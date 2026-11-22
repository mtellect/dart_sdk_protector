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

  ChecksumRecord({this.algorithm = 'sha256', required this.files});

  Map<String, dynamic> toJson() {
    return {
      'algorithm': algorithm,
      'files': Map.fromEntries(
        files.entries.toList()..sort((a, b) => a.key.compareTo(b.key)),
      ),
    };
  }

  factory ChecksumRecord.fromJson(Map<String, dynamic> json) {
    final rawFiles = json['files'] as Map<String, dynamic>? ?? {};
    return ChecksumRecord(
      algorithm: json['algorithm'] as String? ?? 'sha256',
      files: rawFiles.map((k, v) => MapEntry(k, v.toString())),
    );
  }

  void writeToFile(File file) {
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(encoder.convert(toJson()));
  }

  /// Computes checksums for all files in the given directory (excluding metadata/checksums.json itself).
  static ChecksumRecord compute(Directory directory) {
    final fileMap = <String, String>{};
    final rootPath = directory.path;

    for (final entity in directory.listSync(recursive: true)) {
      if (entity is File) {
        final relPath = toPackagePath(p.relative(entity.path, from: rootPath));
        // Exclude checksums.json itself and local tooling artifacts.
        if (relPath == 'metadata/checksums.json') continue;
        if (_isIgnored(relPath)) continue;

        final bytes = entity.readAsBytesSync();
        final hash = sha256.convert(bytes).toString();
        fileMap[relPath] = hash;
      }
    }

    return ChecksumRecord(files: fileMap);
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
      if (!files.containsKey(relPath)) {
        issues.add('Unrecorded file: $relPath');
      }
    }

    return issues;
  }

  static String sha256OfFile(File file) {
    return sha256.convert(file.readAsBytesSync()).toString();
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
