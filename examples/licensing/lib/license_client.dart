import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dart_sdk_protector/licensing.dart';
import 'package:http/http.dart' as http;

import 'license_token.dart';

abstract interface class LicenseCache {
  String? read();
  void write(String token);
  void clear();
}

class MemoryLicenseCache implements LicenseCache {
  String? _value;

  @override
  String? read() => _value;

  @override
  void write(String token) => _value = token;

  @override
  void clear() => _value = null;
}

class FileLicenseCache implements LicenseCache {
  final File file;

  FileLicenseCache(this.file);

  @override
  String? read() {
    if (!file.existsSync()) return null;
    try {
      return file.readAsStringSync();
    } catch (_) {
      return null;
    }
  }

  @override
  void write(String token) {
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(token);
  }

  @override
  void clear() {
    if (file.existsSync()) {
      file.deleteSync();
    }
  }
}

class ExampleLicenseGate implements LicenseGate {
  final Uri baseUrl;
  final SimplePublicKey publicKey;
  final String appId;
  final String deviceId;
  final LicenseCache cache;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final DateTime Function() _now;
  final Duration requestTimeout;

  final LicenseTokenCodec _codec = LicenseTokenCodec();
  LicenseToken? _token;
  LicenseStatus _status = const LicenseStatus(
    state: LicenseState.uninitialized,
  );

  ExampleLicenseGate({
    required this.baseUrl,
    required String publicKeyBase64,
    required this.appId,
    required this.deviceId,
    required this.cache,
    http.Client? httpClient,
    DateTime Function()? now,
    this.requestTimeout = const Duration(seconds: 10),
  }) : publicKey = SimplePublicKey(
         _decodeKey(publicKeyBase64),
         type: KeyPairType.ed25519,
       ),
       _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _now = now ?? (() => DateTime.now().toUtc());

  @override
  Future<LicenseStatus> initialize({
    required String licenseKey,
    Map<String, String> metadata = const {},
  }) async {
    try {
      final response = await _post('/v1/licenses/activate', {
        'license_key': licenseKey,
        'app_id': appId,
        'device_id': deviceId,
        'metadata': metadata,
      });
      return await _applyResponse(response);
    } on LicenseException {
      rethrow;
    } catch (_) {
      final cached = await _loadCached();
      if (cached != null) {
        _token = cached;
        return _evaluate(cached, offline: true);
      }
      throw const LicenseValidationException(
        'License activation failed and no cached entitlement is available.',
      );
    }
  }

  @override
  Future<LicenseStatus> status() async {
    final token = _token;
    if (token == null) return _status;
    return _evaluate(token, offline: true);
  }

  @override
  Future<LicenseEntitlement?> entitlement(String feature) async {
    final token = _token;
    if (token == null) return null;

    final status = _evaluate(token, offline: true);
    if (!status.isUsable) return null;
    if (!token.entitlements.contains(feature) &&
        !token.entitlements.contains('*')) {
      return null;
    }

    return LicenseEntitlement(
      feature: feature,
      expiresAt: token.expiresAt,
      metadata: {'license_id': token.licenseId},
    );
  }

  @override
  Future<bool> isEntitled(String feature) async {
    return await entitlement(feature) != null;
  }

  @override
  Future<LicenseStatus> refresh() async {
    final token = _token;
    if (token == null) {
      throw const LicenseValidationException(
        'License gate has not been initialized.',
      );
    }

    try {
      final response = await _post('/v1/licenses/validate', {
        'token': await _encodeToken(token),
        'device_id': deviceId,
      });
      return await _applyResponse(response);
    } on LicenseException {
      rethrow;
    } catch (_) {
      return _evaluate(token, offline: true);
    }
  }

  @override
  Future<void> dispose() async {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, Object?> body,
  ) async {
    final response = await _httpClient
        .post(
          baseUrl.resolve(path),
          headers: const {'content-type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(requestTimeout);

    if (response.statusCode != 200) {
      throw LicenseValidationException(
        'License server returned ${response.statusCode}: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const LicenseValidationException(
        'License server returned an invalid response.',
      );
    }
    return decoded;
  }

  Future<LicenseStatus> _applyResponse(Map<String, dynamic> response) async {
    final encoded = response['token']?.toString();
    if (encoded == null) {
      throw const LicenseValidationException(
        'License server response did not include a token.',
      );
    }

    final token = await _codec.verify(encoded, publicKey);
    _token = token;
    cache.write(encoded);
    return _evaluate(token, offline: false);
  }

  Future<LicenseToken?> _loadCached() async {
    final encoded = cache.read();
    if (encoded == null) return null;
    try {
      return await _codec.verify(encoded, publicKey);
    } catch (_) {
      cache.clear();
      return null;
    }
  }

  LicenseStatus _evaluate(LicenseToken token, {required bool offline}) {
    final now = _now();
    final LicenseState state;
    String? message;

    if (token.revoked) {
      state = LicenseState.revoked;
      message = token.message ?? 'License has been revoked.';
    } else if (!now.isAfter(token.expiresAt)) {
      state = LicenseState.active;
    } else if (now.isBefore(token.graceEndsAt)) {
      state = LicenseState.offlineGrace;
      message = 'License expired; using offline grace period.';
    } else {
      state = LicenseState.expired;
      message = 'License has expired.';
    }

    _status = LicenseStatus(
      state: state,
      licenseId: token.licenseId,
      expiresAt: token.expiresAt,
      checkedAt: now,
      message: message,
    );
    return _status;
  }

  Future<String> _encodeToken(LicenseToken token) async {
    final cached = cache.read();
    if (cached != null) return cached;
    throw const LicenseValidationException(
      'No signed license token is available.',
    );
  }

  static List<int> _decodeKey(String value) {
    final trimmed = value.trim();
    try {
      return base64Decode(trimmed);
    } on FormatException {
      final hex = trimmed.replaceAll(RegExp(r'\s+'), '');
      if (hex.length.isEven && RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
        return [
          for (var i = 0; i < hex.length; i += 2)
            int.parse(hex.substring(i, i + 2), radix: 16),
        ];
      }
      throw const FormatException('Invalid Ed25519 public key encoding.');
    }
  }
}
