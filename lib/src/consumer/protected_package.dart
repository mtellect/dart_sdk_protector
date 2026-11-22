import 'dart:io';

import '../packaging/manifest.dart';

class ProtectedKernel {
  final String target;
  final String path;
  final String sha256;

  const ProtectedKernel({
    required this.target,
    required this.path,
    required this.sha256,
  });
}

class ProtectedPackage {
  final String name;
  final Directory root;
  final SdkManifest manifest;
  final List<ProtectedKernel> kernels;
  final List<String> publicImportAllowlist;

  const ProtectedPackage({
    required this.name,
    required this.root,
    required this.manifest,
    required this.kernels,
    required this.publicImportAllowlist,
  });

  Map<String, dynamic> toStarterJson() {
    return {
      'name': name,
      'root': root.path,
      'kernels': [
        for (final kernel in kernels)
          {
            'target': kernel.target,
            'path': kernel.path,
            'sha256': kernel.sha256,
          },
      ],
      'public_import_allowlist': publicImportAllowlist,
    };
  }
}
