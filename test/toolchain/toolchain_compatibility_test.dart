import 'package:dart_sdk_protector/dart_sdk_protector.dart';
import 'package:test/test.dart';

void main() {
  ToolchainArtifacts toolchain({
    required String dartVersion,
    String? flutterVersion,
  }) {
    return ToolchainArtifacts(
      dartAotRuntime: '/tmp/dart',
      frontendServerSnapshot: '/tmp/frontend_server',
      genSnapshot: '/tmp/gen_snapshot',
      patchedSdk: '/tmp/patched_sdk',
      patchedSdkProduct: '/tmp/patched_sdk_product',
      flutterRoot: '/tmp/flutter',
      dartVersion: dartVersion,
      flutterVersion: flutterVersion,
    );
  }

  group('ToolchainCompatibility', () {
    test('accepts a compatible toolchain', () {
      final issues = ToolchainCompatibility.validate(
        toolchain: toolchain(dartVersion: '3.14.0', flutterVersion: '3.50.0'),
        dartConstraint: '>=3.14.0 <4.0.0',
        flutterConstraint: '>=3.50.0',
      );

      expect(issues, isEmpty);
    });

    test('rejects an incompatible Dart version', () {
      final issues = ToolchainCompatibility.validate(
        toolchain: toolchain(dartVersion: '3.12.0', flutterVersion: '3.50.0'),
        dartConstraint: '>=3.14.0 <4.0.0',
      );

      expect(issues, isNotEmpty);
      expect(issues.single.component, equals('Dart SDK'));
    });

    test('rejects an incompatible Flutter version', () {
      final issues = ToolchainCompatibility.validate(
        toolchain: toolchain(dartVersion: '3.14.0', flutterVersion: '3.40.0'),
        dartConstraint: '>=3.14.0 <4.0.0',
        flutterConstraint: '>=3.50.0',
      );

      expect(issues, isNotEmpty);
      expect(issues.single.component, equals('Flutter SDK'));
    });

    test('reports an unknown Flutter version when a constraint is present', () {
      final issues = ToolchainCompatibility.validate(
        toolchain: toolchain(dartVersion: '3.14.0'),
        dartConstraint: '>=3.14.0 <4.0.0',
        flutterConstraint: '>=3.50.0',
      );

      expect(issues, isNotEmpty);
      expect(issues.single.message, contains('could not be determined'));
    });
  });
}
