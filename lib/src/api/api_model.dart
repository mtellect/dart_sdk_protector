/// Semantic model representing the extracted public API surface of an SDK.
class PublicApiPackage {
  final String name;
  final List<PublicLibrary> libraries;
  final Set<String> publicImportUris;

  /// Non-fatal analyzer warnings, such as an internal import that could not
  /// be mapped to a public library. Not serialized into `api.json`, so the
  /// public API hash stays stable.
  final List<String> warnings;

  PublicApiPackage({
    required this.name,
    required this.libraries,
    required this.publicImportUris,
    this.warnings = const [],
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'public_import_uris': publicImportUris.toList()..sort(),
      'libraries': libraries.map((l) => l.toJson()).toList(),
    };
  }
}

class PublicLibrary {
  final String uri;
  final String? docComment;
  final Set<String>? requiredImports;

  /// Library URI -> shown names for re-exported external declarations.
  final Map<String, Set<String>>? requiredExports;
  final List<PublicClass> classes;
  final List<PublicEnum> enums;
  final List<PublicExtension> extensions;
  final List<PublicExtensionType> extensionTypes;
  final List<PublicTypeDef> typeDefs;
  final List<PublicTopLevelFunction> functions;
  final List<PublicTopLevelVariable> variables;

  PublicLibrary({
    required this.uri,
    this.docComment,
    this.requiredImports,
    this.requiredExports,
    required this.classes,
    required this.enums,
    required this.extensions,
    required this.extensionTypes,
    required this.typeDefs,
    required this.functions,
    required this.variables,
  });

  Map<String, dynamic> toJson() {
    return {
      'uri': uri,
      if (docComment != null) 'doc': docComment,
      if (requiredImports != null && requiredImports!.isNotEmpty)
        'required_imports': (requiredImports!.toList()..sort()),
      if (requiredExports != null && requiredExports!.isNotEmpty)
        'required_exports': {
          for (final uri in (requiredExports!.keys.toList()..sort()))
            uri: (requiredExports![uri]!.toList()..sort()),
        },
      'classes': classes.map((c) => c.toJson()).toList(),
      'enums': enums.map((e) => e.toJson()).toList(),
      'extensions': extensions.map((e) => e.toJson()).toList(),
      'extension_types': extensionTypes.map((et) => et.toJson()).toList(),
      'type_defs': typeDefs.map((t) => t.toJson()).toList(),
      'functions': functions.map((f) => f.toJson()).toList(),
      'variables': variables.map((v) => v.toJson()).toList(),
    };
  }
}

class PublicClass {
  final String name;
  final String? docComment;
  final List<String> annotations;
  final bool isAbstract;
  final bool isSealed;
  final bool isInterface;
  final bool isMixinClass;
  final List<String> typeParameters;
  final String? superclass;
  final List<String> interfaces;
  final List<String> mixins;
  final List<PublicConstructor> constructors;
  final List<PublicField> fields;
  final List<PublicMethod> methods;

  PublicClass({
    required this.name,
    this.docComment,
    this.annotations = const [],
    this.isAbstract = false,
    this.isSealed = false,
    this.isInterface = false,
    this.isMixinClass = false,
    this.typeParameters = const [],
    this.superclass,
    this.interfaces = const [],
    this.mixins = const [],
    required this.constructors,
    required this.fields,
    required this.methods,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      if (docComment != null) 'doc': docComment,
      if (annotations.isNotEmpty) 'annotations': annotations,
      'is_abstract': isAbstract,
      'type_parameters': typeParameters,
      if (superclass != null) 'superclass': superclass,
      if (interfaces.isNotEmpty) 'interfaces': interfaces,
      if (mixins.isNotEmpty) 'mixins': mixins,
      'constructors': constructors.map((c) => c.toJson()).toList(),
      'fields': fields.map((f) => f.toJson()).toList(),
      'methods': methods.map((m) => m.toJson()).toList(),
    };
  }
}

class PublicConstructor {
  final String name; // empty for unnamed constructor
  final String? docComment;
  final List<String> annotations;
  final bool isFactory;
  final bool isConst;
  final List<PublicParameter> parameters;

  PublicConstructor({
    required this.name,
    this.docComment,
    this.annotations = const [],
    this.isFactory = false,
    this.isConst = false,
    required this.parameters,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'is_factory': isFactory,
      'is_const': isConst,
      if (annotations.isNotEmpty) 'annotations': annotations,
      'parameters': parameters.map((p) => p.toJson()).toList(),
    };
  }
}

