import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../api/api_metadata.dart';
import 'checksums.dart';
import 'manifest.dart';
import 'signing.dart';

enum VerificationSeverity { warning, error }

class VerificationIssue {
  final VerificationSeverity severity;
  final String message;

  const VerificationIssue(this.severity, this.message);

  @override
  String toString() => '${severity.name.toUpperCase()}: $message';
}

class VerificationResult {
  final Directory packageDirectory;
  final SdkManifest? manifest;
  final List<VerificationIssue> issues;

  VerificationResult({
    required this.packageDirectory,
    required this.manifest,
    required this.issues,
  });

  bool get hasErrors =>
      issues.any((issue) => issue.severity == VerificationSeverity.error);

  List<VerificationIssue> get errors => issues
      .where((issue) => issue.severity == VerificationSeverity.error)
      .toList();

  List<VerificationIssue> get warnings => issues
      .where((issue) => issue.severity == VerificationSeverity.warning)
      .toList();
}

class PackageVerifier {
  final ManifestSigner _signer = ManifestSigner();

  Future<VerificationResult> verify({
    required Directory packageDirectory,
    String? pinnedPublicKey,
    bool strict = false,
    bool requireSignature = false,
    String? expectedTarget,
  }) async {
    final issues = <VerificationIssue>[];
    SdkManifest? manifest;

    void error(String message) {
      issues.add(VerificationIssue(VerificationSeverity.error, message));
    }

    void warning(String message) {
      issues.add(VerificationIssue(VerificationSeverity.warning, message));
    }

    if (!packageDirectory.existsSync()) {
      error('Package directory does not exist: ${packageDirectory.path}');
      return VerificationResult(
        packageDirectory: packageDirectory,
        manifest: null,
        issues: issues,
      );
    }

    final manifestFile = File(
      p.join(packageDirectory.path, 'metadata', 'sdk_manifest.json'),
    );
    if (!manifestFile.existsSync()) {
      error('Missing manifest: ${manifestFile.path}');
      return VerificationResult(
        packageDirectory: packageDirectory,
        manifest: null,
        issues: issues,
      );
    }

    Map<String, dynamic> manifestJson;
    try {
      final decoded = jsonDecode(manifestFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        error('Manifest must be a JSON object.');
        return VerificationResult(
          packageDirectory: packageDirectory,
          manifest: null,
          issues: issues,
        );
      }
      manifestJson = decoded;
    } catch (e) {
      error('Unable to parse manifest: $e');
      return VerificationResult(
        packageDirectory: packageDirectory,
        manifest: null,
        issues: issues,
      );
    }

    try {
      manifest = SdkManifest.fromJson(manifestJson);
    } catch (e) {
      error('Invalid manifest structure: $e');
      return VerificationResult(
        packageDirectory: packageDirectory,
        manifest: null,
        issues: issues,
      );
    }

    if (manifest.schemaVersion != 1) {
      error('Unsupported manifest schema version: ${manifest.schemaVersion}');
    }
    if (manifest.format != 'dart-kernel-module') {
      error('Unsupported package format: ${manifest.format}');
    }
    if (manifest.targets.isEmpty) {
      error('Manifest does not declare any targets.');
    }
    if (expectedTarget != null && !manifest.targets.contains(expectedTarget)) {
      error(
        'Package does not support target "$expectedTarget" (targets: ${manifest.targets.join(', ')}).',
      );
    }

    _verifyChecksums(packageDirectory, strict, manifest.generatedPaths, error);
    _verifyPubspec(packageDirectory, manifest, error);
    _verifyPluginLayout(packageDirectory, error, warning);
    _verifyArtifacts(packageDirectory, manifest, error, warning);
    _verifyApiMetadata(packageDirectory, manifest, error, warning);
    _verifySourceLeaks(packageDirectory, manifest, error);

    await _verifySignature(
      manifestJson,
      pinnedPublicKey,
      requireSignature,
      error,
      warning,
    );

    if (manifest.createdAt.isEmpty) {
      warning('Manifest does not include a creation timestamp.');
    }

    return VerificationResult(
      packageDirectory: packageDirectory,
      manifest: manifest,
      issues: issues,
    );
  }

