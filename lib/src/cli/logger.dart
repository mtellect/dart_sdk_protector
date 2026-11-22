import 'dart:convert';
import 'dart:io';

enum LogLevel { quiet, normal, verbose }

class Logger {
  LogLevel level;
  bool json;

  Logger({this.level = LogLevel.normal, this.json = false});

  void info(String message) {
    if (json || level == LogLevel.quiet) return;
    stdout.writeln(message);
  }

  void success(String message) {
    if (json || level == LogLevel.quiet) return;
    stdout.writeln('\x1B[32m✔ $message\x1B[0m');
  }

  void warn(String message) {
    if (json) {
      _jsonLine('warning', message);
      return;
    }
    if (level == LogLevel.quiet) return;
    stdout.writeln('\x1B[33m⚠ $message\x1B[0m');
  }

  void error(String message) {
    if (json) {
      _jsonLine('error', message);
      return;
    }
    stderr.writeln('\x1B[31m✖ $message\x1B[0m');
  }

  void verbose(String message) {
    if (json) {
      if (level == LogLevel.verbose) _jsonLine('debug', message);
      return;
    }
    if (level == LogLevel.verbose) {
      stdout.writeln('\x1B[90m[DEBUG] $message\x1B[0m');
    }
  }

  void event(String type, [Map<String, Object?> data = const {}]) {
    if (!json) return;
    stdout.writeln(jsonEncode({'type': type, ...data}));
  }

  void _jsonLine(String level, String message) {
    stderr.writeln(jsonEncode({'level': level, 'message': message}));
  }
}