class PublicField {
  final String name;
  final String type;
  final String? docComment;
  final List<String> annotations;
  final bool isStatic;
  final bool isFinal;
  final bool isConst;

  PublicField({
    required this.name,
    required this.type,
    this.docComment,
    this.annotations = const [],
    this.isStatic = false,
    this.isFinal = false,
    this.isConst = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'type': type,
      if (docComment != null) 'doc': docComment,
      if (annotations.isNotEmpty) 'annotations': annotations,
      'is_static': isStatic,
      'is_final': isFinal,
      'is_const': isConst,
    };
  }
}

class PublicMethod {
  final String name;
  final String returnType;
  final String? docComment;
  final List<String> annotations;
  final bool isStatic;
  final bool isOperator;
  final bool isGetter;
  final bool isSetter;
  final List<String> typeParameters;
  final List<PublicParameter> parameters;

  PublicMethod({
    required this.name,
    required this.returnType,
    this.docComment,
    this.annotations = const [],
    this.isStatic = false,
    this.isOperator = false,
    this.isGetter = false,
    this.isSetter = false,
    this.typeParameters = const [],
    required this.parameters,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'return_type': returnType,
      if (docComment != null) 'doc': docComment,
      if (annotations.isNotEmpty) 'annotations': annotations,
      'is_static': isStatic,
      'is_getter': isGetter,
      'is_setter': isSetter,
      'parameters': parameters.map((p) => p.toJson()).toList(),
    };
  }
}

class PublicParameter {
  final String name;
  final String type;
  final bool isNamed;
  final bool isRequired;
  final bool isPositional;
  final bool isInitializingFormal;
  final String? defaultValue;

  PublicParameter({
    required this.name,
    required this.type,
    this.isNamed = false,
    this.isRequired = false,
    this.isPositional = false,
    this.isInitializingFormal = false,
    this.defaultValue,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'type': type,
      'is_named': isNamed,
      'is_required': isRequired,
      'is_initializing_formal': isInitializingFormal,
      if (defaultValue != null) 'default_value': defaultValue,
    };
  }
}

class PublicEnum {
  final String name;
  final String? docComment;
  final List<String> annotations;
  final List<String> constants;
  final List<PublicField> fields;
  final List<PublicMethod> methods;

  PublicEnum({
    required this.name,
    this.docComment,
    this.annotations = const [],
    required this.constants,
    this.fields = const [],
    this.methods = const [],
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      if (docComment != null) 'doc': docComment,
      if (annotations.isNotEmpty) 'annotations': annotations,
      'fields': fields.map((f) => f.toJson()).toList(),
      'methods': methods.map((m) => m.toJson()).toList(),
    };
  }
}

class PublicExtension {
  final String name;
  final String onType;
  final String? docComment;
  final List<PublicMethod> methods;

  PublicExtension({
    required this.name,
    required this.onType,
    this.docComment,
    required this.methods,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'on_type': onType,
      'methods': methods.map((m) => m.toJson()).toList(),
    };
  }
}

class PublicExtensionType {
  final String name;
  final String representationType;
  final String? docComment;
  final List<PublicMethod> methods;

  PublicExtensionType({
    required this.name,
    required this.representationType,
    this.docComment,
    required this.methods,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'representation_type': representationType,
      'methods': methods.map((m) => m.toJson()).toList(),
    };
  }
}

class PublicTypeDef {
  final String name;
  final String definition;
  final String? docComment;

  PublicTypeDef({
    required this.name,
    required this.definition,
    this.docComment,
  });

  Map<String, dynamic> toJson() {
    return {'name': name, 'definition': definition};
  }
}

class PublicTopLevelFunction {
  final String name;
  final String returnType;
  final String? docComment;
  final List<String> typeParameters;
  final List<PublicParameter> parameters;

  PublicTopLevelFunction({
    required this.name,
    required this.returnType,
    this.docComment,
    this.typeParameters = const [],
    required this.parameters,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'return_type': returnType,
      'parameters': parameters.map((p) => p.toJson()).toList(),
    };
  }
}

class PublicTopLevelVariable {
  final String name;
  final String type;
  final String? docComment;
  final bool isConst;
  final bool isFinal;

  PublicTopLevelVariable({
    required this.name,
    required this.type,
    this.docComment,
    this.isConst = false,
    this.isFinal = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'type': type,
      'is_const': isConst,
      'is_final': isFinal,
    };
  }
}
