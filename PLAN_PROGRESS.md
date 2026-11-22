# Dart SDK Protector — Plan Progress

- **Status:** Phase 0, Phase 1 & Phase 2 Completed; Phase 3 Next
- **Last Updated:** 2026-11-22
- **Master Specification:** [SPECS.md](./SPECS.md)
- **Detailed Milestones & Architecture:** [PLANS.md](./PLANS.md)
- **Technical & Operational Constraints:** [CONSTRAINTS.md](./CONSTRAINTS.md)
- **Feasibility Report:** [docs/feasibility.md](./docs/feasibility.md)

---

## Milestone Status Overview

| Milestone | Title | Status | Notes / Progress |
| :--- | :--- | :---: | :--- |
| **M0** | Feasibility Spike | **DONE** | Gates 0A-0D passed. Source stripping, kernel concatenation, AOT TFA, and `gen_snapshot` validated. |
| **M1** | Public API Extraction | **DONE** | Analyzer CLI, stub generator, leak detection, `api.json` metadata, 11/11 tests passing. |
| **M2** | Protected Package Packaging | **DONE** | `build` command, dist layout, manifest, checksums, Ed25519 signing, compatibility checks, `verify` and `keygen` commands. 36 tests passing. |
| **M3** | Consumer Integration | **PENDING** | `app init` / `app build` and frontend server starter shim. |
| **M4** | Distribution & Integrity | **PENDING** | Package verification, Ed25519 signing, and private registry support. |
| **M5** | Optional Licensing Example | **PENDING** | Vendor license contract and advisory token gate. |
| **M6** | Seamless Toolchain | **PENDING** | Flutter tool patch / upstream exploration. |

---

## Detailed Progress by Phase

### Phase 0 — Feasibility Spike
- [x] **3.1 Environment baseline:** Dart 3.14.0, Flutter 3.50.0, patched SDKs, and build tools located.
- [x] **3.2 Kernel compilation spike:** Minimal vendor SDK built and compiled to `my_sdk.dill` with source text stripped.
- [x] **3.3 Consumer import spike:** Stubs and modular kernel concatenated; verified execution on Dart VM.
- [x] **3.4 AOT spike:** Two-phase compilation validated; `gen_snapshot` produced `App.dylib` (Mach-O) and `libapp.so` (ELF).
- [x] **3.5 Flutter integration spike:** Starter proxy script verified with Flutter commands.
- [x] **3.6 Security & leak spike:** Zero source text leakage verified in kernel binary.
- [x] **3.7 Deliverables & Exit Gates:** All gates (0A, 0B, 0C, 0D) PASSED. Documented in [docs/feasibility.md](./docs/feasibility.md).

---

### Phase 1 — Public API Extraction
- [x] **4.1 Project foundation:**
  - Root `pubspec.yaml` configured with `analyzer: ^7.0.0`, `args`, `dart_style`, `crypto`, `cryptography`, `pub_semver`, `yaml`, `lints`, `test`.
  - Configured `analysis_options.yaml`.
  - Created `bin/dart_sdk_protector.dart` and `lib/src/cli/command_runner.dart`.
  - Command dispatch, logging (`Logger` with normal/verbose modes), and exit code handling implemented.
- [x] **4.2 Configuration:**
  - Defined `protector.yaml` schema in `lib/src/config/protector_config.dart`.
  - Parses and validates name, entrypoint, output, api rules, protection options, compatibility, distribution, licensing.
  - Implemented `dart_sdk_protector init` command generating starter `protector.yaml`.
- [x] **4.3 Analyzer model:**
  - Implemented `ApiAnalyzer` in `lib/src/api/api_analyzer.dart` utilizing `AnalysisContextCollection`.
  - Traverses exported namespaces and models classes, constructors, methods, parameters, enums, extensions, extension types, typedefs, functions, and variables.
  - Supports `treat_underscore_as_private` and `@internal` exclusion.
- [x] **4.4 Leak detection:**
  - Implemented `LeakDetector` in `lib/src/api/leak_detector.dart`.
  - Detects private/internal types in method return types, parameters, fields, and inheritance hierarchies.
- [x] **4.5 Stub generation:**
  - Implemented `StubGenerator` in `lib/src/api/stub_generator.dart` using `DartFormatter`.
  - Preserves initializing formals (`this.param`) for const constructors, late final fields, and non-functional bodies (`throw UnimplementedError('Protected SDK stub')`).
  - Stubs pass `dart analyze` with zero warnings/errors.
