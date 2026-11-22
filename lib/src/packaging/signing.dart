import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:path/path.dart' as p;

import '../config/protector_config.dart';

class SigningException implements Exception {
  final String message;

  const SigningException(this.message);

  @override
  String toString() => message;
}

class GeneratedSigningKey {
  final String privateKeyBase64;
  final String publicKeyBase64;

  const GeneratedSigningKey({
    required this.privateKeyBase64,
    required this.publicKeyBase64,
  });
}

class ManifestSigner {
  static const String algorithmName = 'ed25519';
  static const String privateKeyEnvironmentVariable =
      'DART_SDK_PROTECTOR_SIGNING_KEY';

  final Ed25519 _ed25519 = Ed25519();

  /// Produces a deterministic JSON representation of a manifest, excluding the
  /// signature object itself. Map keys are sorted recursively so signatures
  /// survive JSON formatters that reorder keys.
  static String canonicalPayload(Map<String, dynamic> manifest) {
    final copy = Map<String, dynamic>.from(manifest)..remove('signature');
    return jsonEncode(_sortJson(copy));
  }

  static Object? _sortJson(Object? value) {
    if (value is Map) {
      final keys = value.keys.map((e) => e.toString()).toList()..sort();
      return <String, dynamic>{
        for (final key in keys) key: _sortJson(value[key]),
      };
    }
    if (value is List) {
      return value.map(_sortJson).toList();
    }
    return value;
  }

  Future<GeneratedSigningKey> generateKeyPair() async {
    final keyPair = await _ed25519.newKeyPair();
    final privateKeyBytes = await keyPair.extractPrivateKeyBytes();
    final publicKey = await keyPair.extractPublicKey();

    return GeneratedSigningKey(
      privateKeyBase64: base64Encode(privateKeyBytes),
      publicKeyBase64: base64Encode(publicKey.bytes),
    );
  }

  Future<Map<String, dynamic>> signManifest({
    required Map<String, dynamic> manifest,
    required SigningConfig config,
    required String projectRoot,
  }) async {
    final seed = _loadPrivateKey(config: config, projectRoot: projectRoot);
    final keyPair = await _ed25519.newKeyPairFromSeed(seed);
    final publicKey = await keyPair.extractPublicKey();
    final payload = utf8.encode(canonicalPayload(manifest));
    final signature = await _ed25519.sign(payload, keyPair: keyPair);

    final signed = Map<String, dynamic>.from(manifest);
    signed['signature'] = {
      'algorithm': algorithmName,
      'key_id': config.keyId,
      'public_key': base64Encode(publicKey.bytes),
      'value': base64Encode(signature.bytes),
    };
    return signed;
  }

  Future<bool> verifyManifest({
    required Map<String, dynamic> manifest,
    String? publicKey,
  }) async {
    final rawSignature = manifest['signature'];
    if (rawSignature is! Map) {
      throw const SigningException('Manifest does not contain a signature.');
    }

    final algorithm = rawSignature['algorithm']?.toString() ?? '';
    if (algorithm != algorithmName) {
      throw SigningException('Unsupported signature algorithm: $algorithm');
    }

    final signatureValue = rawSignature['value']?.toString();
    if (signatureValue == null || signatureValue.isEmpty) {
      throw const SigningException('Manifest signature value is missing.');
    }

    final publicKeyText = publicKey ?? rawSignature['public_key']?.toString();
    if (publicKeyText == null || publicKeyText.isEmpty) {
      throw const SigningException('Manifest public key is missing.');
    }

    final publicKeyBytes = _decodeKey(publicKeyText, label: 'public key');
    final signatureBytes = _decodeBytes(signatureValue, label: 'signature');
    final simplePublicKey = SimplePublicKey(
      publicKeyBytes,
      type: KeyPairType.ed25519,
    );
    final signature = Signature(signatureBytes, publicKey: simplePublicKey);

    try {
      return await _ed25519.verify(
        utf8.encode(canonicalPayload(manifest)),
        signature: signature,
      );
    } on SecretBoxAuthenticationError {
      return false;
    } catch (_) {
      return false;
    }
  }

  String? loadPinnedPublicKey({
    required SigningConfig config,
    required String projectRoot,
  }) {
    if (config.publicKey == null || config.publicKey!.isEmpty) {
      return null;
    }
    final file = _resolveFile(config.publicKey!, projectRoot);
    if (!file.existsSync()) {
      throw SigningException('Signing public key not found: ${file.path}');
    }
    final value = file.readAsStringSync();
    _decodeKey(value, label: 'public key');
    return value.trim();
  }

  List<int> _loadPrivateKey({
    required SigningConfig config,
    required String projectRoot,
  }) {
    final envValue = Platform.environment[privateKeyEnvironmentVariable];
    final rawValue = (envValue != null && envValue.trim().isNotEmpty)
        ? envValue
        : _readRequiredFile(config.privateKey, projectRoot, 'private key');

    final bytes = _decodeKey(rawValue, label: 'private key');
    if (bytes.length == 32) return bytes;
    if (bytes.length == 64) return bytes.sublist(0, 32);

    throw SigningException(
      'Ed25519 private key must be 32 bytes (seed) or 64 bytes, got ${bytes.length}.',
    );
  }

  String _readRequiredFile(String? path, String projectRoot, String label) {
    if (path == null || path.isEmpty) {
      throw SigningException(
        'Signing is enabled but no $label was configured. '
        'Set signing.$label or $privateKeyEnvironmentVariable.',
      );
    }

    final file = _resolveFile(path, projectRoot);
    if (!file.existsSync()) {
      throw SigningException('Signing $label not found: ${file.path}');
    }
    return file.readAsStringSync();
  }

  File _resolveFile(String path, String projectRoot) {
    return File(p.isAbsolute(path) ? path : p.join(projectRoot, path));
  }

  List<int> _decodeKey(String value, {required String label}) {
    final trimmed = value.trim();
    final hex = trimmed.replaceAll(RegExp(r'\s+'), '');
    final isHex = hex.length.isEven && RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex);

    // Prefer an unambiguous hex key. A hex string can also be valid base64,
    // so validate the decoded length before falling back to base64.
    if (isHex) {
      final hexBytes = [
        for (var i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];
      if (hexBytes.length == 32 || hexBytes.length == 64) {
        return hexBytes;
      }
    }

    final bytes = _decodeBytes(trimmed, label: label);
    if (bytes.length == 32 || bytes.length == 64) {
      return bytes;
    }

    if (isHex) {
      final hexBytes = [
        for (var i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];
      throw SigningException(
        'Invalid $label: expected 32 or 64 bytes, got ${hexBytes.length}.',
      );
    }

    throw SigningException(
      'Invalid $label: expected 32 or 64 bytes, got ${bytes.length}.',
    );
  }

  List<int> _decodeBytes(String value, {required String label}) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw SigningException('Empty $label.');
    }

    // Prefer base64. Fall back to hex for keys generated by older tooling.
    try {
      final decoded = base64Decode(trimmed);
      if (decoded.isNotEmpty) return decoded;
    } on FormatException {
      // Try hex next.
    }

    final hex = trimmed.replaceAll(RegExp(r'\s+'), '');
    if (hex.length.isEven && RegExp(r'^[0-9a-fA-F]+$').hasMatch(hex)) {
      return [
        for (var i = 0; i < hex.length; i += 2)
          int.parse(hex.substring(i, i + 2), radix: 16),
      ];
    }

    throw SigningException('Invalid $label encoding. Use base64 or hex.');
  }
}
