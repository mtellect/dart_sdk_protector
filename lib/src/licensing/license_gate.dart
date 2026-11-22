/// Optional licensing contract for protected SDKs.
///
/// This interface is intentionally dependency-free. Vendors can implement it
/// or replace it with their own licensing API.
///
/// Client-side checks are advisory. Sensitive authorization decisions must be
/// enforced by a vendor-controlled backend.
library;

enum LicenseState {
  uninitialized,
  active,
  offlineGrace,
  expired,
  revoked,
  invalid,
}

class LicenseEntitlement {
  final String feature;
  final DateTime? expiresAt;
  final Map<String, Object?> metadata;

  const LicenseEntitlement({
    required this.feature,
    this.expiresAt,
    this.metadata = const {},
  });

  bool isActiveAt(DateTime now) {
    return expiresAt == null || expiresAt!.isAfter(now);
  }
}

class LicenseStatus {
  final LicenseState state;
  final String? licenseId;
  final DateTime? expiresAt;
  final DateTime? checkedAt;
  final String? message;

  const LicenseStatus({
    required this.state,
    this.licenseId,
    this.expiresAt,
    this.checkedAt,
    this.message,
  });

  bool get isUsable =>
      state == LicenseState.active || state == LicenseState.offlineGrace;
}

abstract interface class LicenseGate {
  /// Initializes the gate and exchanges the license key with the vendor
  /// backend when remote validation is used.
  Future<LicenseStatus> initialize({
    required String licenseKey,
    Map<String, String> metadata = const {},
  });

  /// Returns the current status without performing network I/O.
  Future<LicenseStatus> status();

  /// Returns an entitlement if the license is usable and grants [feature].
  Future<LicenseEntitlement?> entitlement(String feature);

  Future<bool> isEntitled(String feature);

  /// Refreshes a cached entitlement from the vendor backend.
  Future<LicenseStatus> refresh();

  Future<void> dispose();
}

class LicenseException implements Exception {
  final String code;
  final String message;
  final Object? cause;

  const LicenseException(this.code, this.message, {this.cause});

  @override
  String toString() => 'LicenseException($code): $message';
}

class LicenseExpiredException extends LicenseException {
  const LicenseExpiredException([String message = 'License has expired.'])
    : super('license_expired', message);
}

class LicenseRevokedException extends LicenseException {
  const LicenseRevokedException([String message = 'License has been revoked.'])
    : super('license_revoked', message);
}

class LicenseValidationException extends LicenseException {
  const LicenseValidationException(String message, {super.cause})
    : super('license_validation_failed', message);
}
