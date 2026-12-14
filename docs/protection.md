# Kernel Protection Notes

- **Status:** Current vendor build + research notes
- **Environment:** Dart 3.14.0, Flutter 3.50.0
- **Related:** [CONSTRAINTS.md](../CONSTRAINTS.md), [feasibility.md](./feasibility.md)

---

## 1. What the Vendor Build Strips

The vendor build compiles the implementation with:

```text
--no-embed-source-text
--no-emit-debug-symbols
--no-experimental-emit-debug-metadata
--no-link-platform
```

Result:

- Dart source text and comments are not embedded in the `.dill`.
- The package contains public stubs and the kernel artifact; implementation source files are excluded.
- The build scans the kernel for the full contents of every vendor `.dart` file before publishing.
- Source file URIs, library URIs, member names, and string literals can remain.

This is the JAR/AAR model: source removal and compiled distribution, not cryptographic DRM.

### 1.1 What each party can see

| Party | What they receive | What they can inspect |
| --- | --- | --- |
| SDK consumer in the IDE | Public stubs from `dist/lib/` | Public method signatures, types, docs |
| SDK consumer on disk | Stubs, `.dill`, manifest, checksums | Kernel structure, names, strings, compiled logic |
| SDK consumer using kernel tools | The `.dill` | Kernel AST and decompilable structure |
| End user | The built AOT application | Native machine code, no separate `.dill` |
| Vendor | Original source + build toolchain | Everything |

So `processData(...)` appears to the consumer as a method signature in the stubs. Its implementation body is not in the consumer's source tree. It is inside the `.dill` and is therefore inspectable with kernel tooling.

---

## 2. What Remains in the Kernel

A `.dill` can still contain:

- absolute or package source URIs (for example `file:///.../lib/src/secret_logic.dart`);
- library and class names;
- method and field names;
- string literals;
- type metadata;
- source location metadata if debug emission is enabled.

Consumers therefore must not treat the kernel as unreadable. The security boundary is documented in [CONSTRAINTS.md](../CONSTRAINTS.md).

---

## 3. Kernel AST Symbol Renaming

The vendor build supports optional kernel AST symbol renaming:

```yaml
protection:
  rename_internal_symbols: true
```

or:

```bash
dart_sdk_protector build --rename-symbols
```

What it does:

- loads the compiled `.dill` with a vendored `package:kernel`;
- builds the public API keep set from the generated API metadata;
- renames internal classes, private members, and safe internal members in
  vendor libraries only;
- rewrites dynamic invocation names that refer to renamed members;
- recomputes kernel canonical names and serializes a new `.dill`;
- writes a map to `.dart_tool/dart_sdk_protector/symbol_map.json`.

The transformer skips:

- public API names;
- declarations in `dart:*` and dependency packages;
- members that override external interfaces;
- constructors, setters, operators, factories, enum constants, and external
  native members;
- string literals;
- source URIs and source text.

Current limits:

- not encryption;
- string literals remain inspectable;
- public API names cannot be renamed;
- kernel API compatibility is tied to the Dart SDK version;
- external interface and native symbol names must never be renamed.

The fixture verifies that `SecretLogic`, `heavyAlgorithm`, and `obfuscatedHash`
are renamed while `MySDK` and `processData` remain, and the consumer AOT pipeline
still succeeds. Details: [kernel-ast-transformer.md](./kernel-ast-transformer.md).

`gen_snapshot --obfuscate` remains a separate consumer-release step for the final
AOT application.

---

## 4. String-Literal Protection

String literals remain in the kernel and in the final AOT application. No string encryption is implemented.

Vendors must not embed long-lived secrets, private API keys, or server authorization secrets in the SDK. Sensitive authorization belongs on the vendor backend.

---

## 5. Debug Metadata

The build disables debug symbol and debug metadata emission. A kernel can still contain source URIs. Those URIs are references, not embedded source text, and are verified separately from source embedding.

`--obfuscate` and split-debug-info options remain the consumer's responsibility for the final application binary.

---

## 6. Build-Time Generated Outputs

Some dependencies generate files inside the package directory during a
consumer build. `flutter_scene`, for example, writes compiled material
artifacts to `flutter_scene_generated/` from its `hook/build.dart`.

Those files do not exist when the vendor package is built, so checksumming them
is impossible. Without a declaration, the consumer's strict verification fails:

```text
ERROR: Unrecorded file:
flutter_scene_generated/metal_desktop/material.materials...shaderbundle
```

Declare the output roots:

```yaml
protection:
  generated_paths:
    - flutter_scene_generated
```

The vendor build then:

- records the roots in `metadata/sdk_manifest.json` (`generated_paths`),
- records them in `metadata/checksums.json` (`generated_paths`),
- omits them from the checksummed file list,
- ignores them during strict verification.

The verifier requires both metadata files to agree and rejects a generated
path that is also checksummed.

Paths must be package-relative POSIX paths. Absolute paths, `..` segments, and
the reserved `lib/`, `metadata/`, and `kernel/` roots are rejected so generated
outputs cannot hide source, API metadata, or kernel tampering.

Generated outputs are intentionally not integrity-protected by the package
checksums. They are rebuilt by the consumer's toolchain from the dependency's
hook, and the hook itself is checksummed.

---

## 7. Recommended Next Steps

- Add an artifact integrity signature and pin the public key in consumer verification.
- Evaluate AOT `--obfuscate` in the consumer build shim and record the resulting obfuscation map if the vendor needs crash symbolication.
- Keep sensitive logic and entitlement decisions server-side.
