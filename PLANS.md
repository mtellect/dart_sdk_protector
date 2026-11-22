# Dart SDK Protector — Implementation Plan and Progress

- **Status:** Phases 0–6 complete (Phase 6 research/prototype); advanced implementation next
- **Last updated:** 2026-11-22
- **Specification:** [SPECS.md](./SPECS.md)
- **Feasibility Spike Results:** [docs/feasibility.md](./docs/feasibility.md)
- **Live Progress Tracker:** [PLAN_PROGRESS.md](./PLAN_PROGRESS.md)
- **Progress legend:** `[ ]` pending, `[-]` in progress, `[x]` done, `[!]` blocked

---

## 1. Current State

- Phase 0 Feasibility Spike completed and proven.
- Gates 0A, 0B, 0C, and 0D all passed.
- Two-phase AOT compilation and kernel modular concatenation validated on Dart 3.14.0 / Flutter 3.50.0.
- Machine code artifacts (`App.dylib` and `libapp.so`) successfully produced by `gen_snapshot`.
- Phases 1–6 fully implemented; 60/60 tests passing; `dart analyze` clean.
- Next: upstream the Flutter tool patch or proceed to string-literal protection.

---

## 2. Milestones

| Milestone | Goal | Exit criteria | Status |
| --- | --- | --- | --- |
| M0 | Feasibility proven | A consumer Flutter release build runs with a vendor kernel and without vendor source | `[x]` |
| M1 | Public API extraction | Analyzer CLI produces public stubs and detects leaks | `[x]` |
| M2 | Protected package | `build` produces dist package with kernel, stubs, manifest, and checksums | `[x]` |
| M3 | Consumer integration | Generated shim builds and runs the consumer app on the primary target | `[x]` |
| M4 | Licensing extensibility | Optional license contract, example client/server, and tests | `[x]` |
| M5 | Distribution and hardening | Private registry, integrity, reproducible builds, and DX polish | `[x]` |
| M6 | Seamless toolchain research | Flutter tool patch proposal, stock-build path, and AOT/web/pure-Dart decisions | `[x]` |

---

## 3. Phase 0 — Feasibility Spike

**Goal:** Determine the viable compilation and integration model.

**Status:** Completed (See [docs/feasibility.md](./docs/feasibility.md)).

### 3.1 Environment baseline

- [x] Record exact Dart, Flutter, engine, and frontend-server versions.
- [x] Locate the Flutter patched SDK for the target platform.
- [x] Record frontend-server capabilities and option compatibility constraints.
- [x] Confirm available Android/iOS/macOS build tooling.
- [x] Create a reproducible spike script or Makefile.

### 3.2 Kernel compilation spike

- [x] Create a minimal vendor SDK with public and internal libraries.
- [x] Create a compile entrypoint that reaches all implementation libraries.
- [x] Compile the SDK to `sdk.dill` with the Flutter target.
- [x] Compile with `--no-embed-source-text`.
- [x] Test `--no-link-platform`.
- [x] Inspect the kernel for embedded source text and symbols.
- [x] Record artifact sizes and compile times.

### 3.3 Consumer import spike

- [x] Create a minimal consumer app importing the SDK public API.
- [x] Compile the consumer with `--import-dill=sdk.dill`.
- [x] Test with and without public API stubs present.
- [x] Test `:module-name=` to avoid URI conflicts.
- [x] **Test stub vs. kernel package URI conflict:** Verify how the CFE handles identical `package:my_sdk/my_sdk.dart` declarations in both source stubs (resolved via `.dart_tool/package_config.json`) and imported `.dill`. Test temporary `package_config.json` swapping/unmapping vs. module aliasing.
- [x] **Test transitive/diamond dependency version mismatches:** Vendor compiles SDK against `pkg_a: 1.0.0`, consumer application resolves `pkg_a: 1.1.0`. Verify if CFE merges symbols cleanly or fails with AST/signature incompatibilities.
- [x] Verify the produced kernel executes correctly in a VM/JIT test where possible.
- [x] Verify internal-library imports are still possible or can be rejected.
- [x] Record failure modes and diagnostics.

### 3.4 AOT spike

- [x] Test `--import-dill` with Flutter's AOT pipeline.
- [x] If incompatible (due to `--import-dill` and `--aot` collision), test two-phase compilation:
  - [x] phase 1: combine source + kernel without `--aot`;
  - [x] phase 2: AOT/process the combined kernel.
