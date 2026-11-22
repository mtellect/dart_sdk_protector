import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('LeakDetector', () {
    late LeakDetector detector;

    setUp(() {
      detector = LeakDetector();
    });

    test('detects private types in method return types and parameters', () {
      final pkg = PublicApiPackage(
        name: 'test_sdk',
        publicImportUris: {'package:test_sdk/test_sdk.dart'},
        libraries: [
          PublicLibrary(
            uri: 'package:test_sdk/test_sdk.dart',
            classes: [
              PublicClass(
                name: 'PublicService',
                constructors: [],
                fields: [],
                methods: [
                  PublicMethod(
                    name: 'getSecret',
                    returnType: '_InternalSecret',
                    parameters: [
                      PublicParameter(name: 'key', type: '_PrivateSessionKey'),
                    ],
                  ),
                ],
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

      final leaks = detector.analyze(pkg);
      expect(leaks, hasLength(2));
      expect(leaks.any((l) => l.message.contains('_InternalSecret')), isTrue);
      expect(leaks.any((l) => l.message.contains('_PrivateSessionKey')), isTrue);
    });

    test('detects private superclass inheritance', () {
      final pkg = PublicApiPackage(
        name: 'test_sdk',
        publicImportUris: {'package:test_sdk/test_sdk.dart'},
        libraries: [
          PublicLibrary(
            uri: 'package:test_sdk/test_sdk.dart',
            classes: [
              PublicClass(
                name: 'PublicSubclass',
                superclass: '_BaseInternalService',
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

      final leaks = detector.analyze(pkg);
      expect(leaks, hasLength(1));
      expect(leaks.first.message, contains('_BaseInternalService'));
    });

    test('passes clean public API package with zero leaks', () {
      final pkg = PublicApiPackage(
        name: 'clean_sdk',
        publicImportUris: {'package:clean_sdk/clean_sdk.dart'},
        libraries: [
          PublicLibrary(
            uri: 'package:clean_sdk/clean_sdk.dart',
            classes: [
              PublicClass(
                name: 'CleanService',
                constructors: [
                  PublicConstructor(name: '', parameters: []),
                ],
                fields: [
                  PublicField(name: 'timeout', type: 'Duration', isFinal: true),
                ],
                methods: [
                  PublicMethod(
                    name: 'fetchData',
                    returnType: 'Future<String>',
                    parameters: [
                      PublicParameter(name: 'query', type: 'String'),
                    ],
                  ),
                ],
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

      final leaks = detector.analyze(pkg);
      expect(leaks, isEmpty);
    });
  });
}
