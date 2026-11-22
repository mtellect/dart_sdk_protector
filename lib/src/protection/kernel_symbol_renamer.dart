import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:path/path.dart' as p;

import '../api/api_model.dart';
import '../config/protector_config.dart';

class SymbolRenameResult {
  final File kernelFile;
  final Map<String, String> mapping;
  final int replacements;

  const SymbolRenameResult({
    required this.kernelFile,
    required this.mapping,
    required this.replacements,
  });

  bool get renamed => mapping.isNotEmpty;
}

/// Best-effort kernel symbol renaming.
///
/// This is not a full kernel transformer. It renames selected identifiers in
/// the kernel string table using same-length byte replacement. Public API
/// names are never renamed. Names that appear in dependencies, source string
/// literals, directives, or other declaration names are skipped.
///
/// The feature is opt-in and experimental. It is not encryption and does not
/// remove string literals.
class KernelSymbolRenamer {
  final ProtectorConfig config;
  final String projectRoot;
  final PublicApiPackage publicPackage;

  final AnalysisContextCollection _contexts;

  KernelSymbolRenamer({
    required this.config,
    required this.projectRoot,
    required this.publicPackage,
  }) : _contexts = AnalysisContextCollection(
         includedPaths: [p.canonicalize(projectRoot)],
       );

  Future<SymbolRenameResult> rename(File kernelFile) async {
    final publicNames = _publicNames();
    final declarations = await _collectDeclarations();
    final allNames = declarations.map((d) => d.name).toSet();
    final sourceText = _readVendorSources();
    final candidateNames = declarations
        .where((decl) => decl.safe)
        .map((decl) => decl.name)
        .where(
          (name) =>
              _isValidIdentifier(name) &&
              name.length >= 3 &&
              !publicNames.contains(name) &&
              !_reservedNames.contains(name),
        )
        .toSet();

    final comparableNames = <String>{...publicNames, ...allNames};
    final selected = candidateNames.where((name) {
      if (_isSubstringOfOther(name, comparableNames)) return false;
      if (_appearsInDirectiveOrLiteral(sourceText, name)) return false;
      return true;
    }).toList()..sort();

    final dependencyHits = _dependencyNames(selected);
    selected.removeWhere(dependencyHits.contains);

    if (Platform.environment['DART_SDK_PROTECTOR_DEBUG'] == 'true') {
      stderr.writeln(
        '[dart_sdk_protector] rename declarations: ${allNames.length}',
      );
      stderr.writeln('[dart_sdk_protector] rename candidates: $candidateNames');
      stderr.writeln('[dart_sdk_protector] dependency hits: $dependencyHits');
      stderr.writeln('[dart_sdk_protector] selected: $selected');
    }

    final mapping = _buildMapping(selected, comparableNames);
    if (mapping.isEmpty) {
      return SymbolRenameResult(
        kernelFile: kernelFile,
        mapping: const {},
        replacements: 0,
      );
    }

    final applied = <String, String>{};
    List<int> bytes = kernelFile.readAsBytesSync();
    var replacements = 0;

    for (final entry in mapping.entries) {
      final from = ascii.encode(entry.key);
      final to = ascii.encode(entry.value);
      final result = _replaceAll(bytes, from, to);
      if (result.count == 0) continue;
      bytes = result.bytes;
      replacements += result.count;
      applied[entry.key] = entry.value;
    }

    if (applied.isNotEmpty) {
      final temp = File('${kernelFile.path}.symbols.tmp');
      temp.writeAsBytesSync(bytes, flush: true);
      temp.renameSync(kernelFile.path);
    }

    return SymbolRenameResult(
      kernelFile: kernelFile,
      mapping: applied,
      replacements: replacements,
    );
  }

  Set<String> _publicNames() {
    final names = <String>{};
    void add(String? value) {
      if (value == null || value.isEmpty || !_isValidIdentifier(value)) return;
      names.add(value);
    }

    void addParameters(Iterable<PublicParameter> parameters) {
      for (final parameter in parameters) {
        add(parameter.name);
      }
    }

    for (final library in publicPackage.libraries) {
      for (final cls in library.classes) {
        add(cls.name);
        for (final constructor in cls.constructors) {
          add(constructor.name);
          addParameters(constructor.parameters);
        }
        for (final field in cls.fields) {
          add(field.name);
        }
        for (final method in cls.methods) {
          add(method.name);
          addParameters(method.parameters);
        }
      }
      for (final enumValue in library.enums) {
        add(enumValue.name);
        for (final constant in enumValue.constants) {
          add(constant);
        }
        for (final field in enumValue.fields) {
          add(field.name);
        }
        for (final method in enumValue.methods) {
          add(method.name);
          addParameters(method.parameters);
        }
      }
      for (final extension in library.extensions) {
        add(extension.name);
        for (final method in extension.methods) {
          add(method.name);
          addParameters(method.parameters);
        }
      }
      for (final extensionType in library.extensionTypes) {
        add(extensionType.name);
        for (final method in extensionType.methods) {
          add(method.name);
          addParameters(method.parameters);
        }
      }
      for (final typeDef in library.typeDefs) {
        add(typeDef.name);
      }
      for (final function in library.functions) {
        add(function.name);
        addParameters(function.parameters);
      }
      for (final variable in library.variables) {
        add(variable.name);
      }
    }
    return names;
  }

