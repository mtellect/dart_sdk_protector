import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../api/api_analyzer.dart';
import '../api/api_metadata.dart';
import '../api/leak_detector.dart';
import '../api/stub_generator.dart';
import '../config/protector_config.dart';
import '../kernel/kernel_compiler.dart';
import '../kernel/toolchain_locator.dart';
import '../protection/kernel_ast_symbol_renamer.dart';
import '../toolchain/toolchain_compatibility.dart';
import 'checksums.dart';
import 'manifest.dart';
import 'signing.dart';

class PackageBuildResult {
  final Directory distDirectory;
  final SdkManifest manifest;
  final ChecksumRecord checksums;
  final CompileResult compileResult;
  final bool signed;
  final bool plugin;
  final Map<String, String> symbolRenames;
  final List<String> warnings;

  PackageBuildResult({
    required this.distDirectory,
    required this.manifest,
    required this.checksums,
    required this.compileResult,
    required this.signed,
    required this.symbolRenames,
    this.plugin = false,
    this.warnings = const [],
  });
}

class SdkPackager {
  final ProtectorConfig config;
  final String projectRoot;
  final ToolchainArtifacts toolchain;

  SdkPackager({
    required this.config,
    required this.projectRoot,
    required this.toolchain,
  });

  /// Builds and packages the protected SDK into the configured output directory.
  Future<PackageBuildResult> build({
    String target = 'flutter',
    bool strictLeaks = false,
  }) async {
    if (config.protection.strategy != 'kernel') {
      throw FormatException(
        'Unsupported protection strategy "${config.protection.strategy}". '
        'Only "kernel" is implemented in this release.',
      );
    }
    if (target != 'flutter') {
      throw FormatException(
        'Unsupported target "$target". Only the Flutter target is implemented '
        'in this release.',
      );
    }

    final compatibilityIssues = ToolchainCompatibility.validate(
      toolchain: toolchain,
      dartConstraint: config.compatibility.dartSdk,
      flutterConstraint: config.compatibility.flutterSdk,
    );
    if (compatibilityIssues.isNotEmpty) {
      throw FormatException(
        'The local toolchain does not satisfy the configured compatibility '
        'constraints:\n${compatibilityIssues.join('\n')}',
      );
    }

    final pubspecInfo = _readPubspecInfo();
    if (pubspecInfo.name != config.name) {
      throw FormatException(
        'protector.yaml name "${config.name}" does not match pubspec.yaml '
        'name "${pubspecInfo.name}".',
      );
    }

    // Analyze and validate before touching an existing distribution.
    final analyzer = ApiAnalyzer(config: config, projectRoot: projectRoot);
    final publicPackage = await analyzer.extractPublicApi();

    final leakDetector = LeakDetector();
    final leaks = leakDetector.analyze(publicPackage);
    final errors = leaks
        .where((l) => l.severity == LeakSeverity.error)
        .toList();
    if (errors.isNotEmpty || (strictLeaks && leaks.isNotEmpty)) {
      throw FormatException(
        'Public API leak detection failed with ${errors.length} error(s) and ${leaks.length - errors.length} warning(s):\n'
        '${leaks.join('\n')}',
      );
    }

    final distDir = Directory(config.resolveOutputPath(projectRoot));
    final stagingDir = Directory(
      p.join(distDir.parent.path, '.${p.basename(distDir.path)}.staging'),
    );
    if (stagingDir.existsSync()) {
      stagingDir.deleteSync(recursive: true);
    }
    stagingDir.createSync(recursive: true);

    try {
      // 1. Generate public API stubs. The stub path is derived from the public
      // package URI so it matches the URI compiled into the kernel.
      final stubGenerator = StubGenerator();
      final stubPaths = <String>{};
      for (final library in publicPackage.libraries) {
        final relativePath = _relativeLibraryPath(library.uri);
        final stubFile = File(p.join(stagingDir.path, 'lib', relativePath));
        stubFile.parent.createSync(recursive: true);
        stubFile.writeAsStringSync(stubGenerator.generateLibraryStub(library));
        stubPaths.add(p.normalize(relativePath));
      }

      // 2. Generate API metadata.
      final apiMetadata = ApiMetadata.fromPackage(publicPackage);
      final apiJsonFile = File(p.join(stagingDir.path, 'metadata', 'api.json'));
      apiMetadata.writeToFile(apiJsonFile);

      // 3. Compile the vendor implementation into a kernel module.
      final relativeKernelPath = p.join(
        'kernel',
        target,
        '${config.name}.dill',
      );
      final manifestKernelPath = p.posix.join(
        'kernel',
        target,
        '${config.name}.dill',
      );
      final compiledKernelFile = File(
        p.join(stagingDir.path, relativeKernelPath),
      );
      final compiler = KernelCompiler(
        config: config,
        projectRoot: projectRoot,
        toolchain: toolchain,
      );
      var compileResult = await compiler.compile(
        outputDillPath: compiledKernelFile.path,
        target: target,
      );

      final vendorSources = Directory(p.join(projectRoot, 'lib'))
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList();
      if (!KernelCompiler.verifyNoEmbeddedSource(
        compileResult.kernelFile,
        vendorSources,
      )) {
        throw const FormatException(
          'SECURITY VIOLATION: the compiled kernel contains embedded vendor source text.',
        );
      }

      var symbolRenames = const <String, String>{};
      if (config.protection.renameInternalSymbols) {
        final renamer = KernelAstSymbolRenamer(
          config: config,
          projectRoot: projectRoot,
          publicPackage: publicPackage,
        );
        final renamedFile = File('${compileResult.kernelFile.path}.ast.tmp');
        final renameResult = await renamer.rename(
          compileResult.kernelFile,
          renamedFile,
        );
        if (renameResult.renamed) {
          renamedFile.renameSync(compileResult.kernelFile.path);
          final bytes = compileResult.kernelFile.readAsBytesSync();
          compileResult = CompileResult(
            kernelFile: compileResult.kernelFile,
            sha256Hash: sha256.convert(bytes).toString(),
            byteSize: bytes.length,
            compilerOutput: compileResult.compilerOutput,
          );
          symbolRenames = renameResult.mapping;

          final mapFile = File(
            p.join(
              projectRoot,
              '.dart_tool',
              'dart_sdk_protector',
              'symbol_map.json',
            ),
          );
          mapFile.parent.createSync(recursive: true);
          mapFile.writeAsStringSync(
            const JsonEncoder.withIndent('  ').convert(symbolRenames),
          );
        } else if (renamedFile.existsSync()) {
          renamedFile.deleteSync();
        }
      }

      // 4. Build the distribution pubspec, documentation, and plugin runtime
      // files. Plugin platform code is visible by design; only the Dart
      // implementation is protected.
      _generateDistributionPubspec(stagingDir, pubspecInfo);
      _copyDocumentationFiles(stagingDir);
      _copyPluginRuntimeFiles(stagingDir);

      // 5. Write the manifest, then optionally sign it.
      var manifest = SdkManifest(
        name: config.name,
        version: pubspecInfo.version,
        description: pubspecInfo.description,
        targets: [target],
        dartSdk: config.compatibility.dartSdk,
        flutterSdk: config.compatibility.flutterSdk,
        artifacts: [
          SdkArtifact(
            target: target,
            type: 'kernel',
            path: manifestKernelPath,
            sha256: compileResult.sha256Hash,
            byteSize: compileResult.byteSize,
            sourceEmbedded: config.protection.embedSourceText,
          ),
        ],
        publicApiPath: 'metadata/api.json',
        publicApiHash: apiMetadata.apiHash,
        dependencies: pubspecInfo.dependencies,
        licensing: {
          'mode': config.licensing.mode,
          'validation': config.licensing.validation,
          if (config.licensing.endpoint != null)
            'endpoint': config.licensing.endpoint,
          if (config.licensing.gracePeriodHours != null)
            'grace_period_hours': config.licensing.gracePeriodHours,
        },
        generatedPaths: config.protection.generatedPaths,
        createdAt: _buildTimestamp(),
      );

      var signed = false;
      if (config.signing.enabled) {
        try {
          final signer = ManifestSigner();
          final signedJson = await signer.signManifest(
            manifest: manifest.toJson(),
            config: config.signing,
            projectRoot: projectRoot,
          );
          manifest = SdkManifest.fromJson(signedJson);
          signed = true;
        } on SigningException catch (e) {
          throw FormatException('Signing failed: ${e.message}');
        }
      }

      final manifestFile = File(
        p.join(stagingDir.path, 'metadata', 'sdk_manifest.json'),
      );
      manifest.writeToFile(manifestFile);

      // 6. Generate checksums over the complete package. Declared build
      // outputs are recorded in the manifest/checksum metadata but excluded
      // from the file list so consumer builds can generate them later.
      final checksums = ChecksumRecord.compute(
        stagingDir,
        generatedPaths: config.protection.generatedPaths,
      );
      final checksumsFile = File(
        p.join(stagingDir.path, 'metadata', 'checksums.json'),
      );
      checksums.writeToFile(checksumsFile);

      // 7. Final security checks before atomically replacing the distribution.
      _performPackageLeakScan(stagingDir, stubPaths);

      if (distDir.existsSync()) {
        distDir.deleteSync(recursive: true);
      }
      stagingDir.renameSync(distDir.path);

      final finalKernelFile = File(p.join(distDir.path, relativeKernelPath));
      final finalCompileResult = CompileResult(
        kernelFile: finalKernelFile,
        sha256Hash: compileResult.sha256Hash,
        byteSize: compileResult.byteSize,
        compilerOutput: compileResult.compilerOutput,
      );

      return PackageBuildResult(
        distDirectory: distDir,
        manifest: manifest,
        checksums: checksums,
        compileResult: finalCompileResult,
        signed: signed,
        symbolRenames: symbolRenames,
        plugin: pubspecInfo.isPlugin,
        warnings: publicPackage.warnings,
      );
    } catch (_) {
      if (stagingDir.existsSync()) {
        stagingDir.deleteSync(recursive: true);
      }
      rethrow;
    }
  }

