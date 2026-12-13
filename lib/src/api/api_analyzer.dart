import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:path/path.dart' as p;

import '../config/protector_config.dart';
import 'api_model.dart';
import 'public_import_resolver.dart';

class ApiAnalyzer {
  final ProtectorConfig config;
  final String projectRoot;

  ApiAnalyzer({required this.config, required this.projectRoot});

  /// Analyzes the SDK project and extracts its public API contract.
  Future<PublicApiPackage> extractPublicApi() async {
    final entrypointPath = config.resolveEntrypointPath(projectRoot);
    if (!File(entrypointPath).existsSync()) {
      throw FormatException('Entrypoint file not found: $entrypointPath');
    }

    final collection = AnalysisContextCollection(
      includedPaths: [p.canonicalize(projectRoot)],
    );

    final context = collection.contextFor(p.canonicalize(entrypointPath));
    final session = context.currentSession;
    final result = await session.getResolvedLibrary(
      p.canonicalize(entrypointPath),
    );

    if (result is! ResolvedLibraryResult) {
      throw FormatException(
        'Failed to resolve entrypoint library: $entrypointPath',
      );
    }

    final libElement = result.element;
    final publicImportUris = <String>{};
    final libraryUri = 'package:${config.name}/${p.basename(entrypointPath)}';
    publicImportUris.add(libraryUri);

    // Extract all publicly exported declarations
    final classes = <PublicClass>[];
    final enums = <PublicEnum>[];
    final extensions = <PublicExtension>[];
    final extensionTypes = <PublicExtensionType>[];
    final typeDefs = <PublicTypeDef>[];
    final functions = <PublicTopLevelFunction>[];
    final variables = <PublicTopLevelVariable>[];

    // Read exported defined names (includes exports from entrypoint)
    final exportedElements = <Element>{};

    // Include top-level elements of the entrypoint itself.
    exportedElements.addAll(libElement.topLevelVariables);
    exportedElements.addAll(libElement.topLevelFunctions);
    exportedElements.addAll(libElement.classes);
    exportedElements.addAll(libElement.enums);
    exportedElements.addAll(libElement.extensions);
    exportedElements.addAll(libElement.extensionTypes);
    exportedElements.addAll(libElement.typeAliases);

    // Include re-exported elements from export directives.
    exportedElements.addAll(libElement.exportNamespace.definedNames2.values);

    final requiredExports = <String, Set<String>>{};

    for (final element in exportedElements) {
      final name = element.name ?? '';
      final bool excludeByUnderscore =
          config.api.treatUnderscoreAsPrivate && name.startsWith('_');
      final bool excludeByInternal = _hasInternalAnnotation(element);
      final hasApiAnnotation =
          config.api.annotation != null &&
          _hasApiAnnotation(element, config.api.annotation!);

      if (excludeByUnderscore || excludeByInternal) {
        // If the API annotation is configured and the element carries it,
        // include it regardless of the original exclusion rules.
        if (!hasApiAnnotation) {
          continue;
        }
      }

      final sourceUri = element.library?.identifier ?? '';
      if (_isExternalLibraryUri(sourceUri, ownPackageName: config.name)) {
        if (name.isNotEmpty && sourceUri != 'dart:core') {
          requiredExports.putIfAbsent(sourceUri, () => <String>{}).add(name);
        }
        continue;
      }

      if (element is ClassElement) {
        classes.add(_modelClass(element));
      } else if (element is EnumElement) {
        enums.add(_modelEnum(element));
      } else if (element is ExtensionElement) {
        extensions.add(_modelExtension(element));
      } else if (element is ExtensionTypeElement) {
        extensionTypes.add(_modelExtensionType(element));
      } else if (element is TypeAliasElement) {
        typeDefs.add(_modelTypeDef(element));
      } else if (element is TopLevelFunctionElement) {
        functions.add(_modelFunction(element));
      } else if (element is TopLevelVariableElement) {
        variables.add(_modelVariable(element));
      }
    }

    final ownDeclarations = exportedElements.where((element) {
      final sourceUri = element.library?.identifier ?? '';
      return !_isExternalLibraryUri(sourceUri, ownPackageName: config.name);
    }).toSet();

    final resolver = PublicImportResolver(projectRoot: projectRoot);
    final warnings = <String>[];
    final requiredImports = _rewriteInternalImports(
      _collectRequiredImports(ownDeclarations, ownPackageName: config.name),
      resolver,
      warnings,
    );
    final rewrittenExports = _rewriteInternalExports(
      requiredExports,
      resolver,
      warnings,
    );

    final publicLib = PublicLibrary(
      uri: libraryUri,
      docComment: libElement.documentationComment,
      classes: classes,
      enums: enums,
      extensions: extensions,
      extensionTypes: extensionTypes,
      typeDefs: typeDefs,
      functions: functions,
      variables: variables,
      requiredImports: requiredImports.keys.toSet(),
      requiredExports: rewrittenExports.isEmpty ? null : rewrittenExports,
    );

    return PublicApiPackage(
      name: config.name,
      libraries: [publicLib],
      publicImportUris: publicImportUris,
      warnings: warnings,
    );
  }

