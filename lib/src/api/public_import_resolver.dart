import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// One `export` directive in a potential public library.
class _ExportDirective {
  final String uri;
  final Set<String>? show;
  final Set<String> hide;

  const _ExportDirective(this.uri, this.show, this.hide);

  /// Returns the subset of [symbols] that this directive exports.
  Set<String> allowedSymbols(Set<String> symbols) {
    final allowed = <String>{};
    for (final symbol in symbols) {
      if (symbol.isEmpty) {
        // An untyped reference cannot be proved to be covered by a partial
        // export, so keep the original import unless the export is open.
        if (show != null || hide.isNotEmpty) return const {};
        allowed.add(symbol);
        continue;
      }
      if (show != null && !show!.contains(symbol)) continue;
      if (hide.contains(symbol)) continue;
      allowed.add(symbol);
    }
    return allowed;
  }
}

class _Candidate {
  final String uri;
  final File file;

  const _Candidate(this.uri, this.file);
}

class _ResolvedPackage {
  final String name;
  final Directory root;
  final String packageUri;

  const _ResolvedPackage({
    required this.name,
    required this.root,
    required this.packageUri,
  });
}

/// Maps `package:<pkg>/src/...` import URIs to public libraries that export
/// the same symbols.
///
/// Generated public stubs only need a library that exposes the referenced
/// types. Vendors often use a type through a public barrel such as
/// `package:camera/camera.dart`, while the analyzer reports the defining
/// library (`package:camera/src/camera_controller.dart`). Importing the
/// `src/` path works until the dependency rearranges its internals.
///
/// Resolution is best-effort and offline: it reads the vendor project's
/// `.dart_tool/package_config.json`, scans the dependency's public `lib/`
/// libraries (skipping `src/`), and follows direct and transitive `export`
/// directives, including `show`/`hide` combinators. If no public library
/// provably covers the symbols, the caller keeps the original URI and emits a
/// warning.
class PublicImportResolver {
  static final RegExp _exportPattern = RegExp(
    r'''export\s+(['"])([^'"]+)\1([^;]*);''',
    multiLine: true,
  );
  static final RegExp _lineComment = RegExp(r'//.*');
  static final RegExp _blockComment = RegExp(r'/\*[\s\S]*?\*/');
  static final RegExp _identifier = RegExp(r'[A-Za-z_$][A-Za-z0-9_$]*');

  final Map<String, _ResolvedPackage> _packages;
  final Map<String, List<_ExportDirective>> _exportsByPath = {};
  final Map<String, String?> _cache = {};

  PublicImportResolver({required String projectRoot})
    : _packages = _loadPackages(projectRoot);

  /// Returns a public library URI for [internalUri] if it exports every name
  /// in [symbols], otherwise `null`.
  String? resolve(String internalUri, Set<String> symbols) {
    final split = _splitPackageUri(internalUri);
    if (split == null) return null;
    final packageName = split.$1;
    final packagePath = split.$2;
    if (!_isInternalPath(packagePath)) return null;

    final package = _packages[packageName];
    if (package == null) return null;

    final key = '$internalUri|${(symbols.toList()..sort()).join(',')}';
    if (_cache.containsKey(key)) return _cache[key];

    final candidates = _candidatesFor(package);
    _Candidate? best;
    for (final candidate in candidates) {
      if (!_covers(
        candidate.file,
        candidate.uri,
        internalUri,
        symbols,
        package,
        <String>{},
      )) {
        continue;
      }
      if (best == null || _isBetter(candidate.uri, best.uri, packageName)) {
        best = candidate;
      }
    }

    final resolved = best?.uri;
    _cache[key] = resolved;
    return resolved;
  }

  /// Returns true when [file] transitively exports every symbol in [required]
  /// from [targetUri].
  bool _covers(
    File file,
    String libraryUri,
    String targetUri,
    Set<String> required,
    _ResolvedPackage package,
    Set<String> visited,
  ) {
    final visitKey = '$libraryUri|${(required.toList()..sort()).join(',')}';
    if (!visited.add(visitKey)) return false;

    for (final directive in _exportsOf(file, libraryUri)) {
      final allowed = directive.allowedSymbols(required);
      if (allowed.length != required.length) continue;

      if (directive.uri == targetUri) return true;

      final nested = _fileForPackageUri(package, directive.uri);
      if (nested == null) continue;
      if (_covers(
        nested.file,
        nested.uri,
        targetUri,
        allowed,
        package,
        visited,
      )) {
        return true;
      }
    }

    return false;
  }

  static bool _isInternalPath(String path) {
    return path.startsWith('src/') || path.contains('/src/');
  }

  static (String, String)? _splitPackageUri(String uri) {
    if (!uri.startsWith('package:')) return null;
    final rest = uri.substring('package:'.length);
    final slash = rest.indexOf('/');
    if (slash <= 0 || slash == rest.length - 1) return null;
    return (rest.substring(0, slash), rest.substring(slash + 1));
  }

  List<_Candidate> _candidatesFor(_ResolvedPackage package) {
    final libDir = Directory(p.join(package.root.path, package.packageUri));
    if (!libDir.existsSync()) return const [];

    final relativePaths = <String>[];
    _collectPublicLibraries(libDir, '', relativePaths);
    relativePaths.sort();

    return [
      for (final relativePath in relativePaths)
        _Candidate(
          'package:${package.name}/${p.posix.joinAll(relativePath.split('/'))}',
          File(p.join(libDir.path, p.joinAll(relativePath.split('/')))),
        ),
    ];
  }

