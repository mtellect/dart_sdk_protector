import 'dart:io';

import 'package:kernel/binary/ast_to_binary.dart';
import 'package:kernel/kernel.dart';
import 'package:path/path.dart' as p;

import '../api/api_model.dart';
import '../config/protector_config.dart';

class KernelAstRenameResult {
  final File kernelFile;
  final Map<String, String> mapping;
  final int renamedDeclarations;

  const KernelAstRenameResult({
    required this.kernelFile,
    required this.mapping,
    required this.renamedDeclarations,
  });

  bool get renamed => mapping.isNotEmpty;
}

/// Renames private/internal declarations in a Dart kernel using the kernel AST.
///
/// Public API names are preserved. External interfaces, enum constants, native
/// members, operators, setters, factories, and constructors are skipped.
class KernelAstSymbolRenamer {
  final ProtectorConfig config;
  final String projectRoot;
  final PublicApiPackage publicPackage;

  KernelAstSymbolRenamer({
    required this.config,
    required this.projectRoot,
    required this.publicPackage,
  });

  Future<KernelAstRenameResult> rename(File input, File output) async {
    final component = loadComponentFromBinary(input.path);
    final publicNames = _publicNames();
    final used = <String>{...publicNames, ..._allVendorNames(component)};
    final mapping = <String, String>{};
    var counter = 0;

    String nextName({required bool private, required bool upperCase}) {
      while (true) {
        final base = _baseName(counter++);
        final candidate = private
            ? '_${upperCase ? base.toUpperCase() : base}'
            : (upperCase ? base.toUpperCase() : base);
        if (used.contains(candidate)) continue;
        if (_reserved.contains(candidate)) continue;
        used.add(candidate);
        return candidate;
      }
    }

    for (final library in component.libraries) {
      if (!_isVendorLibrary(library)) continue;

      for (final cls in library.classes) {
        if (cls.isEnum) continue;
        if (!_validClassName(cls.name)) continue;

        if (!publicNames.contains(cls.name)) {
          final replacement = nextName(
            private: cls.name.startsWith('_'),
            upperCase: true,
          );
          mapping[cls.name] = replacement;
          _clearReference(cls.reference);
          for (final constructor in cls.constructors) {
            _clearReference(constructor.reference);
          }
          for (final field in cls.fields) {
            _clearFieldReferences(field);
          }
          for (final procedure in cls.procedures) {
            _clearReference(procedure.reference);
          }
          cls.dirty = true;
          cls.name = replacement;
        }

        final externalMembers = _hasExternalSupertypes(cls);
        for (final field in cls.fields) {
          if (field.isEnumElement) continue;
          final name = field.name.text;
          if (!_validMemberName(name)) continue;
          if (publicNames.contains(name)) continue;
          if (!name.startsWith('_') && externalMembers) continue;
          final replacement = nextName(
            private: name.startsWith('_'),
            upperCase: false,
          );
          mapping[name] = replacement;
          _clearFieldReferences(field);
          cls.dirty = true;
          field.name = Name(replacement, library);
        }

        for (final procedure in cls.procedures) {
          if (!_canRenameProcedure(procedure)) continue;
          final name = procedure.name.text;
          if (!_validMemberName(name)) continue;
          if (publicNames.contains(name)) continue;
          if (!name.startsWith('_') && externalMembers) continue;
          final replacement = nextName(
            private: name.startsWith('_'),
            upperCase: false,
          );
          mapping[name] = replacement;
          _clearReference(procedure.reference);
          cls.dirty = true;
          procedure.name = Name(replacement, library);
        }
      }

      for (final field in library.fields) {
        if (field.isEnumElement) continue;
        final name = field.name.text;
        if (!_validMemberName(name)) continue;
        if (publicNames.contains(name)) continue;
        final replacement = nextName(
          private: name.startsWith('_'),
          upperCase: false,
        );
        mapping[name] = replacement;
        _clearFieldReferences(field);
        field.name = Name(replacement, library);
      }

      for (final procedure in library.procedures) {
        if (!_canRenameProcedure(procedure)) continue;
        final name = procedure.name.text;
        if (!_validMemberName(name)) continue;
        if (publicNames.contains(name)) continue;
        final replacement = nextName(
          private: name.startsWith('_'),
          upperCase: false,
        );
        mapping[name] = replacement;
        _clearReference(procedure.reference);
        procedure.name = Name(replacement, library);
      }
    }

    if (mapping.isNotEmpty) {
      component.accept(
        _KernelNameRewriter(
          mapping: mapping,
          isVendorLibrary: _isVendorLibrary,
        ),
      );
      output.parent.createSync(recursive: true);
      final sink = output.openWrite();
      try {
        final printer = BinaryPrinter(
          sink,
          includeSources: false,
          includeSourceBytes: false,
          includeOffsets: false,
        );
        printer.writeComponentFile(component);
      } finally {
        await sink.close();
      }
    }

    return KernelAstRenameResult(
      kernelFile: output,
      mapping: mapping,
      renamedDeclarations: mapping.length,
    );
  }

  void _clearReference(Reference reference) {
    final canonicalName = reference.canonicalName;
    if (canonicalName != null) {
      canonicalName.parent?.removeChild(canonicalName.name);
      reference.canonicalName = null;
    }
  }

  void _clearFieldReferences(Field field) {
    _clearReference(field.fieldReference);
    _clearReference(field.getterReference);
    final setterReference = field.setterReference;
    if (setterReference != null) {
      _clearReference(setterReference);
    }
  }

