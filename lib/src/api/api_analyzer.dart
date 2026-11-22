import 'dart:io';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:path/path.dart' as p;
import '../config/protector_config.dart';
import 'api_model.dart';

class ApiAnalyzer {
  final ProtectorConfig config;
  final String projectRoot;

  ApiAnalyzer({
    required this.config,
    required this.projectRoot,
  });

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
    final result = await session.getResolvedLibrary(p.canonicalize(entrypointPath));

    if (result is! ResolvedLibraryResult) {
      throw FormatException('Failed to resolve entrypoint library: $entrypointPath');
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

    // Include top-level elements of the entrypoint itself
    for (final unit in libElement.units) {
      exportedElements.addAll(unit.topLevelVariables);
      exportedElements.addAll(unit.functions);
      exportedElements.addAll(unit.classes);
      exportedElements.addAll(unit.enums);
      exportedElements.addAll(unit.extensions);
      exportedElements.addAll(unit.extensionTypes);
      exportedElements.addAll(unit.typeAliases);
    }

    // Include re-exported elements from export directives
    for (final exported in libElement.exportNamespace.definedNames.values) {
      exportedElements.add(exported);
    }

    for (final element in exportedElements) {
      final name = element.name ?? '';
      if (config.api.treatUnderscoreAsPrivate && name.startsWith('_')) {
        continue;
      }
      if (_hasInternalAnnotation(element)) {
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
      } else if (element is FunctionElement) {
        functions.add(_modelFunction(element));
      } else if (element is TopLevelVariableElement) {
        variables.add(_modelVariable(element));
      }
    }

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
    );

    return PublicApiPackage(
      name: config.name,
      libraries: [publicLib],
      publicImportUris: publicImportUris,
    );
  }

  PublicClass _modelClass(ClassElement cls) {
    final constructors = <PublicConstructor>[];
    final fields = <PublicField>[];
    final methods = <PublicMethod>[];

    for (final ctor in cls.constructors) {
      if (config.api.treatUnderscoreAsPrivate && ctor.name.startsWith('_')) continue;
      if (_hasInternalAnnotation(ctor)) continue;

      constructors.add(PublicConstructor(
        name: ctor.name,
        docComment: ctor.documentationComment,
        isFactory: ctor.isFactory,
        isConst: ctor.isConst,
        parameters: ctor.parameters.map(_modelParameter).toList(),
      ));
    }

    for (final field in cls.fields) {
      if (field.isSynthetic) continue; // Skip getter/setter synthetic fields
      if (config.api.treatUnderscoreAsPrivate && field.name.startsWith('_')) continue;
      if (_hasInternalAnnotation(field)) continue;

      fields.add(PublicField(
        name: field.name,
        type: field.type.getDisplayString(),
        docComment: field.documentationComment,
        isStatic: field.isStatic,
        isFinal: field.isFinal,
        isConst: field.isConst,
      ));
    }

    for (final method in cls.methods) {
      if (config.api.treatUnderscoreAsPrivate && method.name.startsWith('_')) continue;
      if (_hasInternalAnnotation(method)) continue;

      methods.add(PublicMethod(
        name: method.name,
        returnType: method.returnType.getDisplayString(),
        docComment: method.documentationComment,
        isStatic: method.isStatic,
        isOperator: method.isOperator,
        typeParameters: method.typeParameters.map((t) => t.getDisplayString()).toList(),
        parameters: method.parameters.map(_modelParameter).toList(),
      ));
    }

    // Include getters and setters
    for (final accessor in cls.accessors) {
      if (accessor.isSynthetic) continue;
      if (config.api.treatUnderscoreAsPrivate && accessor.name.startsWith('_')) continue;
      if (_hasInternalAnnotation(accessor)) continue;

      if (accessor.isGetter) {
        methods.add(PublicMethod(
          name: accessor.displayName,
          returnType: accessor.returnType.getDisplayString(),
          docComment: accessor.documentationComment,
          isStatic: accessor.isStatic,
          isGetter: true,
          parameters: const [],
        ));
      } else if (accessor.isSetter) {
        methods.add(PublicMethod(
          name: accessor.displayName,
          returnType: 'void',
          docComment: accessor.documentationComment,
          isStatic: accessor.isStatic,
          isSetter: true,
          parameters: accessor.parameters.map(_modelParameter).toList(),
        ));
      }
    }

    return PublicClass(
      name: cls.name,
      docComment: cls.documentationComment,
      isAbstract: cls.isAbstract,
      isSealed: cls.isSealed,
      isInterface: cls.isInterface,
      isMixinClass: cls.isMixinClass,
      typeParameters: cls.typeParameters.map((t) => t.getDisplayString()).toList(),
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
      name: e.name,
      docComment: e.documentationComment,
      constants: e.fields.where((f) => f.isEnumConstant).map((f) => f.name).toList(),
    );
  }

  PublicExtension _modelExtension(ExtensionElement ext) {
    final methods = ext.methods
        .where((m) => !(config.api.treatUnderscoreAsPrivate && m.name.startsWith('_')))
        .map((m) => PublicMethod(
              name: m.name,
              returnType: m.returnType.getDisplayString(),
              docComment: m.documentationComment,
              isStatic: m.isStatic,
              parameters: m.parameters.map(_modelParameter).toList(),
            ))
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
        .where((m) => !(config.api.treatUnderscoreAsPrivate && m.name.startsWith('_')))
        .map((m) => PublicMethod(
              name: m.name,
              returnType: m.returnType.getDisplayString(),
              docComment: m.documentationComment,
              isStatic: m.isStatic,
              parameters: m.parameters.map(_modelParameter).toList(),
            ))
        .toList();

    return PublicExtensionType(
      name: et.name,
      representationType: et.representation.type.getDisplayString(),
      docComment: et.documentationComment,
      methods: methods,
    );
  }

  PublicTypeDef _modelTypeDef(TypeAliasElement alias) {
    return PublicTypeDef(
      name: alias.name,
      definition: alias.aliasedType.getDisplayString(),
      docComment: alias.documentationComment,
    );
  }

  PublicTopLevelFunction _modelFunction(FunctionElement fn) {
    return PublicTopLevelFunction(
      name: fn.name,
      returnType: fn.returnType.getDisplayString(),
      docComment: fn.documentationComment,
      typeParameters: fn.typeParameters.map((t) => t.getDisplayString()).toList(),
      parameters: fn.parameters.map(_modelParameter).toList(),
    );
  }

  PublicTopLevelVariable _modelVariable(TopLevelVariableElement v) {
    return PublicTopLevelVariable(
      name: v.name,
      type: v.type.getDisplayString(),
      docComment: v.documentationComment,
      isConst: v.isConst,
      isFinal: v.isFinal,
    );
  }

  PublicParameter _modelParameter(ParameterElement p) {
    return PublicParameter(
      name: p.name,
      type: p.type.getDisplayString(),
      isNamed: p.isNamed,
      isRequired: p.isRequiredNamed,
      isPositional: p.isOptionalPositional,
      isInitializingFormal: p.isInitializingFormal,
      defaultValue: p.defaultValueCode,
    );
  }

  bool _hasInternalAnnotation(Element element) {
    for (final metadata in element.metadata) {
      final name = metadata.element?.displayName ?? '';
      if (name == 'internal' || name == 'ProtectedSDKInternal') {
        return true;
      }
    }
    return false;
  }
}
