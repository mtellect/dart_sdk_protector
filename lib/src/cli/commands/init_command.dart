import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../../config/protector_config.dart';
import '../logger.dart';

class InitCommand extends Command<int> {
  @override
  final String name = 'init';

  @override
  final String description =
      'Initializes protector.yaml configuration in the current project.';

  final Logger logger;

  InitCommand({required this.logger}) {
    argParser.addFlag(
      'force',
      abbr: 'f',
      negatable: false,
      help: 'Overwrite existing protector.yaml if present.',
    );
  }

  @override
  Future<int> run() async {
    final currentDir = Directory.current.path;
    final configFile = File(p.join(currentDir, 'protector.yaml'));

    if (configFile.existsSync() && !(argResults?['force'] as bool? ?? false)) {
      logger.warn('Configuration file already exists: ${configFile.path}');
      logger.info('Use --force to overwrite.');
      return 1;
    }

    // Try reading package name from pubspec.yaml
    String projectName = 'my_sdk';
    final pubspecFile = File(p.join(currentDir, 'pubspec.yaml'));
    if (pubspecFile.existsSync()) {
      try {
        final pubspec = loadYaml(pubspecFile.readAsStringSync()) as Map?;
        if (pubspec != null && pubspec['name'] is String) {
          projectName = (pubspec['name'] as String).trim();
        }
      } catch (_) {}
    }

    final yamlContent = ProtectorConfig.generateDefaultYaml(
      projectName: projectName,
    );
    configFile.writeAsStringSync(yamlContent);

    logger.success('Generated ${configFile.path}');
    logger.info(
      'Review protector.yaml and verify the public API entrypoint: lib/$projectName.dart',
    );
    logger.event('init', {
      'success': true,
      'config': configFile.path,
      'project': projectName,
    });
    return 0;
  }
}
