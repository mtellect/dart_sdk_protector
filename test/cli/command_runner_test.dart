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

    test('registers app commands', () {
      expect(
        runner.commands.keys,
        containsAll(['app', 'publish', 'completion']),
      );
    });

    test('app build --clean removes shim state', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_app_');
      try {
        final code = await runner.run([
          'app',
          'build',
          '--project',
          tempDir.path,
          '--clean',
        ]);
        expect(code, equals(0));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('app init fails without a consumer package config', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_app_');
      try {
        final code = await runner.run([
          'app',
          'init',
          '--project',
          tempDir.path,
        ]);
        expect(code, equals(1));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('publish fails for a missing package', () async {
      final code = await runner.run([
        'publish',
        '--package',
        '/definitely/missing/protected/package',
      ]);
      expect(code, equals(1));
    });

    test('completion prints a shell script', () async {
      final code = await runner.run(['completion', '--shell', 'bash']);
      expect(code, equals(0));
    });

    test('doctor returns exit code 0', () async {
      final code = await runner.run(['doctor']);
      expect(code, equals(0));
    });

    test('build fails clearly without protector.yaml', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_build_');
      final origDir = Directory.current;
      try {
        Directory.current = tempDir;

        final code = await runner.run(['build']);
        expect(code, equals(1));
      } finally {
        Directory.current = origDir;
        tempDir.deleteSync(recursive: true);
      }
    });

    test('verify fails for a directory without a package', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_verify_');
      try {
        final code = await runner.run(['verify', '--package', tempDir.path]);
        expect(code, equals(1));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('init creates protector.yaml in directory', () async {
      final tempDir = Directory.systemTemp.createTempSync('protector_test_');
      final origDir = Directory.current;
      try {
        Directory.current = tempDir;

        final code = await runner.run(['init']);
        expect(code, equals(0));

        final configFile = File(p.join(tempDir.path, 'protector.yaml'));
        expect(configFile.existsSync(), isTrue);
      } finally {
        Directory.current = origDir;
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
