import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('SdkManifest', () {
    test('round-trips manifest fields and signature', () {
      final manifest = SdkManifest(
        name: 'sample_sdk',
        version: '1.2.3',
        description: 'Sample',
        targets: const ['flutter'],
        dartSdk: '>=3.14.0 <4.0.0',
        flutterSdk: '>=3.50.0',
        artifacts: [
          SdkArtifact(
            target: 'flutter',
            type: 'kernel',
            path: 'kernel/flutter/sample.dill',
            sha256: 'a' * 64,
            byteSize: 1234,
            sourceEmbedded: false,
          ),
        ],
        publicApiPath: 'metadata/api.json',
        publicApiHash: 'b' * 64,
        dependencies: const {
          'http': '^1.0.0',
          'flutter': {'sdk': 'flutter'},
        },
        licensing: const {'mode': 'none'},
        generatedPaths: const ['flutter_scene_generated'],
        createdAt: '2026-11-22T00:00:00.000Z',
        signature: const {
          'algorithm': 'ed25519',
          'key_id': 'test-key',
          'value': 'signature',
        },
      );

      final tempDir = Directory.systemTemp.createTempSync('manifest_test_');
      try {
        final file = File('${tempDir.path}/sdk_manifest.json');
        manifest.writeToFile(file);

        final decoded = SdkManifest.fromJson(
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>,
        );

        expect(decoded.name, equals('sample_sdk'));
        expect(decoded.version, equals('1.2.3'));
        expect(decoded.targets, equals(['flutter']));
        expect(decoded.artifacts.single.byteSize, equals(1234));
        expect(decoded.dependencies['http'], equals('^1.0.0'));
        expect(decoded.generatedPaths, equals(['flutter_scene_generated']));
        expect(decoded.signature?['algorithm'], equals('ed25519'));
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
