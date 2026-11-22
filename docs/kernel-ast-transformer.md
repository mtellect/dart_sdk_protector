# Full Kernel AST Transformer

- **Status:** Implemented
- **Entry point:** `--rename-symbols` / `protection.rename_internal_symbols`
- **Goal:** safely rename private/internal kernel declarations without corrupting
  dependencies or public API names

---

## 1. Why an AST transformer

A byte-level renamer cannot safely distinguish a vendor declaration from a
dependency symbol with the same text, and it cannot update kernel references or
dynamic invocation names. The AST transformer operates on vendor libraries only:

- it renames declarations, not arbitrary bytes;
- it preserves public API names;
- it updates dynamic invocation names for renamed members;
- it recomputes canonical names before serialization;
- it does not modify dependency libraries.


## 1.1 Comparison to JAR/AAR/Xcode frameworks

This is a normal practice in other ecosystems, with different mechanisms.

| Ecosystem | Artifact | Comparable technique |
| --- | --- | --- |
| Java/JVM | JAR | ProGuard/R8: class/member renaming, repackaging, shrinking |
| Android | AAR / DEX | R8/D8, ProGuard rules, resource shrinking, optional string protection |
| iOS/macOS | XCFramework / Framework | Native machine code; symbol stripping, dead-code stripping, LTO, visibility controls |
| Dart/Flutter | `.dill` kernel | Kernel AST transformer: rename internal classes/members, preserve public keep rules |

The Dart kernel transformer is most similar to **ProGuard/R8**:

- public API names are “keep rules”;
- private/internal names are renamed;
- package/type structure may be rewritten;
- debug metadata can be removed;
- string literals require a separate pass and are not automatically secret.

An Xcode framework is different: it is already native machine code. Apple tooling strips
symbols and optimizes code, but it does not operate on a Dart-like AST.

## 2. Required library

Use `package:kernel` from the Dart SDK, pinned to the same Dart version as the
frontend server.

It is not intended for pub.dev and is not published as a stable package. Options:

1. Vendor the `pkg/kernel` sources into the tool (copied from the matching Dart
   SDK tag).
2. Use a git dependency pinned to the Dart SDK tag/commit.
3. Depend on a locally checked-out Dart SDK `pkg/kernel`.

For a product, vendor or pin it. The kernel AST API is version-sensitive.

## 3. Pipeline

```text
vendor .dill
    |
    v
loadComponentFromBinary
    |
    v
public/internal symbol model
    |
    v
rename private/internal declarations
    |
    v
clear renamed canonical names
    |
    v
BinaryPrinter -> transformed .dill
    |
    v
consumer two-phase AOT + gen_snapshot
```

Pseudo-code:

```dart
final component = loadComponentFromBinary(inputPath);
final publicNames = loadPublicNamesFromApiJson(...);

for (final library in component.libraries) {
  // Rename internal classes, procedures, fields, and constructors.
  // Skip public API names and externally overridden members.
}

component.computeCanonicalNames();

final sink = File(outputPath).openWrite();
BinaryPrinter(sink).writeComponentFile(component);
await sink.close();
```

## 4. Safety rules

Rename only when all are true:

- the declaration is not part of the public API;
- the declaration is not externally observable:
  - no override of a dependency interface;
  - no public class member exposed to consumers;
  - no enum constant used by `.name`;
- the name is unique enough in the component or references are rewritten
  consistently;
- the declaration is not required by a platform/native symbol convention.

Preserve:

- public class/type names;
- public constructor and named-parameter names;
- public methods, fields, getters, setters;
- overrides of external interfaces;
- entrypoint `main`;
- native/FFI symbol names.

## 5. Reference handling

Renaming AST declarations is not only a string-table edit.

- Update the declaration name.
- Remove the old canonical name from its parent.
- Clear the declaration reference's canonical name.
- Update dynamic invocation `Name` objects that refer to renamed members.
- Re-serialize with `BinaryPrinter`, which recomputes the link table.
- Verify by loading the output again and traversing references.

The safest implementation starts with class names and private procedures/fields,
then expands after round-trip tests pass.

## 6. String-literal protection

This is a separate problem. A literal can be encoded/encrypted, but the decoder
and key must exist in the kernel/app. That raises reverse-engineering effort; it
is not cryptographic security.

Recommended scope:

- first transform identifiers only;
- add optional literal encoding later;
- keep secrets and authoritative checks server-side.

Do not claim string protection makes the SDK secure against a determined
consumer.

## 7. Validation matrix

1. Load and re-serialize a kernel without changes; consumer build still works.
2. Rename internal class names only; public stubs and behavior unchanged.
3. Rename private members; consumer build and AOT succeed.
4. Rename internal non-private members not overriding external interfaces.
5. Verify public API names are unchanged.
6. Verify external interface dispatch (Flutter/dart:ui types) still works.
7. Run fixture consumer AOT and `gen_snapshot`.
8. Compare behavior before/after transformation.
9. Store the symbol map outside the distributed package.

## 8. Integration

After `KernelCompiler.compile`:

1. run transformer if `protection.rename_internal_symbols` is enabled;
2. write `symbol_map.json` to `.dart_tool/dart_sdk_protector/`;
3. recompute SHA-256 and size;
4. continue manifest, checksums, signing, packaging.

No consumer changes are required.

## 9. Implementation status

Implemented in `lib/src/protection/kernel_ast_symbol_renamer.dart` using the
vendored `package:kernel` at `third_party/kernel` (Dart SDK 3.14.0).

Current scope:

- internal class names;
- private fields and procedures;
- safe non-private members of internal classes with no external supertypes;
- top-level private fields and procedures;
- dynamic invocation name replacement for renamed members.

Not yet implemented:

- constructors, setters, operators, factories;
- enums;
- extension and extension-type declarations;
- string-literal encoding.

## 10. Risks

- Kernel AST API is unstable across Dart versions.
- External interface overrides are easy to break.
- Obfuscating names can affect stack traces and debugging.
- Reflection (`dart:mirrors`) is not supported in Flutter AOT, but should still be
  treated as unsafe.
- Native/FFI symbol names must never be renamed.
- Full string protection is not equivalent to encryption.

## 11. Recommendation

The AST transformer is now the default implementation for `--rename-symbols`.
It was validated with the fixture and a macOS Flutter consumer AOT build.

String-literal protection remains deferred. The decoder/key remain in the
client, so it raises effort but does not provide real secrecy. Server-side logic
is the stronger answer.

The JAR/AAR analogy is still valid: ProGuard/R8 is normal for release JAR/AAR,
but it is a hardening layer, not a guarantee. Xcode frameworks rely on native
compilation and symbol stripping instead; they do not use a Dart-like AST.
