import 'package:pub_semver/pub_semver.dart';

import '../kernel/toolchain_locator.dart';

class CompatibilityIssue {
  final String component;
  final String message;

  const CompatibilityIssue(this.component, this.message);

  @override
  String toString() => '$component: $message';
}

class ToolchainCompatibility {
  /// Validates that the active Dart and Flutter toolchains satisfy the
  /// constraints declared by the SDK vendor.
  static List<CompatibilityIssue> validate({
    required ToolchainArtifacts toolchain,
    required String dartConstraint,
    String? flutterConstraint,
  }) {
    final issues = <CompatibilityIssue>[];

    final dartIssue = _check(
      label: 'Dart SDK',
      versionText: toolchain.dartVersion,
      constraintText: dartConstraint,
    );
    if (dartIssue != null) issues.add(dartIssue);

    if (flutterConstraint != null && flutterConstraint.trim().isNotEmpty) {
      final flutterIssue = _check(
        label: 'Flutter SDK',
        versionText: toolchain.flutterVersion,
        constraintText: flutterConstraint,
      );
      if (flutterIssue != null) issues.add(flutterIssue);
    }

    return issues;
  }

  static CompatibilityIssue? _check({
    required String label,
    required String? versionText,
    required String constraintText,
  }) {
    if (versionText == null || versionText.trim().isEmpty) {
      return CompatibilityIssue(
        label,
        'version could not be determined from the local toolchain',
      );
    }

    try {
      final version = Version.parse(versionText.trim());
      final constraint = VersionConstraint.parse(constraintText.trim());

      if (!constraint.allows(version)) {
        return CompatibilityIssue(
          label,
          'active version $version does not satisfy "$constraintText"',
        );
      }
    } on FormatException catch (e) {
      return CompatibilityIssue(
        label,
        'invalid version or constraint: ${e.message}',
      );
    }

    return null;
  }
}
