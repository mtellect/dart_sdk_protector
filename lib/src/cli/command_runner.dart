import 'dart:io';

import 'package:args/command_runner.dart';

import 'commands/analyze_command.dart';
import 'commands/app_command.dart';
import 'commands/build_command.dart';
import 'commands/doctor_command.dart';
import 'commands/init_command.dart';
import 'commands/keygen_command.dart';
import 'commands/verify_command.dart';
import 'logger.dart';

class ProtectorCommandRunner extends CommandRunner<int> {
  late Logger logger;

  ProtectorCommandRunner()
    : super(
        'dart_sdk_protector',
        'Enterprise toolchain for building, protecting, and distributing proprietary Dart/Flutter SDKs.',
      ) {
    argParser.addFlag(
      'verbose',
      abbr: 'v',
      negatable: false,
      help: 'Show verbose debugging output.',
    );
    argParser.addFlag(
      'quiet',
      abbr: 'q',
      negatable: false,
      help: 'Silence non-error output.',
    );

    logger = Logger(level: LogLevel.normal);

    addCommand(InitCommand(logger: logger));
    addCommand(AnalyzeCommand(logger: logger));
    addCommand(BuildCommand(logger: logger));
    addCommand(VerifyCommand(logger: logger));
    addCommand(KeygenCommand(logger: logger));
    addCommand(AppCommand(logger: logger));
    addCommand(DoctorCommand(logger: logger));
  }

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      final results = parse(args);
      if (results['verbose'] as bool? ?? false) {
        logger = Logger(level: LogLevel.verbose);
      } else if (results['quiet'] as bool? ?? false) {
        logger = Logger(level: LogLevel.quiet);
      }

      final exitCode = await runCommand(results);
      return exitCode ?? 0;
    } on UsageException catch (e) {
      stderr.writeln(e.message);
      stderr.writeln();
      stderr.writeln(e.usage);
      return 64;
    } on FormatException catch (e) {
      logger.error(e.message);
      return 1;
    } catch (e, st) {
      logger.error('Unexpected error: $e');
      if (logger.level == LogLevel.verbose) {
        stderr.writeln(st);
      }
      return 1;
    }
  }
}
