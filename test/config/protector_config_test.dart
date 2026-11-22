import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('ProtectorConfig', () {
    test('parses minimal valid configuration', () {
      const yaml = '''
name: test_sdk
entrypoint: lib/test_sdk.dart
output: build/dist
''';

      final config = ProtectorConfig.fromYamlString(yaml);
      expect(config.name, equals('test_sdk'));
      expect(config.entrypoint, equals('lib/test_sdk.dart'));
      expect(config.output, equals('build/dist'));
      expect(config.protection.strategy, equals('kernel'));
      expect(config.protection.embedSourceText, isFalse);
      expect(config.api.treatUnderscoreAsPrivate, isTrue);
    });

    test('throws FormatException when name is missing', () {
      const yaml = '''
entrypoint: lib/test_sdk.dart
''';
      expect(() => ProtectorConfig.fromYamlString(yaml), throwsFormatException);
    });

    test('generates valid starter YAML template', () {
      final starter = ProtectorConfig.generateDefaultYaml(
        projectName: 'awesome_sdk',
      );
      expect(starter, contains('name: awesome_sdk'));
      expect(starter, contains('entrypoint: lib/awesome_sdk.dart'));
      expect(starter, contains('embed_source_text: false'));

      // Ensure the generated template can be parsed back cleanly
      final parsed = ProtectorConfig.fromYamlString(starter);
      expect(parsed.name, equals('awesome_sdk'));
    });
  });

  test('parses signing configuration', () {
    const yaml = '''
name: test_sdk
signing:
  enabled: true
  key_id: test-key
  private_key: keys/signing.key
  public_key: keys/signing.pub
''';
    final config = ProtectorConfig.fromYamlString(yaml);
    expect(config.signing.enabled, isTrue);
    expect(config.signing.keyId, equals('test-key'));
    expect(config.signing.privateKey, equals('keys/signing.key'));
    expect(config.signing.publicKey, equals('keys/signing.pub'));
  });
}
