import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../config/protector_config.dart';
import '../../packaging/package_verifier.dart';
import '../../packaging/signing.dart';
import '../logger.dart';

class VerifyCommand extends Command<int> {
  @override
  final String name = 'verify';

  @override
  final String description =
      'Verifies a protected package: manifest, checksums, API hash, signature, and source leakage.';

  final Logger logger;

  VerifyCommand({required this.logger}) {
    argParser.addOption(
      'package',
      abbr: 'p',
      help: 'Path to the protected package directory (defaults to current directory).',
    );
    argParser.addOption(
      'config',
      abbr: 'c',
      help:
          'Path to protector.yaml, used to locate a pinned signing public key.',
    );
    argParser.addOption(
      'public-key',
      help: 'Path to a pinned Ed25519 public key (base64 or hex).',
    );
    argParser.addOption(
      'target',
      help: 'Require the package to declare this target.',
    );
    argParser.addFlag(
      'strict',
      defaultsTo: false,
      help: 'Reject unrecorded files in the package.',
    );
    argParser.addFlag(
      'require-signature',
      defaultsTo: false,
      help: 'Fail if the manifest is not signed.',
    );
  }

  @override
  Future<int> run() async {
    final packageDir = _resolvePackageDirectory(
      argResults?['package'] as String? ?? Directory.current.path,
    );

    String? pinnedPublicKey;
    final publicKeyOption = argResults?['public-key'] as String?;
    final configOption = argResults?['config'] as String?;

    if (publicKeyOption != null && publicKeyOption.trim().isNotEmpty) {
      final file = File(publicKeyOption);
      if (!file.existsSync()) {
        logger.error('Public key file not found: ${file.path}');
        return 1;
      }
      pinnedPublicKey = file.readAsStringSync().trim();
    } else if (configOption != null && configOption.trim().isNotEmpty) {
      final configFile = File(configOption);
      if (!configFile.existsSync()) {
        logger.error('Configuration file not found: ${configFile.path}');
        return 1;
      }
      final config = ProtectorConfig.fromFile(configFile);
      try {
        pinnedPublicKey = ManifestSigner().loadPinnedPublicKey(
          config: config.signing,
          projectRoot: configFile.parent.path,
        );
      } on SigningException catch (e) {
        logger.error(e.message);
        return 1;
      }
    }

    logger.info('Verifying protected package: ${packageDir.path}');

    final verifier = PackageVerifier();
    final result = await verifier.verify(
      packageDirectory: packageDir,
      pinnedPublicKey: pinnedPublicKey,
      strict: argResults?['strict'] as bool? ?? false,
      requireSignature: argResults?['require-signature'] as bool? ?? false,
      expectedTarget: argResults?['target'] as String?,
    );

    for (final issue in result.issues) {
      if (issue.severity == VerificationSeverity.error) {
        logger.error(issue.message);
      } else {
        logger.warn(issue.message);
      }
    }

    if (result.manifest != null) {
      logger.info('');
      logger.info('  Name:       ${result.manifest!.name}');
      logger.info('  Version:    ${result.manifest!.version}');
      logger.info('  Targets:    ${result.manifest!.targets.join(', ')}');
      logger.info('  Artifacts:  ${result.manifest!.artifacts.length}');
      logger.info(
        '  Signature:  ${result.manifest!.signature != null ? 'present' : 'absent'}',
      );
    }

    if (result.hasErrors) {
      logger.error(
        'Verification failed: ${result.errors.length} error(s), '
        '${result.warnings.length} warning(s).',
      );
      logger.event('verify', {
        'success': false,
        'package': packageDir.path,
        'errors': result.errors.map((issue) => issue.message).toList(),
        'warnings': result.warnings.map((issue) => issue.message).toList(),
      });
      return 1;
    }

    logger.success(
      'Package verified successfully (${result.warnings.length} warning(s)).',
    );
    logger.event('verify', {
      'success': true,
      'package': packageDir.path,
      'name': result.manifest?.name,
      'version': result.manifest?.version,
      'targets': result.manifest?.targets,
      'artifacts': result.manifest?.artifacts.length,
      'signed': result.manifest?.signature != null,
      'warnings': result.warnings.map((issue) => issue.message).toList(),
    });
    return 0;
  }

  Directory _resolvePackageDirectory(String path) {
    final candidate = Directory(path);
    if (File(p.join(candidate.path, 'metadata', 'sdk_manifest.json'))
        .existsSync()) {
      return candidate;
    }
    if (p.basename(candidate.path) == 'sdk_manifest.json' &&
        File(candidate.path).existsSync()) {
      final metadataDir = candidate.parent;
      if (p.basename(metadataDir.path) == 'metadata') {
        return metadataDir.parent;
      }
    }
    return candidate;
  }
}