  Future<List<_Declaration>> _collectDeclarations() async {
    final declarations = <_Declaration>[];
    final libDir = Directory(p.join(projectRoot, 'lib'));
    if (!libDir.existsSync()) return declarations;

    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      if (p.basename(entity.path) == '.dart_sdk_protector_entrypoint.dart') {
        continue;
      }

      final path = p.canonicalize(entity.path);
      try {
        final result = await _contexts
            .contextFor(path)
            .currentSession
            .getResolvedLibrary(path);
        if (result is! ResolvedLibraryResult) continue;

        for (final unit in result.element.units) {
          for (final cls in unit.classes) {
            final external = _hasExternalSupertypes(cls);
            _add(declarations, cls.name, true);
            for (final constructor in cls.constructors) {
              _add(
                declarations,
                constructor.name,
                constructor.name.startsWith('_') || !external,
              );
            }
            for (final field in cls.fields) {
              if (field.isSynthetic) continue;
              _add(
                declarations,
                field.name,
                field.name.startsWith('_') || !external,
              );
            }
            for (final method in cls.methods) {
              _add(
                declarations,
                method.name,
                method.name.startsWith('_') || !external,
              );
            }
            for (final accessor in cls.accessors) {
              if (accessor.isSynthetic) continue;
              _add(
                declarations,
                accessor.name,
                accessor.name.startsWith('_') || !external,
              );
            }
          }

          for (final mixin in unit.mixins) {
            _add(declarations, mixin.name, true);
            for (final method in mixin.methods) {
              _add(declarations, method.name, method.name.startsWith('_'));
            }
            for (final field in mixin.fields) {
              if (field.isSynthetic) continue;
              _add(declarations, field.name, field.name.startsWith('_'));
            }
          }

          for (final extension in unit.extensions) {
            _add(declarations, extension.name ?? '', true);
            for (final method in extension.methods) {
              _add(declarations, method.name, true);
            }
            for (final field in extension.fields) {
              if (field.isSynthetic) continue;
              _add(declarations, field.name, true);
            }
          }

          for (final enumValue in unit.enums) {
            _add(declarations, enumValue.name, true);
          }

          for (final extensionType in unit.extensionTypes) {
            _add(declarations, extensionType.name, true);
          }

          for (final alias in unit.typeAliases) {
            _add(declarations, alias.name, true);
          }

          for (final function in unit.functions) {
            _add(declarations, function.name, true);
          }

          for (final variable in unit.topLevelVariables) {
            _add(declarations, variable.name, true);
          }
        }
      } catch (_) {
        // Skip libraries that cannot be resolved; the build will still run.
      }
    }