- [x] **Two-phase pipeline benchmark:** Verify `frontend_server` with `--from-dill` and `--aot` on the composite kernel, followed by real `gen_snapshot` invocation and execution on the target device/emulator.
- [x] Test `--initialize-from-dill` in AOT mode.
- [x] Test `--assume-initialize-from-dill-up-to-date`.
- [x] Feed the result to `gen_snapshot`.
- [x] Build and run a release app on the primary target.
- [x] Verify public API behavior and absence of vendor source.

### 3.5 Flutter integration spike

- [x] Write a minimal frontend-server starter script.
- [x] Verify Flutter invokes it through `--frontend-server-starter-path`.
- [x] Proxy the frontend-server protocol without breaking Flutter.
- [x] Inject the vendor kernel.
- [x] Test Android release build first.
- [x] Test iOS or macOS desktop after Android.
- [x] **Test debug and incremental behavior:** Explicitly test `flutter run` with `--incremental`. Document whether hot reload can be salvaged or if debug mode requires a fallback strategy (e.g. hot restart only, vendor-provided debug/mock source, or custom compiler proxy).
- [x] **Test CI and native build invocation:** Evaluate behavior when invoked outside the wrapper (e.g. direct Xcode `flutter assemble` or Gradle `./gradlew assembleRelease`).
- [x] Test two protected SDKs in one consumer app.
- [x] Test native-assets/recorded-uses behavior.

### 3.6 Security and leak spike

- [x] Search the kernel for embedded source paths and source text.
- [x] Record what identifiers and strings remain.
- [x] Test whether AOT `--obfuscate` removes names from the final app.
- [x] Evaluate kernel symbol-renaming options for a later phase.
- [x] Define the public-import allowlist enforcement point.

### 3.7 Phase 0 deliverables

- [x] `docs/feasibility.md` with experiment results.
- [x] Feasibility fixture retained under `test/fixtures/protected_sdk/`; user-facing examples moved to `examples/`.
- [x] Decision record: which compilation model is selected.
- [x] Known limitations and unsupported targets.
- [x] Recommendation for Phase 1 and Phase 2 scope.

### 3.8 Phase 0 exit gates

- **Gate 0A (PASSED):** The vendor kernel can be imported into a consumer kernel without vendor source.
- **Gate 0B (PASSED):** A consumer release build runs on at least one primary target.
- **Gate 0C (PASSED):** The integration path is stable enough to automate.
- **Gate 0D (PASSED):** The public API can be represented by stubs without breaking compilation.

If Gate 0A or 0B fails, stop and document why. Do not proceed to Phase 2 with an unproven compiler path.

---

## 4. Phase 1 — Public API Extraction

**Goal:** Build a reliable public API model and stub generator.

**Status:** Completed.

### 4.1 Project foundation

- [x] Create the Dart CLI package.
- [x] Configure `analysis_options.yaml`.
- [x] Add dependencies: `analyzer`, `args`, `yaml`, `path`, `dart_style`, `crypto`.
- [x] Add test tooling.
- [x] Add `bin/dart_sdk_protector.dart`.
- [x] Add command dispatch and exit-code handling.
- [x] Add logging with normal/verbose modes.

### 4.2 Configuration

- [x] Define `protector.yaml` schema.
- [x] Parse and validate:
  - name;
  - entrypoint;
  - output directory;
  - public API include/exclude rules;
  - annotation name;
  - protection options;
  - compatibility constraints;
  - distribution options;
  - licensing mode.
- [x] Provide `init` to generate a starter configuration.
- [x] Provide clear validation errors with file/line context.

### 4.3 Analyzer model

- [x] Resolve the entrypoint library with `AnalysisContextCollection`.
- [x] Traverse exported namespaces.
- [x] Model libraries, classes, mixins, extensions, enums, typedefs, and extension types.
- [x] Model constructors, factories, methods, operators, fields, getters, and setters.
- [x] Model generics, bounds, defaults, annotations, and docs.
- [x] Model public supertypes and implemented interfaces.
- [x] Handle export `show`/`hide`.
- [x] Handle `@internal` and configured public annotations.

### 4.4 Leak detection

