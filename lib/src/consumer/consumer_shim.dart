import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'frontend_server_starter_source.dart';
import 'protected_package.dart';

class ConsumerShim {
  static const String directoryName = '.dart_sdk_protector';
  static const String configFileName = 'consumer_config.json';
  static const String starterFileName = 'frontend_server_starter.dart';

  final Directory projectRoot;

  ConsumerShim(this.projectRoot);

  Directory get shimDirectory =>
      Directory(p.join(projectRoot.path, directoryName));

  File get configFile => File(p.join(shimDirectory.path, configFileName));

  File get starterFile => File(p.join(shimDirectory.path, starterFileName));

  void write(List<ProtectedPackage> packages) {
    shimDirectory.createSync(recursive: true);
    configFile.writeAsStringSync(_encodeConfig(packages));
    starterFile.writeAsStringSync(frontendServerStarterSource);
  }

  String _encodeConfig(List<ProtectedPackage> packages) {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'schema_version': 1,
      'generated_at': DateTime.now().toUtc().toIso8601String(),
      'protected_packages': [
        for (final package in packages) package.toStarterJson(),
      ],
    });
  }
}
