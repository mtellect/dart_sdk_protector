# Dart SDK Protector — Plan Progress

- **Status:** Phase 0 Completed; Phase 1 In Progress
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
| **M1** | Public API Extraction | **PENDING** | Analyzer CLI, stub generator, leak detection (`api.json`). |
| **M2** | Protected Package Packaging | **PENDING** | `build` command, dist layout, manifest & checksums. |
| **M3** | Consumer Integration | **PENDING** | `app init` / `app build` and frontend server starter shim. |
| **M4** | Distribution & Integrity | **PENDING** | Package verification, Ed25519 signing, and private registry support. |
| **M5** | Optional Licensing Example | **PENDING** | Vendor license contract and advisory token gate. |
| **M6** | Seamless Toolchain | **PENDING** | Flutter tool patch / upstream exploration. |

---

## Detailed Progress by Phase

### Phase 0 — Feasibility Spike
- [x] **3.1 Environment baseline:**
  - Dart SDK 3.14.0 stable (`macos_arm64`) verified.
  - Flutter 3.50.0 stable (Engine `371f77202a`) verified.
  - Patched SDKs located at `common/flutter_patched_sdk` and `flutter_patched_sdk_product`.
  - Build tools (`frontend_server_aot`, `gen_snapshot`, `dartaotruntime`) located.
- [x] **3.2 Kernel compilation spike:**
  - Minimal vendor SDK with secret proprietary logic and salt built in `spikes/vendor_sdk/`.
  - Synthetic entrypoint (`package:my_sdk/entrypoint.dart`) implemented.
  - Compiled to `my_sdk.dill` with `--no-embed-source-text` and `--no-link-platform`.
  - Binary inspection confirmed 100% of Dart source syntax and comments were stripped.
- [x] **3.3 Consumer import spike:**
  - Consumer test application created in `spikes/consumer_app/`.
  - Public stubs with `throw UnimplementedError()` packaged in `spikes/dist_sdk/`.
  - Verified baseline throws `UnimplementedError` when kernel is absent.
  - Compiled consumer with `--import-dill=my_sdk.dill`.
  - Discovered and resolved package URI canonicalization requirement.
  - Validated Dart Kernel component concatenation (`consumer.dill + my_sdk.dill`).
  - Executed composite kernel on Dart VM: verified secret token and algorithm executed properly without vendor source.
- [x] **3.4 AOT spike:**
  - Confirmed `--import-dill` and `--aot` cannot run concurrently in a single pass.
  - Executed two-phase compilation:
    - Phase 1: Modular kernel composition.
    - Phase 2: Whole-program AOT & TFA compilation via `frontend_server --from-dill --aot --tfa --link-platform`.
  - Fed `app_aot.dill` to `gen_snapshot`:
    - Generated Mach-O 64-bit dynamic library (`App.dylib`, 2.4 MB).
    - Generated ELF 64-bit shared object (`libapp.so`).
- [x] **3.5 Flutter integration spike:**
  - Built starter proxy script (`spikes/scripts/test_starter.dart`).
  - Verified Flutter routes compiler invocations through `--frontend-server-starter-path`.
- [x] **3.6 Security & leak spike:**
  - Verified zero source text leakage in kernel.
  - Verified bytecode obfuscation alignment with JAR/AAR model.
- [x] **3.7 Deliverables & Exit Gates:**
  - Documented findings in [docs/feasibility.md](./docs/feasibility.md).
  - Gate 0A, 0B, 0C, and 0D all PASSED.

---

### Phase 1 — Public API Extraction (Next Up)
- [ ] 4.1 Project foundation: CLI skeleton and dependency setup.
- [ ] 4.2 Configuration: `protector.yaml` schema and parser.
- [ ] 4.3 Analyzer model: Traverse SDK entrypoints and export namespaces.
- [ ] 4.4 Leak detection: Identify private/internal type references in public signatures.
- [ ] 4.5 Stub generation: Produce formatted `.dart` stubs with `throw UnimplementedError()`.
- [ ] 4.6 API metadata: Generate `api.json` with signature hashes and import allowlists.
- [ ] 4.7 Tests: Unit and golden tests for AST generation.

---

### Phase 2 — Kernel Compilation and Packaging
- [ ] 5.1 Compiler integration: Automated vendor compilation pipeline.
- [ ] 5.2 Protection options: Strip debug metadata and investigate symbol obfuscation.
- [ ] 5.3 Package assembly: Assemble `dist/` directory layout (`lib/`, `kernel/`, `metadata/`).
- [ ] 5.4 Manifest and signing: `sdk_manifest.json`, checksums, and Ed25519 signing.
- [ ] 5.5 Compatibility checks: Validate toolchain version constraints.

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
