import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../api/api_analyzer.dart';
import '../../api/api_metadata.dart';
import '../../api/leak_detector.dart';
import '../../api/stub_generator.dart';
import '../../config/protector_config.dart';
import '../logger.dart';

class AnalyzeCommand extends Command<int> {
  @override
  final String name = 'analyze';

  @override
  final String description =
      'Analyzes public API surface, checks for internal leaks, and generates stubs.';

  final Logger logger;

  AnalyzeCommand({required this.logger}) {
    argParser.addOption(
      'config',
      abbr: 'c',
      help: 'Path to protector.yaml (defaults to current directory).',
    );
    argParser.addFlag(
      'stubs',
      defaultsTo: true,
      help: 'Generate public API stubs.',
    );
    argParser.addFlag(
      'strict',
      defaultsTo: false,
      help: 'Treat warnings as errors.',
    );
  }

  @override
  Future<int> run() async {
    final configPath =
        (argResults?['config'] as String?) ??
        p.join(Directory.current.path, 'protector.yaml');
    final configFile = File(configPath);

    if (!configFile.existsSync()) {
      logger.error('Configuration file not found: $configPath');
      logger.info(
        'Run `dart_sdk_protector init` first to generate a starter configuration.',
      );
      return 1;
    }

    final projectRoot = configFile.parent.path;
    final config = ProtectorConfig.fromFile(configFile);
    logger.info(
      'Analyzing public API contract for: ${config.name} (${config.entrypoint})...',
    );

    final analyzer = ApiAnalyzer(config: config, projectRoot: projectRoot);
    final package = await analyzer.extractPublicApi();

    logger.info(
      'Discovered ${package.libraries.length} library(ies) and ${package.publicImportUris.length} public URI(s):',
    );
    for (final uri in package.publicImportUris) {
      logger.info('  • $uri');
    }

    // Run leak detection
    final leakDetector = LeakDetector();
    final leaks = leakDetector.analyze(package);

    int errorCount = 0;
    int warningCount = 0;

    for (final leak in leaks) {
      if (leak.severity == LeakSeverity.error) {
        errorCount++;
        logger.error('[ERROR] ${leak.location}: ${leak.message}');
      } else {
        warningCount++;
        logger.warn('[WARN]  ${leak.location}: ${leak.message}');
      }
    }

    final isStrict = argResults?['strict'] as bool? ?? false;
    if (errorCount > 0 || (isStrict && warningCount > 0)) {
      logger.error(
        'Analysis failed: $errorCount error(s), $warningCount warning(s).',
      );
      return 1;
    }

    logger.success('No public API leaks detected.');

    // Generate Stubs and API metadata if requested
    final shouldGenerateStubs = argResults?['stubs'] as bool? ?? true;
    if (shouldGenerateStubs) {
      final stubGenerator = StubGenerator();
      final outputDir = config.resolveOutputPath(projectRoot);

      for (final lib in package.libraries) {
        final stubSource = stubGenerator.generateLibraryStub(lib);
        final stubFile = File(
          p.join(outputDir, 'lib', p.basename(config.entrypoint)),
        );
        stubFile.parent.createSync(recursive: true);
        stubFile.writeAsStringSync(stubSource);
        logger.success('Generated stub: ${stubFile.path}');
      }

      // Generate api.json
      final metadata = ApiMetadata.fromPackage(package);
      final apiJsonFile = File(p.join(outputDir, 'metadata', 'api.json'));
      metadata.writeToFile(apiJsonFile);
      logger.success(
        'Generated API metadata: ${apiJsonFile.path} (Hash: ${metadata.apiHash.substring(0, 8)}...)',
      );
    }

    return 0;
  }
}
