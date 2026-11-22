import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import '../packaging/package_verifier.dart';

class PublishPreflightResult {
  final List<String> errors;
  final List<String> warnings;
  final int totalBytes;
  final int fileCount;
  final Map<String, int> largestFiles;
  final String? version;

  const PublishPreflightResult({
    required this.errors,
    required this.warnings,
    required this.totalBytes,
    required this.fileCount,
    required this.largestFiles,
    required this.version,
  });

  bool get hasErrors => errors.isNotEmpty;
}

class PublishPreflight {
  static const int warningSizeBytes = 100 * 1024 * 1024;
  static const int errorSizeBytes = 200 * 1024 * 1024;

  Future<PublishPreflightResult> check({
    required Directory packageDirectory,
    String? projectRoot,
    String? pinnedPublicKey,
    bool requireSignature = false,
  }) async {
    final errors = <String>[];
    final warnings = <String>[];

    if (!packageDirectory.existsSync()) {
      errors.add('Package directory does not exist: ${packageDirectory.path}');
      return PublishPreflightResult(
        errors: errors,
        warnings: warnings,
        totalBytes: 0,
        fileCount: 0,
        largestFiles: const {},
        version: null,
      );
    }

    final verification = await PackageVerifier().verify(
      packageDirectory: packageDirectory,
      pinnedPublicKey: pinnedPublicKey,
      strict: true,
      requireSignature: requireSignature,
    );
    errors.addAll(verification.errors.map((issue) => issue.message));
    warnings.addAll(verification.warnings.map((issue) => issue.message));

    final pubspecFile = File(p.join(packageDirectory.path, 'pubspec.yaml'));
    String? version;
    if (!pubspecFile.existsSync()) {
      errors.add('Missing pubspec.yaml.');
    } else {
      try {
        final doc = loadYaml(pubspecFile.readAsStringSync());
        if (doc is Map) {
          version = doc['version']?.toString();
        }
      } catch (e) {
        errors.add('Unable to parse pubspec.yaml: $e');
      }
    }

    final readme = File(p.join(packageDirectory.path, 'README.md'));
    if (!readme.existsSync()) {
      warnings.add('Missing README.md; pub.dev recommends a README.');
    }

    final license = File(p.join(packageDirectory.path, 'LICENSE'));
    if (!license.existsSync()) {
      errors.add('Missing LICENSE; pub publishing requires a license file.');
    }

    final changelog = File(p.join(packageDirectory.path, 'CHANGELOG.md'));
    if (!changelog.existsSync()) {
      warnings.add('Missing CHANGELOG.md; pub.dev recommends a changelog.');
    } else if (version != null) {
      final text = changelog.readAsStringSync();
      if (!text.contains(version)) {
        warnings.add(
          'CHANGELOG.md does not mention the current version $version.',
        );
      }
    }

    final fileSizes = <String, int>{};
    var totalBytes = 0;
    for (final entity in packageDirectory.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relative = p.relative(entity.path, from: packageDirectory.path);
      if (_isIgnored(relative)) continue;
      final length = entity.lengthSync();
      fileSizes[relative] = length;
      totalBytes += length;
    }

    final sorted = fileSizes.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final largest = <String, int>{
      for (final entry in sorted.take(8)) entry.key: entry.value,
    };

    if (totalBytes > errorSizeBytes) {
      errors.add(
        'Package is larger than ${errorSizeBytes ~/ (1024 * 1024)} MB '
        '(${totalBytes ~/ (1024 * 1024)} MB).',
      );
    } else if (totalBytes > warningSizeBytes) {
      warnings.add(
        'Package is larger than ${warningSizeBytes ~/ (1024 * 1024)} MB '
        '(${totalBytes ~/ (1024 * 1024)} MB).',
      );
    }

    if (projectRoot != null) {
      _checkVendorDependencies(projectRoot, errors, warnings);
    }

    return PublishPreflightResult(
      errors: errors,
      warnings: warnings,
      totalBytes: totalBytes,
      fileCount: fileSizes.length,
      largestFiles: largest,
      version: version,
    );
  }

  void _checkVendorDependencies(
    String projectRoot,
    List<String> errors,
    List<String> warnings,
  ) {
    final pubspecFile = File(p.join(projectRoot, 'pubspec.yaml'));
    final lockFile = File(p.join(projectRoot, 'pubspec.lock'));
    if (!pubspecFile.existsSync()) return;

    if (!lockFile.existsSync()) {
      warnings.add(
        'Vendor pubspec.lock is missing; dependency versions are not pinned.',
      );
      return;
    }

    try {
      final pubspec = loadYaml(pubspecFile.readAsStringSync());
      final lock = loadYaml(lockFile.readAsStringSync());
      if (pubspec is! Map || lock is! Map || lock['packages'] is! Map) return;

      final lockedPackages = lock['packages'] as Map;
      final dependencies = pubspec['dependencies'];
      if (dependencies is! Map) return;

      for (final entry in dependencies.entries) {
        final name = entry.key.toString();
        if (name == 'flutter') continue;
        final value = entry.value;
        if (value is! String) continue;

        final locked = lockedPackages[name];
        if (locked is! Map) {
          errors.add('Dependency "$name" is missing from pubspec.lock.');
          continue;
        }
        final lockedVersion = locked['version']?.toString();
        if (lockedVersion == null) continue;

        try {
          final constraint = VersionConstraint.parse(value);
          final version = Version.parse(lockedVersion);
          if (!constraint.allows(version)) {
            errors.add(
              'Dependency "$name" resolves to $version, which does not '
              'satisfy "$value".',
            );
          }
        } on FormatException catch (e) {
          warnings.add('Could not check dependency "$name": ${e.message}');
        }
      }
    } catch (e) {
      warnings.add('Could not check vendor dependency lock: $e');
    }
  }

  bool _isIgnored(String relativePath) {
    final normalized = p.normalize(relativePath);
    return normalized.startsWith('.dart_tool${p.separator}') ||
        normalized.startsWith('.git${p.separator}') ||
        normalized.startsWith('build${p.separator}') ||
        normalized == 'pubspec.lock';
  }
}
