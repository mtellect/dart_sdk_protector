import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('SdkPackager integration', () {
    test('builds and verifies the spike vendor SDK', () async {
      ToolchainArtifacts toolchain;
      try {
        toolchain = ToolchainLocator.locate();
      } catch (e) {
        markTestSkipped('Flutter toolchain unavailable: $e');
        return;
      }

      final configFile = File(
        p.join('test', 'fixtures', 'protected_sdk', 'vendor', 'protector.yaml'),
      );
      final packageConfig = File(
        p.join(
          'test',
          'fixtures',
          'protected_sdk',
          'vendor',
          '.dart_tool',
          'package_config.json',
        ),
      );
      if (!configFile.existsSync() || !packageConfig.existsSync()) {
        markTestSkipped(
          'Protected SDK fixture is not prepared. Run '
          '`flutter pub get` in test/fixtures/protected_sdk/vendor.',
        );
        return;
      }

      final tempDir = Directory.systemTemp.createTempSync('sdk_packager_test_');
      try {
        final baseConfig = ProtectorConfig.fromFile(configFile);
        final config = baseConfig.copyWith(output: tempDir.path);

        final packager = SdkPackager(
          config: config,
          projectRoot: configFile.parent.path,
          toolchain: toolchain,
        );

        final result = await packager.build(target: 'flutter');

        expect(result.manifest.name, equals('my_sdk'));
        expect(result.manifest.targets, equals(['flutter']));
        expect(result.compileResult.kernelFile.existsSync(), isTrue);
        expect(
          Directory(p.join(result.distDirectory.path, 'lib', 'src'))
              .existsSync(),
          isFalse,
        );

        final verification = await PackageVerifier().verify(
          packageDirectory: result.distDirectory,
          expectedTarget: 'flutter',
        );
        expect(verification.hasErrors, isFalse);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