  /// Rewrites `package:<pkg>/src/...` imports to public libraries when the
  /// dependency exposes the same symbols through a public `export`.
  Map<String, Set<String>> _rewriteInternalImports(
    Map<String, Set<String>> imports,
    PublicImportResolver resolver,
    List<String> warnings,
  ) {
    final rewritten = <String, Set<String>>{};
    for (final entry in imports.entries) {
      final target = _resolveImport(entry.key, entry.value, resolver, warnings);
      rewritten.putIfAbsent(target, () => <String>{}).addAll(entry.value);
    }
    return rewritten;
  }

  Map<String, Set<String>> _rewriteInternalExports(
    Map<String, Set<String>> exports,
    PublicImportResolver resolver,
    List<String> warnings,
  ) {
    final rewritten = <String, Set<String>>{};
    for (final entry in exports.entries) {
      final target = _resolveImport(entry.key, entry.value, resolver, warnings);
      rewritten.putIfAbsent(target, () => <String>{}).addAll(entry.value);
    }
    return rewritten;
  }

  String _resolveImport(
    String uri,
    Set<String> symbols,
    PublicImportResolver resolver,
    List<String> warnings,
  ) {
    if (!_isInternalImportUri(uri)) return uri;
    final resolved = resolver.resolve(uri, symbols);
    if (resolved != null) return resolved;

    final names = symbols.where((symbol) => symbol.isNotEmpty).toList()..sort();
    final warning =
        'Public API references internal library $uri; no public library '
        'provably exports ${names.isEmpty ? 'the referenced symbols' : names.join(', ')}. '
        'Generated stubs will import the internal path.';
    if (!warnings.contains(warning)) warnings.add(warning);
    return uri;
  }

  static bool _isInternalImportUri(String uri) {
    if (!uri.startsWith('package:')) return false;
    final rest = uri.substring('package:'.length);
    final slash = rest.indexOf('/');
    if (slash <= 0 || slash == rest.length - 1) return false;
    final path = rest.substring(slash + 1);
    return path.startsWith('src/') || path.contains('/src/');
  }

  /// Collects all external `package:` and `dart:` URIs whose types appear
  /// anywhere in the public surface of [elements].
  ///
  /// We only emit an import when:
  ///  * the type originates from a *different* package/library (not the
  ///    SDK being protected), and
  ///  * the source URI is a `package:` or `dart:` URI (not a file URI).
  Map<String, Set<String>> _collectRequiredImports(
    Set<Element> elements, {
    required String ownPackageName,
  }) {
    final imports = <String, Set<String>>{};

    void addLibraryUri(Element? element) {
      if (element == null) return;
      final sourceUri = element.library?.identifier ?? '';
      if (_isExternalLibraryUri(sourceUri, ownPackageName: ownPackageName) &&
          sourceUri != 'dart:core') {
        final names = imports.putIfAbsent(sourceUri, () => <String>{});
        final name = element.name;
        if (name != null && name.isNotEmpty) names.add(name);
      }
    }

    void collectFromType(DartType? type) {
      if (type == null) return;
      final alias = type.alias;
      if (alias != null) {
        addLibraryUri(alias.element);
        for (final arg in alias.typeArguments) {
          collectFromType(arg);
        }
      }
      addLibraryUri(type.element);
      if (type is InterfaceType) {
        for (final arg in type.typeArguments) {
          collectFromType(arg);
        }
      }
      if (type is FunctionType) {
        collectFromType(type.returnType);
        for (final p in type.formalParameters) {
          collectFromType(p.type);
        }
      }
      if (type is RecordType) {
        for (final field in type.positionalFields) {
          collectFromType(field.type);
        }
        for (final field in type.namedFields) {
          collectFromType(field.type);
        }
      }
    }

    void collectMembers({
      required Iterable<FieldElement> fields,
      required Iterable<ConstructorElement> constructors,
      required Iterable<MethodElement> methods,
      required Iterable<PropertyAccessorElement> accessors,
    }) {
      for (final f in fields) {
        collectFromType(f.type);
      }
      for (final ctor in constructors) {
        for (final p in ctor.formalParameters) {
          collectFromType(p.type);
        }
      }
      for (final method in methods) {
        collectFromType(method.returnType);
        for (final p in method.formalParameters) {
          collectFromType(p.type);
        }
      }
      for (final acc in accessors) {
        collectFromType(acc.returnType);
        for (final p in acc.formalParameters) {
          collectFromType(p.type);
        }
      }
    }

    for (final element in elements) {
      if (element is ClassElement) {
        collectFromType(element.supertype);
        for (final i in element.interfaces) {
          collectFromType(i);
        }
        for (final m in element.mixins) {
          collectFromType(m);
        }
        collectMembers(
          fields: element.fields,
          constructors: element.constructors,
          methods: element.methods,
          accessors: [...element.getters, ...element.setters],
        );
      } else if (element is EnumElement) {
        collectMembers(
          fields: element.fields,
          constructors: element.constructors,
          methods: element.methods,
          accessors: [...element.getters, ...element.setters],
        );
      } else if (element is ExtensionElement) {
        collectFromType(element.extendedType);
        collectMembers(
          fields: element.fields,
          constructors: const [],
          methods: element.methods,
          accessors: [...element.getters, ...element.setters],
        );
      } else if (element is ExtensionTypeElement) {
        collectFromType(element.representation.type);
        collectMembers(
          fields: element.fields,
          constructors: element.constructors,
          methods: element.methods,
          accessors: [...element.getters, ...element.setters],
        );
      } else if (element is TypeAliasElement) {
        collectFromType(element.aliasedType);
      } else if (element is TopLevelFunctionElement) {
        collectFromType(element.returnType);
        for (final p in element.formalParameters) {
          collectFromType(p.type);
        }
      } else if (element is TopLevelVariableElement) {
        collectFromType(element.type);
      }
    }

    return imports;
  }