  void _verifyChecksums(
    Directory packageDirectory,
    bool strict,
    List<String> manifestGeneratedPaths,
    void Function(String) error,
  ) {
    final checksumsFile = File(
      p.join(packageDirectory.path, 'metadata', 'checksums.json'),
    );
    if (!checksumsFile.existsSync()) {
      error('Missing checksums file: ${checksumsFile.path}');
      return;
    }

    try {
      final decoded = jsonDecode(checksumsFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        error('Checksum file must be a JSON object.');
        return;
      }
      final record = ChecksumRecord.fromJson(decoded);

      final declared = manifestGeneratedPaths.toSet();
      final recorded = record.generatedPaths.toSet();
      final recordedOnly = recorded.difference(declared);
      final declaredOnly = declared.difference(recorded);
      if (recordedOnly.isNotEmpty) {
        error(
          'Checksum metadata declares generated paths missing from the '
          'manifest: ${recordedOnly.join(', ')}',
        );
      }
      if (declaredOnly.isNotEmpty) {
        error(
          'Manifest declares generated paths missing from checksum metadata: '
          '${declaredOnly.join(', ')}',
        );
      }
      for (final generatedPath in record.generatedPaths) {
        final overlapping = record.files.keys.where(
          (file) => file == generatedPath || file.startsWith('$generatedPath/'),
        );
        if (overlapping.isNotEmpty) {
          error(
            'Generated path "$generatedPath" is also checksummed: '
            '${overlapping.join(', ')}',
          );
        }
      }

      final mismatches = strict
          ? record.verifyStrict(packageDirectory)
          : record.verify(packageDirectory);

      for (final mismatch in mismatches) {
        error(mismatch);
      }
    } catch (e) {
      error('Unable to verify checksums: $e');
    }
  }

