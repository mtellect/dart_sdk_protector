import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('ChecksumRecord', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('checksums_test_');
      File(p.join(tempDir.path, 'lib', 'sdk.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('class Sdk {}\n');
      File(p.join(tempDir.path, 'metadata', 'api.json'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{"api_hash":"abc"}\n');
    });

    tearDown(() {
      tempDir.deleteSync(recursive: true);
    });

    test('computes and verifies deterministic checksums', () {
      final record = ChecksumRecord.compute(tempDir);

      expect(record.files.keys, contains(p.join('lib', 'sdk.dart')));
      expect(record.files.keys, contains(p.join('metadata', 'api.json')));
      expect(record.verify(tempDir), isEmpty);
    });

    test('detects modified and missing files', () {
      final record = ChecksumRecord.compute(tempDir);
      File(p.join(tempDir.path, 'lib', 'sdk.dart'))
          .writeAsStringSync('changed\n');
      File(p.join(tempDir.path, 'metadata', 'api.json')).deleteSync();

      final issues = record.verify(tempDir);
      expect(
        issues.any((issue) => issue.contains('Checksum mismatch')),
        isTrue,
      );
      expect(issues.any((issue) => issue.contains('Missing file')), isTrue);
    });

    test('strict verification detects unrecorded files', () {
      final record = ChecksumRecord.compute(tempDir);
      File(p.join(tempDir.path, 'lib', 'unexpected.dart'))
          .writeAsStringSync('// extra\n');

      expect(record.verify(tempDir), isEmpty);
      expect(
        record
            .verifyStrict(tempDir)
            .any((issue) => issue.contains('Unrecorded file')),
        isTrue,
      );
    });

    test('strict verification ignores local tooling directories', () {
      final record = ChecksumRecord.compute(tempDir);
      File(p.join(tempDir.path, '.dart_tool', 'package_config.json'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('{}\n');

      expect(record.verifyStrict(tempDir), isEmpty);
    });

    test('excludes checksums.json from the record', () {
      final checksumsFile = File(
        p.join(tempDir.path, 'metadata', 'checksums.json'),
      );
      final record = ChecksumRecord.compute(tempDir);
      record.writeToFile(checksumsFile);

      final decoded =
          jsonDecode(checksumsFile.readAsStringSync()) as Map<String, dynamic>;
      final reloaded = ChecksumRecord.fromJson(decoded);

      expect(
        reloaded.files.containsKey(p.join('metadata', 'checksums.json')),
        isFalse,
      );
    });
  });
}