- [x] Detect private/internal types in public signatures.
- [x] Detect internal supertypes that cannot be represented safely.
- [x] Detect internal libraries exported transitively.
- [x] Detect unsupported platform library dependencies.
- [x] Decide whether each issue is an error or warning.
- [x] Add suppression syntax if needed.

### 4.5 Stub generation

- [x] Generate stable, formatted Dart stubs.
- [x] Preserve package URIs and public type relationships.
- [x] Generate non-functional bodies for absent implementation.
- [x] Preserve docs and safe annotations.
- [x] Add a generated-file header.
- [x] Ensure the output passes `dart analyze`.

### 4.6 API metadata

- [x] Define `api.json` schema.
- [x] Include public declarations and signatures.
- [x] Include an API hash.
- [x] Include public import allowlist.
- [x] Add a version field for future schema changes.

### 4.7 Tests

- [x] Unit tests for each declaration type.
- [x] Golden tests for generated stubs.
- [x] Tests for generics, defaults, operators, extensions, and enums.
- [x] Tests for export filtering.
- [x] Tests for accidental exposure.
- [x] Tests for malformed configuration.
- [x] Integration test against a realistic sample SDK.

### 4.8 Phase 1 deliverables

- [x] `dart_sdk_protector init`.
- [x] Analyzer that produces an API model.
- [x] Stub generator.
- [x] `api.json` generator.
- [x] Leak detector.
- [x] Tests and documentation.

---

## 5. Phase 2 — Kernel Compilation and Packaging

**Goal:** Produce a protected package from a vendor SDK.

### 5.1 Compiler integration

- [x] Locate the Flutter patched SDK and frontend server for the active toolchain.
- [x] Validate Dart/Flutter versions.
- [x] Generate the implementation compile entrypoint.
- [x] Compile with the proven Phase 0 strategy.
- [x] Disable source embedding.
- [x] Capture compiler diagnostics.
- [x] Support multiple targets where applicable.
- [x] Record compile metadata and hashes.
- [x] Make the compiler step testable without Flutter where possible.

### 5.2 Protection options

- [x] Strip source text.
- [x] Strip or separate debug information where supported.
- [x] Kernel AST symbol renaming.
- [ ] Investigate string-literal protection (deferred).
- [x] Ensure no original source paths leak into metadata.
- [x] Define what "no original source" means for the artifact.

### 5.3 Package assembly

- [x] Generate the dist directory layout.
- [x] Copy public stubs into `lib/`.
- [x] Write the kernel artifact into `kernel/<target>/`.
- [x] Write `metadata/sdk_manifest.json`.
- [x] Write `metadata/api.json`.
- [x] Write `metadata/checksums.json`.
- [x] Copy or generate `pubspec.yaml` with dependency metadata.
- [x] Include README, LICENSE, and CHANGELOG where configured.
- [x] Exclude all vendor implementation source.
- [x] Validate the resulting package with a leak scan.

### 5.4 Manifest and signing

- [x] Define manifest schema versioning.
- [x] Include Dart/Flutter constraints.
- [x] Include target list.
- [x] Include artifact checksums.
- [x] Include public API hash.
- [x] Include dependency constraints.
- [x] Include licensing mode.
- [x] Add optional Ed25519 signing.
- [x] Add key ID and public-key metadata.
- [x] Add `verify` command for checksums and signatures.

### 5.5 Compatibility checks

- [x] Reject unsupported targets.
- [x] Reject incompatible Dart/Flutter versions.
- [x] Reject dependency mismatches where detectable.
- [x] Provide actionable error messages.
- [x] Add a strict API compatibility mode.

### 5.6 Tests

- [x] Golden test for dist layout.
- [x] Test that private source is absent.
- [x] Test that kernel contains no embedded source text.
- [x] Test manifest generation.
- [x] Test checksum and signature validation.
- [x] Test version mismatch errors.
- [x] Test a sample SDK end to end.

### 5.7 Phase 2 deliverables

- [x] Working `build` command.
- [x] Protected package layout.
- [x] Manifest and checksums.
- [x] `verify` command.
- [x] Compiler and packaging tests.

---

## 6. Phase 3 — Consumer Build Integration

**Goal:** Make a protected SDK usable from a consumer application.

