# Vendored `package:kernel`

- Source: `https://github.com/dart-lang/sdk`, tag `3.14.0`, `pkg/kernel`
- License: BSD-style, see `LICENSE`
- Used by: `lib/src/protection/kernel_ast_symbol_renamer.dart`

Local changes for compatibility with the repository's analyzer 7 /
`_fe_analyzer_shared` 85 dependency:

- removed `test/`, `bin/`, and presubmit files;
- removed the unused `src/debug_helpers.dart` re-export and `testing/` helpers;
- backported `Variance` and `Importability` definitions from newer
  `_fe_analyzer_shared` versions.

Do not edit generated kernel sources without checking the Dart SDK version and
the kernel binary format. The kernel AST API is version-sensitive.
