import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

void main() {
  test('packages plugin runtime files without vendor Dart source', () async {
    final configFile = File(
      p.join('test', 'fixtures', 'plugin_sdk', 'vendor', 'protector.yaml'),
    );
    final packageConfig = File(
      p.join(
        'test',
        'fixtures',
        'plugin_sdk',
        'vendor',
        '.dart_tool',
        'package_config.json',
      ),
    );
    if (!configFile.existsSync() || !packageConfig.existsSync()) {
      markTestSkipped(
        'Plugin fixture is not prepared. Run `flutter pub get` in '
        'test/fixtures/plugin_sdk/vendor.',
      );
      return;
    }

    final ToolchainArtifacts toolchain;
    try {
      toolchain = ToolchainLocator.locate();
    } catch (e) {
      markTestSkipped('Flutter toolchain unavailable: $e');
      return;
    }

    final tempDir = Directory.systemTemp.createTempSync('plugin_sdk_test_');
    try {
      final base = ProtectorConfig.fromFile(configFile);
      final config = base.copyWith(
        output: tempDir.path,
        protection: base.protection.copyWith(renameInternalSymbols: true),
      );

      final result = await SdkPackager(
        config: config,
        projectRoot: configFile.parent.path,
        toolchain: toolchain,
      ).build();

      expect(result.plugin, isTrue);
      expect(result.symbolRenames, contains('SecretBusinessLogic'));

      final dist = result.distDirectory;
      expect(
        File(
          p.join(
            dist.path,
            'android',
            'src',
            'main',
            'kotlin',
            'com',
            'example',
            'plugin_sdk',
            'PluginSdkPlugin.kt',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(dist.path, 'ios', 'Classes', 'PluginSdkPlugin.swift'))
            .existsSync(),
        isTrue,
      );
      expect(
        File(p.join(dist.path, 'assets', 'marker.txt')).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(dist.path, 'lib', 'plugin_sdk.dart')).existsSync(),
        isTrue,
      );
      expect(Directory(p.join(dist.path, 'lib', 'src')).existsSync(), isFalse);
      expect(
        File(p.join(dist.path, 'hook', 'build.dart')).existsSync(),
        isTrue,
      );
      expect(
        File(
          p.join(
            dist.path,
            'android',
            'src',
            'main',
            'jni',
            'plugin_sdk_jni.cpp',
          ),
        ).existsSync(),
        isTrue,
      );
      expect(
        File(p.join(dist.path, 'ios', 'Classes', 'PluginSdkPigeon.swift'))
            .existsSync(),
        isTrue,
      );

      final stub = File(p.join(dist.path, 'lib', 'plugin_sdk.dart'))
          .readAsStringSync();
      expect(stub, contains("import 'dart:typed_data';"));
      expect(stub, contains('Uint8List processBytes'));
      expect(stub, isNot(contains('SecretBusinessLogic')));

      final pubspec = loadYaml(
        File(p.join(dist.path, 'pubspec.yaml')).readAsStringSync(),
      ) as YamlMap;
      final flutter = pubspec['flutter'] as YamlMap;
      final plugin = flutter['plugin'] as YamlMap;
      final platforms = plugin['platforms'] as YamlMap;
      expect(platforms.keys, containsAll(['android', 'ios']));
      expect(flutter['assets'], contains('assets/marker.txt'));

      final verification = await PackageVerifier().verify(
        packageDirectory: dist,
        strict: true,
      );
      expect(verification.hasErrors, isFalse);
    } finally {
      tempDir.deleteSync(recursive: true);
    }
  });
}