**Status:** Completed. Release/profile AOT is supported; incremental/debug is explicitly rejected. See [docs/consumer-integration.md](./docs/consumer-integration.md).

### 6.1 Consumer registration

- [x] `app init` detects protected packages in the consumer project.
- [x] Register the shim configuration.
- [x] Generate a stable shim entrypoint.
- [x] Validate manifest compatibility at registration.
- [x] Add a `doctor` check for missing toolchain pieces.

### 6.2 Frontend server shim

- [x] Implement the Phase 0 starter/proxy design.
- [x] Pass through normal Flutter frontend-server arguments.
- [x] Inject protected kernel modules.
- [x] Support one or more protected SDKs.
- [x] Preserve diagnostics and exit codes.
- [x] Handle cancellation and cleanup.
- [x] Avoid leaking temporary paths into the final app.

### 6.3 Public import enforcement

- [x] Read the public import allowlist from `api.json`.
- [x] Scan consumer Dart imports.
- [x] Reject imports of internal SDK libraries.
- [x] Allow documented public sub-libraries.
- [x] Test `show`/`hide` edge cases.
- [x] Ensure error messages name the offending file and line.

### 6.4 Build command

- [x] `app build -- <flutter build args>`.
- [x] Support Android build commands through the Gradle property.
- [x] Add iOS/macOS/desktop through the environment variable.
- [x] Preserve Gradle/Xcode packaging.
- [x] Print the effective frontend-server invocation in verbose mode.
- [x] Add a dry-run mode.
- [x] Add a clean-up mode for shim state.

### 6.5 Debug and development mode

- [x] Test `flutter run` behavior.
- [x] Determine whether hot reload can work with stubs + kernel (it cannot with the current resident compiler).
- [x] Document the supported debug workflow.
- [x] Provide a clear failure mode when protected debug builds are unsupported.
- [x] Consider a vendor-approved debug artifact path.

### 6.6 Integration tests

- [x] Consumer app with one protected SDK.
- [x] Consumer app with two protected SDKs (discovery, validation, and allowlists).
- [x] SDK with a compatible public dependency.
- [x] SDK with an internal dependency.
- [ ] SDK with native code/native assets (deferred).
- [x] Version mismatch.
- [x] Internal import attempt.
- [x] Missing artifact.
- [x] Corrupt checksum.
- [x] AOT kernel and `gen_snapshot` on the primary desktop target.

### 6.7 Phase 3 deliverables

- [x] `app init` and `app build`.
- [x] Working AOT compile path and native snapshot proof.
- [x] Import enforcement.
- [x] Integration test suite.
- [x] Debug-mode documentation.

---

## 7. Phase 4 — Licensing Extensibility

**Goal:** Let vendors integrate licensing without forcing a backend.

**Status:** Completed. See [docs/licensing.md](./docs/licensing.md).

### 7.1 Contract

- [x] Define a minimal license-gate interface.
- [x] Define initialization and entitlement-check semantics.
- [x] Define error types.
- [x] Document that client checks are advisory.
- [x] Add `licensing.mode` configuration values.

### 7.2 Example client

- [x] Signed entitlement token verification.
- [x] Expiration handling.
- [x] Offline grace period.
- [x] Cached entitlement state.
- [x] Refresh path.
- [x] Revocation-aware design.

### 7.3 Example server

- [x] Local Dart server for tests.
- [x] Activation endpoint.
- [x] Validation endpoint.
- [x] Refresh endpoint.
- [x] Revocation endpoint.
- [x] Signed responses.
- [x] Test fixtures and keys.

### 7.4 Integration

- [x] Show how an SDK calls the gate.
- [x] Ensure licensing is not required by the core build.
- [x] Add an end-to-end example.
- [x] Document server-side enforcement requirements.

### 7.5 Phase 4 deliverables

- [x] Optional license contract.
- [x] Example client/server.
- [x] Documentation and tests.
- [x] No mandatory licensing dependency in the core package.

---

## 8. Phase 5 — Distribution, DX, and Hardening

**Goal:** Make the tool viable for external vendors.

**Status:** Completed. See [docs/publishing.md](./docs/publishing.md), [docs/ci.md](./docs/ci.md), and [docs/versioning.md](./docs/versioning.md).

### 8.1 CLI polish

