import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('ApiMetadata', () {
    test('computes deterministic SHA-256 API hash and allowlist', () {
      final pkg = PublicApiPackage(
        name: 'sample_sdk',
        publicImportUris: {'package:sample_sdk/sample_sdk.dart'},
        libraries: [
          PublicLibrary(
            uri: 'package:sample_sdk/sample_sdk.dart',
            classes: [
              PublicClass(
                name: 'SampleClient',
                constructors: [],
                fields: [],
                methods: [],
              ),
            ],
            enums: [],
            extensions: [],
            extensionTypes: [],
            typeDefs: [],
            functions: [],
            variables: [],
          ),
        ],
      );

      final meta1 = ApiMetadata.fromPackage(pkg);
      final meta2 = ApiMetadata.fromPackage(pkg);

      expect(meta1.apiHash, equals(meta2.apiHash));
      expect(meta1.apiHash, hasLength(64));
      expect(meta1.publicImportAllowlist, equals(['package:sample_sdk/sample_sdk.dart']));
    });
  });
}
