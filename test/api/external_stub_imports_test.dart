import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('external stub imports', () {
    late Directory root;

    setUp(() {
      root = Directory.systemTemp.createTempSync('external_stub_imports_');
    });

    tearDown(() {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    });

    test('stubs import CameraController-like and JNI types', () async {
      final vendorRoot = _writeExternalTypesFixture(root);
      final config = ProtectorConfig.fromYamlString('''
name: plugin_host_sdk
entrypoint: lib/plugin_host_sdk.dart
''');

      final package = await ApiAnalyzer(
        config: config,
        projectRoot: vendorRoot.path,
      ).extractPublicApi();

      final library = package.libraries.single;
      expect(
        library.requiredImports,
        containsAll([
          'dart:async',
          'dart:typed_data',
          'package:camera_like/camera_like.dart',
          'package:jni_like/jni_like.dart',
        ]),
      );
      expect(library.requiredImports, isNot(contains('dart:core')));
      expect(library.classes.map((c) => c.name), ['SecureCamera']);
      expect(
        library.requiredExports?['package:camera_like/camera_like.dart'],
        contains('CameraController'),
      );

      final stub = StubGenerator().generateLibraryStub(library);
      expect(stub, contains("import 'dart:async';"));
      expect(stub, contains("import 'dart:typed_data';"));
      expect(stub, contains("import 'package:camera_like/camera_like.dart';"));
      expect(stub, contains("import 'package:jni_like/jni_like.dart';"));
      expect(
        stub,
        contains(
          "export 'package:camera_like/camera_like.dart' show CameraController;",
        ),
      );
      expect(stub, contains('class SecureCamera'));
      expect(stub, isNot(contains('class CameraController')));
      expect(stub, isNot(contains('class JniGeneratedType')));
      expect(stub, contains('CameraController controller'));
      expect(stub, contains('Future<Uint8List> capture'));
      expect(stub, contains('JniGeneratedType handle'));
    });
  });

  test(
    'warns when a public export covers only part of an internal import',
    () async {
      final tempRoot = Directory.systemTemp.createTempSync('partial_export_');
      try {
        final vendorRoot = _writePartialExportFixture(tempRoot);
        final config = ProtectorConfig.fromYamlString('''
name: partial_sdk
entrypoint: lib/partial_sdk.dart
''');

        final package = await ApiAnalyzer(
          config: config,
          projectRoot: vendorRoot.path,
        ).extractPublicApi();

        final library = package.libraries.single;
        expect(
          library.requiredImports,
          contains('package:leaky_like/src/impl.dart'),
        );
        expect(
          package.warnings.any(
            (warning) =>
                warning.contains('package:leaky_like/src/impl.dart') &&
                warning.contains('Visible') &&
                warning.contains('Hidden'),
          ),
          isTrue,
          reason: package.warnings.join('\n'),
        );
      } finally {
        tempRoot.deleteSync(recursive: true);
      }
    },
  );

  test('emits sorted dart and package imports', () {
    final stub = StubGenerator().generateLibraryStub(
      PublicLibrary(
        uri: 'package:example/example.dart',
        requiredImports: {
          'package:camera/camera.dart',
          'dart:typed_data',
          'dart:async',
        },
        requiredExports: {
          'package:camera/camera.dart': {'CameraController'},
        },
        classes: [
          PublicClass(
            name: 'SecureCamera',
            constructors: const [],
            fields: [
              PublicField(
                name: 'controller',
                type: 'CameraController',
                isFinal: true,
              ),
            ],
            methods: [
              PublicMethod(
                name: 'capture',
                returnType: 'Future<Uint8List>',
                parameters: [PublicParameter(name: 'handle', type: 'JObject')],
              ),
            ],
          ),
        ],
        enums: const [],
        extensions: const [],
        extensionTypes: const [],
        typeDefs: const [],
        functions: const [],
        variables: const [],
      ),
    );

    expect(stub, contains("import 'dart:async';"));
    expect(
      stub.indexOf("import 'dart:async';"),
      lessThan(stub.indexOf("import 'dart:typed_data';")),
    );
    expect(
      stub.indexOf("import 'dart:typed_data';"),
      lessThan(stub.indexOf("import 'package:camera/camera.dart';")),
    );
    expect(
      stub,
      contains("export 'package:camera/camera.dart' show CameraController;"),
    );
  });
}

