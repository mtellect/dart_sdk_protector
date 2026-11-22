import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../consumer/consumer_shim.dart';
import '../../consumer/protected_package_resolver.dart';
import '../logger.dart';

class AppInitCommand extends Command<int> {
  @override
  final String name = 'init';

  @override
  final String description =
      'Registers protected SDK packages in a consumer application and generates the build shim.';

  final Logger logger;

  AppInitCommand({required this.logger}) {
    argParser.addOption(
      'project',
      abbr: 'p',
      help: 'Consumer project root (defaults to the current directory).',
    );
    argParser.addOption(
      'packages',
      help: 'Path to package_config.json (defaults to .dart_tool/package_config.json).',
    );
  }

  @override
  Future<int> run() async {
    final projectRoot = Directory(
      p.absolute(argResults?['project'] as String? ?? Directory.current.path),
    );

    final resolver = ProtectedPackageResolver();
    final resolution = await resolver.resolve(
      projectRoot: projectRoot,
      packageConfigPath: argResults?['packages'] as String?,
    );

    for (final warning in resolution.warnings) {
      logger.warn(warning);
    }

    final shim = ConsumerShim(projectRoot);
    shim.write(resolution.packages);

    logger.success(
      'Registered ${resolution.packages.length} protected SDK package(s):',
    );
    for (final package in resolution.packages) {
      logger.info(
        '  • ${package.name} ${package.manifest.version} '
        '(${package.root.path})',
      );
    }
    logger.info('');
    logger.info('Generated:');
    logger.info('  Config:  ${shim.configFile.path}');
    logger.info('  Starter: ${shim.starterFile.path}');
    logger.info('');
    logger.info(
      'Build with: dart_sdk_protector app build -- flutter build <target> --release',
    );
    logger.event('app_init', {
      'success': true,
      'project': projectRoot.path,
      'packages': resolution.packages
          .map(
            (package) => {
              'name': package.name,
              'version': package.manifest.version,
              'root': package.root.path,
            },
          )
          .toList(),
    });
    return 0;
  }
}
