# Roadmap

## Current state

The toolchain implements the following completed milestones:

- feasibility and compiler proof of concept;
- public API extraction and leak detection;
- protected kernel compilation and package assembly;
- consumer `app init` / `app build` integration with two-phase AOT;
- optional licensing contract and reference client/server;
- publishing, preflight, JSON/CI output, reproducibility, and documentation;
- research/prototype for stock Flutter build integration and independent AOT libraries.

See [PLAN_PROGRESS.md](../PLAN_PROGRESS.md) for phase-level status, [PLANS.md](../PLANS.md) for the detailed implementation plan, and [beta-0.0.1.md](./beta-0.0.1.md) for the current productization milestone.

## Next steps

1. **Upstream the Flutter tool option**
   - Expose `--frontend-server-starter-path` on Flutter build commands.
   - Patch proposal: [`tool/patches/flutter-3.50-protected-sdk-build.patch`](../tool/patches/flutter-3.50-protected-sdk-build.patch).
   - Fallback: maintain a small Flutter tool fork.

2. **Kernel hardening**
   - Experimental private-symbol renaming is implemented for unique internal names.
   - Full kernel AST transformer and string-literal protection remain future work.
   - Continued source-leak and integrity checks.

3. **Developer experience**
   - Debug artifact workflow for vendors that need hot reload.
   - Multi-SDK and native-asset integration matrix.
   - Vendor CI version matrix across supported Flutter/Dart releases.

4. **Platform tracks**
   - Separate web artifact strategy (JavaScript/Wasm).
   - Pure Dart AOT/server-side protected SDK track.

5. **Advanced research**
   - Independently linkable AOT libraries require compiler/VM/engine work.
   - No-go today; see [aot-independent-libraries.md](./aot-independent-libraries.md).