  String _buildTimestamp() {
    final epoch = Platform.environment['SOURCE_DATE_EPOCH'];
    if (epoch != null) {
      final seconds = int.tryParse(epoch.trim());
      if (seconds != null) {
        return DateTime.fromMillisecondsSinceEpoch(
          seconds * 1000,
          isUtc: true,
        ).toIso8601String();
      }
    }
    return DateTime.now().toUtc().toIso8601String();
  }

  String _relativeLibraryPath(String uri) {
    final prefix = 'package:${config.name}/';
    if (!uri.startsWith(prefix)) {
      throw FormatException(
        'Public library URI "$uri" must use the package:${config.name}/ prefix.',
      );
    }

    final relative = uri.substring(prefix.length);
    final segments = p.split(relative);
    if (relative.isEmpty ||
        p.isAbsolute(relative) ||
        segments.any(
          (segment) => segment == '.' || segment == '..' || segment.isEmpty,
        )) {
      throw FormatException('Invalid public library URI: $uri');
    }

    return p.normalize(relative);
  }

  void _generateDistributionPubspec(
    Directory distDir,
    _PubspecInfo pubspecInfo,
  ) {
    final out = StringBuffer();
    out.writeln('name: ${config.name}');
    final description = pubspecInfo.description.trim();
    if (description.isNotEmpty) {
      out.writeln('description: ${_yamlString(description)}');
    }
    out.writeln('version: ${pubspecInfo.version}');

    final publishServer = config.distribution.publishServer;
    if (publishServer != null && publishServer.trim().isNotEmpty) {
      out.writeln('publish_to: ${_yamlString(publishServer.trim())}');
    }

    out.writeln();
    out.writeln('environment:');
    out.writeln('  sdk: ${_yamlString(config.compatibility.dartSdk)}');
    final flutterConstraint = config.compatibility.flutterSdk;
    if (flutterConstraint != null && flutterConstraint.trim().isNotEmpty) {
      out.writeln('  flutter: ${_yamlString(flutterConstraint)}');
    }

    final rawDeps = pubspecInfo.dependencies;
    if (rawDeps.isNotEmpty) {
      out.writeln();
      out.writeln('dependencies:');
      for (final entry in rawDeps.entries) {
        _writeDependency(out, entry.key.toString(), entry.value, indent: '  ');
      }
    }

    final flutter = pubspecInfo.flutter;
    if (flutter != null && flutter.isNotEmpty) {
      out.writeln();
      out.writeln('flutter:');
      _writeYamlNode(out, flutter, indent: '  ');
    }

    File(p.join(distDir.path, 'pubspec.yaml'))
        .writeAsStringSync(out.toString());
  }

