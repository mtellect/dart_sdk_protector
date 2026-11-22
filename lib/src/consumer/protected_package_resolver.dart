import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../api/api_metadata.dart';
import '../kernel/toolchain_locator.dart';
import '../packaging/checksums.dart';
import '../packaging/manifest.dart';
import '../packaging/package_verifier.dart';
import '../toolchain/toolchain_compatibility.dart';
import 'protected_package.dart';

class ProtectedPackageResolution {
  final List<ProtectedPackage> packages;
  final List<String> warnings;

  const ProtectedPackageResolution({
    required this.packages,
    required this.warnings,
  });
}

class ProtectedPackageResolver {
  final PackageVerifier _verifier = PackageVerifier();

  Future<ProtectedPackageResolution> resolve({
    required Directory projectRoot,
    String? packageConfigPath,
    bool verify = true,
  }) async {
    final configFile = File(
      packageConfigPath ??
          p.join(projectRoot.path, '.dart_tool', 'package_config.json'),
    );
    if (!configFile.existsSync()) {
      throw FormatException(
        'Missing package config: ${configFile.path}. Run `flutter pub get` first.',
      );
    }

    final packageConfig = _readPackageConfig(configFile);
    final warnings = <String>[];
    final packages = <ProtectedPackage>[];

    for (final entry in packageConfig) {
      final root = entry.root;
      final manifestFile = File(
        p.join(root.path, 'metadata', 'sdk_manifest.json'),
      );
      if (!manifestFile.existsSync()) continue;

      final manifest = _readManifest(manifestFile);
      if (manifest.format != 'dart-kernel-module') {
        throw FormatException(
          'Package ${entry.name} uses unsupported protected format '
          '"${manifest.format}".',
        );
      }
      if (!manifest.targets.contains('flutter')) {
        throw FormatException(
          'Protected package ${entry.name} does not support the Flutter target.',
        );
      }

      if (verify) {
        final verification = await _verifier.verify(
          packageDirectory: root,
          expectedTarget: 'flutter',
          strict: true,
        );
        if (verification.hasErrors) {
          throw FormatException(
            'Protected package ${entry.name} failed verification:\n'
            '${verification.errors.join('\n')}',
          );
        }
        warnings.addAll(
          verification.warnings.map(
            (issue) => '${entry.name}: ${issue.message}',
          ),
        );
      }

      final kernels = <ProtectedKernel>[];
      for (final artifact in manifest.artifacts) {
        if (artifact.target != 'flutter' || artifact.type != 'kernel') continue;
        final safePath = ChecksumRecord.safeJoin(root.path, artifact.path);
        if (safePath == null) {
          throw FormatException(
            'Invalid kernel path in ${entry.name}: ${artifact.path}',
          );
        }
        final kernelFile = File(safePath);
        if (!kernelFile.existsSync()) {
          throw FormatException(
            'Missing kernel artifact for ${entry.name}: ${artifact.path}',
          );
        }
        kernels.add(
          ProtectedKernel(
            target: artifact.target,
            path: kernelFile.path,
            sha256: artifact.sha256,
          ),
        );
      }

      if (kernels.isEmpty) {
        throw FormatException(
          'Protected package ${entry.name} has no Flutter kernel artifact.',
        );
      }

      final apiMetadata = _readApiMetadata(root, manifest);
      packages.add(
        ProtectedPackage(
          name: entry.name,
          root: root,
          manifest: manifest,
          kernels: kernels,
          publicImportAllowlist: apiMetadata.publicImportAllowlist,
        ),
      );
    }

    if (packages.isEmpty) {
      throw const FormatException(
        'No protected SDK packages were found in the consumer package config. '
        'Add a protected package dependency and run `flutter pub get`.',
      );
    }

    final toolchainIssues = _validateToolchain(packages);
    if (toolchainIssues.isNotEmpty) {
      throw FormatException(
        'Protected package compatibility check failed:\n'
        '${toolchainIssues.join('\n')}',
      );
    }

    final dependencyIssues = _validateDependencies(projectRoot, packages);
    if (dependencyIssues.isNotEmpty) {
      throw FormatException(
        'Protected package dependency check failed:\n'
        '${dependencyIssues.join('\n')}',
      );
    }

    packages.sort((a, b) => a.name.compareTo(b.name));
    return ProtectedPackageResolution(packages: packages, warnings: warnings);
  }