  void _collectPublicLibraries(
    Directory directory,
    String prefix,
    List<String> output,
  ) {
    for (final entity in directory.listSync()) {
      final name = p.basename(entity.path);
      if (entity is Directory) {
        if (name == 'src' || name.startsWith('.')) continue;
        _collectPublicLibraries(
          entity,
          prefix.isEmpty ? name : '$prefix/$name',
          output,
        );
      } else if (entity is File && name.endsWith('.dart')) {
        output.add(prefix.isEmpty ? name : '$prefix/$name');
      }
    }
  }

  List<_ExportDirective> _exportsOf(File file, String libraryUri) {
    final cached = _exportsByPath[file.path];
    if (cached != null) return cached;

    final text = file.readAsStringSync();
    final cleaned = text
        .replaceAll(_blockComment, '')
        .replaceAll(_lineComment, '');
    final exports = <_ExportDirective>[];
    for (final match in _exportPattern.allMatches(cleaned)) {
      final uri = _resolveExportUri(
        libraryUri: libraryUri,
        exportUri: match.group(2)!,
      );
      if (uri == null) continue;
      final clause = match.group(3) ?? '';
      final combinators = _parseCombinators(clause);
      exports.add(_ExportDirective(uri, combinators.$1, combinators.$2));
    }

    _exportsByPath[file.path] = exports;
    return exports;
  }

  static String? _resolveExportUri({
    required String libraryUri,
    required String exportUri,
  }) {
    if (exportUri.startsWith('package:')) return exportUri;
    if (exportUri.startsWith('dart:')) return null;

    final split = _splitPackageUri(libraryUri);
    if (split == null) return null;
    final (packageName, libraryPath) = split;
    final normalized = p.posix.normalize(
      p.posix.join(p.posix.dirname(libraryPath), exportUri),
    );
    if (normalized.startsWith('../') || normalized == '..') return null;
    return 'package:$packageName/$normalized';
  }

  static (Set<String>?, Set<String>) _parseCombinators(String clause) {
    Set<String>? show;
    final hide = <String>{};
    String? current;
    for (final token in clause.split(RegExp(r'[\s,]+'))) {
      if (token.isEmpty) continue;
      if (token == 'show') {
        current = 'show';
        show ??= <String>{};
      } else if (token == 'hide') {
        current = 'hide';
      } else if (current == 'show') {
        if (_identifier.hasMatch(token)) show!.add(token);
      } else if (current == 'hide') {
        if (_identifier.hasMatch(token)) hide.add(token);
      }
    }
    return (show, hide);
  }

  /// Finds the file behind a `package:` URI when it belongs to [package].
  ({File file, String uri})? _fileForPackageUri(
    _ResolvedPackage package,
    String uri,
  ) {
    final split = _splitPackageUri(uri);
    if (split == null) return null;
    final (packageName, packagePath) = split;
    if (packageName != package.name) return null;
    final normalized = p.posix.normalize(packagePath);
    if (normalized.startsWith('../') || normalized == '..') return null;
    final file = File(
      p.join(
        package.root.path,
        package.packageUri,
        p.joinAll(normalized.split('/')),
      ),
    );
    if (!file.existsSync()) return null;
    return (file: file, uri: uri);
  }

  static bool _isBetter(String candidate, String current, String packageName) {
    final rootUri = 'package:$packageName/$packageName.dart';
    final candidateIsRoot = candidate == rootUri;
    final currentIsRoot = current == rootUri;
    if (candidateIsRoot != currentIsRoot) return candidateIsRoot;
    if (candidate.length != current.length) {
      return candidate.length < current.length;
    }
    return candidate.compareTo(current) < 0;
  }

  static Map<String, _ResolvedPackage> _loadPackages(String projectRoot) {
    final configFile = File(
      p.join(projectRoot, '.dart_tool', 'package_config.json'),
    );
    if (!configFile.existsSync()) return const {};

    try {
      final decoded = jsonDecode(configFile.readAsStringSync());
      if (decoded is! Map) return const {};
      final rawPackages = decoded['packages'];
      if (rawPackages is! List) return const {};

      final configDir = configFile.parent.path;
      final packages = <String, _ResolvedPackage>{};
      for (final raw in rawPackages) {
        if (raw is! Map) continue;
        final name = raw['name'];
        final rootUri = raw['rootUri'];
        if (name is! String || rootUri is! String) continue;
        final rootPath = _resolvePackageRoot(configDir, rootUri);
        if (rootPath == null) continue;
        final packageUri = raw['packageUri'] is String
            ? raw['packageUri'] as String
            : 'lib/';
        packages[name] = _ResolvedPackage(
          name: name,
          root: Directory(rootPath),
          packageUri: packageUri,
        );
      }
      return packages;
    } catch (_) {
      return const {};
    }
  }

  static String? _resolvePackageRoot(String configDir, String rootUri) {
    final uri = Uri.tryParse(rootUri);
    if (uri == null) return null;
    if (uri.scheme == 'file') {
      try {
        return uri.toFilePath();
      } catch (_) {
        return null;
      }
    }
    if (uri.hasScheme && uri.scheme.isNotEmpty) return null;
    final path = uri.path.isEmpty ? rootUri : uri.path;
    return p.normalize(p.join(configDir, Uri.decodeComponent(path)));
  }
}
