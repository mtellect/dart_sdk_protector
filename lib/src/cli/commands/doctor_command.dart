import 'dart:io';

import 'package:args/command_runner.dart';

import '../../kernel/toolchain_locator.dart';
import '../logger.dart';

class DoctorCommand extends Command<int> {
  @override
  final String name = 'doctor';

  @override
  final String description =
      'Diagnoses the local Dart/Flutter environment and toolchain artifacts.';

  final Logger logger;

  DoctorCommand({required this.logger});

  @override
  Future<int> run() async {
    logger.info('Dart SDK Protector Doctor: Diagnosing toolchain...\n');

    bool allHealthy = true;

    // 1. Dart SDK version
    final dartVersion = Platform.version.split(' ').first;
    logger.success(
      'Dart SDK: $dartVersion on ${Platform.operatingSystem} (${Platform.version})',
    );

    // 2. Flutter SDK check
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null) {
      logger.success('FLUTTER_ROOT: $flutterRoot');
    } else {
      logger.warn('FLUTTER_ROOT environment variable is not explicitly set.');
    }

    // 3. dartaotruntime
    final currentDart = File(Platform.resolvedExecutable);
    final dartBin = currentDart.parent;
    final siblingName = Platform.isWindows
        ? 'dartaotruntime.exe'
        : 'dartaotruntime';
    final aotRuntime = File('${dartBin.path}/$siblingName');

    if (aotRuntime.existsSync()) {
      logger.success('dartaotruntime: Found at ${aotRuntime.path}');
    } else {
      logger.error('dartaotruntime: Missing in ${dartBin.path}');
      allHealthy = false;
    }

    // 4. Flutter engine artifacts (frontend_server and gen_snapshot)
    final cacheDir = dartBin.parent.parent;
    final engineDir = Directory('${cacheDir.path}/artifacts/engine');

    File? frontendServer;
    File? genSnapshot;

    if (engineDir.existsSync()) {
      for (final entity in engineDir.listSync()) {
        if (entity is Directory) {
          final fsCandidate = File(
            '${entity.path}/frontend_server_aot.dart.snapshot',
          );
          if (fsCandidate.existsSync()) frontendServer = fsCandidate;
        }
      }
      final gsPath = ToolchainLocator.findGenSnapshot(engineDir);
      if (gsPath != null) genSnapshot = File(gsPath);
    }

    if (frontendServer != null) {
      logger.success(
        'frontend_server_aot snapshot: Found at ${frontendServer.path}',
      );
    } else {
      logger.error(
        'frontend_server_aot snapshot: Not found in engine artifacts.',
      );
      allHealthy = false;
    }

    if (genSnapshot != null) {
      logger.success('gen_snapshot: Found at ${genSnapshot.path}');
    } else {
      logger.error('gen_snapshot: Not found in engine artifacts.');
      allHealthy = false;
    }

    // 5. Patched SDK
    final patchedSdk = Directory(
      '${engineDir.path}/common/flutter_patched_sdk',
    );
    if (patchedSdk.existsSync()) {
      logger.success('flutter_patched_sdk: Found at ${patchedSdk.path}');
    } else {
      logger.error('flutter_patched_sdk: Missing at ${patchedSdk.path}');
      allHealthy = false;
    }

    stdout.writeln();
    if (allHealthy) {
      logger.success(
        'All required toolchain components are available and operational.',
      );
      return 0;
    } else {
      logger.warn(
        'Some toolchain components are missing. Ensure Flutter is installed and run `flutter precache`.',
      );
      return 1;
    }
  }
}
