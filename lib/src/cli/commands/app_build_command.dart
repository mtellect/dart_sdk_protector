import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../consumer/consumer_shim.dart';
import '../../consumer/import_guard.dart';
import '../../consumer/protected_package_resolver.dart';
import '../logger.dart';

class AppBuildCommand extends Command<int> {
  @override
  final String name = 'build';

  @override
  final String description =
      'Builds a consumer application with protected SDK kernels linked into the Flutter compilation.';

  final Logger logger;

  AppBuildCommand({required this.logger}) {
    argParser.addOption(
      'project',
      abbr: 'p',
      help: 'Consumer project root (defaults to the current directory).',
    );
    argParser.addOption(
      'packages',
      help: 'Path to package_config.json (defaults to .dart_tool/package_config.json).',
    );
    argParser.addOption(
      'flutter',
      help: 'Path to the Flutter executable (defaults to FLUTTER_ROOT/bin/flutter or PATH).',
    );
    argParser.addFlag(
      'dry-run',
      defaultsTo: false,
      negatable: false,
      help: 'Validate and print the Flutter command without running it.',
    );
    argParser.addFlag(
      'clean',
      defaultsTo: false,
      negatable: false,
      help: 'Remove generated shim state from the consumer project.',
    );
    argParser.addFlag(
      'no-verify',
      defaultsTo: false,
      negatable: false,
      help: 'Skip package verification and public import enforcement.',
    );
    argParser.addFlag(
      'stock-build',
      defaultsTo: false,
      negatable: false,
      help: 'Use a patched Flutter tool that exposes --frontend-server-starter-path on build commands.',
    );
  }

  @override
  Future<int> run() async {
    final projectRoot = Directory(
      p.absolute(argResults?['project'] as String? ?? Directory.current.path),
    );
    final shim = ConsumerShim(projectRoot);

    if (argResults?['clean'] as bool? ?? false) {
      if (shim.shimDirectory.existsSync()) {
        shim.shimDirectory.deleteSync(recursive: true);
        logger.success('Removed ${shim.shimDirectory.path}');
      } else {
        logger.info('No shim state to clean in ${shim.shimDirectory.path}');
      }
      return 0;
    }

    final flutterArgs = _flutterArgs(argResults?.rest ?? const <String>[]);
    if (flutterArgs.isEmpty) {
      logger.error(
        'No Flutter command supplied. Example: '
        'dart_sdk_protector app build -- flutter build apk --release',
      );
      return 64;
    }

    final verify = !(argResults?['no-verify'] as bool? ?? false);
    final resolver = ProtectedPackageResolver();
    final resolution = await resolver.resolve(
      projectRoot: projectRoot,
      packageConfigPath: argResults?['packages'] as String?,
      verify: verify,
    );

    for (final warning in resolution.warnings) {
      logger.warn(warning);
    }

    if (verify) {
      final violations = ImportGuard().check(
        projectRoot: projectRoot,
        packages: resolution.packages,
      );
      if (violations.isNotEmpty) {
        for (final violation in violations) {
          logger.error(violation.toString());
        }
        logger.error(
          'Public API enforcement rejected ${violations.length} internal SDK import(s).',
        );
        return 1;
      }
    }

    shim.write(resolution.packages);

    final flutterExecutable = _resolveFlutterExecutable();
    final invocation = _buildInvocation(
      flutterArgs,
      shim.starterFile.absolute.path,
      stockBuild: argResults?['stock-build'] as bool? ?? false,
    );
    if (invocation.error != null) {
      logger.error(invocation.error!);
      return 1;
    }

    logger.info(
      'Linking ${resolution.packages.length} protected SDK package(s): '
      '${resolution.packages.map((package) => package.name).join(', ')}',
    );
    logger.verbose(
      'Flutter command: $flutterExecutable ${invocation.args.join(' ')}',
    );

    if (argResults?['dry-run'] as bool? ?? false) {
      logger.info('Dry run: $flutterExecutable ${invocation.args.join(' ')}');
      return 0;
    }

    final environment = <String, String>{
      ...Platform.environment,
      'DART_SDK_PROTECTOR_CONFIG': shim.configFile.absolute.path,
      'FRONTEND_SERVER_STARTER_PATH':
          invocation.frontendServerStarterPath ??
          shim.starterFile.absolute.path,
      if (logger.level == LogLevel.verbose) 'DART_SDK_PROTECTOR_DEBUG': 'true',
    };

    try {
      final process = await Process.start(
        flutterExecutable,
        invocation.args,
        mode: ProcessStartMode.inheritStdio,
        environment: environment,
        runInShell: Platform.isWindows,
        workingDirectory: projectRoot.path,
      );
      final exitCode = await process.exitCode;
      logger.event('app_build', {
        'success': exitCode == 0,
        'dry_run': false,
        'project': projectRoot.path,
        'flutter': flutterExecutable,
        'args': invocation.args,
        'packages': resolution.packages.map((package) => package.name).toList(),
        'exit_code': exitCode,
      });
      return exitCode;
    } on ProcessException catch (e) {
      logger.error('Unable to start Flutter: ${e.message}');
      return 1;
    }
  }

