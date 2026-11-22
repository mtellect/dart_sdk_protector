# Full Kernel AST Transformer

- **Status:** Design / not implemented
- **Current fallback:** best-effort byte-level renaming (`--rename-symbols`)
- **Goal:** safely rename private/internal kernel declarations without corrupting
  dependencies or public API names

---

## 1. Why the current renamer is not enough

The current implementation uses same-length byte replacement in the kernel string
table. It is deliberately conservative:

- skips names that appear in dependency sources;
- skips names that are substrings of public/other names;
- skips names in directives or string literals;
- skips non-private members of classes with external supertypes.

That means it cannot rename many useful symbols, and it cannot reason about
kernel references. A full AST transformer removes those limitations.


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
component.computeCanonicalNames()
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
- Recompute canonical names after mutation.
- Ensure every `Reference`/`CanonicalName` resolves to the updated declaration.
- Re-serialize with `BinaryPrinter`.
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

## 9. Risks

- Kernel AST API is unstable across Dart versions.
- External interface overrides are easy to break.
- Obfuscating names can affect stack traces and debugging.
- Reflection (`dart:mirrors`) is not supported in Flutter AOT, but should still be
  treated as unsafe.
- Native/FFI symbol names must never be renamed.
- Full string protection is not equivalent to encryption.

## 10. Recommendation

Keep the current best-effort renamer for Beta 0.0.1.

Implement the full transformer as a separate hardening milestone:

1. no-op load/serialize spike;
2. class-name renaming;
3. private-member renaming;
4. safe internal member renaming;
5. optional literal encoding.

Do not ship the AST transformer until the full fixture and Flutter consumer AOT
tests pass.

### Is it overkill?

For Beta 0.0.1, yes — the full AST transformer is **not a launch blocker**.

- The source is already removed.
- The current renamer handles unique internal names.
- Consumer release builds can use `--obfuscate` / `--split-debug-info`.
- The Flutter patch and private-registry workflow are higher-value priorities.

A full transformer becomes worthwhile when:

- customers explicitly require stronger protection against SDK consumers with
  access to the `.dill`;
- the SDK contains high-value client-side algorithms that cannot move to a
  backend;
- the vendor is prepared to maintain a Dart-version-pinned kernel dependency.

String-literal protection is even lower priority. The decoder/key remain in the
client, so it raises effort but does not provide real secrecy. Server-side logic
is the stronger answer.

The JAR/AAR analogy is still valid: ProGuard/R8 is normal for release JAR/AAR,
but it is a hardening layer, not a guarantee. Xcode frameworks rely on native
compilation and symbol stripping instead; they do not use a Dart-like AST.
