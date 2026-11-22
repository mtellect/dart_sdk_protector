import 'dart:convert';
import 'dart:io';

import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  group('KernelCompiler source scanning', () {
    test('rejects a kernel containing full source text', () {
      final tempDir = Directory.systemTemp.createTempSync('kernel_scan_test_');
      try {
        final source = File('${tempDir.path}/source.dart')
          ..writeAsStringSync('String secret() => "value";\n');
        final kernel = File('${tempDir.path}/kernel.dill')
          ..writeAsBytesSync(utf8.encode('prefix:${source.readAsStringSync()}:suffix'));

        expect(
          KernelCompiler.verifyNoEmbeddedSource(kernel, [source]),
          isFalse,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });

    test('accepts a kernel without source text', () {
      final tempDir = Directory.systemTemp.createTempSync('kernel_scan_test_');
      try {
        final source = File('${tempDir.path}/source.dart')
          ..writeAsStringSync('String secret() => "value";\n');
        final kernel = File('${tempDir.path}/kernel.dill')
          ..writeAsBytesSync(utf8.encode('binary metadata package:example/source.dart'));

        expect(
          KernelCompiler.verifyNoEmbeddedSource(kernel, [source]),
          isTrue,
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
