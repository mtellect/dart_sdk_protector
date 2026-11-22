import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('PublishPreflight', () {
    final packageDir = Directory(
      p.join(Directory.current.path, 'test', 'fixtures', 'protected_sdk', 'dist'),
    );
    final vendorRoot = Directory(
      p.join(Directory.current.path, 'test', 'fixtures', 'protected_sdk', 'vendor'),
    );

    test(
      'reports missing license and package size for the spike package',
      () async {
        if (!File(p.join(packageDir.path, 'metadata', 'sdk_manifest.json'))
            .existsSync()) {
          markTestSkipped('Spike protected package is not built.');
          return;
        }

        final result = await PublishPreflight().check(
          packageDirectory: packageDir,
          projectRoot: vendorRoot.path,
        );

        expect(result.totalBytes, greaterThan(0));
        expect(result.fileCount, greaterThan(0));
        expect(result.largestFiles, isNotEmpty);
        expect(result.errors.any((error) => error.contains('LICENSE')), isTrue);
      },
    );

    test('fails for a missing package directory', () async {
      final result = await PublishPreflight().check(
        packageDirectory: Directory(
          p.join(Directory.current.path, 'test', 'fixtures', 'protected_sdk', 'missing-package'),
        ),
      );

      expect(result.hasErrors, isTrue);
      expect(result.errors.single, contains('does not exist'));
    });
  });
}