  void _writeYamlNode(
    StringBuffer out,
    dynamic value, {
    required String indent,
  }) {
    if (value is Map) {
      for (final entry in value.entries) {
        final key = entry.key.toString();
        final child = entry.value;
        if (child is Map || child is List) {
          out.writeln('$indent$key:');
          _writeYamlNode(out, child, indent: '$indent  ');
        } else {
          out.writeln('$indent$key: ${_yamlValue(child)}');
        }
      }
      return;
    }

    if (value is List) {
      for (final item in value) {
        if (item is Map || item is List) {
          out.writeln('$indent-');
          _writeYamlNode(out, item, indent: '$indent  ');
        } else {
          out.writeln('$indent- ${_yamlValue(item)}');
        }
      }
      return;
    }

    out.writeln('$indent${_yamlValue(value)}');
  }

  void _writeDependency(
    StringBuffer out,
    String name,
    dynamic value, {
    required String indent,
  }) {
    if (value is Map) {
      out.writeln('$indent$name:');
      for (final child in value.entries) {
        _writeDependency(
          out,
          child.key.toString(),
          child.value,
          indent: '$indent  ',
        );
      }
      return;
    }

    out.writeln('$indent$name: ${_yamlValue(value)}');
  }

  String _yamlValue(dynamic value) {
    if (value is String) return _yamlString(value);
    return value.toString();
  }

  String _yamlString(String value) {
    final escaped = value
        .replaceAll('\\', r'\\')
        .replaceAll('"', r'\"')
        .replaceAll('\n', r'\n');
    return '"$escaped"';
  }

