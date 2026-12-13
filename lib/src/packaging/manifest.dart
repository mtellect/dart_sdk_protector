import 'dart:convert';
import 'dart:io';

class SdkArtifact {
  final String target;
  final String type;
  final String path;
  final String sha256;
  final int byteSize;
  final bool sourceEmbedded;

  SdkArtifact({
    required this.target,
    required this.type,
    required this.path,
    required this.sha256,
    required this.byteSize,
    required this.sourceEmbedded,
  });

  Map<String, dynamic> toJson() {
    return {
      'target': target,
      'type': type,
      'path': path,
      'sha256': sha256,
      'byte_size': byteSize,
      'source_embedded': sourceEmbedded,
    };
  }

  factory SdkArtifact.fromJson(Map<String, dynamic> json) {
    return SdkArtifact(
      target: json['target'] as String,
      type: json['type'] as String,
      path: json['path'] as String,
      sha256: json['sha256'] as String,
      byteSize: json['byte_size'] as int? ?? 0,
      sourceEmbedded: json['source_embedded'] as bool? ?? false,
    );
  }
}

class SdkManifest {
  final int schemaVersion;
  final String name;
  final String version;
  final String description;
  final String format;
  final int apiVersion;
  final List<String> targets;
  final String dartSdk;
  final String? flutterSdk;
  final List<SdkArtifact> artifacts;
  final String publicApiPath;
  final String publicApiHash;
  final Map<String, dynamic> dependencies;
  final Map<String, dynamic> licensing;

  /// Package-relative build-output roots that are excluded from checksums.
  final List<String> generatedPaths;
  final String createdAt;
  final Map<String, dynamic>? signature;

  SdkManifest({
    this.schemaVersion = 1,
    required this.name,
    required this.version,
    required this.description,
    this.format = 'dart-kernel-module',
    this.apiVersion = 1,
    required this.targets,
    required this.dartSdk,
    this.flutterSdk,
    required this.artifacts,
    required this.publicApiPath,
    required this.publicApiHash,
    required this.dependencies,
    required this.licensing,
    this.generatedPaths = const [],
    required this.createdAt,
    this.signature,
  });

  Map<String, dynamic> toJson() {
    return {
      'schema_version': schemaVersion,
      'name': name,
      'version': version,
      'description': description,
      'format': format,
      'api_version': apiVersion,
      'targets': targets,
      'dart_sdk': dartSdk,
      if (flutterSdk != null) 'flutter_sdk': flutterSdk,
      'artifacts': artifacts.map((a) => a.toJson()).toList(),
      'public_api': {'path': publicApiPath, 'hash': publicApiHash},
      'dependencies': dependencies,
      'licensing': licensing,
      if (generatedPaths.isNotEmpty) 'generated_paths': generatedPaths,
      'created_at': createdAt,
      if (signature != null) 'signature': signature,
    };
  }

  factory SdkManifest.fromJson(Map<String, dynamic> json) {
    final publicApiMap = json['public_api'] as Map<String, dynamic>? ?? {};
    final artifactsList = (json['artifacts'] as List<dynamic>? ?? [])
        .map((a) => SdkArtifact.fromJson(a as Map<String, dynamic>))
        .toList();

    return SdkManifest(
      schemaVersion: json['schema_version'] as int? ?? 1,
      name: json['name'] as String,
      version: json['version'] as String? ?? '1.0.0',
      description: json['description'] as String? ?? '',
      format: json['format'] as String? ?? 'dart-kernel-module',
      apiVersion: json['api_version'] as int? ?? 1,
      targets: (json['targets'] as List<dynamic>? ?? ['flutter'])
          .map((e) => e.toString())
          .toList(),
      dartSdk: json['dart_sdk'] as String? ?? '>=3.14.0 <4.0.0',
      flutterSdk: json['flutter_sdk'] as String?,
      artifacts: artifactsList,
      publicApiPath: publicApiMap['path'] as String? ?? 'metadata/api.json',
      publicApiHash: publicApiMap['hash'] as String? ?? '',
      dependencies: json['dependencies'] as Map<String, dynamic>? ?? {},
      licensing: json['licensing'] as Map<String, dynamic>? ?? {},
      generatedPaths: (json['generated_paths'] as List<dynamic>? ?? const [])
          .map((value) => value.toString())
          .toList(),
      createdAt:
          json['created_at'] as String? ??
          DateTime.now().toUtc().toIso8601String(),
      signature: json['signature'] is Map<String, dynamic>
          ? json['signature'] as Map<String, dynamic>
          : (json['signature'] is Map
                ? Map<String, dynamic>.from(json['signature'] as Map)
                : null),
    );
  }

  void writeToFile(File file) {
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(encoder.convert(toJson()));
  }
}
