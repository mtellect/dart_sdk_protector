// ignore_for_file: prefer_initializing_formals
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import 'license_token.dart';

class LicenseRecord {
  final String licenseKey;
  final String licenseId;
  final List<String> entitlements;
  final DateTime expiresAt;
  final int gracePeriodHours;
  final int maxDevices;
  final Set<String> devices;
  bool revoked;

  LicenseRecord({
    required this.licenseKey,
    required this.licenseId,
    required this.entitlements,
    required this.expiresAt,
    this.gracePeriodHours = 24,
    this.maxDevices = 1,
    Set<String>? devices,
    this.revoked = false,
  }) : devices = devices ?? <String>{};
}

class LicenseServer {
  final String adminKey;
  final String keyId;
  final Map<String, LicenseRecord> _recordsByKey;
  final Map<String, LicenseRecord> _recordsById;
  final LicenseTokenCodec _codec = LicenseTokenCodec();
  final Ed25519 _ed25519 = Ed25519();

  SimpleKeyPair? _signingKey;
  SimplePublicKey? _publicKey;
  HttpServer? _server;

  LicenseServer({
    required List<LicenseRecord> records,
    this.adminKey = 'dev-admin-key',
    this.keyId = 'example-key',
    SimpleKeyPair? signingKey,
  }) : _signingKey = signingKey,
       _recordsByKey = {
         for (final record in records) record.licenseKey: record,
       },
       _recordsById = {for (final record in records) record.licenseId: record};

  Uri get baseUri {
    final server = _server;
    if (server == null) {
      throw StateError('License server has not been started.');
    }
    return Uri(scheme: 'http', host: server.address.address, port: server.port);
  }

  String get publicKeyBase64 {
    final key = _publicKey;
    if (key == null) {
      throw StateError('License server has not been started.');
    }
    return base64Encode(key.bytes);
  }

  Future<void> start({InternetAddress? address, int port = 8080}) async {
    _signingKey ??= await _ed25519.newKeyPair();
    _publicKey = await _signingKey!.extractPublicKey();
    _server = await HttpServer.bind(
      address ?? InternetAddress.loopbackIPv4,
      port,
    );
    _server!.listen(_handle, onError: (Object error) {});
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }

  bool revoke(String licenseKey) {
    final record = _recordsByKey[licenseKey];
    if (record == null) return false;
    record.revoked = true;
    return true;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      final path = request.uri.path;
      if (request.method == 'GET' && path == '/health') {
        return _json(request, 200, {'ok': true});
      }

      if (request.method != 'POST') {
        return _json(request, 405, {'error': 'method_not_allowed'});
      }

      final body = await _readJson(request);
      switch (path) {
        case '/v1/licenses/activate':
          return await _activate(request, body);
        case '/v1/licenses/validate':
        case '/v1/licenses/refresh':
          return await _validate(request, body);
        case '/v1/licenses/revoke':
          return _revoke(request, body);
        default:
          return _json(request, 404, {'error': 'not_found'});
      }
    } catch (error) {
      return _json(request, 500, {'error': error.toString()});
    }
  }

  Future<void> _activate(HttpRequest request, Map<String, dynamic> body) async {
    final licenseKey = body['license_key']?.toString();
    final deviceId = body['device_id']?.toString();
    if (licenseKey == null || deviceId == null) {
      return _json(request, 400, {
        'error': 'license_key and device_id required',
      });
    }

    final record = _recordsByKey[licenseKey];
    if (record == null) {
      return _json(request, 404, {'error': 'license_not_found'});
    }
    if (record.revoked) {
      return _json(request, 403, {'error': 'license_revoked'});
    }
    if (record.devices.length >= record.maxDevices &&
        !record.devices.contains(deviceId)) {
      return _json(request, 403, {'error': 'device_limit_reached'});
    }

    record.devices.add(deviceId);
    return _json(request, 200, {
      'token': await _issueToken(record, deviceId: deviceId),
    });
  }

  Future<void> _validate(HttpRequest request, Map<String, dynamic> body) async {
    final encoded = body['token']?.toString();
    final deviceId = body['device_id']?.toString();
    if (encoded == null || deviceId == null) {
      return _json(request, 400, {'error': 'token and device_id required'});
    }

    final token = await _codec.verify(encoded, _publicKey!);
    if (token.deviceId != deviceId) {
      return _json(request, 403, {'error': 'device_mismatch'});
    }

    final record = _recordsById[token.licenseId];
    if (record == null) {
      return _json(request, 404, {'error': 'license_not_found'});
    }

    return _json(request, 200, {
      'token': await _issueToken(
        record,
        deviceId: deviceId,
        revoked: record.revoked,
        message: record.revoked ? 'License has been revoked.' : null,
      ),
    });
  }

  void _revoke(HttpRequest request, Map<String, dynamic> body) {
    if (request.headers.value('x-admin-key') != adminKey) {
      return _json(request, 403, {'error': 'admin_key_required'});
    }
    final licenseKey = body['license_key']?.toString();
    if (licenseKey == null || !revoke(licenseKey)) {
      return _json(request, 404, {'error': 'license_not_found'});
    }
    return _json(request, 200, {'revoked': true});
  }

  Future<String> _issueToken(
    LicenseRecord record, {
    required String deviceId,
    bool revoked = false,
    String? message,
  }) {
    final now = DateTime.now().toUtc();
    return _codec.sign(
      LicenseToken(
        licenseId: record.licenseId,
        appId: 'example-app',
        deviceId: deviceId,
        entitlements: record.entitlements,
        issuedAt: now,
        expiresAt: record.expiresAt,
        gracePeriodHours: record.gracePeriodHours,
        revoked: revoked,
        keyId: keyId,
        message: message,
      ),
      _signingKey!,
    );
  }

  Future<Map<String, dynamic>> _readJson(HttpRequest request) async {
    final content = await utf8.decoder.bind(request).join();
    if (content.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(content);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Expected a JSON object.');
    }
    return decoded;
  }

  void _json(HttpRequest request, int status, Map<String, Object?> body) {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    request.response.close();
  }
}
