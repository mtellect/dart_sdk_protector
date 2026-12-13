import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../config/protector_config.dart';
import '../../kernel/toolchain_locator.dart';
import '../../packaging/sdk_packager.dart';
import '../logger.dart';

class BuildCommand extends Command<int> {
  @override
  final String name = 'build';

  @override
  final String description =
      'Compiles the SDK implementation into a protected kernel and assembles a distributable package.';

  final Logger logger;

  BuildCommand({required this.logger}) {
    argParser.addOption(
      'config',
      abbr: 'c',
      help: 'Path to protector.yaml (defaults to ./protector.yaml).',
    );
    argParser.addOption(
      'output',
      abbr: 'o',
      help: 'Override the output directory from protector.yaml.',
    );
    argParser.addOption(
      'target',
      defaultsTo: 'flutter',
      allowed: ['flutter'],
      help: 'Compilation target for the kernel module (Flutter only in this release).',
    );
    argParser.addFlag(
      'strict',
      defaultsTo: false,
      help: 'Treat public API warnings as errors.',
    );
    argParser.addFlag(
      'rename-symbols',
      negatable: false,
      help: 'Experimentally rename private/internal kernel symbols while preserving public API names.',
    );
    argParser.addOption(
      'signing-key',
      help: 'Ed25519 private key file (base64 or hex). Enables signing for this build.',
    );
    argParser.addOption(
      'signing-key-id',
      help: 'Signing key identifier recorded in the manifest.',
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
      logger.info('Run `dart_sdk_protector init` first.');
      return 1;
    }

    final projectRoot = configFile.parent.path;
    var config = ProtectorConfig.fromFile(configFile);
    final outputOverride = argResults?['output'] as String?;
    if (outputOverride != null && outputOverride.trim().isNotEmpty) {
      config = config.copyWith(output: outputOverride.trim());
    }

    if (config.protection.embedSourceText) {
      logger.warn(
        'protection.embed_source_text is enabled. The kernel will contain '
        'Dart source text; do not use this for production distribution.',
      );
    }
    if (!File(p.join(projectRoot, 'LICENSE')).existsSync()) {
      logger.warn(
        'No LICENSE file found in the vendor project. A private registry may '
        'accept the package, but pub.dev publishing requires a LICENSE.',
      );
    }

    if (argResults?['rename-symbols'] as bool? ?? false) {
      config = config.copyWith(
        protection: config.protection.copyWith(renameInternalSymbols: true),
      );
    }

    final signingKey = argResults?['signing-key'] as String?;
    if (signingKey != null && signingKey.trim().isNotEmpty) {
      config = config.copyWith(
        signing: SigningConfig(
          enabled: true,
          privateKey: signingKey.trim(),
          publicKey: config.signing.publicKey,
          keyId:
              (argResults?['signing-key-id'] as String?) ??
              config.signing.keyId,
        ),
      );
    }

    final target = argResults?['target'] as String? ?? 'flutter';
    final strict = argResults?['strict'] as bool? ?? false;

    logger.info('Building protected SDK: ${config.name}');
    logger.info('  Project root: $projectRoot');
    logger.info('  Entrypoint:   ${config.entrypoint}');
    logger.info('  Target:       $target');
    logger.info('  Output:       ${config.resolveOutputPath(projectRoot)}');

    final toolchain = ToolchainLocator.locate();
    logger.verbose('Dart runtime: ${toolchain.dartAotRuntime}');
    logger.verbose('Frontend server: ${toolchain.frontendServerSnapshot}');
    logger.verbose(
      'Flutter SDK: ${toolchain.flutterVersion ?? 'unknown'} (${toolchain.flutterRoot})',
    );

    final packager = SdkPackager(
      config: config,
      projectRoot: projectRoot,
      toolchain: toolchain,
    );

    final result = await packager.build(target: target, strictLeaks: strict);

    for (final warning in result.warnings) {
      logger.warn(warning);
    }

    logger.success('Protected package built: ${result.distDirectory.path}');
    logger.info('  Version:        ${result.manifest.version}');
    logger.info('  Kernel:         ${result.compileResult.kernelFile.path}');
    logger.info('  Kernel size:    ${result.compileResult.byteSize} bytes');
    logger.info('  Kernel SHA-256: ${result.compileResult.sha256Hash}');
    logger.info('  API hash:       ${result.manifest.publicApiHash}');
    logger.info('  Files tracked:  ${result.checksums.files.length}');
    logger.info('  Signed:         ${result.signed ? 'yes' : 'no'}');
    logger.info('  Renamed symbols: ${result.symbolRenames.length}');

    if (logger.level == LogLevel.verbose &&
        result.compileResult.compilerOutput.trim().isNotEmpty) {
      logger.verbose(
        'Compiler output:\n${result.compileResult.compilerOutput}',
      );
    }

    return 0;
  }
}
