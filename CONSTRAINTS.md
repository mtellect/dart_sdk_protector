# Dart SDK Protector — Technical & Operational Constraints

- **Document Version:** 1.0.0
- **Status:** Active / Normative
- **Last Updated:** 2026-11-22
- **Master Specification:** [SPECS.md](./SPECS.md)
- **Feasibility Report:** [docs/feasibility.md](./docs/feasibility.md)

---

## 1. Executive Overview

Dart SDK Protector establishes a distribution model for proprietary Dart/Flutter SDKs modeled on the native Android JAR/AAR pattern: **delivering compiled intermediate artifacts (`.dill`) accompanied by public API stubs rather than raw Dart source code.**

To maintain intellectual honesty, prevent security theater, and ensure sound engineering decisions, this document records the immutable technical realities, trade-offs, and operational boundaries of this toolchain.

---

## 2. Security & Obfuscation Boundary

### 2.1 The JAR/AAR Analogy vs. Native Frameworks / DRM
* **Source Removal, Not Cryptographic DRM:**
  Compiling Dart code into a kernel artifact (`.dill`) with `--no-embed-source-text` strips 100% of the raw Dart source text, comments, and private file hierarchies. The consumer does not receive source code.
* **Bytecode Inspection & Decompilation:**
  Like Java bytecode in a `.class` or Android DEX code, Dart kernel binaries represent an Abstract Syntax Tree (AST) intermediate representation. Anyone with the artifact can inspect the class structure, member names, and string literals using kernel dumping tools (`pkg/kernel`) or future Dart decompilers.
* **Native iOS Framework Comparison:**
  A `.dill` artifact is **not** equivalent to an iOS native dynamic framework (`.dylib` / `.framework` containing compiled Mach-O machine code). The transformation into native machine code occurs only *after* the consumer app compiles via `gen_snapshot`.

### 2.2 Licensing & Client-Side Secrets
* **Advisory Client Checks:**
  Any client-side license check, entitlement gate, or API key validation executed in Dart code on a client device is strictly **advisory**. A determined reverse engineer with device control can patch or bypass client-side conditional branches.
* **Server-Side Enforcement Requirement:**
  Sensitive business logic, high-value proprietary algorithms, or authorization checks that cannot tolerate any reverse engineering must be enforced on a vendor-controlled server backend.

### 2.3 Obfuscation Capabilities
* The vendor build strips source text and debug metadata.
* Optional kernel AST symbol renaming (`protection.rename_internal_symbols` or `--rename-symbols`) renames internal classes and private/internal members in vendor libraries. Public API names and external interfaces are preserved; dependency libraries, constructors, setters, operators, enums, and string literals are skipped.
* String literals remain inspectable in the `.dill` even with symbol renaming.
* The consumer can pass `--obfuscate` and `--split-debug-info` to Flutter's release build. `gen_snapshot` then renames symbols in the final AOT application.
* The full kernel AST transformer is implemented in the toolchain; see [docs/kernel-ast-transformer.md](./docs/kernel-ast-transformer.md).

---

## 3. Toolchain & Versioning Constraints

### 3.1 Kernel Format Version Sensitivity
* **No Long-Term Binary ABI:**
  Unlike Java `.class` files (which maintain backward compatibility across decades), the Dart Kernel binary format (`KernelFormatVersion`) is tightly coupled to the Dart compiler commit. It changes across minor (and occasionally patch) Dart releases.
* **SDK Lock-In:**
  A `.dill` compiled on Dart `3.14.0` cannot be consumed by a project running Dart `3.12.x` or `3.16.x`.
* **Vendor Mitigation (Matrix Builds):**
  Vendors distributing commercial protected SDKs must maintain a matrix build pipeline in CI, compiling and publishing versioned artifacts for each supported Flutter/Dart stable branch (e.g. Flutter 3.24.x, 3.27.x, 3.50.x).

