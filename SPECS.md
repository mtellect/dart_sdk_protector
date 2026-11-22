# Dart SDK Protector — Product and Technical Specification

- **Status:** Draft / implemented through Phase 4 (feasibility, API extraction, kernel packaging, consumer integration, licensing extensibility)
- **Document version:** 0.1.0
- **Date:** 2026-11-22
- **Environment studied:** Dart 3.14.0 stable, Flutter 3.50.0 stable (macOS arm64)
- **Repository state:** Phases 0–4 implemented; distribution and hardening next

---

## 1. Executive Summary

Dart SDK Protector is a toolchain for building, protecting, and distributing proprietary Dart/Flutter SDKs.

The vendor writes an SDK in Dart, declares the public API, and runs the protector CLI. The CLI produces a package that contains:

- generated public API stubs,
- a compiled Dart kernel artifact (`.dill`) containing the implementation,
- a manifest with compatibility, integrity, and distribution metadata,
- an optional build integration shim for consumers.

The consumer adds the package to a Flutter or Dart application and builds it with the generated shim. The shim combines the vendor's compiled kernel with the consumer's application before AOT compilation. The consumer never receives the vendor's original implementation source.

The closest native analogy is a JAR/AAR: a compiled intermediate artifact that can be inspected and decompiled, but is not source code. It is not equivalent to a native iOS framework. True independently linkable AOT Dart libraries require changes to the Dart compiler, VM, and/or Flutter engine.

This specification records the problem, research, decisions, architecture, constraints, and success criteria for the MVP and the longer-term path.

---

## 2. Problem Statement

Dart and Flutter package distribution is source-based.

When a vendor publishes a Dart package through pub.dev, a private registry, or a path/git dependency, the consumer receives the package's Dart source. This creates commercial and security problems for proprietary SDK vendors:

- proprietary algorithms and business logic are exposed;
- internal implementation details and architecture are visible;
- client-side licensing code can be inspected and modified;
- competitors can copy or reproduce functionality;
- vendors have limited control over how their SDK implementation is distributed.

Native SDK vendors have a familiar alternative:

| Platform | Common distribution format |
| --- | --- |
| Android | JAR, AAR |
| iOS/macOS | XCFramework, Framework |
| CocoaPods | source or binary frameworks |
| Dart/Flutter | Dart source packages |

The goal is to bring a comparable distribution model to Dart: a public interface for consumers and a vendor-controlled implementation artifact.

---

## 3. Goals

### 3.1 Primary goals

1. Let vendors write SDKs entirely in Dart.
2. Let vendors explicitly define the consumer-facing public API.
3. Compile and distribute the implementation without original source.
4. Allow consumers to use the SDK from normal Flutter/Dart applications.
5. Preserve the normal Flutter build and packaging pipeline as much as possible.
6. Support platform-specific native code when the SDK needs it, while keeping the Dart part protected.
7. Provide integrity and compatibility metadata.
8. Allow vendors to integrate their own licensing and entitlement system.
9. Be honest about the protection boundary and avoid security theater.

### 3.2 Secondary goals

- Work across Flutter mobile, desktop, and pure Dart targets where the compilation model allows it.
- Support multiple protected SDKs in one consumer application.
- Support private package registries.
- Provide a path toward stock `flutter build` support without a wrapper.
- Provide a research path toward independently linkable AOT Dart libraries.

### 3.3 Non-goals for the MVP

- A new Dart language or a Dart fork.
- A new Flutter engine.
- A custom Dart runtime.
- A replacement for pub.dev or a complete package registry.
- Automatic conversion of Android AAR/JAR into Dart.
- Automatic conversion of Swift/Objective-C frameworks into Dart.
- A complete anti-reverse-engineering or DRM solution.
- A mandatory licensing backend.
- Runtime loading of independently compiled AOT Dart libraries.
- Web support through the same kernel artifact.
- Guaranteed protection against a determined attacker with full device control.

---

## 4. Product Vision

### 4.1 Vendor workflow

```text
dart_sdk_protector init
# edit protector.yaml and the public API
dart_sdk_protector build
dart_sdk_protector verify
dart_sdk_protector publish
```