- [x] **4.6 API metadata:**
  - Implemented `ApiMetadata` in `lib/src/api/api_metadata.dart`.
  - Generates `api.json` with canonical SHA-256 API hash and `public_import_allowlist`.
- [x] **4.7 Tests:**
  - 11 unit and integration tests passing in `test/config/`, `test/api/`, and `test/cli/`.
- [x] **4.8 Deliverables:**
  - Working `dart_sdk_protector init`, `doctor`, and `analyze` commands.
  - `dart analyze`: No issues found.
  - `dart test`: All tests passed.

---

### Phase 2 — Kernel Compilation and Packaging
- [x] **5.1 Compiler integration:**
  - `KernelCompiler` compiles the vendor implementation via the Flutter frontend server.
  - Synthetic package-URI entrypoint generation and cleanup.
  - Source text stripping, debug metadata disabling, and `--no-link-platform`.
  - Toolchain/artifact discovery and version metadata.
  - Kernel hash, byte size, and compiler diagnostics captured.
- [x] **5.2 Protection options:**
  - Source text is stripped and verified by scanning the kernel for complete source-file contents.
  - Debug symbols and debug metadata are disabled.
  - Kernel symbol renaming and string-literal protection investigated; documented in [docs/protection.md](./docs/protection.md).
- [x] **5.3 Package assembly:**
  - Atomic staging directory and dist replacement.
  - Public stubs, kernel artifact, manifest, API metadata, checksums, pubspec, and docs.
  - Generated README fallback and vendor dependency preservation.
  - Leak scan rejects unexpected files and `lib/src/`.
- [x] **5.4 Manifest and signing:**
  - Versioned `sdk_manifest.json` with targets, constraints, artifacts, API hash, dependencies, and licensing mode.
  - SHA-256 checksums and strict unrecorded-file detection.
  - Optional Ed25519 manifest signing with key IDs and embedded public keys.
  - `verify` command with checksums, artifact hashes, API hash, signature, and source-leak checks.
  - `keygen` command for signing key generation.
- [x] **5.5 Compatibility checks:**
  - Dart and Flutter version constraints validated with `pub_semver`.
  - Unsupported targets rejected.
  - Actionable build/verify diagnostics.
- [x] **5.6 Tests:**
  - Manifest, checksums, signing, signature tampering, compatibility, package verification, source scanning, CLI behavior, and spike SDK end-to-end build.
  - `dart analyze`: No issues found.
  - `dart test`: 36 tests passing.

### Phase 2 completion notes
- The vendor package is now produced with a single `dart_sdk_protector build` command.
- Packages can be verified without consumer integration: `dart_sdk_protector verify --package dist`.
- Dependency-drift validation is deferred to the consumer integration phase, where the consumer package graph is available.
- Kernel symbol renaming remains a hardening item for Phase 5; `--obfuscate` currently applies at `gen_snapshot` time in the consumer build.

---

### Phase 3 — Consumer Build Integration
- [ ] 6.1 Consumer registration: `dart_sdk_protector app init`.
- [ ] 6.2 Frontend server shim: Production-ready starter proxy.
- [ ] 6.3 Public import enforcement: Prevent consumers from importing internal SDK libraries.
- [ ] 6.4 Build command: `dart_sdk_protector app build -- flutter build ...`.
- [ ] 6.5 Debug mode support: Incremental compiler handling.

---

### Phase 4 — Licensing Extensibility
- [ ] 7.1 License gate contract: `LicenseGate` interface.
- [ ] 7.2 Example client: Token validation, expiration, and offline grace.
- [ ] 7.3 Reference server: Local test activation/validation server.

---

### Phase 5 — Distribution, DX, and Hardening
- [ ] 8.1 CLI polish & JSON output for CI.
- [ ] 8.2 Private registry publication integration.
- [ ] 8.3 Hardening & reproducible build checks.
- [ ] 8.4 Documentation and comprehensive examples.
- [ ] 8.5 Automated CI test matrix.

---

### Phase 6 — Seamless Toolchain & Advanced Protection
- [ ] 9.1 Stock build integration (Flutter tool patch investigation).
- [ ] 9.2 Independent AOT linking research.
- [ ] 9.3 Web & pure Dart strategy evaluation.
