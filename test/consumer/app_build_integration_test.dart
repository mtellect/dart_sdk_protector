import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('app build integration', () {
    Directory? consumer;
    final sdkRoot = Directory(
      p.join(Directory.current.path, 'test', 'fixtures', 'protected_sdk', 'dist'),
    );

    setUp(() {
      if (!File(p.join(sdkRoot.path, 'metadata', 'sdk_manifest.json'))
          .existsSync()) {
        return;
      }
      final dir = Directory.systemTemp.createTempSync('app_build_test_');
      consumer = dir;
      final packageConfig = File(
        p.join(dir.path, '.dart_tool', 'package_config.json'),
      )..parent.createSync(recursive: true);
      packageConfig.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert({
          'configVersion': 2,
          'packages': [
            {
              'name': 'my_sdk',
              'rootUri': sdkRoot.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.14',
            },
          ],
        }),
      );
    });

    tearDown(() {
      if (consumer != null && consumer!.existsSync()) {
        consumer!.deleteSync(recursive: true);
      }
    });

    test('rejects internal SDK imports', () async {
      if (!File(p.join(sdkRoot.path, 'metadata', 'sdk_manifest.json'))
          .existsSync()) {
        markTestSkipped('Spike protected package is not built.');
        return;
      }

      final dir = consumer!;
      File(p.join(dir.path, 'lib', 'main.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
import 'package:my_sdk/my_sdk.dart';
import 'package:my_sdk/src/secret_logic.dart';

void main() {}
''');

      final code = await ProtectorCommandRunner().run([
        'app',
        'build',
        '--project',
        dir.path,
        '--dry-run',
        '--',
        'apk',
        '--release',
      ]);

      expect(code, equals(1));
    });

    test('stock-build mode adds the Flutter starter option', () async {
      if (!File(p.join(sdkRoot.path, 'metadata', 'sdk_manifest.json'))
          .existsSync()) {
        markTestSkipped('Spike protected package is not built.');
        return;
      }

      final dir = consumer!;
      File(p.join(dir.path, 'lib', 'main.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
import 'package:my_sdk/my_sdk.dart';

void main() {}
''');

      final code = await ProtectorCommandRunner().run([
        'app',
        'build',
        '--project',
        dir.path,
        '--stock-build',
        '--dry-run',
        '--',
        'macos',
        '--release',
      ]);

      expect(code, equals(0));
    });

    test('accepts public imports in dry-run mode', () async {
      if (!File(p.join(sdkRoot.path, 'metadata', 'sdk_manifest.json'))
          .existsSync()) {
        markTestSkipped('Spike protected package is not built.');
        return;
      }

      final dir = consumer!;
      File(p.join(dir.path, 'lib', 'main.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
import 'package:my_sdk/my_sdk.dart';

void main() {}
''');

      final code = await ProtectorCommandRunner().run([
        'app',
        'build',
        '--project',
        dir.path,
        '--dry-run',
        '--',
        'macos',
        '--release',
      ]);

      expect(code, equals(0));
    });
  });
}
