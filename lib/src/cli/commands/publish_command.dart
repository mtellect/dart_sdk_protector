import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../config/protector_config.dart';
import '../../publishing/publish_preflight.dart';
import '../exit_codes.dart';
import '../logger.dart';

class PublishCommand extends Command<int> {
  @override
  final String name = 'publish';

  @override
  final String description =
      'Runs pre-publish validation and publishes a protected package to a registry.';

  final Logger logger;

  PublishCommand({required this.logger}) {
    argParser.addOption(
      'config',
      abbr: 'c',
      help: 'Path to protector.yaml, used to locate dist/ and the publish server.',
    );
    argParser.addOption(
      'package',
      abbr: 'p',
      help: 'Protected package directory (defaults to <config output> or ./dist).',
    );
    argParser.addOption(
      'server',
      help: 'Private registry URL for `dart pub publish --server`.',
    );
    argParser.addOption(
      'public-key',
      help: 'Pinned Ed25519 public key for verifying a signed manifest.',
    );
    argParser.addFlag(
      'dry-run',
      negatable: false,
      help: 'Validate the package with `dart pub publish --dry-run`.',
    );
    argParser.addFlag(
      'force',
      negatable: false,
      help: 'Pass --force to `dart pub publish`.',
    );
    argParser.addFlag(
      'require-signature',
      negatable: false,
      help: 'Fail preflight if the package manifest is not signed.',
    );
    argParser.addFlag(
      'skip-preflight',
      negatable: false,
      help: 'Skip protector preflight validation before invoking pub.',
    );
  }

  @override
  Future<int> run() async {
    ProtectorConfig? config;
    final configPath = argResults?['config'] as String?;
    if (configPath != null && configPath.trim().isNotEmpty) {
      final configFile = File(configPath);
      if (!configFile.existsSync()) {
        logger.error('Configuration file not found: ${configFile.path}');
        return ExitCodes.usage;
      }
      config = ProtectorConfig.fromFile(configFile);
    }

    final projectRoot = configPath != null
        ? File(configPath).parent.path
        : Directory.current.path;
    final packageOption = argResults?['package'] as String?;
    final packageDir = packageOption != null && packageOption.trim().isNotEmpty
        ? Directory(p.absolute(packageOption))
        : config != null
        ? Directory(config.resolveOutputPath(projectRoot))
        : Directory(p.join(Directory.current.path, 'dist'));

    if (!packageDir.existsSync()) {
      logger.error('Package directory not found: ${packageDir.path}');
      logger.info('Run `dart_sdk_protector build` first.');
      logger.event('publish', {
        'success': false,
        'package': packageDir.path,
        'error': 'package_not_found',
      });
      return ExitCodes.failure;
    }

    final server = (argResults?['server'] as String?)?.trim().isNotEmpty == true
        ? (argResults!['server'] as String).trim()
        : config?.distribution.publishServer;
    final dryRun = argResults?['dry-run'] as bool? ?? false;
    final force = argResults?['force'] as bool? ?? false;
    final skipPreflight = argResults?['skip-preflight'] as bool? ?? false;

    PublishPreflightResult? preflight;
    if (!skipPreflight) {
      logger.info('Running pre-publish validation for ${packageDir.path}...');
      preflight = await PublishPreflight().check(
        packageDirectory: packageDir,
        projectRoot: projectRoot,
        pinnedPublicKey: argResults?['public-key'] as String?,
        requireSignature: argResults?['require-signature'] as bool? ?? false,
      );

      for (final warning in preflight.warnings) {
        logger.warn(warning);
      }
      for (final error in preflight.errors) {
        logger.error(error);
      }

      logger.info(
        'Package size: ${_formatBytes(preflight.totalBytes)} '
        'across ${preflight.fileCount} file(s).',
      );
      if (preflight.largestFiles.isNotEmpty) {
        logger.info('Largest files:');
        for (final entry in preflight.largestFiles.entries) {
          logger.info(
            '  ${_formatBytes(entry.value).padLeft(10)}  ${entry.key}',
          );
        }
      }

      if (preflight.hasErrors) {
        logger.event('publish', {
          'success': false,
          'package': packageDir.path,
          'server': server,
          'dry_run': dryRun,
          'errors': preflight.errors,
          'warnings': preflight.warnings,
          'bytes': preflight.totalBytes,
          'files': preflight.fileCount,
        });
        return ExitCodes.failure;
      }
    }

    if (server == null || server.isEmpty) {
      logger.warn(
        'No private server configured. `dart pub publish` will use the '
        'default registry (pub.dev).',
      );
    }

    final args = <String>['pub', 'publish'];
    if (dryRun) args.add('--dry-run');
    if (force) args.add('--force');
    if (server != null && server.isNotEmpty) {
      args.addAll(['--server', server]);
    }

    logger.info(
      '${dryRun ? 'Dry-run publishing' : 'Publishing'} '
      '${config?.name ?? p.basename(packageDir.path)}'
      '${server != null ? ' to $server' : ''}...',
    );

    final result = await _runPub(args, packageDir);
    logger.event('publish', {
      'success': result.exitCode == 0,
      'package': packageDir.path,
      'server': server,
      'dry_run': dryRun,
      'exit_code': result.exitCode,
      if (preflight != null) ...{
        'warnings': preflight.warnings,
        'bytes': preflight.totalBytes,
        'files': preflight.fileCount,
      },
      if (logger.json) 'stdout': result.stdout,
      if (logger.json) 'stderr': result.stderr,
    });
    return result.exitCode;
  }

  Future<_PubResult> _runPub(
    List<String> args,
    Directory workingDirectory,
  ) async {
    if (logger.json) {
      final result = await Process.run(
        Platform.resolvedExecutable,
        args,
        workingDirectory: workingDirectory.path,
      );
      return _PubResult(
        result.exitCode,
        result.stdout.toString(),
        result.stderr.toString(),
      );
    }

    final process = await Process.start(
      Platform.resolvedExecutable,
      args,
      workingDirectory: workingDirectory.path,
      mode: ProcessStartMode.inheritStdio,
    );
    final exitCode = await process.exitCode;
    return _PubResult(exitCode, '', '');
  }

  String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} KB';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _PubResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const _PubResult(this.exitCode, this.stdout, this.stderr);
}