  void _copyPluginRuntimeFiles(Directory distDir) {
    const runtimeDirectories = [
      'android',
      'ios',
      'macos',
      'linux',
      'windows',
      'web',
      'assets',
      'fonts',
      'shaders',
      'hook',
    ];
    const ignoredDirectories = {
      '.dart_tool',
      '.git',
      '.gradle',
      '.idea',
      '.symlinks',
      'Pods',
      'build',
      'DerivedData',
      'node_modules',
    };

    for (final name in runtimeDirectories) {
      final source = Directory(p.join(projectRoot, name));
      if (!source.existsSync()) continue;
      final target = Directory(p.join(distDir.path, name));
      target.createSync(recursive: true);

      for (final entity in source.listSync(recursive: true)) {
        final relative = p.relative(entity.path, from: source.path);
        final segments = p.split(relative);
        if (segments.any(ignoredDirectories.contains)) continue;
        if (entity is Directory) {
          Directory(p.join(target.path, relative)).createSync(recursive: true);
        } else if (entity is File) {
          final destination = File(p.join(target.path, relative));
          destination.parent.createSync(recursive: true);
          entity.copySync(destination.path);
        }
      }
    }
  }

  void _copyDocumentationFiles(Directory distDir) {
    var copiedReadme = false;
    for (final filename in ['README.md', 'LICENSE', 'CHANGELOG.md']) {
      final srcFile = File(p.join(projectRoot, filename));
      if (srcFile.existsSync()) {
        srcFile.copySync(p.join(distDir.path, filename));
        if (filename == 'README.md') copiedReadme = true;
      }
    }

    if (!copiedReadme) {
      File(p.join(distDir.path, 'README.md')).writeAsStringSync(
        '# ${config.name}\n\n'
        'This package contains a protected Dart/Flutter SDK. '
        'The implementation is distributed as a compiled Dart kernel module.\n\n'
        'Build consumer applications with `dart_sdk_protector app build` so the '
        'kernel module is linked into the application.\n',
      );
    }
  }

  _PubspecInfo _readPubspecInfo() {
    final pubspecFile = File(p.join(projectRoot, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      throw FormatException('Missing pubspec.yaml in $projectRoot.');
    }

    final doc = loadYaml(pubspecFile.readAsStringSync()) as Map?;
    if (doc == null) {
      throw const FormatException('pubspec.yaml must be a YAML mapping.');
    }

    final name = doc['name']?.toString();
    if (name == null || name.trim().isEmpty) {
      throw const FormatException('pubspec.yaml is missing a package name.');
    }

    final version = doc['version'] as String? ?? '1.0.0';
    final description = doc['description'] as String? ?? '';
    final rawDeps = doc['dependencies'] as Map? ?? {};
    final deps = rawDeps.map(
      (k, v) => MapEntry(k.toString(), _normalizeYaml(v)),
    );
    final rawFlutter = doc['flutter'];
    final flutter = rawFlutter is Map
        ? Map<String, dynamic>.from(_normalizeYaml(rawFlutter) as Map)
        : null;
    final plugin = flutter?['plugin'];
    final platforms = plugin is Map ? plugin['platforms'] : null;
    final isPlugin = platforms is Map && platforms.isNotEmpty;

    return _PubspecInfo(
      name: name.trim(),
      version: version,
      description: description,
      dependencies: deps,
      flutter: flutter,
      isPlugin: isPlugin,
    );
  }

  dynamic _normalizeYaml(dynamic value) {
    if (value is YamlMap) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): _normalizeYaml(entry.value),
      };
    }
    if (value is YamlList) {
      return value.map(_normalizeYaml).toList();
    }
    return value;
  }

  void _performPackageLeakScan(Directory distDir, Set<String> stubPaths) {
    final srcDir = Directory(p.join(distDir.path, 'lib', 'src'));
    if (srcDir.existsSync()) {
      throw FormatException(
        'SECURITY VIOLATION: Private source directory leaked into package: ${srcDir.path}',
      );
    }

    final libDir = Directory(p.join(distDir.path, 'lib'));
    if (!libDir.existsSync()) {
      throw const FormatException('Package is missing lib/ directory.');
    }

    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.normalize(p.relative(entity.path, from: libDir.path));
      if (!stubPaths.contains(relative)) {
        throw FormatException(
          'SECURITY VIOLATION: Unexpected source file in package lib/: $relative',
        );
      }
    }
  }
}

class _PubspecInfo {
  final String name;
  final String version;
  final String description;
  final Map<String, dynamic> dependencies;
  final Map<String, dynamic>? flutter;
  final bool isPlugin;

  _PubspecInfo({
    required this.name,
    required this.version,
    required this.description,
    required this.dependencies,
    this.flutter,
    this.isPlugin = false,
  });
}
