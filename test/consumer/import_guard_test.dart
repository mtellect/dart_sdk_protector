import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('ImportGuard', () {
    late Directory projectRoot;
    late ProtectedPackage package;

    setUp(() {
      projectRoot = Directory.systemTemp.createTempSync('import_guard_test_');
      package = ProtectedPackage(
        name: 'sample_sdk',
        root: projectRoot,
        manifest: SdkManifest(
          name: 'sample_sdk',
          version: '1.0.0',
          description: '',
          targets: const ['flutter'],
          dartSdk: '>=3.14.0 <4.0.0',
          artifacts: const [],
          publicApiPath: 'metadata/api.json',
          publicApiHash: '',
          dependencies: const {},
          licensing: const {},
          createdAt: '2026-11-22T00:00:00.000Z',
        ),
        kernels: const [],
        publicImportAllowlist: const ['package:sample_sdk/sample_sdk.dart'],
      );
    });

    tearDown(() {
      projectRoot.deleteSync(recursive: true);
    });

    test('allows public imports and rejects internal imports', () {
      final file = File(p.join(projectRoot.path, 'lib', 'main.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
import 'package:sample_sdk/sample_sdk.dart';
import 'package:sample_sdk/src/internal.dart';
export 'package:sample_sdk/src/other.dart';
''');

      final violations = ImportGuard().check(
        projectRoot: projectRoot,
        packages: [package],
      );

      expect(violations, hasLength(2));
      expect(violations.first.file, equals(p.join('lib', 'main.dart')));
      expect(violations.first.line, equals(2));
      expect(
        violations.first.uri,
        equals('package:sample_sdk/src/internal.dart'),
      );
      expect(violations.last.line, equals(3));
      expect(file.existsSync(), isTrue);
    });

    test('ignores tooling directories and non-SDK packages', () {
      File(p.join(projectRoot.path, '.dart_tool', 'generated.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("import 'package:sample_sdk/src/internal.dart';");
      File(p.join(projectRoot.path, 'lib', 'main.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("import 'package:other/other.dart';");

      final violations = ImportGuard().check(
        projectRoot: projectRoot,
        packages: [package],
      );

      expect(violations, isEmpty);
    });
  });
}