### 4.2 Consumer workflow

```text
dart_sdk_protector app init
# add the protected SDK dependency
dart_sdk_protector app build -- flutter build apk --release
```

The long-term target is for the consumer to use normal `flutter build` with no extra command. The MVP uses a generated shim because stock Flutter does not understand protected kernel packages.

### 4.3 Consumer code

```dart
import 'package:my_proprietary_sdk/my_sdk.dart';

final sdk = MySDK();
final result = await sdk.process('Hello');
```

The consumer should not need to know whether the implementation was compiled, stripped, or packaged separately.

---

## 5. Research Findings

This section records the technical facts that drive the decisions.

### 5.1 Dart compilation pipeline

A Dart/Flutter application is generally built in these stages:

```text
Dart source
    |
    v
frontend_server
    |
    v
Dart kernel (.dill)
    |
    v
gen_snapshot
    |
    v
AOT machine code
    |
    v
libapp.so / App.framework / application bundle
```

Flutter's tool invokes `frontend_server` to compile the application and its dependencies into a kernel file. In release/profile modes, Flutter then invokes `gen_snapshot` to produce AOT code.

Relevant installed tools:

- `frontend_server_aot.dart.snapshot`
- `gen_snapshot`
- `dartaotruntime`
- Flutter patched SDK: `flutter_patched_sdk` and `flutter_patched_sdk_product`

### 5.2 Dart kernel files (`.dill`)

Kernel is the compiler's intermediate representation.

Key properties:

- It is a binary, compiled representation.
- It can be generated without source text.
- It is not encrypted.
- It can be inspected and decompiled with kernel tooling.
- Identifiers, string literals, library URIs, and structure remain unless transformed.
- It is therefore analogous to JVM bytecode in a JAR, not to optimized native machine code.

The frontend server exposes `--no-embed-source-text`:

> Includes sources into generated dill file. Having sources allows to effectively use observatory to debug produced application, produces better stack traces on exceptions.

For protected distribution, this should be disabled.

`dart compile kernel` also exposes `--[no-]embed-sources`, but it targets the standard VM SDK. Flutter target compilation is better handled directly through `frontend_server` with the Flutter patched SDK.

### 5.3 Frontend server module options

The installed frontend server documents:

```text
--import-dill=<file.dill>[:module-name=name]
    Import libraries from existing dill file(s), optionally with an explicit
    module name.

--from-dill
    Read existing dill file instead of compiling from sources.

--[no-]incremental
--initialize-from-dill=<file.dill>
--assume-initialize-from-dill-up-to-date
--[no-]aot
--recorded-uses=<file>
--[no-]link-platform
--[no-]embed-source-text
--[no-]split-output-by-packages
--dynamic-interface=<yaml>
--dump-detailed-dynamic-interface=<file>
```

Observed compatibility constraints from the installed frontend server:

- `--import-dill` cannot be used with `--aot`.
- `--import-dill` cannot be used with `--incremental`.
- `--import-dill` cannot be used with `--initialize-from-dill`.
- `--import-dill` and `--platform` cannot both be given.
- `--from-dill` cannot be used with `--incremental`.
- `--split-output-by-packages` cannot be used with `--aot`.

These constraints shape the candidate build pipelines:

#### Candidate A: direct import during kernel compilation

```text
frontend_server --import-dill=sdk.dill --output-dill=app.dill ...
```

This is a normal kernel compile, not an AOT-mode compile. AOT code generation happens separately with `gen_snapshot`.

#### Candidate B: incremental initialization

```text
frontend_server --initialize-from-dill=sdk.dill --aot ...
```

Flutter currently sets `initializeFromDill` only for non-precompiled builds, so using it in AOT mode would require a shim or a Flutter tool change.

#### Candidate C: two-phase compilation

1. Combine application source and the imported SDK kernel without `--aot`.
2. Re-emit or AOT-process the combined kernel with `--from-dill` / `gen_snapshot`.

This preserves Flutter's downstream AOT packaging if the intermediate kernel is valid.

These candidates must be proven by the Phase 0 spike.

