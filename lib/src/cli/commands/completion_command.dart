import 'dart:io';

import 'package:args/command_runner.dart';

class CompletionCommand extends Command<int> {
  @override
  final String name = 'completion';

  @override
  final String description = 'Prints shell completion for dart_sdk_protector.';

  CompletionCommand() {
    argParser.addOption(
      'shell',
      defaultsTo: 'bash',
      allowed: ['bash', 'zsh', 'fish'],
      help: 'Target shell.',
    );
  }

  @override
  Future<int> run() async {
    final shell = argResults?['shell'] as String? ?? 'bash';
    const commands =
        'init analyze build verify keygen app publish doctor completion';
    switch (shell) {
      case 'zsh':
        stdout.writeln(
          '#compdef dart_sdk_protector\n'
          '_dart_sdk_protector() {\n'
          '  local -a commands\n'
          '  commands=(${commands.split(' ').map((c) => "'$c'").join(' ')})\n'
          '  _describe "command" commands\n'
          '}\n'
          'compdef _dart_sdk_protector dart_sdk_protector',
        );
      case 'fish':
        stdout.writeln(
          'complete -c dart_sdk_protector -f -a "${commands.replaceAll(' ', ' ')}"',
        );
      default:
        stdout.writeln('complete -W "$commands" dart_sdk_protector');
    }
    return 0;
  }
}
