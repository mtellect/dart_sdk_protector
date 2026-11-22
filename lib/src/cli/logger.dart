import 'dart:io';

enum LogLevel { quiet, normal, verbose }

class Logger {
  final LogLevel level;

  Logger({this.level = LogLevel.normal});

  void info(String message) {
    if (level != LogLevel.quiet) {
      stdout.writeln(message);
    }
  }

  void success(String message) {
    if (level != LogLevel.quiet) {
      stdout.writeln('\x1B[32m✔ $message\x1B[0m');
    }
  }

  void warn(String message) {
    if (level != LogLevel.quiet) {
      stdout.writeln('\x1B[33m⚠ $message\x1B[0m');
    }
  }

  void error(String message) {
    stderr.writeln('\x1B[31m✖ $message\x1B[0m');
  }

  void verbose(String message) {
    if (level == LogLevel.verbose) {
      stdout.writeln('\x1B[90m[DEBUG] $message\x1B[0m');
    }
  }
}
