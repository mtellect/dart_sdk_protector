import 'dart:io';
import 'package:dart_sdk_protector/src/cli/command_runner.dart';

void main(List<String> args) async {
  final runner = ProtectorCommandRunner();
  final exitCodeVal = await runner.run(args);
  exit(exitCodeVal);
}
