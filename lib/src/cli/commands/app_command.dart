import 'package:args/command_runner.dart';

import '../logger.dart';
import 'app_build_command.dart';
import 'app_init_command.dart';

class AppCommand extends Command<int> {
  @override
  final String name = 'app';

  @override
  final String description =
      'Consumer-side commands for integrating protected SDK packages into an application.';

  AppCommand({required Logger logger}) {
    addSubcommand(AppInitCommand(logger: logger));
    addSubcommand(AppBuildCommand(logger: logger));
  }

  @override
  Future<int> run() async {
    printUsage();
    return 1;
  }
}
