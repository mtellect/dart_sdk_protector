import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('StubGenerator', () {
    late StubGenerator generator;

    setUp(() {
      generator = StubGenerator();
    });

    test('generates valid stub with const constructor and initializing formals', () {
      final lib = PublicLibrary(
        uri: 'package:example/example.dart',
        classes: [
          PublicClass(
            name: 'Result',
            superclass: 'Object',
            constructors: [
              PublicConstructor(
                name: '',
                isConst: true,
                parameters: [
                  PublicParameter(name: 'code', type: 'int', isInitializingFormal: true),
                  PublicParameter(name: 'message', type: 'String', isInitializingFormal: true),
                ],
              ),
            ],
            fields: [
              PublicField(name: 'code', type: 'int', isFinal: true),
              PublicField(name: 'message', type: 'String', isFinal: true),
            ],
            methods: [
              PublicMethod(
                name: 'format',
                returnType: 'String',
                parameters: [],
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
      );

      final stub = generator.generateLibraryStub(lib);
      expect(stub, contains('class Result extends Object {'));
      expect(stub, contains('const Result(this.code, this.message);'));
      expect(stub, contains('final int code;'));
      expect(stub, contains('final String message;'));
      expect(stub, contains('String format() => throw UnimplementedError(\'Protected SDK stub\');'));
    });
  });
}
