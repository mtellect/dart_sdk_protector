import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Configuration parsed from `protector.yaml`.
class ProtectorConfig {
  final String name;
  final String entrypoint;
  final String output;
  final ApiConfig api;
  final ProtectionConfig protection;
  final CompatibilityConfig compatibility;
  final DistributionConfig distribution;
  final LicensingConfig licensing;
  final SigningConfig signing;

  ProtectorConfig({
    required this.name,
    required this.entrypoint,
    required this.output,
    required this.api,
    required this.protection,
    required this.compatibility,
    required this.distribution,
    required this.licensing,
    required this.signing,
  });

  /// Loads and validates configuration from the specified YAML file path or project directory.
  factory ProtectorConfig.fromFile(File file) {
    if (!file.existsSync()) {
      throw FormatException('Configuration file not found: ${file.path}');
    }

    final content = file.readAsStringSync();
    return ProtectorConfig.fromYamlString(content, configDir: file.parent.path);
  }

  factory ProtectorConfig.fromYamlString(
    String yamlString, {
    String? configDir,
  }) {
    final doc = loadYaml(yamlString);
    if (doc is! YamlMap) {
      throw const FormatException(
        'Expected protector.yaml to be a YAML mapping.',
      );
    }

    final name = doc['name'] as String?;
    if (name == null || name.trim().isEmpty) {
      throw const FormatException(
        "Missing required configuration field: 'name'",
      );
    }

    final entrypoint = doc['entrypoint'] as String? ?? 'lib/$name.dart';
    final output = doc['output'] as String? ?? 'dist';

    final apiMap = doc['api'] as YamlMap? ?? YamlMap();
    final api = ApiConfig.fromYaml(apiMap);

    final protectionMap = doc['protection'] as YamlMap? ?? YamlMap();
    final protection = ProtectionConfig.fromYaml(protectionMap);

    final compatibilityMap = doc['compatibility'] as YamlMap? ?? YamlMap();
    final compatibility = CompatibilityConfig.fromYaml(compatibilityMap);

    final distributionMap = doc['distribution'] as YamlMap? ?? YamlMap();
    final distribution = DistributionConfig.fromYaml(distributionMap);

    final licensingMap = doc['licensing'] as YamlMap? ?? YamlMap();
    final licensing = LicensingConfig.fromYaml(licensingMap);

    final signingMap = doc['signing'] as YamlMap? ?? YamlMap();
    final signing = SigningConfig.fromYaml(signingMap);

    return ProtectorConfig(
      name: name.trim(),
      entrypoint: entrypoint.trim(),
      output: output.trim(),
      api: api,
      protection: protection,
      compatibility: compatibility,
      distribution: distribution,
      licensing: licensing,
      signing: signing,
    );
  }

  /// Generates default `protector.yaml` contents for a project with the given name.
  static String generateDefaultYaml({required String projectName}) {
    return '''name: $projectName
entrypoint: lib/$projectName.dart
output: dist

api:
  include:
    - "lib/$projectName.dart"
  exclude:
    - "lib/src/internal/**"
  treat_underscore_as_private: true

protection:
  strategy: kernel
  embed_source_text: false
  strip_debug_metadata: true
  rename_internal_symbols: false

compatibility:
  dart_sdk: ">=3.14.0 <4.0.0"
  flutter_sdk: ">=3.50.0"

distribution:
  format: protected

signing:
  enabled: false
  key_id: vendor-key-1
  private_key: ""
  public_key: ""

licensing:
  mode: none
  validation: none
''';
  }

  ProtectorConfig copyWith({
    String? name,
    String? entrypoint,
    String? output,
    ApiConfig? api,
    ProtectionConfig? protection,
    CompatibilityConfig? compatibility,
    DistributionConfig? distribution,
    LicensingConfig? licensing,
    SigningConfig? signing,
  }) {
    return ProtectorConfig(
      name: name ?? this.name,
      entrypoint: entrypoint ?? this.entrypoint,
      output: output ?? this.output,
      api: api ?? this.api,
      protection: protection ?? this.protection,
      compatibility: compatibility ?? this.compatibility,
      distribution: distribution ?? this.distribution,
      licensing: licensing ?? this.licensing,
      signing: signing ?? this.signing,
    );
  }

  /// Resolves absolute path to entrypoint relative to project root.
  String resolveEntrypointPath(String projectRoot) {
    return p.isAbsolute(entrypoint)
        ? entrypoint
        : p.normalize(p.join(projectRoot, entrypoint));
  }

  /// Resolves absolute path to output directory relative to project root.
  String resolveOutputPath(String projectRoot) {
    return p.isAbsolute(output)
        ? output
        : p.normalize(p.join(projectRoot, output));
  }
}

class ApiConfig {
  final List<String> include;
  final List<String> exclude;
  final String? annotation;
  final bool treatUnderscoreAsPrivate;

  ApiConfig({
    required this.include,
    required this.exclude,
    this.annotation,
    required this.treatUnderscoreAsPrivate,
  });

