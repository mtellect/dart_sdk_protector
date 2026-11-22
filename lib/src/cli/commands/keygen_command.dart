import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../../packaging/signing.dart';
import '../logger.dart';

class KeygenCommand extends Command<int> {
  @override
  final String name = 'keygen';

  @override
  final String description =
      'Generates an Ed25519 signing key pair for protected packages.';

  final Logger logger;

  KeygenCommand({required this.logger}) {
    argParser.addOption(
      'output',
      abbr: 'o',
      defaultsTo: '.',
      help: 'Directory where signing.key and signing.pub will be written.',
    );
    argParser.addFlag(
      'force',
      abbr: 'f',
      negatable: false,
      help: 'Overwrite existing key files.',
    );
  }

  @override
  Future<int> run() async {
    final outputDir = Directory(argResults?['output'] as String? ?? '.');
    outputDir.createSync(recursive: true);

    final privateKeyFile = File(p.join(outputDir.path, 'signing.key'));
    final publicKeyFile = File(p.join(outputDir.path, 'signing.pub'));

    if (!(argResults?['force'] as bool? ?? false) &&
        (privateKeyFile.existsSync() || publicKeyFile.existsSync())) {
      logger.error(
        'Signing key files already exist. Use --force to overwrite.',
      );
      return 1;
    }

    final generated = await ManifestSigner().generateKeyPair();
    privateKeyFile.writeAsStringSync('${generated.privateKeyBase64}\n');
    publicKeyFile.writeAsStringSync('${generated.publicKeyBase64}\n');
    if (!Platform.isWindows) {
      Process.runSync('chmod', ['600', privateKeyFile.path]);
    }

    logger.success('Generated signing key pair:');
    logger.info('  Private key: ${privateKeyFile.path}');
    logger.info('  Public key:  ${publicKeyFile.path}');
    logger.info('');
    logger.info('Add this to protector.yaml:');
    logger.info('  signing:');
    logger.info('    enabled: true');
    logger.info('    key_id: vendor-key-1');
    logger.info('    private_key: ${p.relative(privateKeyFile.path)}');
    logger.info('    public_key: ${p.relative(publicKeyFile.path)}');
    logger.warn('Keep the private key secret and out of source control.');
    logger.event('keygen', {
      'success': true,
      'private_key': privateKeyFile.path,
      'public_key': publicKeyFile.path,
      'public_key_base64': generated.publicKeyBase64,
    });
    return 0;
  }
}