### 5.4 Flutter tool integration points

Flutter's tool has hidden options that are useful for a build shim:

- `--frontend-server-starter-path=<path>`: starts the frontend server from a Dart source file or kernel file instead of the bundled AOT snapshot.
- `--extra-front-end-options=<comma-separated flags>`: passes additional flags to the frontend server.
- `--initialize-from-dill=<path>`: initializes the resident compiler from a kernel file.
- `--assume-initialize-from-dill-up-to-date`: assumes the kernel file is current.

`--frontend-server-starter-path` is especially important. Flutter invokes it as:

```text
<engine-dart> <starter-path> <normal frontend server arguments>
```

A generated starter can proxy the frontend server protocol, add module artifacts, and preserve Flutter's normal Gradle/Xcode packaging.

However, stock Flutter does not read a protected package manifest or automatically import a `.dill`. A wrapper or a Flutter tool patch is required.

### 5.5 AOT snapshot loading

Flutter's embedder loads AOT data through `Dart_LoadELF`. The AOT data contains VM and isolate snapshot data/instructions for the application.

Deferred components and loading units are compiled as part of the same application compilation and are loaded by loading-unit ID. They are not independently compiled third-party libraries with a stable ABI.

There is no supported mechanism in the installed Dart/Flutter toolchain for a vendor to independently compile a Dart AOT library and have an existing application link it as a native shared library.

Any claim of true independent AOT library distribution requires:

- compiler support for cross-module AOT linking;
- stable or remappable class/object IDs;
- symbol resolution and relocation across snapshots;
- VM loading-unit support for external code;
- Flutter engine integration;
- a compatible package format.

This is a research track, not an MVP deliverable.

### 5.6 Native assets and build hooks

Dart/Flutter native assets can build and bundle native code (C/C++/Rust/etc.) through build hooks.

They cannot inject a separately compiled Dart kernel into the application's Dart compilation. Native assets are useful for SDKs that already contain native code, but they are not a substitute for a Dart kernel module format.

### 5.7 Web

Web builds use dart2js or dart2wasm. They do not consume `.dill` artifacts.

A future web protection strategy would need a separate artifact model:

- compiled JavaScript module with a generated API shim;
- WebAssembly module with an API shim;
- or compile-time composition inside the consumer build.

The MVP must explicitly report web as unsupported for kernel artifacts.

### 5.8 Pure Dart

Pure Dart VM/JIT and AOT applications can use the same frontend-server/kernel concepts, but stock `dart run` and `dart compile exe` do not expose a simple "import this protected module" workflow.

The protector can own a pure Dart build pipeline later. This is separate from the Flutter integration work.

### 5.9 Shorebird comparison

Shorebird is a useful reference for developer experience and toolchain strategy.

Similarities:

- It wraps the Flutter build with its own CLI.
- It maintains forked Flutter/Dart tooling.
- It validates that developers accept a custom build command for a powerful packaging capability.

Differences:

- Shorebird's product is over-the-air Dart code push.
- It ships a modified Flutter engine and a modified Dart SDK to load and interpret patched code, especially on iOS.
- Dart SDK Protector's MVP combines a vendor kernel at application build time. It does not load code at runtime.
- A wrapper is sufficient for the MVP build-time composition. An engine fork would only become necessary for runtime-loadable binary SDK artifacts.

Shorebird demonstrates both the opportunity and the cost: a wrapper is a reasonable MVP, while runtime loading requires deep toolchain investment.

---

## 6. Decisions and Rationale

### D-001: Use compiled kernel modules, not original source

**Decision:** The protected implementation is distributed as a `.dill` kernel module, not as original Dart source.

**Why:**

- It removes original implementation source from the consumer package.
- It is compatible with the Dart compiler pipeline.
- It is the closest practical equivalent to a JAR/AAR.
- It avoids building a custom runtime.
- It provides a path to build-time composition using frontend-server module support.

**Trade-off:**

- Kernel is decompilable.
- Names and strings can remain.
- It is not native machine code.
- Additional obfuscation and integrity work is required for stronger protection.

