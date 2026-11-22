import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('plugin app build integration', () {
    final fixtureRoot = Directory(
      p.join(Directory.current.path, 'test', 'fixtures', 'plugin_sdk'),
    );
    final dist = Directory(p.join(fixtureRoot.path, 'dist'));
    final manifest = File(p.join(dist.path, 'metadata', 'sdk_manifest.json'));
    var distReady = false;

    setUpAll(() async {
      if (manifest.existsSync()) {
        distReady = true;
        return;
      }

      final ToolchainArtifacts toolchain;
      try {
        toolchain = ToolchainLocator.locate();
      } catch (_) {
        return;
      }

      final config = ProtectorConfig.fromFile(
        File(p.join(fixtureRoot.path, 'vendor', 'protector.yaml')),
      );
      await SdkPackager(
        config: config,
        projectRoot: p.join(fixtureRoot.path, 'vendor'),
        toolchain: toolchain,
      ).build();
      distReady = manifest.existsSync();
    });

    test('accepts public plugin imports in dry-run mode', () async {
      if (!distReady) {
        markTestSkipped('Plugin fixture dist is not available.');
        return;
      }

      final dir = Directory.systemTemp.createTempSync('plugin_consumer_test_');
      try {
        File(p.join(dir.path, '.dart_tool', 'package_config.json'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync(
            const JsonEncoder.withIndent('  ').convert({
              'configVersion': 2,
              'packages': [
                {
                  'name': 'plugin_sdk',
                  'rootUri': dist.uri.toString(),
                  'packageUri': 'lib/',
                  'languageVersion': '3.14',
                },
              ],
            }),
          );
        File(p.join(dir.path, 'lib', 'main.dart'))
          ..parent.createSync(recursive: true)
          ..writeAsStringSync('''
import 'package:plugin_sdk/plugin_sdk.dart';

void main() {
  PluginSdk().getPlatformVersion();
  PluginSdk().getBatteryLevel();
}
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
      } finally {
        dir.deleteSync(recursive: true);
      }
    });

    test('builds a macOS consumer app with the protected plugin', () async {
      if (!distReady) {
        markTestSkipped('Plugin fixture dist is not available.');
        return;
      }
      if (!Platform.isMacOS) {
        markTestSkipped('Native plugin build is only exercised on macOS.');
        return;
      }

      final dir = Directory.systemTemp.createTempSync('plugin_consumer_build_');
      try {
        final created = Process.runSync('flutter', [
          'create',
          '--platforms=macos',
          '--project-name=plugin_consumer',
          dir.path,
        ]);
        if (created.exitCode != 0) {
          fail('flutter create failed:\n${created.stdout}\n${created.stderr}');
        }

        File(p.join(dir.path, 'pubspec.yaml')).writeAsStringSync('''
name: plugin_consumer
description: Plugin consumer integration test.
version: 1.0.0
publish_to: none

environment:
  sdk: '>=3.14.0 <4.0.0'

dependencies:
  flutter:
    sdk: flutter
  plugin_sdk:
    path: ${dist.path}
''');
        File(p.join(dir.path, 'lib', 'main.dart')).writeAsStringSync('''
import 'package:flutter/widgets.dart';
import 'package:plugin_sdk/plugin_sdk.dart';

void main() {
  runApp(const Directionality(
    textDirection: TextDirection.ltr,
    child: SizedBox(),
  ));
  PluginSdk().getPlatformVersion();
  PluginSdk().getBatteryLevel();
}
''');

        final pubGet = Process.runSync('flutter', [
          'pub',
          'get',
        ], workingDirectory: dir.path);
        if (pubGet.exitCode != 0) {
          fail('flutter pub get failed:\n${pubGet.stdout}\n${pubGet.stderr}');
        }

        final code = await ProtectorCommandRunner().run([
          'app',
          'build',
          '--project',
          dir.path,
          '--',
          'macos',
          '--release',
        ]);
        expect(code, equals(0));
      } finally {
        dir.deleteSync(recursive: true);
      }
    }, timeout: const Timeout(Duration(minutes: 5)));
  });
}