  bool _isExternalLibraryUri(
    String sourceUri, {
    required String ownPackageName,
  }) {
    if (sourceUri.isEmpty) return false;
    if (sourceUri.startsWith('package:$ownPackageName/')) return false;
    return sourceUri.startsWith('package:') || sourceUri.startsWith('dart:');
  }

  PublicClass _modelClass(ClassElement cls) {
    final constructors = <PublicConstructor>[];
    final fields = <PublicField>[];
    final methods = <PublicMethod>[];

    for (final ctor in cls.constructors) {
      if (config.api.treatUnderscoreAsPrivate &&
          (ctor.name ?? '').startsWith('_')) {
        continue;
      }
      if (_hasInternalAnnotation(ctor)) continue;

      constructors.add(
        PublicConstructor(
          name: ctor.name ?? '',
          docComment: ctor.documentationComment,
          isFactory: ctor.isFactory,
          isConst: ctor.isConst,
          parameters: ctor.formalParameters.map(_modelParameter).toList(),
        ),
      );
    }

    for (final field in cls.fields) {
      if (!field.isOriginDeclaration) continue;
      if (config.api.treatUnderscoreAsPrivate &&
          (field.name ?? '').startsWith('_')) {
        continue;
      }
      if (_hasInternalAnnotation(field)) continue;

      fields.add(
        PublicField(
          name: field.name ?? '',
          type: field.type.getDisplayString(),
          docComment: field.documentationComment,
          isStatic: field.isStatic,
          isFinal: field.isFinal,
          isConst: field.isConst,
        ),
      );
    }

    for (final method in cls.methods) {
      if (config.api.treatUnderscoreAsPrivate &&
          (method.name ?? '').startsWith('_')) {
        continue;
      }
      if (_hasInternalAnnotation(method)) continue;

      methods.add(
        PublicMethod(
          name: method.name ?? '',
          returnType: method.returnType.getDisplayString(),
          docComment: method.documentationComment,
          isStatic: method.isStatic,
          isOperator: method.isOperator,
          typeParameters: method.typeParameters
              .map(_typeParameterDisplay)
              .toList(),
          parameters: method.formalParameters.map(_modelParameter).toList(),
        ),
      );
    }

    // Include getters and setters
    for (final accessor in [...cls.getters, ...cls.setters]) {
      if (!accessor.isOriginDeclaration) continue;
      if (config.api.treatUnderscoreAsPrivate &&
          (accessor.name ?? '').startsWith('_')) {
        continue;
      }
      if (_hasInternalAnnotation(accessor)) continue;

      if (accessor is GetterElement) {
        methods.add(
          PublicMethod(
            name: accessor.displayName,
            returnType: accessor.returnType.getDisplayString(),
            docComment: accessor.documentationComment,
            isStatic: accessor.isStatic,
            isGetter: true,
            parameters: const [],
          ),
        );
      } else if (accessor is SetterElement) {
        methods.add(
          PublicMethod(
            name: accessor.displayName,
            returnType: 'void',
            docComment: accessor.documentationComment,
            isStatic: accessor.isStatic,
            isSetter: true,
            parameters: accessor.formalParameters.map(_modelParameter).toList(),
          ),
        );
      }
    }

    return PublicClass(
      name: cls.name ?? '',
      docComment: cls.documentationComment,
      isAbstract: cls.isAbstract,
      isSealed: cls.isSealed,
      isInterface: cls.isInterface,
      isMixinClass: cls.isMixinClass,
      typeParameters: cls.typeParameters.map(_typeParameterDisplay).toList(),
      superclass: cls.supertype?.getDisplayString(),
      interfaces: cls.interfaces.map((i) => i.getDisplayString()).toList(),
      mixins: cls.mixins.map((m) => m.getDisplayString()).toList(),
      constructors: constructors,
      fields: fields,
      methods: methods,
    );
  }