### D-002: Do not use source-to-source obfuscation as the primary strategy

**Decision:** Source obfuscation is not the chosen fallback.

**Why:**

- The product goal is native-like distribution.
- Obfuscated source still distributes source and still relies on the consumer's compiler.
- It is harder to guarantee semantic preservation.
- It does not create a binary-ish distribution artifact.

Source transformation may still be used later for optional additional protection, but it is not the core distribution format.

### D-003: Use a generated consumer build shim for the MVP

**Decision:** Consumers run `dart_sdk_protector app build` (or a generated `flutter`/`dart` shim) for the protected build.

**Why:**

- Stock Flutter cannot consume a `.dill` package today.
- A shim can use existing Flutter integration points without forking the engine.
- It preserves Flutter's Gradle/Xcode packaging.
- It is the fastest path to a working end-to-end proof.
- It mirrors the accepted DX pattern used by tools such as Shorebird.

**Trade-off:**

- It is not a stock `flutter build`.
- It must track Flutter frontend-server arguments and versions.
- Seamless stock support is a later Flutter tool patch/upstream track.

### D-004: Generate public API stubs and enforce an import allowlist

**Decision:** The consumer package exposes only generated public API stubs. The build shim enforces which `package:sdk/...` URIs the consumer may import.

**Why:**

- The analyzer and IDE should see only the public API.
- Internal library URIs in the kernel should not become part of the documented contract.
- A build-time check prevents accidental or casual imports of internal libraries.
- It does not prevent a determined attacker from inspecting the kernel.

### D-005: Keep licensing flexible and optional

**Decision:** Licensing is not a mandatory part of the protection pipeline. The tool provides integration points, an optional example, and documentation.

**Why:**

- Vendors have different business models and backends.
- Client-side license checks are not authoritative.
- A mandatory backend would slow the MVP and reduce adoption.
- The core product is SDK compilation, API separation, and distribution.

### D-006: Platform support is staged

**Decision:** Flutter AOT is the first target. Pure Dart and web are separate tracks.

**Why:**

- Flutter AOT is the highest-value commercial SDK case.
- The frontend-server module pipeline can be integrated into Flutter first.
- Web needs a different artifact format.
- Pure Dart needs a separate build wrapper.

### D-007: No engine fork for the MVP

**Decision:** Do not fork the Flutter engine for build-time kernel composition.

**Why:**

- The MVP does not load code at runtime.
- The required work is in the build pipeline and package format.
- Avoiding an engine fork keeps compatibility and maintenance cost manageable.
- An engine fork is only justified for runtime loading or deeper runtime protection.

### D-008: Be explicit about the protection boundary

**Decision:** The documentation must state that kernel modules provide JAR/AAR-level obscurity, not native-framework-level secrecy.

**Why:**

- Misrepresenting security leads to bad commercial decisions.
- Sensitive authorization must remain server-side.
- A determined attacker with the artifact can inspect it.
- The product still provides meaningful friction and source removal.

---

## 7. Proposed Architecture

```text
                  SDK VENDOR
                      |
                      v
              Dart SDK source project
                      |
                      v
              dart_sdk_protector CLI
                      |
        +-------------+-------------+
        |                           |
        v                           v
  Public API analyzer        Implementation compiler
        |                           |
        v                           v
  Public API stubs             Kernel module (.dill)
  API metadata                 Signature / checksum
        |                           |
        +-------------+-------------+
                      |
                      v
                SDK packager
                      |
                      v
           Protected SDK package
        lib/ + kernel/ + metadata/
                      |
                      v
              Private registry
                      |
                      v
             CONSUMER APP
                      |
                      v
          Generated build shim
                      |
        +-------------+-------------+
        |                           |
        v                           v
  Validate manifest           Invoke frontend server
  Check public imports        with imported kernel
        |                           |
        +-------------+-------------+
                      |
                      v
             Normal Flutter build
                      |
                      v
               AOT application
```

### 7.1 Components

1. **CLI**
   - `init`, `build`, `verify`, `publish`, `doctor`.
   - Consumer-side `app init`, `app build`.

