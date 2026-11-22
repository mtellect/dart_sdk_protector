# Dart SDK Protector

[![Dart SDK](https://img.shields.io/badge/Dart-3.14.0-blue.svg)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.0-02569B.svg)](https://flutter.dev)
[![Status](https://img.shields.io/badge/Status-Phase%206%20Research%20Complete-brightgreen.svg)](./PLAN_PROGRESS.md)

**Dart SDK Protector** is an enterprise toolchain for building, protecting, and distributing proprietary Dart and Flutter SDKs without shipping original Dart source code.

---

## 1. The Problem

Dart and Flutter package distribution is historically source-based. When you publish a package (to pub.dev, a private registry, or via Git), the consumer receives your raw Dart source code.

For proprietary SDK vendors, this presents critical commercial and intellectual property risks:
- Proprietary algorithms and business logic are exposed in plain text.
- Internal architecture and sensitive patterns are easily reverse-engineered.
- Client-side licensing and entitlement gates can be inspected and tampered with.
- Competitors can easily copy or clone functionality.

### The Solution: The "JAR/AAR" Analogy for Dart
In the native Android ecosystem, vendors distribute compiled intermediate artifacts (JAR/AAR) rather than source code. While bytecode can still be decompiled, original source code, internal comments, and file structures are stripped.

Dart SDK Protector brings this model to Flutter and Dart using **Dart Kernel (`.dill`) modular compilation**:
1. The vendor defines the public API and writes the implementation in Dart.
2. The protector CLI compiles the implementation into an intermediate binary kernel (`.dill`) with all source text stripped.
3. The CLI generates public API stubs (`throw UnimplementedError()`) for consumer IDE and static analysis support.
4. During the consumer's Flutter release build, a lightweight build shim merges the vendor's kernel with the consumer app before Ahead-of-Time (AOT) native compilation (`gen_snapshot`).
5. The consumer application compiles into a native binary (`App.dylib` / `libapp.so`) that runs the vendor's proprietary logic, while the consumer never receives the vendor's original source code.

---

## 2. Architecture & How It Works

```text
                  SDK VENDOR
                      │
                      ▼
              Dart SDK Source Project
                      │
                      ▼
            dart_sdk_protector CLI
                      │
        ┌─────────────┴─────────────┐
        ▼                           ▼
  Public API Analyzer        Kernel Compiler
        │                           │
        ▼                           ▼
  Public API Stubs             Kernel Module (.dill)
  (lib/*.dart)                 (Source 100% Stripped)
        │                           │
        └─────────────┬─────────────┘
                      │
                      ▼
            Protected SDK Package
         lib/ + kernel/ + metadata/
                      │
                      ▼
               Private Registry / Git
                      │
══════════════════════╪════════════════════════════════
                      │
                 CONSUMER APP
                      │
                      ▼
             Generated Build Shim
        (frontend_server starter proxy)
                      │
        ┌─────────────┴─────────────┐
        ▼                           ▼
   Modular Compile             Two-Phase Link
   (--import-dill)             (--from-dill --aot --tfa)
        │                           │
        └─────────────┬─────────────┘
                      │
                      ▼
              Flutter AOT Engine
                 gen_snapshot
                      │
                      ▼
             Native Binary Application
             (App.dylib / libapp.so)
```

---

## 3. Security Boundary & Anti-Security-Theater

Dart SDK Protector adheres strictly to intellectual honesty regarding security:

| Feature | Dart Source Package | Dart Kernel Module (Protected) | Native iOS Framework |
| :--- | :---: | :---: | :---: |
| **Compiled Artifact** | No | **Yes** (Binary AST / bytecode) | Yes (Mach-O Machine code) |
| **Original Source Included** | Yes | **No** (100% Stripped) | No |
| **Comments & Private Files Stripped** | No | **Yes** | Yes |
| **Decompilable** | N/A (Plain text) | Yes (Bytecode inspection) | Yes (Disassembly / Ghidra) |
| **Runtime Engine Modification** | None | **None** (Stock Flutter Toolchain) | None |

> [!IMPORTANT]
> A compiled `.dill` file provides **JAR/AAR-level obscurity and source removal**, not hardware-grade DRM. Member names and string literals remain in the kernel bytecode unless obfuscated. Any sensitive authorization or cryptographic secrets must be enforced server-side.
>
> See [CONSTRAINTS.md](./CONSTRAINTS.md) for the complete breakdown of technical, security, toolchain, and operational boundaries.

---

## 4. Current Status: Phases 0–6 Complete

### Phase 0 — Feasibility Spike (Complete)

Phase 0 **proved the technical viability** of this architecture on Flutter 3.50.0 / Dart 3.14.0:

* [x] **Source Stripping:** Vendor code compiled with `--no-embed-source-text` had all raw Dart syntax, comments, and private files stripped.
* [x] **Stub Replacement:** Consumer app written against stubs (`throw UnimplementedError()`) successfully executed the proprietary logic at runtime.
* [x] **Two-Phase AOT Compilation:** Composite kernel was processed through `frontend_server` with `--aot`, `--tfa`, and `--link-platform`.
* [x] **Native Machine Code:** `gen_snapshot` generated native 64-bit binaries:
  * `App.dylib` (Mach-O 64-bit shared library for macOS / iOS)
  * `libapp.so` (ELF 64-bit shared object for Android / Linux)

Read the full test logs, exact command invocations, and findings in [docs/feasibility.md](./docs/feasibility.md).

### Phase 1 — Public API Extraction (Complete)

* [x] Analyzer-backed public API model and export traversal.
* [x] Public API stubs with valid Dart signatures.
* [x] Internal type leak detection.
* [x] `api.json` metadata with canonical API hash and public import allowlist.
* [x] `init`, `analyze`, and `doctor` commands.

### Phase 2 — Kernel Compilation and Packaging (Complete)

* [x] `build` command compiles the vendor implementation into a protected `.dill`.
* [x] Source text and debug metadata are stripped and verified.
* [x] Dist package layout: public stubs, kernel, manifest, API metadata, checksums, and pubspec.
* [x] Atomic package staging and leak scanning.
* [x] Versioned `sdk_manifest.json` with compatibility constraints and artifact hashes.
* [x] Optional Ed25519 signing with `keygen` and pinned-key verification.
* [x] `verify` command for checksums, artifact hashes, API hash, signatures, and source leakage.
* [x] Dart/Flutter compatibility checks.
* [x] `dart analyze` clean and 57 tests passing.

### Phase 3 — Consumer Build Integration (Complete)

* [x] `app init` discovers protected packages and writes the consumer shim.
* [x] Manifest, checksum, artifact, compatibility, and dependency-lock validation.
* [x] Public import enforcement with file/line diagnostics.
* [x] `app build` wires the shim into Android/Gradle, Xcode/desktop, and run/test paths.
* [x] Two-phase AOT kernel composition and `gen_snapshot` proof.
* [x] Debug/incremental mode rejected with a clear message.
* [x] Consumer integration documentation: [docs/consumer-integration.md](./docs/consumer-integration.md).

### Phase 4 — Licensing Extensibility (Complete)

* [x] Dependency-free `LicenseGate` contract and license status/error types.
* [x] `licensing.mode`, `validation`, `endpoint`, and grace-period configuration.
* [x] Ed25519 signed license tokens, activation, refresh, revocation, expiration, and offline grace.
* [x] Reference client/server example under `examples/licensing/`.
* [x] Documentation: [docs/licensing.md](./docs/licensing.md).

### Phase 5 — Distribution, DX, and Hardening (Complete)

* [x] `publish` command with preflight validation, package-size reporting, and private registry support.
* [x] JSON output mode, stack-trace control, shell completion, and consistent exit codes.
* [x] Ed25519 signing/checksums, reproducible manifest timestamps, source-leak checks, and dependency checks.
* [x] Vendor/consumer quick starts, configuration, publishing, troubleshooting, versioning, and CI documentation.
* [x] GitHub Actions CI workflow.
* [x] See [docs/quickstart.md](./docs/quickstart.md), [docs/publishing.md](./docs/publishing.md), and [docs/versioning.md](./docs/versioning.md).

### Phase 6 — Seamless Toolchain & Advanced Protection (Research Complete)

* [x] Flutter 3.50 tool patch proposal to expose `--frontend-server-starter-path` on build commands.
* [x] `app build --stock-build` path for patched Flutter.
* [x] Independent AOT-library research report with no-go decision.
* [x] Web and pure-Dart strategy decisions.
* [x] See [stock-build-integration.md](./docs/stock-build-integration.md), [aot-independent-libraries.md](./docs/aot-independent-libraries.md), [web-strategy.md](./docs/web-strategy.md), and [pure-dart-strategy.md](./docs/pure-dart-strategy.md).

Read [PLAN_PROGRESS.md](./PLAN_PROGRESS.md) for the detailed completion checklist.

---

## 5. Documentation

The written guides live in [`docs/`](./docs), not under `examples/`. The only example package is the licensing reference under [`examples/licensing/`](./examples/licensing).

| Guide | Description |
| --- | --- |
| [Quick start](./docs/quickstart.md) | Vendor and consumer setup commands |
| [Configuration](./docs/configuration.md) | `protector.yaml` reference |
| [Publishing](./docs/publishing.md) | Preflight, signing, private registry |
| [Consumer integration](./docs/consumer-integration.md) | `app init`, `app build`, platform wiring, debug limits |
| [Licensing](./docs/licensing.md) | Optional license contract and reference client/server |
| [Troubleshooting](./docs/troubleshooting.md) | Common build, verification, and import errors |
| [Versioning](./docs/versioning.md) | Kernel, manifest, API, and signing compatibility |
| [CI](./docs/ci.md) | CI workflow and JSON output |
| [Stock-build integration](./docs/stock-build-integration.md) | Flutter tool patch proposal and `--stock-build` |
| [AOT research](./docs/aot-independent-libraries.md) | Why independent AOT libraries are a no-go today |
| [Web strategy](./docs/web-strategy.md) | Why web is out of scope for kernel artifacts |
| [Pure Dart strategy](./docs/pure-dart-strategy.md) | Future pure-Dart AOT track |

---

## 6. Repository Structure

```text
dart_sdk_protector/
├── README.md               # Project overview, architecture, and quickstart
├── SPECS.md                # Comprehensive technical and product specification
├── PLANS.md                # Milestone breakdown and implementation roadmap
├── PLAN_PROGRESS.md        # Real-time task tracking per milestone
├── CONSTRAINTS.md          # Technical, security, and operational boundaries
├── docs/
│   ├── feasibility.md      # Phase 0 spike report and compiler benchmarks
│   ├── protection.md       # Kernel protection and obfuscation findings
│   ├── consumer-integration.md # Phase 3 consumer shim and build workflow
│   ├── licensing.md        # Phase 4 optional license contract and example
│   ├── quickstart.md       # Vendor and consumer quick start
│   ├── configuration.md    # protector.yaml reference
│   ├── publishing.md       # Preflight and private registry publishing
│   ├── troubleshooting.md  # Common failures and fixes
│   ├── versioning.md       # Kernel/manifest/API compatibility
│   ├── ci.md               # CI pipeline
│   ├── stock-build-integration.md # Flutter tool patch proposal
│   ├── aot-independent-libraries.md # AOT library research
│   ├── web-strategy.md     # Web decision
│   └── pure-dart-strategy.md # Pure Dart decision
├── examples/
│   └── licensing/          # Reference license client/server example
├── tool/
│   └── patches/            # Proposed Flutter tool patch
└── spikes/
    ├── vendor_sdk/         # Minimal sample vendor SDK with secret logic
    ├── dist_sdk/           # Simulated packaged SDK (stubs + compiled dill)
    ├── consumer_app/       # Sample Flutter application consuming the SDK
    └── scripts/            # Compiler driver scripts and starter proxies
```

---

## 7. Developer Workflows (Target Experience)

### For SDK Vendors
```bash
# 1. Initialize configuration in your Dart SDK project
dart_sdk_protector init

# 2. Compile implementation into kernel & generate public stubs
dart_sdk_protector build

# 3. Optional: create a signing key pair, then sign the build
dart_sdk_protector keygen --output keys
dart_sdk_protector build --signing-key keys/signing.key --signing-key-id vendor-key-1

# 4. Verify package integrity and absence of source leaks
dart_sdk_protector verify --package dist --require-signature \
  --public-key keys/signing.pub

# 5. Publish to your private registry
dart_sdk_protector publish --server https://packages.mycompany.com
```

### For Consumers
```bash
# 1. Add dependency to pubspec.yaml
dependencies:
  my_proprietary_sdk:
    hosted: https://packages.mycompany.com
    version: ^1.0.0

# 2. Register protected build integration
dart_sdk_protector app init

# 3. Build your release application normally
dart_sdk_protector app build -- flutter build apk --release
```

---

## 8. Roadmap & Next Steps

- **Milestone 0 (Feasibility Spike):** **COMPLETE** (Gates 0A–0D passed)
- **Milestone 1 (Public API Extraction):** **COMPLETE** — analyzer CLI, stubs, leak detection, and API metadata.
- **Milestone 2 (Packaging & Verification):** **COMPLETE** — `build`, manifest, checksums, Ed25519 signing, `verify`, and `keygen`.
- **Milestone 3 (Consumer Integration):** **COMPLETE** — `app init`, `app build`, import enforcement, and the two-phase AOT shim.
- **Milestone 4 (Licensing Extensibility):** **COMPLETE** — optional contract, signed-token client/server example, revocation, offline grace.
- **Milestone 5 (Distribution & Hardening):** **COMPLETE** — publish, private registry, JSON/CI, docs, and reproducibility.
- **Milestone 6 (Seamless Toolchain):** **RESEARCH COMPLETE** — Flutter tool patch proposal, stock-build mode, AOT/web/pure-Dart decisions.

---

## 9. License

Apache 2.0 (or proprietary commercial dual-license as designated by the vendor).