  List<_PackageConfigEntry> _readPackageConfig(File configFile) {
    try {
      final decoded = jsonDecode(configFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'package_config.json must be a JSON object.',
        );
      }
      final entries = <_PackageConfigEntry>[];
      for (final raw in decoded['packages'] as List<dynamic>? ?? const []) {
        if (raw is! Map) continue;
        final name = raw['name']?.toString();
        final rootUri = raw['rootUri']?.toString();
        if (name == null || rootUri == null) continue;

        Uri uri = Uri.parse(rootUri);
        if (!uri.isAbsolute) {
          uri = configFile.parent.uri.resolveUri(uri);
        }
        entries.add(_PackageConfigEntry(name, Directory.fromUri(uri)));
      }
      return entries;
    } catch (e) {
      throw FormatException('Unable to parse ${configFile.path}: $e');
    }
  }

  SdkManifest _readManifest(File manifestFile) {
    try {
      final decoded = jsonDecode(manifestFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Manifest must be a JSON object.');
      }
      return SdkManifest.fromJson(decoded);
    } catch (e) {
      throw FormatException('Unable to parse ${manifestFile.path}: $e');
    }
  }

  ApiMetadata _readApiMetadata(Directory root, SdkManifest manifest) {
    final safePath = ChecksumRecord.safeJoin(root.path, manifest.publicApiPath);
    if (safePath == null) {
      throw FormatException(
        'Invalid public API path in ${manifest.name}: ${manifest.publicApiPath}',
      );
    }
    final apiFile = File(safePath);
    if (!apiFile.existsSync()) {
      throw FormatException(
        'Missing public API metadata for ${manifest.name}: ${apiFile.path}',
      );
    }

    try {
      final decoded = jsonDecode(apiFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException(
          'Public API metadata must be a JSON object.',
        );
      }
      final metadata = ApiMetadata.fromJson(decoded);
      if (!metadata.verifyDeclarationsHash()) {
        throw const FormatException('Public API metadata hash is invalid.');
      }
      return metadata;
    } catch (e) {
      throw FormatException('Unable to parse ${apiFile.path}: $e');
    }
  }

  List<String> _validateToolchain(List<ProtectedPackage> packages) {
    final ToolchainArtifacts toolchain;
    try {
      toolchain = ToolchainLocator.locate();
    } on FormatException catch (e) {
      return [e.message];
    }

    final issues = <String>[];
    for (final package in packages) {
      final packageIssues = ToolchainCompatibility.validate(
        toolchain: toolchain,
        dartConstraint: package.manifest.dartSdk,
        flutterConstraint: package.manifest.flutterSdk,
      );
      issues.addAll(packageIssues.map((issue) => '${package.name}: $issue'));
    }
    return issues;
  }

  List<String> _validateDependencies(
    Directory projectRoot,
    List<ProtectedPackage> packages,
  ) {
    final lockFile = File(p.join(projectRoot.path, 'pubspec.lock'));
    if (!lockFile.existsSync()) {
      return [];
    }

    final Map<dynamic, dynamic> packagesLock;
    try {
      final doc = loadYaml(lockFile.readAsStringSync());
      if (doc is! Map || doc['packages'] is! Map) return [];
      packagesLock = doc['packages'] as Map;
    } catch (_) {
      return [];
    }

    final issues = <String>[];
    for (final package in packages) {
      for (final entry in package.manifest.dependencies.entries) {
        final name = entry.key;
        final value = entry.value;
        if (name == 'flutter' || value is! String) continue;

        final locked = packagesLock[name];
        if (locked is! Map) {
          issues.add(
            '${package.name}: required dependency "$name" is missing from pubspec.lock.',
          );
          continue;
        }

        final lockedVersion = locked['version']?.toString();
        if (lockedVersion == null) continue;

        try {
          final constraint = VersionConstraint.parse(value);
          final version = Version.parse(lockedVersion);
          if (!constraint.allows(version)) {
            issues.add(
              '${package.name}: dependency "$name" resolves to $version, '
              'which does not satisfy "$value".',
            );
          }
        } on FormatException catch (e) {
          issues.add(
            '${package.name}: invalid dependency constraint for "$name": ${e.message}',
          );
        }
      }
    }
    return issues;
  }
}

class _PackageConfigEntry {
  final String name;
  final Directory root;

  const _PackageConfigEntry(this.name, this.root);
}
