import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'api_model.dart';

class ApiMetadata {
  final int schemaVersion;
  final String name;
  final String apiHash;
  final List<String> publicImportAllowlist;
  final Map<String, dynamic> declarations;

  ApiMetadata({
    this.schemaVersion = 1,
    required this.name,
    required this.apiHash,
    required this.publicImportAllowlist,
    required this.declarations,
  });

  factory ApiMetadata.fromPackage(PublicApiPackage package) {
    final allowlist = package.publicImportUris.toList()..sort();
    final jsonDeclarations = package.toJson();
    final canonicalJson = const JsonEncoder.withIndent('  ')
        .convert(jsonDeclarations);
    final hash = sha256.convert(utf8.encode(canonicalJson)).toString();

    return ApiMetadata(
      name: package.name,
      apiHash: hash,
      publicImportAllowlist: allowlist,
      declarations: jsonDeclarations,
    );
  }

  factory ApiMetadata.fromJson(Map<String, dynamic> json) {
    return ApiMetadata(
      schemaVersion: json['schema_version'] as int? ?? 1,
      name: json['name'] as String,
      apiHash: json['api_hash'] as String,
      publicImportAllowlist: (json['public_import_allowlist'] as List<dynamic>)
          .map((e) => e.toString())
          .toList(),
      declarations: json['declarations'] as Map<String, dynamic>? ?? {},
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schema_version': schemaVersion,
      'name': name,
      'api_hash': apiHash,
      'public_import_allowlist': publicImportAllowlist,
      'declarations': declarations,
    };
  }

  void writeToFile(File file) {
    file.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    file.writeAsStringSync(encoder.convert(toJson()));
  }

  static String computeDeclarationsHash(Map<String, dynamic> declarations) {
    final canonicalJson = const JsonEncoder.withIndent('  ')
        .convert(declarations);
    return sha256.convert(utf8.encode(canonicalJson)).toString();
  }

  bool verifyDeclarationsHash() {
    return apiHash == computeDeclarationsHash(declarations);
  }
}