  Set<String> _publicNames() {
    final names = <String>{};
    void add(String? value) {
      if (value == null || value.isEmpty) return;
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

  Set<String> _allVendorNames(Component component) {
    final names = <String>{};
    for (final library in component.libraries) {
      if (!_isVendorLibrary(library)) continue;
      for (final cls in library.classes) {
        names.add(cls.name);
        for (final field in cls.fields) {
          names.add(field.name.text);
        }
        for (final procedure in cls.procedures) {
          names.add(procedure.name.text);
        }
      }
      for (final field in library.fields) {
        names.add(field.name.text);
      }
      for (final procedure in library.procedures) {
        names.add(procedure.name.text);
      }
    }
    return names;
  }

  bool _isVendorLibrary(Library library) {
    final uri = library.importUri;
    if (uri.scheme == 'package') {
      return uri.pathSegments.isNotEmpty &&
          uri.pathSegments.first == config.name;
    }
    if (uri.scheme == 'file') {
      try {
        return p.isWithin(projectRoot, uri.toFilePath());
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  bool _hasExternalSupertypes(Class cls) {
    return _hasExternalClass(cls, <Class>{});
  }

  bool _hasExternalClass(Class cls, Set<Class> visited) {
    if (!visited.add(cls)) return false;
    final supertypes = <Supertype>[
      if (cls.supertype != null) cls.supertype!,
      if (cls.mixedInType != null) cls.mixedInType!,
      ...cls.implementedTypes,
    ];
    for (final supertype in supertypes) {
      final node = supertype.classNode;
      final uri = node.enclosingLibrary.importUri;
      if (uri.scheme == 'dart' && uri.path == 'core' && node.name == 'Object') {
        continue;
      }
      if (_isVendorLibrary(node.enclosingLibrary)) {
        if (_hasExternalClass(node, visited)) return true;
        continue;
      }
      return true;
    }
    return false;
  }

  bool _canRenameProcedure(Procedure procedure) {
    if (procedure.isExternal || procedure.isSynthetic) return false;
    if (procedure.kind == ProcedureKind.Setter ||
        procedure.kind == ProcedureKind.Operator ||
        procedure.kind == ProcedureKind.Factory) {
      return false;
    }
    final name = procedure.name.text;
    if (name == 'main') return false;
    return true;
  }

  bool _validClassName(String name) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name) &&
        !name.contains('&');
  }

  bool _validMemberName(String name) {
    return RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$').hasMatch(name);
  }

  String _baseName(int index) {
    const letters = 'abcdefghijklmnopqrstuvwxyz';
    final buffer = StringBuffer(letters[index % letters.length]);
    var value = index ~/ letters.length;
    if (value > 0) buffer.write(value);
    return buffer.toString();
  }

  static const Set<String> _reserved = {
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

class _KernelNameRewriter extends RecursiveVisitor {
  final Map<String, String> mapping;
  final bool Function(Library) isVendorLibrary;

  Library? _currentLibrary;

  _KernelNameRewriter({required this.mapping, required this.isVendorLibrary});

  bool get _inVendorLibrary {
    final library = _currentLibrary;
    return library != null && isVendorLibrary(library);
  }

  Name _rewrite(Name name) {
    if (!_inVendorLibrary) return name;
    final replacement = mapping[name.text];
    if (replacement == null) return name;
    return Name(replacement, name.library);
  }

  @override
  void visitLibrary(Library node) {
    final previous = _currentLibrary;
    _currentLibrary = node;
    super.visitLibrary(node);
    _currentLibrary = previous;
  }

  @override
  void visitDynamicGet(DynamicGet node) {
    node.name = _rewrite(node.name);
    super.visitDynamicGet(node);
  }

  @override
  void visitDynamicSet(DynamicSet node) {
    node.name = _rewrite(node.name);
    super.visitDynamicSet(node);
  }

  @override
  void visitDynamicInvocation(DynamicInvocation node) {
    node.name = _rewrite(node.name);
    super.visitDynamicInvocation(node);
  }

  @override
  void visitInstanceGet(InstanceGet node) {
    node.name = _rewrite(node.name);
    super.visitInstanceGet(node);
  }

  @override
  void visitInstanceSet(InstanceSet node) {
    node.name = _rewrite(node.name);
    super.visitInstanceSet(node);
  }

  @override
  void visitInstanceTearOff(InstanceTearOff node) {
    node.name = _rewrite(node.name);
    super.visitInstanceTearOff(node);
  }

  @override
  void visitInstanceInvocation(InstanceInvocation node) {
    node.name = _rewrite(node.name);
    super.visitInstanceInvocation(node);
  }

  @override
  void visitInstanceGetterInvocation(InstanceGetterInvocation node) {
    node.name = _rewrite(node.name);
    super.visitInstanceGetterInvocation(node);
  }

  @override
  void visitAbstractSuperPropertyGet(AbstractSuperPropertyGet node) {
    node.name = _rewrite(node.name);
    super.visitAbstractSuperPropertyGet(node);
  }

  @override
  void visitAbstractSuperPropertySet(AbstractSuperPropertySet node) {
    node.name = _rewrite(node.name);
    super.visitAbstractSuperPropertySet(node);
  }

  @override
  void visitSuperPropertyGet(SuperPropertyGet node) {
    node.name = _rewrite(node.name);
    super.visitSuperPropertyGet(node);
  }

  @override
  void visitSuperPropertySet(SuperPropertySet node) {
    node.name = _rewrite(node.name);
    super.visitSuperPropertySet(node);
  }

  @override
  void visitAbstractSuperMethodInvocation(AbstractSuperMethodInvocation node) {
    node.name = _rewrite(node.name);
    super.visitAbstractSuperMethodInvocation(node);
  }

  @override
  void visitSuperMethodInvocation(SuperMethodInvocation node) {
    node.name = _rewrite(node.name);
    super.visitSuperMethodInvocation(node);
  }
}