  void _verifyPubspec(
    Directory packageDirectory,
    SdkManifest manifest,
    void Function(String) error,
  ) {
    final pubspecFile = File(p.join(packageDirectory.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      error('Missing pubspec.yaml.');
      return;
    }

    try {
      final doc = loadYaml(pubspecFile.readAsStringSync());
      if (doc is! Map) {
        error('pubspec.yaml must be a YAML mapping.');
        return;
      }
      if (doc['name']?.toString() != manifest.name) {
        error('pubspec.yaml name does not match the manifest name.');
      }
      final pubspecVersion = doc['version']?.toString();
      if (pubspecVersion != null && pubspecVersion != manifest.version) {
        error('pubspec.yaml version does not match the manifest version.');
      }
    } catch (e) {
      error('Unable to parse pubspec.yaml: $e');
    }
  }

  void _verifyPluginLayout(
    Directory packageDirectory,
    void Function(String) error,
    void Function(String) warning,
  ) {
    final pubspecFile = File(p.join(packageDirectory.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) return;

    try {
      final doc = loadYaml(pubspecFile.readAsStringSync());
      if (doc is! Map) return;
      final flutter = doc['flutter'];
      if (flutter is! Map) return;
      final plugin = flutter['plugin'];
      if (plugin is! Map) return;
      final platforms = plugin['platforms'];
      if (platforms is! Map) {
        warning('flutter.plugin.platforms is missing or invalid.');
        return;
      }

      for (final platform in platforms.keys) {
        final directory = Directory(
          p.join(packageDirectory.path, platform.toString()),
        );
        if (!directory.existsSync()) {
          error(
            'Plugin declares platform "$platform" but its directory is missing.',
          );
        }
      }
    } catch (e) {
      error('Unable to verify plugin layout: $e');
    }
  }

  void _verifyArtifacts(
    Directory packageDirectory,
    SdkManifest manifest,
    void Function(String) error,
    void Function(String) warning,
  ) {
    if (manifest.artifacts.isEmpty) {
      error('Manifest does not declare any artifacts.');
      return;
    }

    for (final artifact in manifest.artifacts) {
      final safePath = ChecksumRecord.safeJoin(
        packageDirectory.path,
        artifact.path,
      );
      if (safePath == null) {
        error('Invalid artifact path: ${artifact.path}');
        continue;
      }
      final file = File(safePath);
      if (!file.existsSync()) {
        error('Missing artifact: ${artifact.path}');
        continue;
      }

      final bytes = file.readAsBytesSync();
      if (artifact.byteSize > 0 && bytes.length != artifact.byteSize) {
        error(
          'Artifact size mismatch for ${artifact.path} '
          '(expected ${artifact.byteSize}, got ${bytes.length}).',
        );
      }

      final hash = ChecksumRecord.sha256OfFile(file);
      if (hash != artifact.sha256) {
        error('Artifact checksum mismatch for ${artifact.path}.');
      }

      if (artifact.sourceEmbedded) {
        warning('Artifact ${artifact.path} reports embedded source text.');
      }
    }
  }

  void _verifyApiMetadata(
    Directory packageDirectory,
    SdkManifest manifest,
    void Function(String) error,
    void Function(String) warning,
  ) {
    final safePath = ChecksumRecord.safeJoin(
      packageDirectory.path,
      manifest.publicApiPath,
    );
    if (safePath == null) {
      error('Invalid public API metadata path: ${manifest.publicApiPath}');
      return;
    }
    final apiFile = File(safePath);
    if (!apiFile.existsSync()) {
      error('Missing public API metadata: ${manifest.publicApiPath}');
      return;
    }

    try {
      final decoded = jsonDecode(apiFile.readAsStringSync());
      if (decoded is! Map<String, dynamic>) {
        error('Public API metadata must be a JSON object.');
        return;
      }

      final metadata = ApiMetadata.fromJson(decoded);
      if (!metadata.verifyDeclarationsHash()) {
        error('Public API metadata hash does not match its declarations.');
      }
      if (metadata.apiHash != manifest.publicApiHash) {
        error('Manifest public API hash does not match metadata/api.json.');
      }
      if (metadata.publicImportAllowlist.isEmpty) {
        warning('Public API metadata has an empty import allowlist.');
      }
    } catch (e) {
      error('Unable to verify public API metadata: $e');
    }
  }

  void _verifySourceLeaks(
    Directory packageDirectory,
    SdkManifest manifest,
    void Function(String) error,
  ) {
    final srcDir = Directory(p.join(packageDirectory.path, 'lib', 'src'));
    if (srcDir.existsSync()) {
      error('Private source directory is present: ${srcDir.path}');
    }

    final libDir = Directory(p.join(packageDirectory.path, 'lib'));
    if (!libDir.existsSync()) {
      error('Package is missing lib/ directory.');
      return;
    }

    // Build the set of stub paths allowed by the public import allowlist.
    try {
      final safePath = ChecksumRecord.safeJoin(
        packageDirectory.path,
        manifest.publicApiPath,
      );
      final apiFile = safePath == null ? null : File(safePath);
      if (apiFile != null && apiFile.existsSync()) {
        final decoded =
            jsonDecode(apiFile.readAsStringSync()) as Map<String, dynamic>;
        final metadata = ApiMetadata.fromJson(decoded);
        final allowed = <String>{};
        for (final uri in metadata.publicImportAllowlist) {
          final prefix = 'package:${manifest.name}/';
          if (!uri.startsWith(prefix)) {
            error(
              'Public import URI does not belong to ${manifest.name}: $uri',
            );
            continue;
          }
          final relative = uri.substring(prefix.length);
          allowed.add(p.normalize(relative));
        }

        for (final entity in libDir.listSync(recursive: true)) {
          if (entity is! File) continue;
          final relative = p.normalize(
            p.relative(entity.path, from: libDir.path),
          );
          if (!allowed.contains(relative)) {
            error('Unexpected source file in lib/: $relative');
          }
        }
      }
    } catch (e) {
      error('Unable to verify lib/ contents: $e');
    }

    for (final entity in packageDirectory.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final relative = p.relative(entity.path, from: packageDirectory.path);
      if (_isIgnored(relative)) continue;
      if (relative.startsWith('hook${p.separator}')) {
        // Native-asset hooks execute in the consumer build and are expected
        // to ship with plugin packages.
        continue;
      }
      if (!relative.startsWith('lib${p.separator}')) {
        error('Dart source file outside lib/: $relative');
      }
    }
  }

  bool _isIgnored(String relativePath) {
    final normalized = p.normalize(relativePath);
    if (ChecksumRecord.ignoredFiles.contains(normalized)) return true;
    for (final directory in ChecksumRecord.ignoredDirectories) {
      if (normalized == directory ||
          normalized.startsWith('$directory${p.separator}')) {
        return true;
      }
    }
    return false;
  }

  Future<void> _verifySignature(
    Map<String, dynamic> manifestJson,
    String? pinnedPublicKey,
    bool requireSignature,
    void Function(String) error,
    void Function(String) warning,
  ) async {
    final hasSignature = manifestJson['signature'] is Map;
    if (!hasSignature) {
      if (requireSignature) {
        error('Manifest is not signed.');
      } else {
        warning('Manifest is not signed.');
      }
      return;
    }

    if (pinnedPublicKey == null) {
      warning(
        'No pinned public key supplied; using the public key embedded in the manifest. '
        'Pass --public-key for a meaningful integrity check.',
      );
    }

    try {
      final valid = await _signer.verifyManifest(
        manifest: manifestJson,
        publicKey: pinnedPublicKey,
      );
      if (!valid) {
        error('Manifest signature verification failed.');
      }
    } catch (e) {
      error('Unable to verify manifest signature: $e');
    }
  }
}
