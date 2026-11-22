import 'dart:io';

import 'package:args/command_runner.dart';

import 'commands/analyze_command.dart';
import 'commands/app_command.dart';
import 'commands/build_command.dart';
import 'commands/completion_command.dart';
import 'commands/doctor_command.dart';
import 'commands/init_command.dart';
import 'commands/keygen_command.dart';
import 'commands/publish_command.dart';
import 'commands/verify_command.dart';
import 'exit_codes.dart';
import 'logger.dart';

class ProtectorCommandRunner extends CommandRunner<int> {
  late Logger logger;
  bool _stackTraceEnabled = false;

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
    argParser.addFlag(
      'json',
      negatable: false,
      help: 'Emit machine-readable JSON. Diagnostics go to stderr.',
    );
    argParser.addFlag(
      'stack-trace',
      negatable: false,
      help: 'Print stack traces for unexpected errors.',
    );

    logger = Logger(level: LogLevel.normal);

    addCommand(InitCommand(logger: logger));
    addCommand(AnalyzeCommand(logger: logger));
    addCommand(BuildCommand(logger: logger));
    addCommand(VerifyCommand(logger: logger));
    addCommand(KeygenCommand(logger: logger));
    addCommand(PublishCommand(logger: logger));
    addCommand(AppCommand(logger: logger));
    addCommand(DoctorCommand(logger: logger));
    addCommand(CompletionCommand());
  }

  @override
  Future<int> run(Iterable<String> args) async {
    try {
      final results = parse(args);
      final json = results['json'] as bool? ?? false;
      _stackTraceEnabled = results['stack-trace'] as bool? ?? false;
      logger.json = json;
      if (results['verbose'] as bool? ?? false) {
        logger.level = LogLevel.verbose;
      } else if (results['quiet'] as bool? ?? false) {
        logger.level = LogLevel.quiet;
      }

      final exitCode = await runCommand(results);
      return exitCode ?? 0;
    } on UsageException catch (e) {
      logger.error(e.message);
      if (!logger.json) {
        stderr.writeln();
        stderr.writeln(e.usage);
      }
      return ExitCodes.usage;
    } on FormatException catch (e) {
      logger.error(e.message);
      return ExitCodes.failure;
    } catch (e, st) {
      logger.error('Unexpected error: $e');
      final bool showStack =
          logger.level == LogLevel.verbose || _stackTraceEnabled;
      if (showStack && !logger.json) {
        stderr.writeln(st);
      } else if (showStack && logger.json) {
        logger.verbose(st.toString());
      }
      return ExitCodes.software;
    }
  }
}