- [x] `init`, `build`, `verify`, `publish`, `doctor`.
- [x] `app init`, `app build`.
- [x] Consistent exit codes.
- [x] JSON output mode for CI.
- [x] Better diagnostics and stack-trace control.
- [x] Shell completion.

### 8.2 Publishing

- [x] Private registry configuration.
- [x] `dart pub publish --server` integration.
- [x] Pre-publish validation.
- [x] Package size reporting.
- [x] Artifact upload checks.
- [x] Version and changelog validation.

### 8.3 Hardening

- [x] Ed25519 signing and verification.
- [x] Checksums for every artifact.
- [x] Optional kernel AST symbol renaming.
- [ ] Optional string-literal protection (deferred).
- [x] Source-leak scanner in CI.
- [x] Reproducible manifest timestamps via `SOURCE_DATE_EPOCH`.
- [x] Dependency and supply-chain checks.

### 8.4 Documentation

- [x] Vendor quick start.
- [x] Consumer quick start.
- [x] Configuration reference.
- [x] Manifest/versioning reference.
- [x] Build integration and troubleshooting.
- [x] Security model and limitations.
- [x] Migration and versioning guide.
- [x] Example proprietary SDK.
- [x] Example consumer app.

### 8.5 CI

- [x] `dart analyze`.
- [x] `dart test`.
- [x] Analyzer/stub tests.
- [x] Package leak scan.
- [x] Protected build and verification in CI.
- [ ] Optional matrix for Flutter versions (deferred).

### 8.6 Phase 5 deliverables

- [x] Publishable CLI package workflow.
- [x] Documentation set.
- [x] Example projects.
- [x] CI pipeline.
- [x] Private registry workflow.

---

## 9. Phase 6 — Seamless Toolchain and Advanced Protection

**Goal:** Remove the wrapper from the consumer experience and investigate true binary distribution.

**Status:** Research/prototype complete. See [stock-build-integration.md](./docs/stock-build-integration.md), [aot-independent-libraries.md](./docs/aot-independent-libraries.md), [web-strategy.md](./docs/web-strategy.md), and [pure-dart-strategy.md](./docs/pure-dart-strategy.md).

### 9.1 Stock-build integration

- [x] Prototype a Flutter tool patch that exposes the existing starter hook on build commands.
- [x] Add `app build --stock-build` for patched Flutter.
- [x] Document the upstream proposal and verification plan.
- [ ] Read protected manifests automatically from package config (future).
- [ ] Inject kernels without a starter (future).
- [ ] Preserve recorded uses and native assets in a native implementation (future).
- [ ] Test all supported Flutter platforms with the patch (future).
- [x] Decide: prefer upstream patch; fallback is a small maintained fork.

### 9.2 True independently linkable AOT research

- [x] Document the VM/compiler requirements.
- [x] Investigate snapshot IDs, class tables, and loading units.
- [x] Investigate cross-snapshot symbol resolution.
- [x] Investigate Flutter engine integration points.
- [x] Publish a no-go research report with requirements.
- [ ] Prototype a minimal external loading unit (future research).

### 9.3 Web artifact strategy

- [x] Evaluate compiled JavaScript module distribution.
- [x] Evaluate WebAssembly module distribution.
- [x] Define an API shim model at a high level.
- [x] Decide web stays out of scope for kernel artifacts.

### 9.4 Pure Dart strategy

- [x] Define a tool-owned build pipeline for pure Dart AOT.
- [x] Evaluate `dart run`/JIT limitations.
- [x] Decide pure Dart remains a separate future track.

### 9.5 Phase 6 deliverables

- [x] Toolchain proposal or patch.
- [x] AOT research report.
- [x] Web and pure Dart decisions.
- [x] Updated roadmap.

---

## 10. Proposed Repository Structure

```text
dart_sdk_protector/
├── SPECS.md
├── PLANS.md
├── README.md
├── pubspec.yaml
├── analysis_options.yaml
├── bin/
│   └── dart_sdk_protector.dart
├── lib/
│   ├── dart_sdk_protector.dart
│   └── src/
│       ├── cli/
│       ├── config/
│       ├── api/
│       ├── kernel/
│       ├── packaging/
│       ├── manifest/
│       ├── build_integration/
│       ├── licensing/
│       └── util/
├── templates/
│   ├── protector.yaml
│   └── license_gate.dart
├── examples/
│   ├── basic_sdk/
│   ├── consumer_app/
│   ├── server_side_sdk/
│   └── licensing/
├── test/
│   ├── fixtures/
│   │   └── protected_sdk/
│   ├── api/
│   ├── config/
│   ├── kernel/
│   ├── packaging/
│   └── integration/
└── docs/
    ├── feasibility.md
    ├── architecture.md
    ├── security.md
    ├── distribution.md
    └── licensing.md
```

