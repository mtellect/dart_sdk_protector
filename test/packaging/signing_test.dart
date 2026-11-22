import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('ManifestSigner', () {
    test('signs and verifies a manifest', () async {
      final tempDir = Directory.systemTemp.createTempSync('signing_test_');
      try {
        final signer = ManifestSigner();
        final generated = await signer.generateKeyPair();
        final privateKeyFile = File('${tempDir.path}/signing.key')
          ..writeAsStringSync(generated.privateKeyBase64);

        final config = SigningConfig(
          enabled: true,
          privateKey: privateKeyFile.path,
          keyId: 'test-key',
        );

        final manifest = <String, dynamic>{
          'schema_version': 1,
          'name': 'sample_sdk',
          'version': '1.0.0',
          'targets': ['flutter'],
        };

        final signed = await signer.signManifest(
          manifest: manifest,
          config: config,
          projectRoot: tempDir.path,
        );

        expect(signed['signature'], isA<Map<String, dynamic>>());
        expect(
          await signer.verifyManifest(
            manifest: signed,
            publicKey: generated.publicKeyBase64,
          ),
          isTrue,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('rejects a tampered manifest', () async {
      final tempDir = Directory.systemTemp.createTempSync('signing_test_');
      try {
        final signer = ManifestSigner();
        final generated = await signer.generateKeyPair();
        final privateKeyFile = File('${tempDir.path}/signing.key')
          ..writeAsStringSync(generated.privateKeyBase64);

        final signed = await signer.signManifest(
          manifest: {'name': 'sample_sdk', 'version': '1.0.0'},
          config: SigningConfig(
            enabled: true,
            privateKey: privateKeyFile.path,
            keyId: 'test-key',
          ),
          projectRoot: tempDir.path,
        );

        signed['version'] = '2.0.0';

        expect(
          await signer.verifyManifest(
            manifest: signed,
            publicKey: generated.publicKeyBase64,
          ),
          isFalse,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('accepts hex-encoded private keys', () async {
      final tempDir = Directory.systemTemp.createTempSync('signing_test_');
      try {
        final signer = ManifestSigner();
        final generated = await signer.generateKeyPair();
        final hexKey = base64Decode(generated.privateKeyBase64)
            .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
            .join();
        final privateKeyFile = File('${tempDir.path}/signing.hex')
          ..writeAsStringSync(hexKey);

        final signed = await signer.signManifest(
          manifest: {'name': 'sample_sdk'},
          config: SigningConfig(
            enabled: true,
            privateKey: privateKeyFile.path,
            keyId: 'test-key',
          ),
          projectRoot: tempDir.path,
        );

        expect(
          await signer.verifyManifest(
            manifest: signed,
            publicKey: generated.publicKeyBase64,
          ),
          isTrue,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('canonical payload ignores map key order and the signature field', () {
      final a = <String, dynamic>{
        'name': 'sample_sdk',
        'version': '1.0.0',
        'signature': {'value': 'ignored'},
      };
      final b = <String, dynamic>{'version': '1.0.0', 'name': 'sample_sdk'};

      expect(
        ManifestSigner.canonicalPayload(a),
        equals(ManifestSigner.canonicalPayload(b)),
      );
    });
  });
}