2. **Configuration loader**
   - Reads `protector.yaml`.
   - Validates paths, targets, and public API rules.

3. **Public API analyzer**
   - Uses `package:analyzer`.
   - Resolves the SDK entrypoint and exports.
   - Builds a public API model.
   - Detects accidental internal exposure.
   - Generates stubs and `api.json`.

4. **Kernel compiler**
   - Compiles all implementation libraries to one or more `.dill` artifacts.
   - Uses the Flutter patched SDK and frontend server.
   - Disables source embedding.
   - Applies target-specific options.
   - Optionally strips or renames symbols later.

5. **Packager**
   - Writes the protected package layout.
   - Copies dependency metadata.
   - Generates manifest, checksums, and optional signatures.
   - Validates that private source is absent.

6. **Build integration shim**
   - Registers protected packages in the consumer project.
   - Validates versions and public imports.
   - Computes the frontend-server invocation.
   - Uses `--frontend-server-starter-path` or a two-phase compile.
   - Preserves Flutter's packaging steps.

7. **Licensing hooks (optional)**
   - Contract/interface for vendor-defined license checks.
   - Example client and local server.
   - No mandatory backend.

---

## 8. Protected Package Format

### 8.1 Proposed layout

```text
dist/my_proprietary_sdk/
├── lib/
│   └── my_sdk.dart                 # public API stubs only
├── kernel/
│   └── flutter/
│       └── my_sdk.dill             # compiled implementation
├── metadata/
│   ├── sdk_manifest.json
│   ├── api.json
│   └── checksums.json
├── pubspec.yaml
├── README.md
├── LICENSE
└── CHANGELOG.md
```

The exact kernel directory may later be split by target:

```text
kernel/
├── vm/
├── flutter/
└── web/           # future; not a dill
```

### 8.2 Manifest example

```json
{
  "schema_version": 1,
  "name": "my_proprietary_sdk",
  "version": "1.0.0",
  "description": "Protected SDK for example use",
  "format": "dart-kernel-module",
  "api_version": 1,
  "targets": ["flutter"],
  "dart_sdk": ">=3.14.0 <4.0.0",
  "flutter_sdk": ">=3.50.0",
  "artifacts": [
    {
      "target": "flutter",
      "type": "kernel",
      "path": "kernel/flutter/my_sdk.dill",
      "sha256": "...",
      "source_embedded": false
    }
  ],
  "public_api": {
    "path": "metadata/api.json",
    "hash": "..."
  },
  "dependencies": {
    "http": "^1.0.0"
  },
  "licensing": {
    "mode": "vendor-defined",
    "required_at_build": false
  },
  "signature": {
    "algorithm": "ed25519",
    "public_key_id": "vendor-key-1",
    "value": "..."
  }
}
```

### 8.3 Vendor configuration example

```yaml
name: my_proprietary_sdk
entrypoint: lib/my_sdk.dart
output: dist

api:
  include:
    - "lib/my_sdk.dart"
  exclude:
    - "lib/src/internal/**"
  annotation: ProtectedSDKPublic
  treat_underscore_as_private: true

protection:
  strategy: kernel
  embed_source_text: false
  strip_debug_metadata: true
  split_by_target: true
  include_all_implementation_libraries: true

compatibility:
  dart_sdk: ">=3.14.0 <4.0.0"
  flutter_sdk: ">=3.50.0"

distribution:
  format: protected
  publish_server: https://packages.example.com

licensing:
  mode: vendor-defined
  notes: "The SDK may call a vendor-provided license gate."
```

---

## 9. Public API Contract

The public API is the only consumer-facing contract.

### 9.1 Extraction rules

The analyzer should resolve:

- the configured entrypoint library;
- exported libraries and their namespaces;
- public classes, mixins, extensions, enums, typedefs, and extension types;
- constructors, factories, methods, operators, fields, getters, and setters;
- top-level functions and variables;
- generic parameters and bounds;
- default values;
- supertypes and implemented interfaces;
- annotations and documentation.

### 9.2 Visibility rules

An element is public if:

- its name does not start with `_`;
- it is not annotated as internal;
- it is reachable through the configured public entrypoint;
- it is not excluded by configuration.