  PublicEnum _modelEnum(EnumElement e) {
    return PublicEnum(
      name: e.name ?? '',
      docComment: e.documentationComment,
      constants: e.fields
          .where((f) => f.isEnumConstant)
          .map((f) => f.name ?? '')
          .toList(),
    );
  }

  PublicExtension _modelExtension(ExtensionElement ext) {
    final methods = ext.methods
        .where(
          (m) =>
              !(config.api.treatUnderscoreAsPrivate &&
                  (m.name ?? '').startsWith('_')),
        )
        .map(
          (m) => PublicMethod(
            name: m.name ?? '',
            returnType: m.returnType.getDisplayString(),
            docComment: m.documentationComment,
            isStatic: m.isStatic,
            parameters: m.formalParameters.map(_modelParameter).toList(),
          ),
        )
        .toList();

    return PublicExtension(
      name: ext.name ?? '',
      onType: ext.extendedType.getDisplayString(),
      docComment: ext.documentationComment,
      methods: methods,
    );
  }

  PublicExtensionType _modelExtensionType(ExtensionTypeElement et) {
    final methods = et.methods
        .where(
          (m) =>
              !(config.api.treatUnderscoreAsPrivate &&
                  (m.name ?? '').startsWith('_')),
        )
        .map(
          (m) => PublicMethod(
            name: m.name ?? '',
            returnType: m.returnType.getDisplayString(),
            docComment: m.documentationComment,
            isStatic: m.isStatic,
            parameters: m.formalParameters.map(_modelParameter).toList(),
          ),
        )
        .toList();

    return PublicExtensionType(
      name: et.name ?? '',
      representationType: et.representation.type.getDisplayString(),
      docComment: et.documentationComment,
      methods: methods,
    );
  }

  PublicTypeDef _modelTypeDef(TypeAliasElement alias) {
    return PublicTypeDef(
      name: alias.name ?? '',
      definition: alias.aliasedType.getDisplayString(),
      docComment: alias.documentationComment,
    );
  }

  PublicTopLevelFunction _modelFunction(TopLevelFunctionElement fn) {
    return PublicTopLevelFunction(
      name: fn.name ?? '',
      returnType: fn.returnType.getDisplayString(),
      docComment: fn.documentationComment,
      typeParameters: fn.typeParameters.map(_typeParameterDisplay).toList(),
      parameters: fn.formalParameters.map(_modelParameter).toList(),
    );
  }

  PublicTopLevelVariable _modelVariable(TopLevelVariableElement v) {
    return PublicTopLevelVariable(
      name: v.name ?? '',
      type: v.type.getDisplayString(),
      docComment: v.documentationComment,
      isConst: v.isConst,
      isFinal: v.isFinal,
    );
  }

  PublicParameter _modelParameter(FormalParameterElement p) {
    return PublicParameter(
      name: p.name ?? '',
      type: p.type.getDisplayString(),
      isNamed: p.isNamed,
      isRequired: p.isRequiredNamed,
      isPositional: p.isOptionalPositional,
      isInitializingFormal: p is FieldFormalParameterElement,
      defaultValue: p.defaultValueCode,
    );
  }

  String _typeParameterDisplay(TypeParameterElement parameter) {
    final bound = parameter.bound;
    final name = parameter.name ?? '';
    if (bound == null) return name;
    return '$name extends ${bound.getDisplayString()}';
  }

  bool _hasInternalAnnotation(Element element) {
    for (final metadata in element.metadata.annotations) {
      final name = metadata.element?.displayName ?? '';
      if (name == 'internal' || name == 'ProtectedSDKInternal') {
        return true;
      }
    }
    return false;
  }

  /// Checks whether [element] carries the given [annotationName].
  /// Compares against the display name of the annotation's class.
  bool _hasApiAnnotation(Element element, String annotationName) {
    for (final metadata in element.metadata.annotations) {
      final name = metadata.element?.displayName ?? '';
      if (name == annotationName) {
        return true;
      }
    }
    return false;
  }
}
