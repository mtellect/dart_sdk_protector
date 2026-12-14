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
        final config = baseConfig.copyWith(
          output: tempDir.path,
          protection: baseConfig.protection.copyWith(
            generatedPaths: const ['generated_outputs'],
          ),
        );

        final packager = SdkPackager(
          config: config,
          projectRoot: configFile.parent.path,
          toolchain: toolchain,
        );

        final result = await packager.build(target: 'flutter');

        expect(result.manifest.name, equals('my_sdk'));
        expect(result.manifest.targets, equals(['flutter']));
        expect(result.manifest.generatedPaths, equals(['generated_outputs']));
        expect(result.compileResult.kernelFile.existsSync(), isTrue);
        expect(
          Directory(p.join(result.distDirectory.path, 'lib', 'src'))
              .existsSync(),
          isFalse,
        );

        // Simulate a dependency hook writing build outputs after packaging.
        final generatedFile = File(
          p.join(
            result.distDirectory.path,
            'generated_outputs',
            'hook',
            'output.bin',
          ),
        )..parent.createSync(recursive: true);
        generatedFile.writeAsBytesSync([1, 2, 3]);

        final verification = await PackageVerifier().verify(
          packageDirectory: result.distDirectory,
          expectedTarget: 'flutter',
          strict: true,
        );
        expect(
          verification.hasErrors,
          isFalse,
          reason: verification.issues.join('\n'),
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  });
}
