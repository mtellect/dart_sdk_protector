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

## 3. Symbol Renaming Investigation

The installed frontend server does not expose a general-purpose kernel symbol-renaming flag.

- `gen_snapshot --obfuscate` renames identifiers when producing the final AOT application.
- That obfuscation happens in the consumer's release build, after the vendor kernel is linked.
- `--save-obfuscation-map` is a `gen_snapshot` option and is not a vendor-side kernel-protection step.
- The vendor build currently disables debug symbol emission, but it does not rename public or private kernel symbols.

Adding kernel-level renaming would require either:

1. a post-processing kernel transformer that rewrites private/internal symbols while preserving public API names; or
2. a Dart compiler/frontend-server feature.

This remains future hardening work. Public API names cannot be renamed because consumer source and stubs reference them.

---

## 4. String-Literal Protection

String literals remain in the kernel and in the final AOT application. No string encryption is implemented.

Vendors must not embed long-lived secrets, private API keys, or server authorization secrets in the SDK. Sensitive authorization belongs on the vendor backend.

---

## 5. Debug Metadata

The build disables debug symbol and debug metadata emission. A kernel can still contain source URIs. Those URIs are references, not embedded source text, and are verified separately from source embedding.

`--obfuscate` and split-debug-info options remain the consumer's responsibility for the final application binary.

---

## 6. Recommended Next Steps

- Add an optional kernel transformer for private symbol renaming.
- Add an artifact integrity signature and pin the public key in consumer verification.
- Evaluate AOT `--obfuscate` in the consumer build shim and record the resulting obfuscation map if the vendor needs crash symbolication.
- Keep sensitive logic and entitlement decisions server-side.
