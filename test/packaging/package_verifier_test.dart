import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  group('PackageVerifier', () {
    late Directory packageDir;

    setUp(() {
      packageDir = Directory.systemTemp.createTempSync(
        'package_verifier_test_',
      );
    });

    tearDown(() {
      if (packageDir.existsSync()) {
        packageDir.deleteSync(recursive: true);
      }
    });

    test('verifies a well-formed unsigned package', () async {
      _writePackage(packageDir);

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
      );

      expect(result.hasErrors, isFalse, reason: result.issues.join('\n'));
      expect(
        result.warnings.any((w) => w.message.contains('not signed')),
        isTrue,
      );
      expect(result.manifest?.name, equals('sample_sdk'));
    });

    test('requires a signature when requested', () async {
      _writePackage(packageDir);

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
        requireSignature: true,
      );

      expect(result.hasErrors, isTrue);
      expect(
        result.errors.any((e) => e.message.contains('not signed')),
        isTrue,
      );
    });

    test('detects tampered files', () async {
      _writePackage(packageDir);
      File(p.join(packageDir.path, 'lib', 'sample_sdk.dart'))
          .writeAsStringSync('// tampered\n');

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
      );

      expect(result.hasErrors, isTrue);
      expect(
        result.errors.any((e) => e.message.contains('Checksum mismatch')),
        isTrue,
      );
    });

    test('detects leaked private source', () async {
      _writePackage(packageDir);
      final leak = File(p.join(packageDir.path, 'lib', 'src', 'internal.dart'));
      leak.parent.createSync(recursive: true);
      leak.writeAsStringSync('class Internal {}\n');

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
      );

      expect(result.hasErrors, isTrue);
      expect(
        result.errors.any(
          (e) => e.message.contains('Private source directory'),
        ),
        isTrue,
      );
    });

    test('verifies a signed package with a pinned public key', () async {
      final generated = await _writeSignedPackage(packageDir);

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
        pinnedPublicKey: generated.publicKeyBase64,
        requireSignature: true,
        strict: true,
      );

      expect(result.hasErrors, isFalse, reason: result.issues.join('\n'));
    });

    test('strict verification ignores declared generated outputs', () async {
      _writePackage(
        packageDir,
        generatedPaths: const ['flutter_scene_generated'],
      );
      final generated = File(
        p.join(
          packageDir.path,
          'flutter_scene_generated',
          'metal_desktop',
          'material.shaderbundle',
        ),
      )..parent.createSync(recursive: true);
      generated.writeAsStringSync('generated\n');

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
        strict: true,
      );

      expect(result.hasErrors, isFalse, reason: result.issues.join('\n'));
    });

    test('strict verification still rejects undeclared outputs', () async {
      _writePackage(packageDir);
      final generated = File(
        p.join(packageDir.path, 'flutter_scene_generated', 'manifest.json'),
      )..parent.createSync(recursive: true);
      generated.writeAsStringSync('{}\n');

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
        strict: true,
      );

      expect(
        result.errors.any(
          (error) =>
              error.message.contains('Unrecorded file') &&
              error.message.contains('flutter_scene_generated'),
        ),
        isTrue,
      );
    });

    test('rejects manifest/checksum generated path mismatches', () async {
      _writePackage(
        packageDir,
        generatedPaths: const ['flutter_scene_generated'],
      );
      final checksumsFile = File(
        p.join(packageDir.path, 'metadata', 'checksums.json'),
      );
      final decoded =
          jsonDecode(checksumsFile.readAsStringSync()) as Map<String, dynamic>;
      decoded.remove('generated_paths');
      checksumsFile.writeAsStringSync(jsonEncode(decoded));

      final result = await PackageVerifier().verify(
        packageDirectory: packageDir,
        strict: true,
      );

      expect(
        result.errors.any(
          (error) => error.message.contains(
            'Manifest declares generated paths missing from checksum metadata',
          ),
        ),
        isTrue,
      );
    });
  });
}

void _writePackage(
  Directory dir, {
  Map<String, dynamic>? signature,
  List<String> generatedPaths = const [],
}) {
  const libraryUri = 'package:sample_sdk/sample_sdk.dart';
  final package = PublicApiPackage(
    name: 'sample_sdk',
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

  final apiFile = File(p.join(dir.path, 'metadata', 'api.json'));
  metadata.writeToFile(apiFile);

  final stubFile = File(p.join(dir.path, 'lib', 'sample_sdk.dart'));
  stubFile.parent.createSync(recursive: true);
  stubFile.writeAsStringSync('// public stub\n');

  File(p.join(dir.path, 'pubspec.yaml'))
      .writeAsStringSync('name: sample_sdk\nversion: 1.0.0\n');

  final kernelFile = File(
    p.join(dir.path, 'kernel', 'flutter', 'sample_sdk.dill'),
  );
  kernelFile.parent.createSync(recursive: true);
  kernelFile.writeAsBytesSync(List<int>.generate(32, (i) => i));

  final manifest = SdkManifest(
    name: 'sample_sdk',
    version: '1.0.0',
    description: 'Sample',
    targets: const ['flutter'],
    dartSdk: '>=3.14.0 <4.0.0',
    artifacts: [
      SdkArtifact(
        target: 'flutter',
        type: 'kernel',
        path: p.join('kernel', 'flutter', 'sample_sdk.dill'),
        sha256: ChecksumRecord.sha256OfFile(kernelFile),
        byteSize: kernelFile.lengthSync(),
        sourceEmbedded: false,
      ),
    ],
    publicApiPath: p.join('metadata', 'api.json'),
    publicApiHash: metadata.apiHash,
    dependencies: const {},
    licensing: const {'mode': 'none'},
    generatedPaths: generatedPaths,
    createdAt: '2026-11-22T00:00:00.000Z',
    signature: signature,
  );
  manifest.writeToFile(File(p.join(dir.path, 'metadata', 'sdk_manifest.json')));

  final checksums = ChecksumRecord.compute(dir, generatedPaths: generatedPaths);
  checksums.writeToFile(File(p.join(dir.path, 'metadata', 'checksums.json')));
}

Future<GeneratedSigningKey> _writeSignedPackage(Directory dir) async {
  _writePackage(dir);

  final manifestFile = File(p.join(dir.path, 'metadata', 'sdk_manifest.json'));
  final manifestJson =
      jsonDecode(manifestFile.readAsStringSync()) as Map<String, dynamic>;
  final signer = ManifestSigner();
  final generated = await signer.generateKeyPair();
  final privateKeyFile = File(p.join(dir.path, 'signing.key'))
    ..writeAsStringSync(generated.privateKeyBase64);

  final signed = await signer.signManifest(
    manifest: manifestJson,
    config: SigningConfig(
      enabled: true,
      privateKey: privateKeyFile.path,
      keyId: 'test-key',
    ),
    projectRoot: dir.path,
  );

  const encoder = JsonEncoder.withIndent('  ');
  manifestFile.writeAsStringSync(encoder.convert(signed));
  privateKeyFile.deleteSync();

  final checksums = ChecksumRecord.compute(dir);
  checksums.writeToFile(File(p.join(dir.path, 'metadata', 'checksums.json')));

  return generated;
}
