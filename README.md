# Dart SDK Protector

[![Dart SDK](https://img.shields.io/badge/Dart-3.14.0-blue.svg)](https://dart.dev)
[![Flutter](https://img.shields.io/badge/Flutter-3.50.0-02569B.svg)](https://flutter.dev)
[![Status](https://img.shields.io/badge/Status-Implemented-brightgreen.svg)](./PLAN_PROGRESS.md)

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

## 4. Current Status

The toolchain is implemented and verified:

- `dart analyze`: clean
- `dart test`: 81 tests passing
- licensing example: 3 tests passing
- protected AOT kernel and `gen_snapshot` proof completed
- protected two-package iOS app installed and run on a physical iPhone
  (`prism_vto` + `prism_vto_engine`: camera, tracking, 3D overlay)

### Recent hardening

- `protection.generated_paths` lets a package declare build-hook outputs
  (for example `flutter_scene_generated/`). Declared roots are recorded in the
  manifest and checksum metadata, excluded from strict verification, and
  checked for manifest/checksum agreement. See
  [docs/protection.md](./docs/protection.md#6-build-time-generated-outputs).
- Generated public stubs rewrite `package:*/src/*` imports to the dependency's
  public barrel exports, following direct and transitive `export` directives
  and honoring `show`/`hide`. Unresolved internal imports produce a build
  warning instead of a silent fragile stub. See
  [docs/plugin-sdks.md](./docs/plugin-sdks.md#41-public-library-rewriting).

Beta 0.0.1 productization is in progress: [docs/beta-0.0.1.md](./docs/beta-0.0.1.md).

Current status and progress: [PLAN_PROGRESS.md](./PLAN_PROGRESS.md). Implementation plan: [PLANS.md](./PLANS.md). Next steps: [docs/roadmap.md](./docs/roadmap.md).

---

## 5. Installation

The CLI must be activated or run from source before any of the workflows below.

```bash
git clone <repository-url>
cd dart_sdk_protector
dart pub get
dart pub global activate --source path .
export PATH="$HOME/.pub-cache/bin:$PATH"
dart_sdk_protector doctor
```

Without activation:

```bash
dart run bin/dart_sdk_protector.dart --help
```

Requirements:

- Dart `>=3.14.0 <4.0.0`
- Flutter `>=3.50.0` for Flutter-protected builds
- `flutter precache` and the target platform toolchain

Hosted registries, Windows PATH notes, updates, uninstall, and completion are covered in [docs/installation.md](./docs/installation.md).

---

## 6. Documentation

The written guides live in [`docs/`](./docs). Runnable examples live under [`examples/`](./examples) — basic SDK, consumer app, server-side SDK, and licensing.

| Guide | Description |
| --- | --- |
| [Examples](./examples/README.md) | Vendor, consumer, server-side, and licensing examples |
| [Project status](./PLAN_PROGRESS.md) | Current status and progress log |
| [Implementation plan](./PLANS.md) | Milestones, architecture, and phases |
| [Beta 0.0.1 milestone](./docs/beta-0.0.1.md) | Upstream, symbol hardening, and vendor distribution |
| [Roadmap](./docs/roadmap.md) | Completed milestones and next steps |
| [Repository structure](./docs/repository-structure.md) | Source, docs, examples, and test fixture layout |
| [Specification](./SPECS.md) | Product and technical specification |
| [Constraints](./CONSTRAINTS.md) | Security, toolchain, and operational boundaries |
| [Installation](./docs/installation.md) | Activate or run the CLI, PATH setup, updates |
| [Quick start](./docs/quickstart.md) | Vendor and consumer setup commands |
| [Configuration](./docs/configuration.md) | `protector.yaml` reference |
| [Protection notes](./docs/protection.md) | Kernel contents, symbol renaming, generated outputs |
| [Publishing](./docs/publishing.md) | Preflight, signing, private registry |
| [Consumer integration](./docs/consumer-integration.md) | `app init`, `app build`, platform wiring, debug limits |
| [Licensing](./docs/licensing.md) | Optional license contract and reference client/server |
| [Troubleshooting](./docs/troubleshooting.md) | Common build, verification, and import errors |
| [Versioning](./docs/versioning.md) | Kernel, manifest, API, and signing compatibility |
| [CI](./docs/ci.md) | CI workflow and JSON output |
| [Stock-build integration](./docs/stock-build-integration.md) | Flutter tool patch proposal and `--stock-build` |
| [Plugin SDK support](./docs/plugin-sdks.md) | Plugin-aware packaging, native boundaries, and binding choices |
| [AOT research](./docs/aot-independent-libraries.md) | Why independent AOT libraries are a no-go today |
| [Web strategy](./docs/web-strategy.md) | Why web is out of scope for kernel artifacts |
| [Pure Dart strategy](./docs/pure-dart-strategy.md) | Future pure-Dart AOT track |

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

## 8. License

Apache 2.0 (or proprietary commercial dual-license as designated by the vendor).
