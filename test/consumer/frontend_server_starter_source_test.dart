import 'dart:io';

import 'package:dart_style/dart_style.dart';
import 'package:dart_sdk_protector/src/consumer/frontend_server_starter_source.dart';
import 'package:test/test.dart';

void main() {
  group('frontendServerStarterSource', () {
    test('is syntactically valid Dart', () {
      final formatter = DartFormatter(
        languageVersion: DartFormatter.latestLanguageVersion,
      );

      expect(
        () => formatter.format(frontendServerStarterSource),
        returnsNormally,
      );
    });

    test('can be materialized and executed as a standalone script', () async {
      final tempDir = Directory.systemTemp.createTempSync(
        'starter_source_test_',
      );
      try {
        final file = File('${tempDir.path}/frontend_server_starter.dart')
          ..writeAsStringSync(frontendServerStarterSource);

        // No args means the starter will try to locate tools and run a
        // passthrough server. It should fail cleanly rather than crash during
        // parsing or import resolution.
        final result = await Process.run(
          Platform.resolvedExecutable,
          [file.path],
          environment: {
            ...Platform.environment,
            'DART_SDK_PROTECTOR_CONFIG': '${tempDir.path}/missing.json',
          },
          workingDirectory: tempDir.path,
        );

        expect(result.exitCode, anyOf(0, 1));
        expect(
          result.stderr.toString(),
          isNot(contains('Unhandled exception')),
        );
      } finally {
        tempDir.deleteSync(recursive: true);
      }
    });
  });
}