### 9.3 Leak detection

The build must warn or fail when:

- a public signature references a private or internal type;
- a public class extends an internal class that is not representable in the stubs;
- an internal library is exported transitively;
- a public API depends on an unsupported target library;
- generated stubs cannot preserve the public type hierarchy.

### 9.4 Stub generation

Stubs preserve:

- library URIs;
- public names and signatures;
- public inheritance and mixins;
- documentation;
- annotations that are safe for consumers.

Stub bodies are intentionally non-functional (`throw UnimplementedError`) unless a build-safe representation is required. They exist for analyzer and IDE use; the runtime implementation comes from the kernel artifact when the shim is active.

If a consumer runs without the shim, the SDK should fail loudly rather than silently using stubs.

---

## 10. Build and Link Pipeline

### 10.1 Vendor build

1. Load `protector.yaml`.
2. Resolve the public API and generate stubs.
3. Generate an implementation compile entrypoint.
4. Invoke the frontend server with the Flutter patched SDK.
5. Produce a kernel with no embedded source text.
6. Compute checksums and optionally sign.
7. Assemble the protected package.
8. Validate that no original source or private library source leaked.

### 10.2 Consumer build

1. `app init` registers protected packages and writes a shim.
2. `app build` validates manifests, versions, hashes, and public imports.
3. The shim starts the frontend server with the protected kernel:
   - preferred: direct `--import-dill`;
   - if incompatible with the required AOT stage: two-phase compilation;
   - fallback: `--initialize-from-dill` only if validated.
4. The normal Flutter build continues through gen_snapshot and platform packaging.
5. The resulting app contains the SDK implementation but not the SDK source.

### 10.3 Candidate pipeline details to prove

Phase 0 must answer:

- Does `--import-dill` work with the Flutter target and the Flutter patched SDK?
- What happens when the consumer package also contains public stubs with the same library URIs?
- Can a duplicate-free module be produced with `module-name`?
- Can the combined kernel be fed to `gen_snapshot`?
- Does a `--frontend-server-starter-path` shim integrate cleanly with `flutter build`?
- Does the result run on a release device/emulator?
- What happens in debug/hot-reload mode?
- Can internal library imports be rejected without breaking valid builds?

### 10.4 Toolchain and Environment Discovery

The toolchain and generated build shims must never assume fixed installation paths (such as FVM paths, Homebrew, asdf, or hardcoded user home directories). All components must resolve paths dynamically:

1. **Flutter Engine and Tools:**
   - Detect `FLUTTER_ROOT` from `Platform.environment['FLUTTER_ROOT']`.
   - Inspect `--sdk-root` passed to the compiler to locate the engine artifact cache (`bin/cache/artifacts/engine/<host_platform>/`).
   - Traverse up from `Platform.resolvedExecutable` (`bin/cache/dart-sdk/bin/dart`).
   - Fall back to PATH discovery (`which flutter` / `where flutter`).
2. **Protected Package Resolution:**
   - Parse `--packages` argument (`.dart_tool/package_config.json`).
   - Dynamically resolve the `rootUri` for each protected package dependency.
   - Locate `metadata/sdk_manifest.json` and `kernel/<target>/<name>.dill` relative to the package root, ensuring compatibility across local path dependencies, Git dependencies, and hosted pub caches.

---

## 11. Security Model

### 11.1 What is protected

- Original Dart implementation source is not shipped.
- Internal implementation code is compiled into a kernel artifact.
- Public API stubs define the supported consumer surface.
- The build shim validates the artifact and version metadata.
- Optional signing detects tampering with the package.

### 11.2 What is not protected

- Kernel artifacts can be inspected and decompiled.
- Identifiers and string literals may remain unless transformed.
- A determined attacker can patch the consumer application.
- Client-side license checks can be bypassed.
- Native code inside the SDK follows native platform security rules.
- The system is not DRM and is not resistant to a fully compromised device.

### 11.3 Comparison to native formats