  factory ApiConfig.fromYaml(YamlMap yaml) {
    final includeList =
        (yaml['include'] as YamlList?)?.map((e) => e.toString()).toList() ??
        <String>[];
    final excludeList =
        (yaml['exclude'] as YamlList?)?.map((e) => e.toString()).toList() ??
        <String>[];
    final annotation = yaml['annotation'] as String?;
    final treatUnderscore =
        yaml['treat_underscore_as_private'] as bool? ?? true;

    return ApiConfig(
      include: includeList,
      exclude: excludeList,
      annotation: annotation,
      treatUnderscoreAsPrivate: treatUnderscore,
    );
  }
}

class ProtectionConfig {
  final String strategy;
  final bool embedSourceText;
  final bool stripDebugMetadata;
  final bool splitByTarget;
  final bool renameInternalSymbols;

  ProtectionConfig({
    required this.strategy,
    required this.embedSourceText,
    required this.stripDebugMetadata,
    required this.splitByTarget,
    this.renameInternalSymbols = false,
  });

  factory ProtectionConfig.fromYaml(YamlMap yaml) {
    return ProtectionConfig(
      strategy: yaml['strategy'] as String? ?? 'kernel',
      embedSourceText: yaml['embed_source_text'] as bool? ?? false,
      stripDebugMetadata: yaml['strip_debug_metadata'] as bool? ?? true,
      splitByTarget: yaml['split_by_target'] as bool? ?? true,
      renameInternalSymbols: yaml['rename_internal_symbols'] as bool? ?? false,
    );
  }

  ProtectionConfig copyWith({
    String? strategy,
    bool? embedSourceText,
    bool? stripDebugMetadata,
    bool? splitByTarget,
    bool? renameInternalSymbols,
  }) {
    return ProtectionConfig(
      strategy: strategy ?? this.strategy,
      embedSourceText: embedSourceText ?? this.embedSourceText,
      stripDebugMetadata: stripDebugMetadata ?? this.stripDebugMetadata,
      splitByTarget: splitByTarget ?? this.splitByTarget,
      renameInternalSymbols:
          renameInternalSymbols ?? this.renameInternalSymbols,
    );
  }
}

class CompatibilityConfig {
  final String dartSdk;
  final String? flutterSdk;

  CompatibilityConfig({required this.dartSdk, this.flutterSdk});

  factory CompatibilityConfig.fromYaml(YamlMap yaml) {
    return CompatibilityConfig(
      dartSdk: yaml['dart_sdk'] as String? ?? '>=3.14.0 <4.0.0',
      flutterSdk: yaml['flutter_sdk'] as String?,
    );
  }
}

class DistributionConfig {
  final String format;
  final String? publishServer;
  final String? registryType; // pub or private
  final String? registryUrl;
  final String? packageName;

DistributionConfig({
    required this.format, this.publishServer, this.registryType, this.registryUrl, this.packageName});

  factory DistributionConfig.fromYaml(YamlMap yaml) {
    return DistributionConfig(
      format: yaml['format'] as String? ?? 'protected',
      publishServer: yaml['publish_server'] as String?,
      registryType: yaml['registry']?['type'] as String?,
      registryUrl: yaml['registry']?['url'] as String?,
      packageName: yaml['package']?['name'] as String?,
    );
  }
}

class LicensingConfig {
  static const List<String> modes = ['none', 'vendor-defined', 'example'];
  static const List<String> validations = ['none', 'remote', 'offline'];

  final String mode;
  final String validation;
  final String? endpoint;
  final int? gracePeriodHours;
  final String? notes;

  LicensingConfig({
    required this.mode,
    required this.validation,
    this.endpoint,
    this.gracePeriodHours,
    this.notes,
  });

  factory LicensingConfig.fromYaml(YamlMap yaml) {
    final mode = (yaml['mode'] as String?)?.trim() ?? 'none';
    if (!modes.contains(mode)) {
      throw FormatException(
        'Unsupported licensing.mode "$mode". Allowed values: ${modes.join(', ')}.',
      );
    }

    final validation = (yaml['validation'] as String?)?.trim() ?? 'none';
    if (!validations.contains(validation)) {
      throw FormatException(
        'Unsupported licensing.validation "$validation". '
        'Allowed values: ${validations.join(', ')}.',
      );
    }

    final grace = yaml['grace_period_hours'];
    if (grace != null && grace is! int) {
      throw const FormatException(
        'licensing.grace_period_hours must be an integer.',
      );
    }

    return LicensingConfig(
      mode: mode,
      validation: validation,
      endpoint: yaml['endpoint'] as String?,
      gracePeriodHours: grace as int?,
      notes: yaml['notes'] as String?,
    );
  }
}

class SigningConfig {
  final bool enabled;
  final String? privateKey;
  final String? publicKey;
  final String keyId;

  SigningConfig({
    this.enabled = false,
    this.privateKey,
    this.publicKey,
    this.keyId = 'vendor-key-1',
  });

  factory SigningConfig.fromYaml(YamlMap yaml) {
    final privateKey = (yaml['private_key'] as String?)?.trim();
    final publicKey = (yaml['public_key'] as String?)?.trim();

    return SigningConfig(
      enabled: yaml['enabled'] as bool? ?? false,
      privateKey: privateKey == null || privateKey.isEmpty ? null : privateKey,
      publicKey: publicKey == null || publicKey.isEmpty ? null : publicKey,
      keyId: (yaml['key_id'] as String?)?.trim().isNotEmpty == true
          ? (yaml['key_id'] as String).trim()
          : 'vendor-key-1',
    );
  }
}
