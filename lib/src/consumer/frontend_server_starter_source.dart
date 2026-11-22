/// Self-contained Dart source generated into the consumer project.
///
/// Flutter launches this file as:
///
///     <engine-dart> frontend_server_starter.dart <normal frontend server args>
///
/// It must not import any packages from the consumer application or from
/// `dart_sdk_protector`; Flutter starts it with a minimal context.
const String frontendServerStarterSource = r'''
import 'dart:convert';
import 'dart:io';

Future<void> main(List<String> args) async {
  try {
    final config = _loadConfig();
    final code = await _run(args, config);
    exit(code);
  } catch (error, stack) {
    stderr.writeln('[dart_sdk_protector] $error');
    if (Platform.environment['DART_SDK_PROTECTOR_DEBUG'] == 'true') {
      stderr.writeln(stack);
    }
    exit(1);
  }
}

Future<int> _run(List<String> args, _StarterConfig config) async {
  final hasAot = _hasFlag(args, '--aot');
  final hasIncremental = _hasFlag(args, '--incremental');
  final outputDill = _flagValue(args, '--output-dill');

  if (config.kernels.isEmpty) {
    return _runPassthrough(args);
  }

  if (hasAot && outputDill != null) {
    return _runAot(args, config.kernels, outputDill);
  }
  if (hasIncremental) {
    stderr.writeln(
      '[dart_sdk_protector] Debug/incremental builds are not supported by this '
      'release. Use a release/profile build or a vendor-provided debug artifact.',
    );
    return 2;
  }
  return _runBatchImport(args, config.kernels);
}

Future<int> _runBatchImport(List<String> args, List<_Kernel> kernels) async {
  final withImports = <String>[...args];
  for (final kernel in kernels) {
    withImports.add('--import-dill=${kernel.path}');
  }
  return _runPassthrough(withImports);
}

Future<int> _runAot(
  List<String> args,
  List<_Kernel> kernels,
  String outputDill,
) async {
  final tools = _resolveTools(args);
  final combinedPath = '$outputDill.protector_combined';
  final combinedFile = File(combinedPath);
  final packageConfig = _flagValue(args, '--packages');
  final buildPackages = _writeBuildPackageConfig(
    packageConfig,
    outputDill,
  );

  try {
    if (combinedFile.existsSync()) {
      combinedFile.deleteSync();
    }

    final phase1 = _phase1Args(
      args,
      combinedPath,
      kernels,
      buildPackages,
    );
    _debug('phase 1: ${phase1.join(' ')}');
    final phase1Result = await _runCaptured(tools, phase1);
    if (phase1Result.exitCode != 0) {
      stdout.write(phase1Result.stdout);
      stderr.write(phase1Result.stderr);
      return phase1Result.exitCode;
    }
    if (!combinedFile.existsSync()) {
      stderr.writeln('[dart_sdk_protector] phase 1 did not produce $combinedPath');
      return 1;
    }

    // Phase 1 intentionally excludes imported libraries from its output.
    // Append the vendor kernel components to form a complete component.
    _appendKernels(combinedPath, kernels);

    final phase2 = _phase2Args(args, combinedPath);
    _debug('phase 2: ${phase2.join(' ')}');
    final phase2Result = await _runCaptured(tools, phase2);
    stdout.write(phase2Result.stdout);
    stderr.write(phase2Result.stderr);

    if (phase2Result.exitCode == 0 && !File(outputDill).existsSync()) {
      stderr.writeln('[dart_sdk_protector] AOT phase did not produce $outputDill');
      return 1;
    }
    return phase2Result.exitCode;
  } finally {
    if (combinedFile.existsSync()) {
      try {
        combinedFile.deleteSync();
      } catch (_) {
        // Best-effort cleanup.
      }
    }
    if (buildPackages != null) {
      try {
        final file = File(buildPackages);
        if (file.existsSync()) file.deleteSync();
      } catch (_) {
        // Best-effort cleanup.
      }
    }
  }
}

List<String> _phase1Args(
  List<String> args,
  String combinedPath,
  List<_Kernel> kernels,
  String? buildPackages,
) {
  final result = <String>[];
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--aot' || arg == '--tfa' || arg == '--no-link-platform') {
      continue;
    }
    if (arg == '--target-os' || arg == '--recorded-uses' || arg == '--packages') {
      i++;
      continue;
    }
    if (arg.startsWith('--target-os=') ||
        arg.startsWith('--recorded-uses=') ||
        arg.startsWith('--packages=') ||
        arg.startsWith('--from-dill=') ||
        arg.startsWith('--import-dill=')) {
      continue;
    }
    if (arg == '--from-dill' || arg == '--import-dill') {
      i++;
      continue;
    }
    if (arg == '--output-dill') {
      i++;
      continue;
    }
    if (arg.startsWith('--output-dill=')) {
      continue;
    }
    result.add(arg);
  }

  if (buildPackages != null) {
    result.add('--packages=$buildPackages');
  }
  result.add('--output-dill=$combinedPath');
  for (final kernel in kernels) {
    result.add('--import-dill=${kernel.path}');
  }
  return result;
}

List<String> _phase2Args(List<String> args, String combinedPath) {
  final result = <String>[];
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == '--from-dill' || arg == '--import-dill') {
      i++;
      continue;
    }
    if (arg.startsWith('--from-dill=') || arg.startsWith('--import-dill=')) {
      continue;
    }
    result.add(arg);
  }

  result.add('--from-dill=$combinedPath');
  return result;
}

/// Creates a build-only package config that omits protected SDK packages.
/// Their libraries are supplied by --import-dill instead of source stubs.
String? _writeBuildPackageConfig(String? packagesPath, String outputDill) {
  if (packagesPath == null) return null;
  final configFile = File(packagesPath);
  if (!configFile.existsSync()) return null;

  try {
    final decoded = jsonDecode(configFile.readAsStringSync());
    if (decoded is! Map) return null;
    final rawPackages = decoded['packages'];
    if (rawPackages is! List) return null;

    final filtered = <Object?>[];
    for (final raw in rawPackages) {
      if (raw is! Map) continue;
      final name = raw['name']?.toString();
      final rootUri = raw['rootUri']?.toString();
      if (name == null || rootUri == null) continue;

      Uri uri = Uri.parse(rootUri);
      if (!uri.isAbsolute) {
        uri = configFile.parent.uri.resolveUri(uri);
      }
      final root = Directory.fromUri(uri);
      final protectedManifest = File(
        _join(_join(root.path, 'metadata'), 'sdk_manifest.json'),
      );
      if (protectedManifest.existsSync()) continue;
      final rewritten = Map<String, Object?>.from(raw);
      rewritten['rootUri'] = root.uri.toString();
      filtered.add(rewritten);
    }

    final result = Map<String, Object?>.from(decoded);
    result['packages'] = filtered;
    final output = File('$outputDill.protector_packages.json');
    output.writeAsStringSync(jsonEncode(result));
    return output.path;
  } catch (_) {
    return null;
  }
}

Future<int> _runIncremental(
  List<String> args,
  List<_Kernel> kernels,
  String outputDill,
) async {
  final tools = _resolveTools(args);
  final process = await Process.start(tools.dartAotRuntime, [
    tools.frontendServerSnapshot,
    ...args,
  ]);

  final stdinFuture = stdin.pipe(process.stdin);
  final stderrFuture = process.stderr.pipe(stderr);
  String? boundaryKey;

  await for (final line
      in process.stdout.transform(utf8.decoder).transform(const LineSplitter())) {
    if (boundaryKey == null && line.startsWith('result ')) {
      boundaryKey = line.substring('result '.length);
      stdout.writeln(line);
      continue;
    }

    if (boundaryKey != null && _isResultLine(line, boundaryKey)) {
      _appendKernels(outputDill, kernels);
      stdout.writeln(line);
      boundaryKey = null;
      continue;
    }

    stdout.writeln(line);
  }

  await stdinFuture.catchError((_) {});
  await stderrFuture.catchError((_) {});
  return process.exitCode;
}

Future<int> _runPassthrough(List<String> args) async {
  final tools = _resolveTools(args);
  final process = await Process.start(
    tools.dartAotRuntime,
    [tools.frontendServerSnapshot, ...args],
    mode: ProcessStartMode.inheritStdio,
  );
  return process.exitCode;
}

Future<_ProcessResult> _runCaptured(_Tools tools, List<String> args) async {
  final process = await Process.start(tools.dartAotRuntime, [
    tools.frontendServerSnapshot,
    ...args,
  ]);
  await process.stdin.close();

  final stdoutFuture = process.stdout.transform(utf8.decoder).join();
  final stderrFuture = process.stderr.transform(utf8.decoder).join();
  final exitCode = await process.exitCode;
  return _ProcessResult(
    exitCode,
    await stdoutFuture,
    await stderrFuture,
  );
}

void _appendKernels(String outputDill, List<_Kernel> kernels) {
  final outputFile = File(outputDill);
  if (!outputFile.existsSync()) return;

  List<int> outputBytes = outputFile.readAsBytesSync();
  var changed = false;
  for (final kernel in kernels) {
    final kernelFile = File(kernel.path);
    if (!kernelFile.existsSync()) {
      throw '[dart_sdk_protector] Missing protected kernel: ${kernel.path}';
    }
    final kernelBytes = kernelFile.readAsBytesSync();
    if (!_containsBytes(outputBytes, kernelBytes)) {
      outputBytes = <int>[...outputBytes, ...kernelBytes];
      changed = true;
    }
  }

  if (changed) {
    final temp = File('$outputDill.protector_tmp');
    temp.writeAsBytesSync(outputBytes, flush: true);
    temp.renameSync(outputDill);
  }
}

bool _isResultLine(String line, String boundaryKey) {
  if (!line.startsWith(boundaryKey) || line.length <= boundaryKey.length) {
    return false;
  }
  final space = line.lastIndexOf(' ');
  if (space <= boundaryKey.length) return false;
  return int.tryParse(line.substring(space + 1).trim()) != null;
}

bool _containsBytes(List<int> haystack, List<int> needle) {
  if (needle.isEmpty) return true;
  if (needle.length > haystack.length) return false;
  final first = needle.first;
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    if (haystack[i] != first) continue;
    var matches = true;
    for (var j = 1; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        matches = false;
        break;
      }
    }
    if (matches) return true;
  }
  return false;
}

bool _hasFlag(List<String> args, String name) {
  return args.any((arg) => arg == name || arg.startsWith('$name='));
}

String? _flagValue(List<String> args, String name) {
  for (var i = 0; i < args.length; i++) {
    final arg = args[i];
    if (arg == name && i + 1 < args.length) {
      return args[i + 1];
    }
    if (arg.startsWith('$name=')) {
      return arg.substring(name.length + 1);
    }
  }
  return null;
}

_Tools _resolveTools(List<String> args) {
  final dartAotRuntime = _resolveDartAotRuntime();
  if (dartAotRuntime == null) {
    throw '[dart_sdk_protector] Could not locate dartaotruntime.';
  }

  final frontendServerSnapshot = _resolveFrontendServerSnapshot(args);
  if (frontendServerSnapshot == null) {
    throw '[dart_sdk_protector] Could not locate frontend_server_aot.dart.snapshot.';
  }

  return _Tools(dartAotRuntime, frontendServerSnapshot);
}

String? _resolveDartAotRuntime() {
  final dartDir = File(Platform.resolvedExecutable).parent;
  final siblingName = Platform.isWindows ? 'dartaotruntime.exe' : 'dartaotruntime';
  final sibling = File(_join(dartDir.path, siblingName));
  if (sibling.existsSync()) return sibling.path;

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final dartSdkBin = _join(
      _join(_join(_join(flutterRoot, 'bin'), 'cache'), 'dart-sdk'),
      'bin',
    );
    final runtime = File(_join(dartSdkBin, siblingName));
    if (runtime.existsSync()) return runtime.path;
  }
  return null;
}

String? _resolveFrontendServerSnapshot(List<String> args) {
  final sdkRoot = _flagValue(args, '--sdk-root');
  if (sdkRoot != null) {
    final engineDir = Directory(_join(Directory(sdkRoot).parent.path, '..'));
    final snapshot = _findSnapshot(engineDir);
    if (snapshot != null) return snapshot;
  }

  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final engineDir = Directory(
      _join(
        _join(_join(_join(flutterRoot, 'bin'), 'cache'), 'artifacts'),
        'engine',
      ),
    );
    final snapshot = _findSnapshot(engineDir);
    if (snapshot != null) return snapshot;
  }

  final dartDir = File(Platform.resolvedExecutable).parent;
  final cacheDir = Directory(dartDir.path).parent.parent;
  final engineDir = Directory(
    _join(_join(cacheDir.path, 'artifacts'), 'engine'),
  );
  final snapshot = _findSnapshot(engineDir);
  if (snapshot != null) return snapshot;

  return null;
}

String? _findSnapshot(Directory engineDir) {
  if (!engineDir.existsSync()) return null;
  for (final entity in engineDir.listSync()) {
    if (entity is Directory) {
      final candidate = File(
        _join(entity.path, 'frontend_server_aot.dart.snapshot'),
      );
      if (candidate.existsSync()) return candidate.path;
    }
  }
  return null;
}

_StarterConfig _loadConfig() {
  final scriptFile = File.fromUri(Platform.script);
  final configPath = Platform.environment['DART_SDK_PROTECTOR_CONFIG'] ??
      _join(scriptFile.parent.path, 'consumer_config.json');
  final configFile = File(configPath);
  if (!configFile.existsSync()) {
    return const _StarterConfig([]);
  }

  try {
    final decoded = jsonDecode(configFile.readAsStringSync());
    if (decoded is! Map) return const _StarterConfig([]);
    final packages = decoded['protected_packages'];
    if (packages is! List) return const _StarterConfig([]);

    final kernels = <_Kernel>[];
    for (final pkg in packages) {
      if (pkg is! Map) continue;
      final pkgKernels = pkg['kernels'];
      if (pkgKernels is! List) continue;
      for (final kernel in pkgKernels) {
        if (kernel is! Map) continue;
        final path = kernel['path']?.toString();
        if (path == null || path.isEmpty) continue;
        final target = kernel['target']?.toString() ?? 'flutter';
        if (target != 'flutter') continue;
        kernels.add(_Kernel(path, kernel['sha256']?.toString() ?? ''));
      }
    }
    return _StarterConfig(kernels);
  } catch (error) {
    stderr.writeln('[dart_sdk_protector] Invalid consumer config: $error');
    return const _StarterConfig([]);
  }
}

String _join(String left, String right) {
  if (left.endsWith(Platform.pathSeparator)) return '$left$right';
  return '$left${Platform.pathSeparator}$right';
}

void _debug(String message) {
  if (Platform.environment['DART_SDK_PROTECTOR_DEBUG'] == 'true') {
    stderr.writeln('[dart_sdk_protector] $message');
  }
}

class _StarterConfig {
  final List<_Kernel> kernels;

  const _StarterConfig(this.kernels);
}

class _Kernel {
  final String path;
  final String sha256;

  const _Kernel(this.path, this.sha256);
}

class _Tools {
  final String dartAotRuntime;
  final String frontendServerSnapshot;

  const _Tools(this.dartAotRuntime, this.frontendServerSnapshot);
}

class _ProcessResult {
  final int exitCode;
  final String stdout;
  final String stderr;

  const _ProcessResult(this.exitCode, this.stdout, this.stderr);
}
''';
