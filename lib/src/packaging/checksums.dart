import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

class ChecksumRecord {
  static const List<String> ignoredDirectories = [
    '.dart_tool',
    '.git',
    'build',
  ];

  static const List<String> ignoredFiles = [
    'pubspec.lock',
    '.packages',
    '.flutter-plugins',
    '.flutter-plugins-dependencies',
  ];

  final String algorithm;
  final Map<String, String> files;

  /// Package-relative roots that are build outputs and are intentionally
  /// excluded from checksums and strict verification.
  final List<String> generatedPaths;

  ChecksumRecord({
    this.algorithm = 'sha256',
    required this.files,
    List<String> generatedPaths = const [],
  }) : generatedPaths = normalizeGeneratedPaths(generatedPaths);

  Map<String, dynamic> toJson() {
    return {
      'algorithm': algorithm,
      if (generatedPaths.isNotEmpty) 'generated_paths': generatedPaths,
      'files': Map.fromEntries(
        files.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      ),
    };
  }

  factory ChecksumRecord.fromJson(Map<String, dynamic> json) {
    final rawFiles = json['files'] as Map<String, dynamic>? ?? {};
    final rawGenerated = json['generated_paths'] as List<dynamic>? ?? const [];
    return ChecksumRecord(
      algorithm: json['algorithm'] as String? ?? 'sha256',
      files: rawFiles.map((k, v) => MapEntry(k, v.toString())),
      generatedPaths: rawGenerated.map((value) => value.toString()).toList(),
    );
  }

  void writeToFile(File file) {
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(encoder.convert(toJson()));
  }

  /// Computes checksums for all files in the given directory (excluding metadata/checksums.json itself).
  ///
  /// Paths in [generatedPaths] are skipped. They are build outputs created by
  /// dependency hooks or code generators after the package is verified.
  static ChecksumRecord compute(
    Directory directory, {
    List<String> generatedPaths = const [],
  }) {
    final fileMap = <String, String>{};
    final rootPath = directory.path;
    final normalizedGenerated = normalizeGeneratedPaths(generatedPaths);

    for (final entity in directory.listSync(recursive: true)) {
      if (entity is File) {
        final relPath = toPackagePath(p.relative(entity.path, from: rootPath));
        // Exclude checksums.json itself and local tooling artifacts.
        if (relPath == 'metadata/checksums.json') continue;
        if (_isIgnored(relPath)) continue;
        if (isGeneratedPath(relPath, normalizedGenerated)) continue;

        final bytes = entity.readAsBytesSync();
        final hash = sha256.convert(bytes).toString();
        fileMap[relPath] = hash;
      }
    }

    return ChecksumRecord(files: fileMap, generatedPaths: normalizedGenerated);
  }

  /// Verifies files on disk against the checksum record.
  List<String> verify(Directory directory) {
    final mismatches = <String>[];
    final rootPath = directory.path;

    for (final entry in files.entries) {
      final safePath = safeJoin(rootPath, entry.key);
      if (safePath == null) {
        mismatches.add('Invalid checksum path: ${entry.key}');
        continue;
      }
      final file = File(safePath);
      if (!file.existsSync()) {
        mismatches.add('Missing file: ${entry.key}');
        continue;
      }

      final bytes = file.readAsBytesSync();
      final actualHash = sha256.convert(bytes).toString();
      if (actualHash != entry.value) {
        mismatches.add(
          'Checksum mismatch for ${entry.key} (expected ${entry.value}, got $actualHash)',
        );
      }
    }

    return mismatches;
  }

  /// Verifies checksums and reports files that are present in the package but
  /// were not recorded in the manifest checksum list.
  List<String> verifyStrict(Directory directory) {
    final issues = verify(directory);
    final rootPath = directory.path;

    for (final entity in directory.listSync(recursive: true)) {
      if (entity is! File) continue;
      final relPath = toPackagePath(p.relative(entity.path, from: rootPath));
      if (relPath == 'metadata/checksums.json') continue;
      if (_isIgnored(relPath)) continue;
      if (isGeneratedPath(relPath, generatedPaths)) continue;
      if (!files.containsKey(relPath)) {
        issues.add('Unrecorded file: $relPath');
      }
    }

    return issues;
  }

  static String sha256OfFile(File file) {
    return sha256.convert(file.readAsBytesSync()).toString();
  }

  /// Normalizes and validates generated output roots.
  ///
  /// This mirrors the config validation so a tampered or hand-written
  /// `checksums.json` cannot exclude `lib/`, `metadata/`, or `kernel/`.
  static List<String> normalizeGeneratedPaths(Iterable<String> paths) {
    final normalized = <String>[];
    for (final value in paths) {
      final path = value.trim();
      if (path.isEmpty) {
        throw const FormatException('Generated path must not be empty.');
      }
      if (path.contains('\\') || path.startsWith('/') || path.contains(':')) {
        throw FormatException(
          'Generated path "$value" must be package-relative and use "/" '
          'separators.',
        );
      }
      final trimmed = path.replaceAll(RegExp(r'/+$'), '');
      final segments = trimmed.split('/');
      if (segments.any(
        (segment) => segment.isEmpty || segment == '.' || segment == '..',
      )) {
        throw FormatException(
          'Generated path "$value" must not contain empty, "." or ".." '
          'segments.',
        );
      }
      final root = segments.first;
      if (root == 'lib' || root == 'metadata' || root == 'kernel') {
        throw FormatException(
          'Generated path "$value" is reserved; generated outputs must not '
          'live under lib/, metadata/, or kernel/.',
        );
      }
      if (!normalized.contains(trimmed)) normalized.add(trimmed);
    }
    return List.unmodifiable(normalized);
  }

  /// Returns true when [relativePath] is equal to or inside a generated root.
  static bool isGeneratedPath(
    String relativePath,
    List<String> generatedPaths,
  ) {
    final normalized = toPackagePath(relativePath);
    for (final root in generatedPaths) {
      if (normalized == root || normalized.startsWith('$root/')) return true;
    }
    return false;
  }

  /// Normalizes a platform path for storage in portable JSON metadata.
  static String toPackagePath(String path) => p.split(path).join('/');

  /// Converts a portable package path to the host platform's path form.
  static String fromPackagePath(String path) => p.joinAll(path.split('/'));

  /// Joins a package-relative path to a root directory, rejecting absolute
  /// paths and traversal outside the package.
  static String? safeJoin(String root, String relativePath) {
    if (p.isAbsolute(relativePath)) return null;
    final platformPath = fromPackagePath(relativePath);
    final normalized = p.normalize(platformPath);
    if (normalized == '..' || normalized.startsWith('..${p.separator}')) {
      return null;
    }
    return p.join(root, normalized);
  }

  static bool _isIgnored(String relativePath) {
    final normalized = toPackagePath(relativePath);
    if (ignoredFiles.contains(normalized)) return true;
    for (final directory in ignoredDirectories) {
      if (normalized == directory || normalized.startsWith('$directory/')) {
        return true;
      }
    }
    return false;
  }
}