    return declarations;
  }

  void _add(List<_Declaration> list, String name, bool safe) {
    if (name.isEmpty) return;
    list.add(_Declaration(name, safe));
  }

  bool _hasExternalSupertypes(InterfaceElement element) {
    for (final supertype in element.allSupertypes) {
      final value = supertype.element.library.identifier.toString();
      if (value == 'dart:core') continue;
      if (value.startsWith('package:${config.name}/')) continue;
      return true;
    }
    return false;
  }

  String _readVendorSources() {
    final buffer = StringBuffer();
    final libDir = Directory(p.join(projectRoot, 'lib'));
    if (!libDir.existsSync()) return '';
    for (final entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        buffer.writeln(entity.readAsStringSync());
      }
    }
    return buffer.toString();
  }

  Set<String> _dependencyNames(Iterable<String> candidates) {
    final remaining = candidates.toSet();
    final found = <String>{};
    if (remaining.isEmpty) return const {};

    final configFile = File(
      p.join(projectRoot, '.dart_tool', 'package_config.json'),
    );
    if (!configFile.existsSync()) return const {};

    try {
      final decoded = jsonDecode(configFile.readAsStringSync());
      if (decoded is! Map || decoded['packages'] is! List) return const {};

      for (final raw in decoded['packages'] as List<dynamic>) {
        if (raw is! Map) continue;
        final rootUri = raw['rootUri']?.toString();
        if (rootUri == null) continue;

        Uri uri = Uri.parse(rootUri);
        if (!uri.isAbsolute) {
          uri = configFile.parent.uri.resolveUri(uri);
        }
        final root = Directory.fromUri(uri);
        if (p.normalize(root.path) == p.normalize(projectRoot)) continue;

        final libDir = Directory(p.join(root.path, 'lib'));
        if (!libDir.existsSync()) continue;
        for (final entity in libDir.listSync(recursive: true)) {
          if (entity is! File || !entity.path.endsWith('.dart')) continue;
          final text = entity.readAsStringSync();
          for (final name in remaining.toList()) {
            if (text.contains(name)) {
              found.add(name);
              remaining.remove(name);
            }
          }
          if (remaining.isEmpty) return found;
        }
      }
    } catch (_) {
      return const {};
    }

    return found;
  }

  Map<String, String> _buildMapping(
    Iterable<String> candidates,
    Set<String> existing,
  ) {
    final used = <String>{...existing};
    final mapping = <String, String>{};
    var counter = 0;

    for (final name in candidates) {
      String? replacement;
      for (var attempt = 0; attempt < 1000; attempt++) {
        final generated = _generateName(name, counter++);
        if (used.contains(generated)) continue;
        if (_containsAnyName(generated, existing)) continue;
        replacement = generated;
        break;
      }
      if (replacement == null) continue;
      used.add(replacement);
      mapping[name] = replacement;
    }
    return mapping;
  }

  String _generateName(String original, int seed) {
    const alphabet = 'abcdefghijklmnopqrstuvwxyz0123456789';
    final private = original.startsWith('_');
    final upper = original[0].toUpperCase() == original[0];
    final first = private ? '_' : (upper ? 'A' : 'a');
    final length = original.length;
    final buffer = StringBuffer(first);
    var value = seed + 17;
    for (var i = 1; i < length; i++) {
      buffer.write(alphabet[value % alphabet.length]);
      value = value ~/ alphabet.length + 7;
    }
    return buffer.toString();
  }

  bool _containsAnyName(String value, Set<String> names) {
    for (final name in names) {
      if (value.contains(name)) return true;
    }
    return false;
  }

  bool _isSubstringOfOther(String name, Set<String> names) {
    for (final other in names) {
      if (other != name && other.contains(name)) return true;
    }
    return false;
  }

  bool _appearsInDirectiveOrLiteral(String source, String name) {
    final escaped = RegExp.escape(name);
    final quoted = RegExp('''['"][^'"\n]*\\b$escaped\\b[^'"\n]*['"]''');
    if (quoted.hasMatch(source)) return true;

    for (final line in const LineSplitter().convert(source)) {
      final trimmed = line.trimLeft();
      if ((trimmed.startsWith('import ') ||
              trimmed.startsWith('export ') ||
              trimmed.startsWith('part ')) &&
          line.contains(name)) {
        return true;
      }
    }
    return false;
  }

  bool _isValidIdentifier(String value) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(value);
  }

  _Replacement _replaceAll(List<int> bytes, List<int> from, List<int> to) {
    if (from.isEmpty || from.length != to.length) {
      return _Replacement(bytes, 0);
    }

    final result = <int>[];
    var count = 0;
    var index = 0;
    while (index < bytes.length) {
      if (index + from.length <= bytes.length) {
        var match = true;
        for (var i = 0; i < from.length; i++) {
          if (bytes[index + i] != from[i]) {
            match = false;
            break;
          }
        }
        if (match) {
          result.addAll(to);
          index += from.length;
          count++;
          continue;
        }
      }
      result.add(bytes[index]);
      index++;
    }
    return _Replacement(result, count);
  }

  static const Set<String> _reservedNames = {
    'main',
    'Object',
    'String',
    'bool',
    'int',
    'double',
    'num',
    'List',
    'Map',
    'Set',
    'Iterable',
    'Future',
    'Stream',
    'Function',
    'Type',
    'Never',
    'dynamic',
    'void',
    'toString',
    'hashCode',
    'runtimeType',
    'noSuchMethod',
    'then',
    'catchError',
    'whenComplete',
    'timeout',
    'length',
    'iterator',
    'value',
    'close',
    'call',
    'start',
    'end',
    'values',
    'keys',
    'entries',
    'contains',
    'forEach',
    'map',
    'where',
    'first',
    'last',
    'single',
    'add',
    'remove',
    'clear',
    'body',
    'headers',
    'statusCode',
    'request',
    'response',
    'client',
    'uri',
    'url',
  };
}

class _Declaration {
  final String name;
  final bool safe;

  const _Declaration(this.name, this.safe);
}

class _Replacement {
  final List<int> bytes;
  final int count;

  const _Replacement(this.bytes, this.count);
}