  List<String> _flutterArgs(List<String> raw) {
    final result = <String>[];
    var skipNext = false;

    for (var i = 0; i < raw.length; i++) {
      final arg = raw[i];
      if (skipNext) {
        skipNext = false;
        continue;
      }
      if (arg == '--frontend-server-starter-path') {
        skipNext = true;
        continue;
      }
      if (arg.startsWith('--frontend-server-starter-path=')) {
        continue;
      }
      result.add(arg);
    }

    if (result.isNotEmpty &&
        (result.first == 'flutter' || p.basename(result.first) == 'flutter')) {
      result.removeAt(0);
    }
    if (result.isEmpty) return result;

    const flutterCommands = {
      'build',
      'run',
      'test',
      'assemble',
      'pub',
      'drive',
      'analyze',
      'clean',
      'precache',
      'devices',
      'doctor',
      'upgrade',
    };

    if (!flutterCommands.contains(result.first)) {
      return ['build', ...result];
    }
    return result;
  }

  _FlutterInvocation _buildInvocation(
    List<String> flutterArgs,
    String starterPath, {
    required bool stockBuild,
  }) {
    final args = [...flutterArgs];
    final isBuild = args.first == 'build';
    final subcommand = isBuild && args.length > 1 ? args[1] : null;

    if (isBuild && subcommand == 'web') {
      return const _FlutterInvocation(
        [],
        error:
            'Flutter Web does not consume Dart kernel modules. '
            'Web protection requires a separate JavaScript/Wasm artifact strategy.',
      );
    }
    if (isBuild && subcommand == 'bundle') {
      return const _FlutterInvocation(
        [],
        error:
            '`flutter build bundle` is not supported by the shim. '
            'Use `flutter build <platform>` or `flutter run`/`flutter test`.',
      );
    }

    if (stockBuild &&
        (isBuild || args.first == 'run' || args.first == 'test')) {
      args.add('--frontend-server-starter-path=$starterPath');
      return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
    }

    if (isBuild &&
        (subcommand == 'apk' ||
            subcommand == 'appbundle' ||
            subcommand == 'aar')) {
      args.add(
        '--android-project-arg=frontend-server-starter-path=$starterPath',
      );
      return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
    }

    if (args.first == 'run' || args.first == 'test') {
      args.add('--frontend-server-starter-path=$starterPath');
      return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
    }

    if (args.first == 'assemble') {
      args.add('--define=FrontendServerStarterPath=$starterPath');
      return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
    }

    if (isBuild) {
      // macOS, iOS, Linux, and Windows build scripts read the environment
      // variable. Android is handled through the Gradle project property.
      return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
    }

    return _FlutterInvocation(args, frontendServerStarterPath: starterPath);
  }

  String _resolveFlutterExecutable() {
    final configured = argResults?['flutter'] as String?;
    if (configured != null && configured.trim().isNotEmpty) {
      return configured.trim();
    }

    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null && flutterRoot.isNotEmpty) {
      final candidate = File(
        p.join(
          flutterRoot,
          'bin',
          Platform.isWindows ? 'flutter.bat' : 'flutter',
        ),
      );
      if (candidate.existsSync()) return candidate.path;
    }

    return 'flutter';
  }
}

class _FlutterInvocation {
  final List<String> args;
  final String? frontendServerStarterPath;
  final String? error;

  const _FlutterInvocation(
    this.args, {
    this.frontendServerStarterPath,
    this.error,
  });
}
