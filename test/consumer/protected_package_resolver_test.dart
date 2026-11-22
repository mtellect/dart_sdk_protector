import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('ProtectedPackageResolver', () {
    late Directory consumerRoot;
    late Directory sdkRoot;

    setUp(() {
      consumerRoot = Directory.systemTemp.createTempSync('resolver_consumer_');
      sdkRoot = Directory(p.join(consumerRoot.path, 'packages', 'sample_sdk'));
      _writeProtectedPackage(sdkRoot);
      _writePackageConfig(consumerRoot, sdkRoot);
    });

    tearDown(() {
      consumerRoot.deleteSync(recursive: true);
    });

    test('discovers and validates protected packages', () async {
      final resolution = await ProtectedPackageResolver().resolve(
        projectRoot: consumerRoot,
      );

      expect(resolution.packages, hasLength(1));
      final package = resolution.packages.single;
      expect(package.name, equals('sample_sdk'));
      expect(package.kernels, hasLength(1));
      expect(package.kernels.single.path, endsWith('sample_sdk.dill'));
      expect(
        package.publicImportAllowlist,
        equals(['package:sample_sdk/sample_sdk.dart']),
      );
    });

    test('discovers multiple protected packages', () async {
      final secondRoot = Directory(
        p.join(consumerRoot.path, 'packages', 'other_sdk'),
      );
      _writeProtectedPackage(secondRoot, name: 'other_sdk');
      _writePackageConfig(consumerRoot, sdkRoot, secondRoot: secondRoot);

      final resolution = await ProtectedPackageResolver().resolve(
        projectRoot: consumerRoot,
      );

      expect(
        resolution.packages.map((package) => package.name),
        equals(['other_sdk', 'sample_sdk']),
      );
    });

    test('accepts compatible public dependencies', () async {
      _writeProtectedPackage(sdkRoot, dependencies: const {'http': '^1.0.0'});
      File(p.join(consumerRoot.path, 'pubspec.lock')).writeAsStringSync('''
packages:
  http:
    dependency: transitive
    description:
      name: http
      url: "https://pub.dev"
    source: hosted
    version: "1.2.0"
''');

      final resolution = await ProtectedPackageResolver().resolve(
        projectRoot: consumerRoot,
      );
      expect(resolution.packages, hasLength(1));
    });

    test('fails when the kernel artifact is missing', () async {
      File(p.join(sdkRoot.path, 'kernel', 'flutter', 'sample_sdk.dill'))
          .deleteSync();

      await expectLater(
        ProtectedPackageResolver().resolve(projectRoot: consumerRoot),
        throwsA(isA<FormatException>()),
      );
    });

    test('fails on an incompatible dependency lock', () async {
      _writeProtectedPackage(sdkRoot, dependencies: const {'http': '^2.0.0'});
      File(p.join(consumerRoot.path, 'pubspec.lock')).writeAsStringSync('''
packages:
  http:
    dependency: transitive
    description:
      name: http
      url: "https://pub.dev"
    source: hosted
    version: "1.0.0"
''');

      await expectLater(
        ProtectedPackageResolver().resolve(projectRoot: consumerRoot),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('does not satisfy'),
          ),
        ),
      );
    });
  });
}

void _writeProtectedPackage(
  Directory root, {
  String name = 'sample_sdk',
  Map<String, dynamic> dependencies = const {},
}) {
  final libraryUri = 'package:$name/$name.dart';
  final package = PublicApiPackage(
    name: name,
    publicImportUris: {libraryUri},
    libraries: [
      PublicLibrary(
        uri: libraryUri,
        classes: const [],
        enums: const [],
        extensions: const [],
        extensionTypes: const [],
        typeDefs: const [],
        functions: const [],
        variables: const [],
      ),
    ],
  );
  final metadata = ApiMetadata.fromPackage(package);
  metadata.writeToFile(File(p.join(root.path, 'metadata', 'api.json')));

  final kernel = File(p.join(root.path, 'kernel', 'flutter', '$name.dill'));
  kernel.parent.createSync(recursive: true);
  kernel.writeAsBytesSync(List<int>.generate(64, (i) => i));

  File(p.join(root.path, 'lib', '$name.dart'))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync('// public stub\n');
  File(p.join(root.path, 'pubspec.yaml'))
      .writeAsStringSync('name: $name\nversion: 1.0.0\n');

  final manifest = SdkManifest(
    name: name,
    version: '1.0.0',
    description: 'Sample',
    targets: const ['flutter'],
    dartSdk: '>=3.14.0 <4.0.0',
    flutterSdk: '>=3.50.0',
    artifacts: [
      SdkArtifact(
        target: 'flutter',
        type: 'kernel',
        path: 'kernel/flutter/$name.dill',
        sha256: ChecksumRecord.sha256OfFile(kernel),
        byteSize: kernel.lengthSync(),
        sourceEmbedded: false,
      ),
    ],
    publicApiPath: 'metadata/api.json',
    publicApiHash: metadata.apiHash,
    dependencies: dependencies,
    licensing: const {'mode': 'none'},
    createdAt: '2026-11-22T00:00:00.000Z',
  );
  manifest.writeToFile(
    File(p.join(root.path, 'metadata', 'sdk_manifest.json')),
  );

  final checksums = ChecksumRecord.compute(root);
  checksums.writeToFile(File(p.join(root.path, 'metadata', 'checksums.json')));
}

void _writePackageConfig(
  Directory consumerRoot,
  Directory sdkRoot, {
  Directory? secondRoot,
}) {
  final packageConfig = File(
    p.join(consumerRoot.path, '.dart_tool', 'package_config.json'),
  );
  packageConfig.parent.createSync(recursive: true);
  final packages = <Map<String, Object?>>[
    {
      'name': 'sample_sdk',
      'rootUri': sdkRoot.uri.toString(),
      'packageUri': 'lib/',
      'languageVersion': '3.14',
    },
    if (secondRoot != null)
      {
        'name': 'other_sdk',
        'rootUri': secondRoot.uri.toString(),
        'packageUri': 'lib/',
        'languageVersion': '3.14',
      },
  ];
  packageConfig.writeAsStringSync(
    const JsonEncoder.withIndent('  ')
        .convert({'configVersion': 2, 'packages': packages}),
  );
}
