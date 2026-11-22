import 'api_model.dart';

enum LeakSeverity { error, warning }

class ApiLeak {
  final LeakSeverity severity;
  final String location;
  final String message;

  ApiLeak({
    required this.severity,
    required this.location,
    required this.message,
  });

  @override
  String toString() => '[${severity.name.toUpperCase()}] $location: $message';
}

/// Detects accidental exposure of internal or private symbols in the public API contract.
class LeakDetector {
  final List<ApiLeak> leaks = [];

  List<ApiLeak> analyze(PublicApiPackage package) {
    leaks.clear();

    for (final lib in package.libraries) {
      _checkLibrary(lib);
    }

    return List.unmodifiable(leaks);
  }

  void _checkLibrary(PublicLibrary lib) {
    // Check classes
    for (final cls in lib.classes) {
      _checkName(cls.name, '${lib.uri}#${cls.name}');

      // Check inheritance
      if (cls.superclass != null && _isInternalName(cls.superclass!)) {
        leaks.add(ApiLeak(
          severity: LeakSeverity.error,
          location: '${lib.uri}#${cls.name}',
          message: 'Public class extends private or internal superclass: ${cls.superclass}',
        ));
      }

      for (final iface in cls.interfaces) {
        if (_isInternalName(iface)) {
          leaks.add(ApiLeak(
            severity: LeakSeverity.error,
            location: '${lib.uri}#${cls.name}',
            message: 'Public class implements private or internal interface: $iface',
          ));
        }
      }

      for (final mixin in cls.mixins) {
        if (_isInternalName(mixin)) {
          leaks.add(ApiLeak(
            severity: LeakSeverity.error,
            location: '${lib.uri}#${cls.name}',
            message: 'Public class mixes in private or internal mixin: $mixin',
          ));
        }
      }

      // Check fields
      for (final field in cls.fields) {
        _checkName(field.name, '${lib.uri}#${cls.name}.${field.name}');
        if (_isInternalName(field.type)) {
          leaks.add(ApiLeak(
            severity: LeakSeverity.error,
            location: '${lib.uri}#${cls.name}.${field.name}',
            message: 'Public field references private or internal type: ${field.type}',
          ));
        }
      }

      // Check constructors
      for (final ctor in cls.constructors) {
        if (ctor.name.isNotEmpty) {
          _checkName(ctor.name, '${lib.uri}#${cls.name}.${ctor.name}');
        }
        for (final param in ctor.parameters) {
          if (_isInternalName(param.type)) {
            leaks.add(ApiLeak(
              severity: LeakSeverity.error,
              location: '${lib.uri}#${cls.name} constructor(${param.name})',
              message: 'Constructor parameter references private or internal type: ${param.type}',
            ));
          }
        }
      }

      // Check methods
      for (final method in cls.methods) {
        _checkName(method.name, '${lib.uri}#${cls.name}.${method.name}');
        if (_isInternalName(method.returnType)) {
          leaks.add(ApiLeak(
            severity: LeakSeverity.error,
            location: '${lib.uri}#${cls.name}.${method.name}',
            message: 'Public method return type references private or internal type: ${method.returnType}',
          ));
        }
        for (final param in method.parameters) {
          if (_isInternalName(param.type)) {
            leaks.add(ApiLeak(
              severity: LeakSeverity.error,
              location: '${lib.uri}#${cls.name}.${method.name}(${param.name})',
              message: 'Method parameter references private or internal type: ${param.type}',
            ));
          }
        }
      }
    }

    // Check top-level functions
    for (final fn in lib.functions) {
      _checkName(fn.name, '${lib.uri}#${fn.name}');
      if (_isInternalName(fn.returnType)) {
        leaks.add(ApiLeak(
          severity: LeakSeverity.error,
          location: '${lib.uri}#${fn.name}',
          message: 'Top-level function return type references private or internal type: ${fn.returnType}',
        ));
      }
      for (final param in fn.parameters) {
        if (_isInternalName(param.type)) {
          leaks.add(ApiLeak(
            severity: LeakSeverity.error,
            location: '${lib.uri}#${fn.name}(${param.name})',
            message: 'Function parameter references private or internal type: ${param.type}',
          ));
        }
      }
    }
  }

  void _checkName(String name, String location) {
    if (name.startsWith('_')) {
      leaks.add(ApiLeak(
        severity: LeakSeverity.warning,
        location: location,
        message: 'Private identifier exposed in public API surface: $name',
      ));
    }
  }

  bool _isInternalName(String typeName) {
    // Check if type begins with an underscore or contains _ prefix in generics/names
    final clean = typeName.replaceAll(RegExp(r'[<>?,]'), ' ');
    final tokens = clean.split(RegExp(r'\s+')).where((t) => t.isNotEmpty);
    for (final token in tokens) {
      if (token.startsWith('_')) return true;
      if (token.toLowerCase().contains('internal')) return true;
    }
    return false;
  }
}