### 3.2 Transitive & Diamond Dependencies
* When the vendor's SDK depends on a shared public package (e.g. `package:http ^1.2.0`), the AST inside the compiled `sdk.dill` binds to that package's canonical declarations.
* If a consumer application resolves a newer minor version of `package:http` (e.g. `1.3.0`), the Dart Common Front End (CFE) will generally merge non-breaking additions. However, breaking API changes in shared transitive dependencies will cause kernel linking errors.
* **Rule:** Vendors must keep public transitive dependencies to an absolute minimum, or shade/vendor them internally where possible.

---

## 4. Compilation Pipeline Constraints

### 4.1 Two-Phase Compilation Requirement
* Flutter's `frontend_server` enforces strict option compatibility:
  * `--import-dill` **cannot** be passed simultaneously with `--aot`.
  * Flutter release builds require `--aot` to generate the whole-program tree-shaken snapshot for `gen_snapshot`.
* **Consequence:** Single-pass compilation is impossible out of the box.
* **Resolution:** All release builds must use the validated **Two-Phase Pipeline**:
  1. *Modular Pass:* Compile consumer source against the imported vendor `.dill` without `--aot`.
  2. *Link Pass:* Concatenate components (`consumer.dill + sdk.dill`) and run `frontend_server --from-dill --aot --tfa --link-platform`.
  3. *Snapshot Pass:* Invoke `gen_snapshot`.

### 4.2 Web Target Limitation
* Flutter Web targets compile via `dart2js` or `dart2wasm`.
* Neither `dart2js` nor `dart2wasm` consume `.dill` kernel artifacts.
* **Consequence:** Dart SDK Protector kernel artifacts **do not support Flutter Web**.
* Web support requires an entirely separate distribution strategy (e.g. compiled minified JS modules or pre-compiled Wasm modules with JS interop stubs).

---

## 5. Developer Experience & Debug Constraints

### 5.1 Debug Mode & Hot Reload Conflict
* During local development (`flutter run`), Flutter runs the Dart VM in JIT mode with an incremental compiler (`--incremental`).
* `frontend_server` explicitly disallows `--import-dill` when running in `--incremental` mode.
* **Consequence:** A consumer application cannot use `--import-dill` directly during standard Hot Reload development cycles.
* **Phase 3 status:** Debug/incremental protected builds are explicitly rejected by the starter with a clear message. Release/profile AOT builds are the supported protected workflow.
* **Supported Workarounds:**
  1. *Development Source Mock:* The vendor provides an optional, un-obfuscated development/mock implementation package for consumer testing during rapid UI iteration, enforcing protected binary builds on CI and release environments.
  2. *Future debug artifact:* A vendor-approved debug artifact can be designed in a later phase if hot reload support is required.

---

## 6. Build System & CI Integration Constraints

### 6.1 Native CI Invocations (Xcode & Gradle)
* In standard enterprise workflows, native builds are often triggered directly without the Flutter CLI:
  * iOS: `xcodebuild` invoking `flutter assemble` inside Xcode build phases.
  * Android: `./gradlew assembleRelease` invoking the Flutter Gradle Plugin.
* If the consumer uses only a manual CLI wrapper (`dart_sdk_protector app build`), running Xcode or Gradle directly will bypass the shim and result in runtime `UnimplementedError` crashes.
* **Requirement:** The consumer integration shim must hook into the build process through standard Flutter configuration points (such as `FRONTEND_SERVER_STARTER_PATH` environment variables or Gradle/Xcode script phases).

---

## 7. Constraint Summary Matrix

