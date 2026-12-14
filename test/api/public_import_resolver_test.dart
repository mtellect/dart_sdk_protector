import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/src/api/public_import_resolver.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('PublicImportResolver', () {
    late Directory root;
    late Directory dep;

    setUp(() {
      root = Directory.systemTemp.createTempSync('public_imports_');
      dep = Directory(p.join(root.path, 'dep'))..createSync(recursive: true);
      File(p.join(dep.path, 'pubspec.yaml')).writeAsStringSync('''
name: dep
version: 1.0.0
publish_to: none
''');
      File(p.join(dep.path, 'lib', 'src', 'impl.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync('''
class Visible {}
class Hidden {}
''');
      _writePackageConfig(root, dep);
    });

    tearDown(() {
      root.deleteSync(recursive: true);
    });

    test('rewrites an internal URI to a public barrel export', () {
      File(p.join(dep.path, 'lib', 'dep.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export 'src/impl.dart';\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        equals('package:dep/dep.dart'),
      );
      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible', 'Hidden'}),
        equals('package:dep/dep.dart'),
      );
    });

    test('honors show and hide combinators', () {
      File(p.join(dep.path, 'lib', 'dep.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export 'src/impl.dart' show Visible;\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        equals('package:dep/dep.dart'),
      );
      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible', 'Hidden'}),
        isNull,
      );
    });

    test('resolves relative exports from nested public libraries', () {
      File(p.join(dep.path, 'lib', 'public', 'api.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export '../src/impl.dart' show Visible;\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        equals('package:dep/public/api.dart'),
      );
    });

    test('follows transitive export barrels and their combinators', () {
      File(p.join(dep.path, 'lib', 'dep.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export 'src/types/types.dart' show Visible;\n");
      File(p.join(dep.path, 'lib', 'src', 'types', 'types.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export '../impl.dart';\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        equals('package:dep/dep.dart'),
      );
      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible', 'Hidden'}),
        isNull,
      );
    });

    test('prefers the package root library', () {
      File(p.join(dep.path, 'lib', 'dep.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export 'src/impl.dart';\n");
      File(p.join(dep.path, 'lib', 'aaa.dart'))
          .writeAsStringSync("export 'src/impl.dart';\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        equals('package:dep/dep.dart'),
      );
    });

    test('leaves public URIs and unknown packages alone', () {
      File(p.join(dep.path, 'lib', 'dep.dart'))
        ..parent.createSync(recursive: true)
        ..writeAsStringSync("export 'src/impl.dart';\n");

      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(resolver.resolve('package:dep/dep.dart', {'Visible'}), isNull);
      expect(
        resolver.resolve('package:missing/src/impl.dart', {'Visible'}),
        isNull,
      );
      expect(resolver.resolve('dart:async', {'Future'}), isNull);
    });

    test('returns null when the project has no package config', () {
      Directory(p.join(root.path, '.dart_tool')).deleteSync(recursive: true);
      final resolver = PublicImportResolver(projectRoot: root.path);

      expect(
        resolver.resolve('package:dep/src/impl.dart', {'Visible'}),
        isNull,
      );
    });
  });
}

void _writePackageConfig(Directory projectRoot, Directory dep) {
  final configFile = File(
    p.join(projectRoot.path, '.dart_tool', 'package_config.json'),
  );
  configFile.parent.createSync(recursive: true);
  configFile.writeAsStringSync(
    const JsonEncoder.withIndent('  ').convert({
      'configVersion': 2,
      'packages': [
        {
          'name': 'dep',
          'rootUri': dep.uri.toString(),
          'packageUri': 'lib/',
          'languageVersion': '3.14',
        },
      ],
    }),
  );
}
