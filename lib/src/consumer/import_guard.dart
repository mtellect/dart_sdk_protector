import 'dart:io';

import 'package:path/path.dart' as p;

import 'protected_package.dart';

class ImportViolation {
  final String file;
  final int line;
  final String uri;
  final String message;

  const ImportViolation({
    required this.file,
    required this.line,
    required this.uri,
    required this.message,
  });

  @override
  String toString() => '$file:$line: $message';
}

class ImportGuard {
  static const List<String> _scanDirectories = [
    'lib',
    'bin',
    'test',
    'integration_test',
    'tool',
  ];

  final RegExp _packageUri = RegExp(r'''['"](package:[^'"]+)['"]''');

  List<ImportViolation> check({
    required Directory projectRoot,
    required List<ProtectedPackage> packages,
  }) {
    final allowlists = <String, Set<String>>{
      for (final package in packages)
        package.name: package.publicImportAllowlist.toSet(),
    };
    if (allowlists.isEmpty) return const [];

    final violations = <ImportViolation>[];
    for (final directoryName in _scanDirectories) {
      final directory = Directory(p.join(projectRoot.path, directoryName));
      if (!directory.existsSync()) continue;

      for (final entity in directory.listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final relative = p.relative(entity.path, from: projectRoot.path);
        if (_isIgnored(relative)) continue;

        final lines = entity.readAsLinesSync();
        for (var index = 0; index < lines.length; index++) {
          final line = lines[index];
          final trimmed = line.trimLeft();
          if (!trimmed.startsWith('import ') &&
              !trimmed.startsWith('export ')) {
            continue;
          }

          for (final match in _packageUri.allMatches(line)) {
            final uri = match.group(1)!;
            final packageName = _packageName(uri);
            if (packageName == null) continue;

            final allowed = allowlists[packageName];
            if (allowed == null || allowed.contains(uri)) continue;

            violations.add(
              ImportViolation(
                file: relative,
                line: index + 1,
                uri: uri,
                message:
                    'Import of internal SDK library is not allowed: $uri. '
                    'Allowed imports: ${allowed.join(', ')}',
              ),
            );
          }
        }
      }
    }

    return violations;
  }

  String? _packageName(String uri) {
    if (!uri.startsWith('package:')) return null;
    final rest = uri.substring('package:'.length);
    final slash = rest.indexOf('/');
    if (slash <= 0) return null;
    return rest.substring(0, slash);
  }

  bool _isIgnored(String relativePath) {
    final normalized = p.normalize(relativePath);
    return normalized.startsWith('.dart_tool${p.separator}') ||
        normalized.startsWith('build${p.separator}') ||
        normalized.startsWith('.dart_sdk_protector${p.separator}');
  }
}
