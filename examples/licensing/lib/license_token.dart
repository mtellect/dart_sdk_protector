import 'dart:convert';

import 'package:cryptography/cryptography.dart';

class LicenseToken {
  final String licenseId;
  final String appId;
  final String deviceId;
  final List<String> entitlements;
  final DateTime issuedAt;
  final DateTime expiresAt;
  final int gracePeriodHours;
  final bool revoked;
  final String keyId;
  final String? message;

  const LicenseToken({
    required this.licenseId,
    required this.appId,
    required this.deviceId,
    required this.entitlements,
    required this.issuedAt,
    required this.expiresAt,
    this.gracePeriodHours = 0,
    this.revoked = false,
    this.keyId = 'example-key',
    this.message,
  });

  Map<String, Object?> toJson() {
    return {
      'license_id': licenseId,
      'app_id': appId,
      'device_id': deviceId,
      'entitlements': entitlements,
      'issued_at': issuedAt.toUtc().toIso8601String(),
      'expires_at': expiresAt.toUtc().toIso8601String(),
      'grace_period_hours': gracePeriodHours,
      'revoked': revoked,
      'key_id': keyId,
      if (message != null) 'message': message,
    };
  }

  factory LicenseToken.fromJson(Map<String, dynamic> json) {
    return LicenseToken(
      licenseId: json['license_id'] as String,
      appId: json['app_id'] as String,
      deviceId: json['device_id'] as String,
      entitlements: (json['entitlements'] as List<dynamic>)
          .map((entry) => entry.toString())
          .toList(),
      issuedAt: DateTime.parse(json['issued_at'] as String).toUtc(),
      expiresAt: DateTime.parse(json['expires_at'] as String).toUtc(),
      gracePeriodHours: (json['grace_period_hours'] as num?)?.toInt() ?? 0,
      revoked: json['revoked'] as bool? ?? false,
      keyId: json['key_id'] as String? ?? 'example-key',
      message: json['message'] as String?,
    );
  }

  DateTime get graceEndsAt => expiresAt.add(Duration(hours: gracePeriodHours));

  bool get isExpired => DateTime.now().toUtc().isAfter(expiresAt);
}

class LicenseTokenCodec {
  final Ed25519 _ed25519 = Ed25519();

  Future<String> sign(LicenseToken token, SimpleKeyPair keyPair) async {
    final payload = utf8.encode(jsonEncode(token.toJson()));
    final signature = await _ed25519.sign(payload, keyPair: keyPair);
    return '${_encode(payload)}.${_encode(signature.bytes)}';
  }

  Future<LicenseToken> verify(String encoded, SimplePublicKey publicKey) async {
    final parts = encoded.split('.');
    if (parts.length != 2) {
      throw const FormatException('Malformed license token.');
    }

    final payloadBytes = _decode(parts[0]);
    final signatureBytes = _decode(parts[1]);
    final signature = Signature(signatureBytes, publicKey: publicKey);
    final valid = await _ed25519.verify(payloadBytes, signature: signature);
    if (!valid) {
      throw const FormatException('Invalid license token signature.');
    }

    final decoded = jsonDecode(utf8.decode(payloadBytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid license token payload.');
    }
    return LicenseToken.fromJson(decoded);
  }

  static String _encode(List<int> bytes) =>
      base64UrlEncode(bytes).replaceAll('=', '');

  static List<int> _decode(String value) {
    final padded = value.padRight((value.length + 3) & ~3, '=');
    return base64Url.decode(padded);
  }
}