| Category | Constraint | Impact | Mitigation / Strategy |
| :--- | :--- | :--- | :--- |
| **Security** | Bytecode decompilability | Algorithms hidden, but signatures/strings inspectable | Avoid storing raw keys; use optional kernel symbol renaming and `gen_snapshot --obfuscate`; strings remain inspectable. |
| **Security** | Advisory client checks | Client-side license gates can be patched by attackers | Critical authorizations must be verified server-side. |
| **Toolchain** | Kernel format versioning | `.dill` binary incompatibilities across Dart versions | Vendor must build artifact matrices per supported Dart SDK. |
| **Toolchain** | Transitive dependency drift | Incompatible major versions of shared packages break linking | Vendor minimizes external public package dependencies. |
| **Compiler** | Mutual exclusivity of `--import-dill` and `--aot` | Single-pass release compilation fails | Use validated two-phase compilation pipeline. |
| **Platforms** | Flutter Web incompatibility | `.dill` cannot be consumed by `dart2js` or `dart2wasm` | Explicitly marked unsupported; separate Web strategy needed. |
| **Workflow** | Hot Reload with `--incremental` | Incremental compiler disallows `--import-dill` | Debug/incremental is explicitly rejected; use release/profile or a vendor debug mock artifact. |
| **CI/CD** | Direct Xcode/Gradle builds | Direct native builds bypass CLI wrapper | Set the Gradle property or `FRONTEND_SERVER_STARTER_PATH`; use the proposed Flutter tool patch for stock builds. |

---

## 8. Implementation Status

This section maps every normative constraint to the current implementation or accepted mitigation.

| Constraint | Status | Where addressed | Remaining action |
| :--- | :--- | :--- | :--- |
| Source text removal | Implemented | `--no-embed-source-text`; source-content scan in `build` | Keep source-embedding opt-in prohibited in production |
| Kernel decompilability | Accepted | Security model and [docs/protection.md](./docs/protection.md) | Do not claim native-framework secrecy |
| Client-side licensing is advisory | Implemented/documented | `LicenseGate` contract; [docs/licensing.md](./docs/licensing.md) | Enforce sensitive checks server-side |
| Symbol renaming | Implemented | Optional `--rename-symbols`; kernel AST, public API keep set | String-literal protection |
| Kernel version lock-in | Implemented | Manifest Dart/Flutter constraints; compatibility checks | Vendor CI matrix across supported Flutter versions |
| Transitive dependency drift | Implemented | Publish preflight lock checks; consumer resolver checks | Minimize public dependencies; test dependency upgrades |
| `--import-dill` / `--aot` incompatibility | Implemented | Two-phase starter in `app build` | Keep tested against new Flutter releases |
| Web incompatibility | Accepted | `app build` rejects web; [docs/web-strategy.md](./docs/web-strategy.md) | Separate JS/Wasm artifact track |
| Debug/hot-reload incompatibility | Accepted | Starter rejects incremental builds; [docs/consumer-integration.md](./docs/consumer-integration.md) | Vendor debug mock or future debug artifact |
| Direct Xcode/Gradle builds | Mitigated | Gradle property and `FRONTEND_SERVER_STARTER_PATH` wiring; [docs/consumer-integration.md](./docs/consumer-integration.md) | Upstream Flutter tool patch (`tool/patches/`) |

### 8.1 Consumer release hardening

Use Flutter's release obfuscation in addition to kernel protection:

```bash
dart_sdk_protector app build -- \
  flutter build apk --release --obfuscate \
  --split-debug-info=build/symbols
```

Keep the obfuscation map private for crash symbolication. Obfuscation is not encryption and does not make client-side licensing authoritative.

### 8.2 Version matrix

Vendors should rebuild protected artifacts for each supported Flutter/Dart stable version. The manifest constraints cause `app build` to fail clearly on a mismatch. See [docs/versioning.md](./docs/versioning.md).

### 8.3 Direct native builds

When bypassing `dart_sdk_protector app build`, set:

- Android: `-Pfrontend-server-starter-path=/abs/path/frontend_server_starter.dart`;
- Xcode: `FRONTEND_SERVER_STARTER_PATH=/abs/path/frontend_server_starter.dart`.

Both are documented in [docs/consumer-integration.md](./docs/consumer-integration.md).
