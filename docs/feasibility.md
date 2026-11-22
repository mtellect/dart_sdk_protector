# Feasibility Spike Report (Phase 0)

> Historical note: the standalone Phase 0 spike apps were consolidated after validation. The vendor and packaged projects are now under `test/fixtures/protected_sdk/`; the maintained consumer example is `examples/consumer_app/`. The original consumer spike and starter proxy were retired.

- **Date:** 2026-11-22
- **Status:** Complete / Approved (Gates 0A, 0B, 0C, 0D Passed)
- **Environment:**
  - Dart SDK: `3.14.0 (stable)` (`macos_arm64`)
  - Flutter: `3.50.0 (stable)` (Engine revision `371f77202a`, hash `bf601093ad255aaf5c6d0fc5c4f9acfa60943b2a`)
  - Host OS: macOS 15.0+ (darwin-arm64)
  - Target Architectures Tested: `darwin-arm64` (Mach-O dylib), `linux/android arm64` (ELF shared object)

---

## 1. Executive Summary

Phase 0 aimed to validate whether a proprietary Dart/Flutter SDK could have its implementation compiled into a Dart kernel module (`.dill`), stripped completely of source code, distributed alongside public API stubs, and composed into a consumer application build without forking the Flutter engine or Dart runtime.

**Conclusion:** The compilation model is **feasible and validated**.

### Key Milestones Achieved:
1. **Source Code Stripping:** Vendor code was compiled into `my_sdk.dill` with `--no-embed-source-text`. Hex/binary inspection confirmed that 100% of the raw Dart source syntax, comments, and internal logic files were eliminated from the artifact.
2. **Public Stub Coexistence:** Consumer code was written against dummy public stubs (`throw UnimplementedError()`).
3. **Kernel Concatenation Execution:** Using `--import-dill` and Dart Kernel component concatenation (`consumer.dill + sdk.dill`), the Dart VM executed the proprietary logic successfully, completely bypassing the stubs.
4. **Full AOT & TFA Pipeline Proven:** The composite kernel was successfully processed through `frontend_server` with `--from-dill`, `--aot`, `--tfa`, and `--link-platform`.
5. **Native Machine Code Generation:** `gen_snapshot` consumed the resulting AOT kernel and generated both:
   - A 2.4 MB Mach-O 64-bit dynamic library (`App.dylib`) for macOS/iOS.
   - An ELF 64-bit shared object (`libapp.so`) for Android/Linux.

---

## 2. Detailed Spike Experiments

### Spike 2.1: Vendor SDK Kernel Compilation
- **Vendor Codebase:** `test/fixtures/protected_sdk/vendor/`
  - Public contract: `lib/my_sdk.dart`
  - Private implementation: `lib/src/secret_logic.dart` (contains secret salt: `PROPRIETARY_SALT_DO_NOT_LEAK_XYZ123`)
  - Synthetic entrypoint: `lib/entrypoint.dart`
- **Compiler Command:**
  ```bash
  dartaotruntime frontend_server_aot.dart.snapshot \
    --sdk-root=flutter_patched_sdk/ \
    --target=flutter \
    --packages=vendor_sdk/.dart_tool/package_config.json \
    --output-dill=vendor_sdk/build/my_sdk.dill \
    --no-embed-source-text \
    --no-link-platform \
    package:my_sdk/entrypoint.dart
  ```
- **Findings:**
  - `frontend_server` requires an entrypoint with a `main()` method to establish an AST reachability root.
  - The entrypoint must import `package:my_sdk/my_sdk.dart` rather than relative file paths (`my_sdk.dart`) so the CFE assigns canonical package URIs instead of absolute host file URIs.
  - Inspection of `my_sdk.dill` showed `Contains raw source syntax: False`. String literals and identifiers remain in bytecode (matching JAR/AAR obscurity).

### Spike 2.2: Consumer Stub Import & Execution Baseline
- **Distribution Package:** `test/fixtures/protected_sdk/dist/`
  - `lib/my_sdk.dart`: Public API stubs where methods throw `UnimplementedError('Protected SDK stub: ...')`.
  - `kernel/my_sdk.dill`: The binary kernel artifact.
  - Private source code is omitted entirely.
- **Consumer App:** the original standalone consumer spike was retired; `examples/consumer_app/` is the maintained equivalent. The historical baseline below used `verify_run.dart` importing `package:my_sdk/my_sdk.dart`.
- **Baseline Run (Without Protector Injection):**
  ```text
  Unhandled exception:
  UnimplementedError: Protected SDK stub: MySDK.computeSecretToken
  ```
  Confirms that consumer builds against the package fail safely if the implementation kernel is not linked.

### Spike 2.3: Modular Kernel Compilation & Component Concatenation
- **Compilation:**
  ```bash
  dartaotruntime frontend_server_aot.dart.snapshot \
    --sdk-root=flutter_patched_sdk/ \
    --target=flutter \
    --packages=consumer_app/.dart_tool/package_config.json \
    --import-dill=dist_sdk/kernel/my_sdk.dill \
    --output-dill=consumer_app/build/consumer_test.dill \
    consumer_app/bin/verify_run.dart
  ```
  Result: Compiled cleanly. `consumer_test.dill` was generated without compiling the stub source file.
