import 'dart:io';
import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('ProtectorCommandRunner', () {
    late ProtectorCommandRunner runner;

    setUp(() {
      runner = ProtectorCommandRunner();
    });

    test('--help returns exit code 0', () async {
      final code = await runner.run(['--help']);
      expect(code, equals(0));
    });

    test('doctor returns exit code 0', () async {
      final code = await runner.run(['doctor']);
      expect(code, equals(0));
    });

    test('init creates protector.yaml in directory', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_test_');
      try {
        final origDir = Directory.current;
        Directory.current = tempDir;

        final code = await runner.run(['init']);
        expect(code, equals(0));

        final configFile = File(p.join(tempDir.path, 'protector.yaml'));
        expect(configFile.existsSync(), isTrue);

        Directory.current = origDir;
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