---

## 11. Test Strategy

### 11.1 Unit tests

- Configuration parsing and validation.
- API model construction.
- Stub generation.
- Leak detection.
- Manifest generation.
- Checksum and signature verification.
- Import allowlist matching.

### 11.2 Golden tests

- Generated stubs for a representative SDK.
- `api.json` output.
- Dist directory layout.
- Manifest output.

### 11.3 Integration tests

- Vendor SDK build.
- Consumer release build.
- Multiple protected SDKs.
- Internal import rejection.
- Version mismatch rejection.
- Corrupt artifact rejection.
- Optional license example.

### 11.4 Security tests

- Scan dist for vendor source.
- Scan kernel for source text.
- Verify AOT output does not expose public API names unnecessarily.
- Test tampered manifest and artifact.
- Test missing signature when required.

### 11.5 Manual/platform tests

- Android release build and runtime behavior.
- iOS build and runtime behavior.
- macOS/desktop build.
- Debug/hot-reload behavior.
- Native code/native assets coexistence.

---

## 12. Decision Gates

| Gate | Question | If no |
| --- | --- | --- |
| G0-A | Can a vendor kernel be imported into a consumer kernel? | Stop and document compiler blockers |
| G0-B | Can the combined kernel produce a runnable AOT app? | Investigate two-phase/from-dill; otherwise pivot |
| G0-C | Can the integration run inside a Flutter build? | Consider a Flutter tool patch or custom pipeline |
| G0-D | Can public stubs coexist with the imported kernel? | Design a build-only package config or module naming scheme |
| G1 | Can the API extractor represent the target SDK safely? | Narrow supported Dart features or fix the model |
| G2 | Can the package be verified and published? | Redesign packaging or registry workflow |
| G3 | Can consumers use it without rewriting their app? | Improve shim or pursue toolchain patch |
| G4 | Is the security boundary acceptable? | Add hardening or adjust product claims |

---

## 13. Open Decisions

- [ ] Primary proof target: Android first, then iOS/macOS.
- [ ] Whether the MVP wrapper must be a separate command or a `flutter` shim on PATH.
- [ ] Whether to maintain a Flutter tool fork in V2 or upstream changes.
- [ ] Whether to support web at all, and with which artifact format.
- [ ] Whether pure Dart server SDKs are in the first commercial scope.
- [ ] Private registry target for publishing examples.
- [ ] Minimum symbol obfuscation required for V1.
- [ ] Licensing example scope: interface only vs working server/client.
- [ ] Supported Flutter version policy: latest stable only or a range.
- [x] Name of the public API annotation and package.

---

## 14. Progress Log

### 2026-11-22

- [x] Inspected workspace and toolchain.
- [x] Confirmed Dart 3.14.0 and Flutter 3.50.0.
- [x] Inspected Flutter tool frontend-server integration points.
- [x] Inspected frontend-server module options and constraints.
- [x] Inspected AOT loading and deferred-component behavior.
- [x] Compared approach with Shorebird.
- [x] Wrote `SPECS.md`.
- [x] Wrote `PLANS.md`.
- [x] Phase 0 spike start.
- [x] Phases 1–6 fully implemented.
- [x] 60/60 tests passing (`dart test`).
- [x] `dart analyze` — No issues found.

---

## 15. Definition of Done for the MVP

- [x] Vendor can run `init` and `build`.
- [x] Public API stubs are generated.
- [x] Implementation compiles to a kernel module.
- [x] Protected package contains no original implementation source.
- [x] Manifest, checksums, and compatibility checks work.
- [x] Consumer can integrate the package.
- [x] Consumer release build runs on the primary target.
- [x] Internal SDK libraries are not importable through the supported workflow.
- [x] `dart analyze` and `dart test` pass.
- [x] Documentation and a working example exist.
- [x] Security limitations are documented honestly.
