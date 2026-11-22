# Dart SDK Protector — Plan Progress

- **Status:** Phases 0–6 Completed (Phase 6 research/prototype); next: upstream or advanced implementation
- **Last Updated:** 2026-11-22
- **Test suite:** `dart analyze` — No issues found | `dart test` — 60/60 passed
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
| **M3** | Consumer Integration | **DONE** | `app init` / `app build`, resolver, import guard, starter shim, Android/Gradle + Xcode/desktop wiring, AOT proof. 50 tests passing. |
| **M4** | Licensing Extensibility | **DONE** | Dependency-free `LicenseGate`, signed-token client/server example, revocation, offline grace, docs. 52 core tests + 3 example tests passing. |
| **M5** | Distribution, DX & Hardening | **DONE** | `publish`, JSON/CI output, private registry preflight, reproducibility, docs, and CI workflow. 56 core tests + 3 licensing tests. |
| **M6** | Seamless Toolchain Research | **RESEARCH DONE** | Flutter tool patch proposal, `--stock-build`, AOT/web/pure-Dart decisions. 59 core tests + 3 licensing tests. |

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
  - Kernel AST symbol renaming implemented with vendored `package:kernel`; string-literal protection documented in [docs/protection.md](./docs/protection.md).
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
  - `dart test`: 36 tests passing at Phase 2 completion.

### Phase 2 completion notes
- The vendor package is now produced with a single `dart_sdk_protector build` command.
- Packages can be verified without consumer integration: `dart_sdk_protector verify --package dist`.
- Dependency-drift validation is deferred to the consumer integration phase, where the consumer package graph is available.
- Kernel AST symbol renaming is implemented; string-literal protection remains future hardening work. `--obfuscate` also applies at `gen_snapshot` time in the consumer build.

---

### Phase 3 — Consumer Build Integration
- [x] **6.1 Consumer registration:**
  - `app init` discovers protected packages from `.dart_tool/package_config.json`.
  - Validates manifests, checksums, artifacts, compatibility constraints, and dependency lock versions.
  - Writes `.dart_sdk_protector/consumer_config.json` and a self-contained starter script.
- [x] **6.2 Frontend server shim:**
  - Two-phase AOT: build-only package config, `--import-dill`, component concatenation, `--from-dill --aot --tfa`.
  - Batch import mode for non-AOT batch compiles.
  - Android Gradle property, Apple/desktop environment variable, and run/test CLI wiring.
  - Diagnostics, exit-code propagation, and temp artifact cleanup.
- [x] **6.3 Public import enforcement:**
  - Public import allowlist read from `api.json`.
  - Internal `import`/`export` URIs rejected with file and line.
  - Tooling directories ignored.
- [x] **6.4 Build command:**
  - `app build -- flutter <args>` with validation, dry-run, clean, and `--no-verify`.
  - Android, macOS, iOS, Linux, Windows wiring; web and `build bundle` rejected with clear messages.
- [x] **6.5 Debug/development mode:**
  - Incremental mode investigated; `--incremental` is incompatible with kernel import and appending duplicates platform components.
  - Starter now fails clearly for debug/incremental builds.
  - Release/profile workflow documented; vendor debug artifact is the future path.
- [x] **6.6 Integration tests:**
  - One protected SDK end to end at the kernel/AOT level.
  - Internal import rejection, public import acceptance.
  - Version mismatch, missing artifact, corrupt checksum, and source leak coverage.
  - Flutter `kernel_snapshot_program` with starter; AOT kernel inspected; `gen_snapshot` produced a Mach-O dylib.
  - Multi-SDK and native-asset matrix deferred to Phase 6.
- [x] **6.7 Phase 3 deliverables:**
  - `app init` and `app build`.
  - Working AOT compile path and native snapshot proof.
  - Import enforcement.
  - Integration tests and debug documentation.

### Phase 3 completion notes
- See [docs/consumer-integration.md](./docs/consumer-integration.md) for the consumer workflow and platform wiring.
- Release/profile AOT is supported. Incremental/debug compilation is explicitly rejected because the resident compiler cannot import a precompiled kernel safely.
- The full Xcode/Gradle packaging step remains Flutter's normal responsibility; the shim injects at the kernel snapshot target and was verified through `flutter assemble` + `gen_snapshot`.

---

### Phase 4 — Licensing Extensibility
- [x] **7.1 License gate contract:**
  - Dependency-free `LicenseGate`, `LicenseStatus`, `LicenseEntitlement`, and error types.
  - Exported through `package:dart_sdk_protector/licensing.dart`.
  - `licensing.mode`, `validation`, `endpoint`, and `grace_period_hours` configuration.