| Format | Compiled | Source included | Decompilable | Native machine code |
| --- | --- | --- | --- | --- |
| Dart source package | No | Yes | N/A | No |
| Dart kernel module | Yes | No (when stripped) | Yes | No |
| Android JAR/AAR | Yes | No | Yes (bytecode) | Partly |
| iOS framework | Yes | No | Reverse engineering required | Yes |

The kernel module is intended to provide JAR/AAR-level obscurity, not iOS-framework-level binary protection.

### 11.4 Integrity

- SHA-256 checksums for each artifact.
- Manifest hash or signature.
- Optional Ed25519 signing.
- The consumer shim verifies the manifest and artifacts before building.
- Runtime anti-tamper is optional and never authoritative.

### 11.5 Licensing

- The vendor chooses the licensing model.
- The tool may generate hooks or an interface.
- Sensitive authorization must be enforced by the vendor's backend.
- The example implementation must clearly state that client checks are advisory.

---

## 12. Platform Support Matrix

| Target | MVP | Distribution mechanism | Notes |
| --- | --- | --- | --- |
| Flutter Android | Yes | Kernel module + shim | Primary proof target |
| Flutter iOS | Later MVP phase | Kernel module + shim | Build-time composition; no runtime loading |
| Flutter macOS/Linux/Windows | Later MVP phase | Kernel module + shim | Same frontend-server model |
| Pure Dart AOT/executable | Separate track | Tool-owned compile pipeline | Not stock `dart compile exe` |
| Dart VM/JIT (`dart run`) | Limited | Custom launcher/frontend-server integration | Needs investigation |
| Web (dart2js) | No | Future JS module strategy | `.dill` is not consumed |
| Web (dart2wasm) | No | Future Wasm module strategy | `.dill` is not consumed |
| Runtime-loaded SDK artifact | Research | Dart VM/engine changes | Not MVP |

The manifest must declare the exact supported targets. The build shim must fail clearly if a protected package does not support the requested target.

---

## 13. Compatibility and Versioning

Protected kernel artifacts are sensitive to toolchain versions.

The manifest should capture:

- protector format version;
- Dart SDK constraint;
- Flutter SDK constraint;
- compilation target;
- package dependencies and constraints;
- public API version and hash;
- artifact checksum;
- optional signature.

The build shim should:

- reject incompatible Dart/Flutter versions;
- reject missing or mismatched artifacts;
- reject a public API hash mismatch when strict mode is enabled;
- print actionable diagnostics.

Kernel compatibility across Dart versions is not guaranteed. Vendors must rebuild protected packages for supported toolchain ranges.

---

## 14. Licensing Extensibility

Licensing is deliberately outside the core build path.

Possible modes:

- `none`: no licensing integration.
- `vendor-defined`: the SDK calls a vendor interface; the vendor supplies implementation and backend.
- `example`: a reference client/server exists for demonstration and tests.

Suggested contract:

```dart
abstract interface class LicenseGate {
  Future<void> initialize({required String licenseKey});
  Future<bool> isEntitled(String entitlement);
  Future<void> refresh();
}
```

The tool may generate the interface and documentation, but it should not force a network library, token format, or backend.

The example may include:

- signed entitlement tokens;
- expiration and offline grace;
- revocation checks;
- activation and device limits;
- a local reference server.

---

## 15. Developer Experience

### 15.1 Vendor commands

```text
dart_sdk_protector init
dart_sdk_protector build
dart_sdk_protector verify
dart_sdk_protector publish
dart_sdk_protector doctor
```

### 15.2 Consumer commands

```text
dart_sdk_protector app init
dart_sdk_protector app build -- flutter build apk --release
```

### 15.3 Failure behavior

The tool must fail clearly when:

- a public API leak is detected;
- the kernel compiler is unavailable or mismatched;
- a source file would be shipped in the protected package;
- the consumer imports a non-public SDK library;
- a manifest or artifact checksum fails;
- the target platform is unsupported;
- the Flutter version is incompatible with the artifact.

---

## 16. Success Criteria

The MVP is successful when an independent vendor can:

