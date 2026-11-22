import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:kernel/kernel.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'renames selected internal symbols while preserving public API names',
    () async {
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

      final ToolchainArtifacts toolchain;
      try {
        toolchain = ToolchainLocator.locate();
      } catch (e) {
        markTestSkipped('Flutter toolchain unavailable: $e');
        return;
      }

      final tempDir = Directory.systemTemp.createTempSync(
        'symbol_rename_test_',
      );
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

        expect(result.symbolRenames, contains('SecretLogic'));
        expect(result.symbolRenames, contains('heavyAlgorithm'));

        final kernel = result.compileResult.kernelFile.readAsBytesSync();
        expect(_contains(kernel, 'MySDK'), isTrue);
        expect(_contains(kernel, 'processData'), isTrue);
        expect(_contains(kernel, 'SecretLogic'), isFalse);
        expect(_contains(kernel, 'heavyAlgorithm'), isFalse);

        final component = loadComponentFromBinary(
          result.compileResult.kernelFile.path,
        );
        final vendorClasses = <String>{};
        final vendorProcedures = <String>{};
        for (final library in component.libraries) {
          if (!library.importUri.toString().startsWith('package:my_sdk/')) {
            continue;
          }
          for (final cls in library.classes) {
            vendorClasses.add(cls.name);
            for (final procedure in cls.procedures) {
              vendorProcedures.add(procedure.name.text);
            }
          }
        }
        expect(vendorClasses, contains('MySDK'));
        expect(vendorClasses, contains('PublicResult'));
        expect(vendorClasses, isNot(contains('SecretLogic')));
        expect(vendorProcedures, contains('processData'));
        expect(vendorProcedures, isNot(contains('heavyAlgorithm')));

        final verification = await PackageVerifier().verify(
          packageDirectory: result.distDirectory,
        );
        expect(verification.hasErrors, isFalse);
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    },
  );
}

bool _contains(List<int> haystack, String value) {
  final needle = ascii.encode(value);
  for (var i = 0; i <= haystack.length - needle.length; i++) {
    var match = true;
    for (var j = 0; j < needle.length; j++) {
      if (haystack[i + j] != needle[j]) {
        match = false;
        break;
      }
    }
    if (match) return true;
  }
  return false;
}
