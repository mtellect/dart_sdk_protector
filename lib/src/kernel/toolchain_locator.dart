import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

class ToolchainArtifacts {
  final String dartAotRuntime;
  final String frontendServerSnapshot;
  final String genSnapshot;
  final String patchedSdk;
  final String patchedSdkProduct;
  final String flutterRoot;
  final String dartVersion;
  final String? flutterVersion;

  ToolchainArtifacts({
    required this.dartAotRuntime,
    required this.frontendServerSnapshot,
    required this.genSnapshot,
    required this.patchedSdk,
    required this.patchedSdkProduct,
    required this.flutterRoot,
    required this.dartVersion,
    required this.flutterVersion,
  });
}

class ToolchainLocator {
  /// Locates all required Dart & Flutter toolchain artifacts dynamically.
  static ToolchainArtifacts locate() {
    final aotRuntime = _resolveDartAotRuntime();
    if (aotRuntime == null) {
      throw const FormatException(
        'Could not locate dartaotruntime binary. Ensure Flutter or Dart SDK is installed.',
      );
    }

    final engineDir = _resolveEngineArtifactsDir();
    if (engineDir == null || !engineDir.existsSync()) {
      throw const FormatException(
        'Could not locate Flutter engine artifacts directory. Ensure Flutter is installed and run `flutter precache`.',
      );
    }

    final frontendServer = _findFileInEngineDir(
      engineDir,
      'frontend_server_aot.dart.snapshot',
    );
    if (frontendServer == null) {
      throw const FormatException(
        'Could not locate frontend_server_aot.dart.snapshot in Flutter engine cache.',
      );
    }

    final genSnapshot = findGenSnapshot(engineDir);
    if (genSnapshot == null) {
      throw const FormatException(
        'Could not locate gen_snapshot in the Flutter engine cache.',
      );
    }

    final patchedSdk = Directory(
      p.join(engineDir.path, 'common', 'flutter_patched_sdk'),
    );
    final patchedSdkProduct = Directory(
      p.join(engineDir.path, 'common', 'flutter_patched_sdk_product'),
    );

    if (!patchedSdk.existsSync()) {
      throw FormatException(
        'Could not locate flutter_patched_sdk at ${patchedSdk.path}.',
      );
    }

    final flutterRoot = _resolveFlutterRoot(engineDir);
    final versionInfo = _readFlutterVersionInfo(flutterRoot);
    final dartVersion =
        versionInfo?['dartSdkVersion'] as String? ??
        Platform.version.split(' ').first;

    return ToolchainArtifacts(
      dartAotRuntime: aotRuntime,
      frontendServerSnapshot: frontendServer,
      genSnapshot: genSnapshot,
      patchedSdk: patchedSdk.path,
      patchedSdkProduct: patchedSdkProduct.existsSync()
          ? patchedSdkProduct.path
          : patchedSdk.path,
      flutterRoot: flutterRoot ?? '',
      dartVersion: dartVersion,
      flutterVersion:
          versionInfo?['flutterVersion'] as String? ??
          versionInfo?['frameworkVersion'] as String?,
    );
  }

  static String? _resolveFlutterRoot(Directory engineDir) {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null && flutterRoot.isNotEmpty) {
      return Directory(flutterRoot).absolute.path;
    }

    // <flutter>/bin/cache/artifacts/engine -> <flutter>
    try {
      final artifactsDir = engineDir.parent;
      final cacheDir = artifactsDir.parent;
      final binDir = cacheDir.parent;
      return binDir.parent.path;
    } catch (_) {
      return null;
    }
  }

  static Map<String, dynamic>? _readFlutterVersionInfo(String? flutterRoot) {
    if (flutterRoot == null || flutterRoot.isEmpty) return null;

    final versionFile = File(
      p.join(flutterRoot, 'bin', 'cache', 'flutter.version.json'),
    );
    if (!versionFile.existsSync()) return null;

    try {
      final decoded = jsonDecode(versionFile.readAsStringSync());
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  static String? _resolveDartAotRuntime() {
    final currentDart = File(Platform.resolvedExecutable);
    final dartDir = currentDart.parent;
    final siblingName = Platform.isWindows
        ? 'dartaotruntime.exe'
        : 'dartaotruntime';
    final sibling = File(p.join(dartDir.path, siblingName));

    if (sibling.existsSync()) return sibling.path;

    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null) {
      final candidate = File(
        p.join(flutterRoot, 'bin', 'cache', 'dart-sdk', 'bin', siblingName),
      );
      if (candidate.existsSync()) return candidate.path;
    }

    return null;
  }

  static Directory? _resolveEngineArtifactsDir() {
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot != null) {
      final dir = Directory(
        p.join(flutterRoot, 'bin', 'cache', 'artifacts', 'engine'),
      );
      if (dir.existsSync()) return dir;
    }

    // Traverse from Platform.resolvedExecutable (e.g. <flutter>/bin/cache/dart-sdk/bin/dart)
    final dartBin = File(Platform.resolvedExecutable).parent;
    final cacheDir = dartBin.parent.parent;
    final engineDir = Directory(p.join(cacheDir.path, 'artifacts', 'engine'));
    if (engineDir.existsSync()) return engineDir;

    return null;
  }

  static String? findGenSnapshot(Directory engineDir) {
    final arch = _hostArch();
    final names = <String>[
      if (Platform.isWindows) 'gen_snapshot_$arch.exe',
      'gen_snapshot_$arch',
      if (Platform.isWindows) 'gen_snapshot.exe',
      'gen_snapshot',
      if (Platform.isWindows) 'gen_snapshot_x64.exe',
      'gen_snapshot_x64',
      if (Platform.isWindows) 'gen_snapshot_arm64.exe',
      'gen_snapshot_arm64',
      if (Platform.isWindows) 'gen_snapshot_ia32.exe',
      'gen_snapshot_ia32',
    ];

    for (final name in names) {
      final candidate = _findFileInEngineDir(engineDir, name);
      if (candidate != null) return candidate;
    }
    return null;
  }

  static String _hostArch() {
    final version = Platform.version.toLowerCase();
    if (version.contains('arm64') || version.contains('aarch64')) {
      return 'arm64';
    }
    if (version.contains('ia32') || version.contains('x86 ')) {
      return 'ia32';
    }
    return 'x64';
  }

  static String? _findFileInEngineDir(Directory engineDir, String filename) {
    final directories = engineDir.listSync().whereType<Directory>().toList();
    directories.sort((a, b) {
      final aProfile = a.path.contains('-profile') ? 1 : 0;
      final bProfile = b.path.contains('-profile') ? 1 : 0;
      return aProfile.compareTo(bProfile);
    });

    for (final directory in directories) {
      final candidate = File(p.join(directory.path, filename));
      if (candidate.existsSync()) return candidate.path;
    }
    return null;
  }
}