1. Write an SDK entirely in Dart.
2. Define its public API.
3. Build a distributable protected package.
4. Keep original implementation source out of the consumer package.
5. Integrate the package into an existing Flutter application.
6. Compile and run the application with the existing Flutter toolchain plus the generated shim.
7. Update and distribute new SDK versions without consumer rewrites.
8. Optionally integrate vendor-controlled licensing.

Technical acceptance:

- Public API stubs are generated and analyzable.
- The implementation is compiled to a kernel artifact.
- The artifact contains no embedded source text.
- A consumer release build succeeds on the primary target.
- The consumer cannot import internal libraries through the supported workflow.
- Manifest and checksum validation works.
- Tests and static analysis pass.

---

## 17. Risks and Open Questions

### 17.1 Technical risks

- `--import-dill` may not compose with Flutter's required AOT kernel stage.
- `--frontend-server-starter-path` may be too fragile across Flutter versions.
- Duplicate library URIs between stubs and imported kernels may require a custom build package config.
- Debug/hot-reload support may be difficult or impossible without source.
- Kernel artifacts may be larger than expected without AOT tree shaking.
- Tree shaking and icon/native-asset recorded uses may need special handling.
- iOS build integration may differ from Android.
- Pure Dart and web require separate strategies.
- Dependency version mismatches can break kernel imports.

### 17.2 Product risks

- Vendors may expect native-framework-level protection from a kernel artifact.
- Consumers may reject a custom build shim.
- A Flutter tool patch may be required for a seamless experience.
- Private registry support and package discovery need definition.
- Licensing expectations may exceed what client-side code can enforce.

### 17.3 Open questions

1. Does direct `--import-dill` work with the Flutter patched SDK in a real Flutter build?
2. What is the cleanest way to avoid stub/kernel URI conflicts?
3. Is a two-phase kernel/AOT pipeline stable enough for CI?
4. Which Flutter versions can the shim support?
5. Is a maintained Flutter tool patch acceptable for V2?
6. What is the web artifact strategy?
7. What is the pure Dart build/run strategy?
8. Which private registry should be targeted first?
9. Does the MVP need a generated license interface, or only documentation/examples?
10. What level of symbol renaming is required for V1.5?

---

## 18. Roadmap Summary

| Version | Capability |
| --- | --- |
| MVP | API extraction, kernel compilation, protected package, Flutter build shim, proof on one platform |
| V1 | Stable protected distribution, compatibility checks, signing, multiple targets |
| V1.5 | Kernel symbol renaming, stronger integrity, artifact hardening |
| V2 | Flutter tool support for protected kernel packages; stock-build-like experience |
| V3 | Research/prototype independently linkable AOT Dart libraries |
| V4 | SDK registry, licensing dashboard, commercial distribution platform |

---

## 19. Glossary

- **Vendor:** The SDK author or software vendor distributing a proprietary SDK.
- **Consumer:** The application developer using the protected SDK.
- **Public API:** The declarations consumers are allowed to use.
- **Internal implementation:** Code not part of the consumer contract.
- **Kernel / `.dill`:** Dart compiler intermediate representation.
- **Frontend server:** Dart compiler process used by Flutter to produce kernel files.
- **AOT:** Ahead-of-time compilation to native machine code.
- **Shim:** A generated build command or frontend-server starter that integrates protected artifacts into a consumer build.
- **Manifest:** JSON metadata describing the protected package, compatibility, hashes, and targets.
- **Stub:** Generated public API source used for analysis and IDE support.
- **JAR/AAR analogy:** Compiled but decompilable distribution artifact, not source and not native machine code.

---

## 20. References

Local toolchain inspected:

- Dart SDK 3.14.0
- Flutter 3.50.0
- `frontend_server_aot.dart.snapshot`
- `gen_snapshot`
- Flutter tool sources: `packages/flutter_tools/lib/src/compile.dart`, `packages/flutter_tools/lib/src/build_system/targets/common.dart`, `packages/flutter_tools/lib/src/runner/options/common_options.dart`
- Flutter engine sources for `Dart_LoadELF` and deferred loading units

External references:

- Shorebird architecture and code-push documentation: https://docs.shorebird.dev/
- Dart and Flutter documentation for compilation and native assets.