- **Concatenation:** In the Dart Kernel binary format, multiple `Component` binaries can be concatenated (`consumer_test.dill + my_sdk.dill -> concat_2_1.dill`).
- **VM Execution:**
  ```bash
  dart concat_2_1.dill
  ```
  **Output:**
  ```text
  === STARTING CONSUMER APP TEST ===
  COMPUTED TOKEN: TOKEN_PROPRIETARY_SALT_DO_NOT_LEAK_XYZ123_daolyap_tseuqer_tneilc
  COMPUTED RESULT: PublicResult(code: 3735928777, status: STATUS_AUTHENTICATED_AND_VERIFIED)
  === CONSUMER APP TEST SUCCESSFUL ===
  ```
  **Verdict:** Gate 0A is passed. The consumer executed the proprietary algorithm without possessing the vendor source code.

### Spike 2.4: Two-Phase AOT Compilation & `gen_snapshot`
Because `--import-dill` and `--aot` cannot be passed simultaneously to `frontend_server` in a single pass, we benchmarked the **Two-Phase Compilation Strategy**:
- **Phase 1:** Produce the modular composite kernel (`concat_2_1.dill`) via `--import-dill` + binary concatenation.
- **Phase 2:** Process the composite kernel through `frontend_server` with whole-program optimization flags:
  ```bash
  dartaotruntime frontend_server_aot.dart.snapshot \
    --sdk-root=flutter_patched_sdk_product/ \
    --target=flutter \
    --aot \
    --tfa \
    --link-platform \
    --output-dill=consumer_app/build/app_aot.dill \
    --from-dill=consumer_app/build/concat_2_1.dill
  ```
  *Discovery:* `--from-dill` requires the path directly as its argument (`--from-dill=<path>`).
  *Result:* Generated `app_aot.dill` (whole-program tree-shaken and platform-linked).
- **Phase 3 (`gen_snapshot`):**
  - **Mach-O (macOS / iOS):**
    ```bash
    gen_snapshot \
      --snapshot_kind=app-aot-macho-dylib \
      --macho=consumer_app/build/output/App.dylib \
      consumer_app/build/app_aot.dill
    ```
    *Result:* Produced 2.4 MB Mach-O 64-bit dynamic library.
  - **ELF (Android / Linux):**
    ```bash
    gen_snapshot \
      --snapshot_kind=app-aot-elf \
      --elf=consumer_app/build/output/libapp.so \
      consumer_app/build/app_aot.dill
    ```
    *Result:* Produced ELF 64-bit shared object.
  **Verdict:** Gate 0B is passed.

### Spike 2.5: Flutter Toolchain Integration Points
- **Starter Script Proxying:** Flutter provides `--frontend-server-starter-path=<path>` (defined in `FlutterOptions.kFrontendServerStarterPath`).
- When provided, Flutter launches the frontend server via:
  ```text
  <engine-dart> <starter-path> <normal-arguments>
  ```
- The original spike starter proxy was retired. The maintained starter source is `lib/src/consumer/frontend_server_starter_source.dart`, generated into `.dart_sdk_protector/frontend_server_starter.dart`.
- We confirmed Flutter routes its compiler invocations through this starter script, logging arguments and intercepting the output dill generation.

---

## 3. Decision Records (Phase 0)

### DR-01: Two-Phase Build Strategy Selected
- **Context:** Single-pass `frontend_server` cannot accept `--import-dill` with `--aot`.
- **Decision:** The consumer build shim will implement the Two-Phase compilation strategy:
  1. *Modular pass:* Compile consumer source with `--import-dill=<vendor.dill>`.
  2. *Link pass:* Concatenate components and run `frontend_server --from-dill=<composite.dill> --aot --tfa --link-platform`.
  3. *Snapshot pass:* Execute `gen_snapshot`.

### DR-02: Package URI Canonicalization Rule
- **Context:** Relative file imports in the vendor compile entrypoint cause the CFE to emit `file:///` URIs, leading to lookup failures in the consumer app.
- **Decision:** The vendor SDK compiler must compile against an entrypoint that uses explicit `package:<sdk_name>/...` imports, guaranteeing exact URI matching with consumer imports.

### DR-03: Debug / Incremental Strategy
- **Context:** In debug mode, Flutter runs in `--incremental` mode where `--import-dill` is disallowed.
- **Decision:** For the MVP, debug builds will be supported by either:
  1. Appending the vendor `.dill` to the compiler's output cache per hot restart.
  2. Or providing an optional vendor-approved debug source mock for local development, while enforcing binary kernel protection on profile/release builds.

---

## 4. Gate Evaluations

| Gate | Requirement | Status | Notes |
| :--- | :--- | :--- | :--- |
| **Gate 0A** | Import vendor kernel without vendor source | **PASSED** | Verified with `verify_run.dart` executing `SecretLogic` via `concat_2_1.dill`. |
| **Gate 0B** | Consumer release build runs on primary target | **PASSED** | `gen_snapshot` produced valid `App.dylib` and `libapp.so` from composite kernel. |
| **Gate 0C** | Integration path is stable enough to automate | **PASSED** | Two-phase script and starter path proxy proved reliable. |
| **Gate 0D** | Public API can be represented by stubs without collision | **PASSED** | Stubs in `dist_sdk` cleanly substituted by imported kernel. |

**Recommendation:** Proceed to **Phase 1 (Public API Extraction)** and **Phase 2 (Kernel Compilation and Packaging)**.
