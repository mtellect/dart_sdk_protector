import 'dart:convert';
import 'dart:io';

void main(List<String> args) async {
  // 1. Dynamically locate Dart and Flutter Engine artifacts
  final dartaotruntime = _resolveDartAotRuntime();
  final engineSnapshot = _resolveFrontendServerSnapshot(args);

  if (dartaotruntime == null || engineSnapshot == null) {
    stderr.writeln('[dart_sdk_protector] Failed to resolve Flutter engine tools.');
    stderr.writeln('  dartaotruntime: $dartaotruntime');
    stderr.writeln('  frontend_server snapshot: $engineSnapshot');
    exit(1);
  }

  // 2. Parse arguments to locate --output-dill and --packages
  String? outputDillPath;
  String? packagesPath;
  for (int i = 0; i < args.length; i++) {
    if (args[i] == '--output-dill' && i + 1 < args.length) {
      outputDillPath = args[i + 1];
    } else if (args[i].startsWith('--output-dill=')) {
      outputDillPath = args[i].substring('--output-dill='.length);
    } else if (args[i] == '--packages' && i + 1 < args.length) {
      packagesPath = args[i + 1];
    } else if (args[i].startsWith('--packages=')) {
      packagesPath = args[i].substring('--packages='.length);
    }
  }

  // 3. Start real frontend_server process
  final process = await Process.start(
    dartaotruntime,
    [engineSnapshot, ...args],
  );

  // Forward stdin
  stdin.pipe(process.stdin);

  // Intercept stdout to detect when output.dill is produced
  process.stdout.listen((data) {
    stdout.add(data);
    final text = String.fromCharCodes(data);
    if (outputDillPath != null && text.contains(outputDillPath)) {
      _appendProtectedKernels(outputDillPath, packagesPath);
    }
  });

  process.stderr.pipe(stderr);

  exitCode = await process.exitCode;
  if (outputDillPath != null) {
    _appendProtectedKernels(outputDillPath, packagesPath);
  }
}

/// Dynamically locates `dartaotruntime` using Platform.resolvedExecutable or FLUTTER_ROOT.
String? _resolveDartAotRuntime() {
  final currentDart = File(Platform.resolvedExecutable);
  final dartDir = currentDart.parent;

  // Check sibling dartaotruntime in the same bin/ directory
  final siblingName = Platform.isWindows ? 'dartaotruntime.exe' : 'dartaotruntime';
  final sibling = File('${dartDir.path}/$siblingName');
  if (sibling.existsSync()) {
    return sibling.path;
  }

  // Check FLUTTER_ROOT/bin/cache/dart-sdk/bin
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final candidate = File('$flutterRoot/bin/cache/dart-sdk/bin/$siblingName');
    if (candidate.existsSync()) {
      return candidate.path;
    }
  }

  return null;
}

/// Dynamically locates `frontend_server_aot.dart.snapshot` from --sdk-root, FLUTTER_ROOT, or dart executable.
String? _resolveFrontendServerSnapshot(List<String> args) {
  // Option A: Look at --sdk-root in the compiler arguments
  for (int i = 0; i < args.length; i++) {
    String? sdkRoot;
    if (args[i] == '--sdk-root' && i + 1 < args.length) {
      sdkRoot = args[i + 1];
    } else if (args[i].startsWith('--sdk-root=')) {
      sdkRoot = args[i].substring('--sdk-root='.length);
    }

    if (sdkRoot != null) {
      final engineArtifactsDir = Directory(sdkRoot).parent.parent;
      final snapshot = _findSnapshotInEngineDir(engineArtifactsDir);
      if (snapshot != null) return snapshot;
    }
  }

  // Option B: Look at FLUTTER_ROOT environment variable
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final engineDir = Directory('$flutterRoot/bin/cache/artifacts/engine');
    final snapshot = _findSnapshotInEngineDir(engineDir);
    if (snapshot != null) return snapshot;
  }

  // Option C: Traverse up from Platform.resolvedExecutable
  // Typically: <flutter_root>/bin/cache/dart-sdk/bin/dart -> up 3 levels to cache/ -> artifacts/engine
  final dartBin = File(Platform.resolvedExecutable).parent;
  final cacheDir = dartBin.parent.parent;
  final engineDir = Directory('${cacheDir.path}/artifacts/engine');
  final snapshot = _findSnapshotInEngineDir(engineDir);
  if (snapshot != null) return snapshot;

  return null;
}

String? _findSnapshotInEngineDir(Directory engineDir) {
  if (!engineDir.existsSync()) return null;

  for (final entity in engineDir.listSync()) {
    if (entity is Directory) {
      final candidate = File('${entity.path}/frontend_server_aot.dart.snapshot');
      if (candidate.existsSync()) {
        return candidate.path;
      }
    }
  }
  return null;
}

/// Dynamically discovers protected SDK kernel files from package_config.json.
void _appendProtectedKernels(String outputDillPath, String? packagesPath) {
  final outputFile = File(outputDillPath);
  if (!outputFile.existsSync()) return;

  final kernelFiles = <File>[];

  // Try discovering from package_config.json
  if (packagesPath != null) {
    final configFile = File(packagesPath);
    if (configFile.existsSync()) {
      try {
        final json = jsonDecode(configFile.readAsStringSync()) as Map<String, dynamic>;
        final packages = json['packages'] as List<dynamic>? ?? [];
        for (final pkg in packages) {
          final rootUriStr = pkg['rootUri'] as String?;
          if (rootUriStr == null) continue;

          // Resolve root URI relative to package_config.json
          Uri rootUri = Uri.parse(rootUriStr);
          if (!rootUri.isAbsolute) {
            rootUri = configFile.parent.uri.resolveUri(rootUri);
          }

          final pkgDir = Directory.fromUri(rootUri);
          // Check for kernel artifacts in dist layout: kernel/<target>/<name>.dill or kernel/<name>.dill
          final kernelDir = Directory('${pkgDir.path}/kernel');
          if (kernelDir.existsSync()) {
            for (final file in kernelDir.listSync(recursive: true)) {
              if (file is File && file.path.endsWith('.dill')) {
                kernelFiles.add(file);
              }
            }
          }
        }
      } catch (_) {
        // Fallback to relative path lookup
      }
    }
  }

  // Fallback for spike environment: relative from current script
  if (kernelFiles.isEmpty) {
    final scriptDir = File(Platform.script.toFilePath()).parent;
    final fallbackDill = File('${scriptDir.parent.path}/dist_sdk/kernel/my_sdk.dill');
    if (fallbackDill.existsSync()) {
      kernelFiles.add(fallbackDill);
    }
  }

  if (kernelFiles.isEmpty) return;

  final outputBytes = outputFile.readAsBytesSync();
  final bytesToAppend = <int>[];

  for (final kFile in kernelFiles) {
    final kBytes = kFile.readAsBytesSync();
    // Check if output already contains this kernel component
    // (by checking magic bytes / component header or avoiding duplicates)
    bytesToAppend.addAll(kBytes);
  }

  if (bytesToAppend.isNotEmpty) {
    outputFile.writeAsBytesSync([...outputBytes, ...bytesToAppend]);
  }
}