Directory _writeExternalTypesFixture(Directory root) {
  final cameraLike = Directory(p.join(root.path, 'camera_like'))..createSync();
  File(p.join(cameraLike.path, 'pubspec.yaml')).writeAsStringSync('''
name: camera_like
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.14.0 <4.0.0'
''');
  Directory(p.join(cameraLike.path, 'lib')).createSync();
  File(p.join(cameraLike.path, 'lib', 'camera_like.dart')).writeAsStringSync('''
export 'src/camera_controller.dart';
''');
  File(p.join(cameraLike.path, 'lib', 'src', 'camera_controller.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
class CameraController {
  void start() {}
}
''');

  final jniLike = Directory(p.join(root.path, 'jni_like'))..createSync();
  File(p.join(jniLike.path, 'pubspec.yaml')).writeAsStringSync('''
name: jni_like
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.14.0 <4.0.0'
''');
  Directory(p.join(jniLike.path, 'lib')).createSync();
  File(p.join(jniLike.path, 'lib', 'jni_like.dart')).writeAsStringSync('''
class JniGeneratedType {
  JniGeneratedType(this.handle);
  final int handle;
}
''');

  final vendor = Directory(p.join(root.path, 'vendor'))..createSync();
  File(p.join(vendor.path, 'pubspec.yaml')).writeAsStringSync('''
name: plugin_host_sdk
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.14.0 <4.0.0'
dependencies:
  camera_like:
    path: ../camera_like
  jni_like:
    path: ../jni_like
''');
  Directory(p.join(vendor.path, 'lib')).createSync();
  File(p.join(vendor.path, 'lib', 'plugin_host_sdk.dart')).writeAsStringSync('''
import 'dart:async';
import 'dart:typed_data';

import 'package:camera_like/camera_like.dart';
import 'package:jni_like/jni_like.dart';

export 'package:camera_like/camera_like.dart' show CameraController;

class SecureCamera {
  SecureCamera(this.controller);

  final CameraController controller;

  Future<Uint8List> capture(JniGeneratedType handle) async {
    return Uint8List(0);
  }
}
''');

  final pubGet = Process.runSync('dart', [
    'pub',
    'get',
  ], workingDirectory: vendor.path);
  if (pubGet.exitCode != 0) {
    fail('dart pub get failed in fixture:\n${pubGet.stdout}\n${pubGet.stderr}');
  }
  return vendor;
}

Directory _writePartialExportFixture(Directory root) {
  final leaky = Directory(p.join(root.path, 'leaky_like'))..createSync();
  File(p.join(leaky.path, 'pubspec.yaml')).writeAsStringSync('''
name: leaky_like
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.14.0 <4.0.0'
''');
  File(p.join(leaky.path, 'lib', 'leaky_like.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync("export 'src/impl.dart' show Visible;\n");
  File(p.join(leaky.path, 'lib', 'src', 'impl.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
class Visible {}
class Hidden {}
''');

  final vendor = Directory(p.join(root.path, 'partial_vendor'))..createSync();
  File(p.join(vendor.path, 'pubspec.yaml')).writeAsStringSync('''
name: partial_sdk
version: 1.0.0
publish_to: none
environment:
  sdk: '>=3.14.0 <4.0.0'
dependencies:
  leaky_like:
    path: ../leaky_like
''');
  File(p.join(vendor.path, 'lib', 'partial_sdk.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('''
import 'package:leaky_like/src/impl.dart';

class UsesBoth {
  UsesBoth(this.visible, this.hidden);

  final Visible visible;
  final Hidden hidden;
}
''');

  final pubGet = Process.runSync('dart', [
    'pub',
    'get',
  ], workingDirectory: vendor.path);
  if (pubGet.exitCode != 0) {
    fail('dart pub get failed in fixture:\n${pubGet.stdout}\n${pubGet.stderr}');
  }
  return vendor;
}