- [x] **7.2 Example client:**
  - Ed25519 signed license tokens.
  - Activation, validation, refresh, expiry, offline grace, and revocation states.
  - File and memory cache implementations.
  - Network-failure fallback to cached entitlement.
- [x] **7.3 Reference server:**
  - `dart:io` HTTP activation/validation/refresh/revocation endpoints.
  - Ed25519 signing key and in-memory license records.
  - Demo server binary at `examples/licensing/bin/license_server.dart`.
- [x] **7.4 Integration and docs:**
  - Client/server example and end-to-end tests in `examples/licensing/`.
  - Licensing is optional; the core build never injects or requires it.
  - Server-side enforcement responsibilities documented.
  - See [docs/licensing.md](./docs/licensing.md).

### Phase 4 completion notes
- Root suite: 52 tests passing. Licensing example: 3 tests passing.
- Example tests cover activation, entitlements, revocation, offline grace, expiration, and cached offline fallback.
- Production licensing still requires durable storage, key management, authentication, rate limiting, and backend enforcement.

---

### Phase 5 — Distribution, DX, and Hardening
- [x] **8.1 CLI polish & JSON output for CI:**
  - `publish` and `completion` commands.
  - Global `--json` and `--stack-trace`.
  - Consistent exit-code constants and structured command events.
- [x] **8.2 Private registry publication integration:**
  - `publish` with preflight, `dart pub publish --server`, dry-run, force, and signature checks.
  - License/changelog/version/package-size/dependency preflight.
- [x] **8.3 Hardening & reproducible build checks:**
  - Ed25519 signing/checksums and source-leak checks already enforced.
  - `SOURCE_DATE_EPOCH` reproducible manifest timestamps.
  - Dependency-lock checks in publish preflight.
  - Symbol/string hardening remains documented as deferred.
- [x] **8.4 Documentation and examples:**
  - Quickstart, configuration, publishing, troubleshooting, versioning, CI docs.
  - Protected SDK fixture, vendor/consumer examples, and licensing example.
- [x] **8.5 Automated CI:**
  - GitHub Actions workflow for analyze, tests, licensing example, protected build, and verify.

### Phase 5 completion notes
- Root suite: 56 tests passing. Licensing example: 3 tests passing.
- Private registry publishing requires vendor credentials; the CLI invokes the standard `dart pub publish --server` flow.
- Symbol renaming and string-literal protection remain future hardening work, documented in [docs/protection.md](./docs/protection.md).

---

### Phase 6 — Seamless Toolchain & Advanced Protection
- [x] **9.1 Stock-build integration:**
  - Flutter 3.50 tool patch proposal at `tool/patches/flutter-3.50-protected-sdk-build.patch`.
  - Patch checked with `git apply --check`.
  - `app build --stock-build` uses the patched CLI option.
- [x] **9.2 Independent AOT linking research:**
  - Inspected `gen_snapshot`, AOT pipeline, loading units, and `Dart_LoadELF`.
  - Documented requirements and no-go decision in [docs/aot-independent-libraries.md](./docs/aot-independent-libraries.md).
- [x] **9.3 Web & pure Dart strategy:**
  - Web decision in [docs/web-strategy.md](./docs/web-strategy.md).
  - Pure Dart decision in [docs/pure-dart-strategy.md](./docs/pure-dart-strategy.md).
- [x] **9.4/9.5 Deliverables:**
  - Toolchain proposal/patch.
  - Research reports and decisions.
  - Updated roadmap.

### Phase 6 completion notes
- Root suite: 59 tests passing. Licensing example: 3 tests passing.
- The Flutter patch is a proposal; it was not applied to the active system SDK.
- True independently linkable AOT libraries remain a compiler/VM/engine research project.
- Next step is upstreaming the Flutter tool option or maintaining a small fork.

---

### Beta 0.0.1 — Upstream, Hardening, and Vendor Distribution
- [x] Flutter tool patch proposal and `--stock-build`.
- [x] Kernel AST symbol renaming with vendored `package:kernel`.
- [x] Regression test verifying public names remain and internal names are renamed.
- [x] Vendor CI/private-registry workflow template.
- [ ] Upstream Flutter patch accepted.
- [x] Full kernel AST transformer.
- [ ] String-literal protection.
- [ ] Exercise the vendor workflow against a real private registry.
- [ ] Verify the patched stock build on all supported Flutter targets.

See [docs/beta-0.0.1.md](./docs/beta-0.0.1.md).
