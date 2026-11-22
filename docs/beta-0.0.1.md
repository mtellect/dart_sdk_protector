# Beta 0.0.1 — Upstream, Hardening, and Vendor Distribution

Status: implementation in progress

This milestone turns the validated toolchain into a usable commercial SDK
distribution workflow.

## 1. Upstream Flutter build option

- [x] Patch proposal at `tool/patches/flutter-3.50-protected-sdk-build.patch`.
- [x] Patch checked with `git apply --check`.
- [x] Local apply/revert and Flutter tool snapshot rebuild verified; build help exposes the option.
- [x] Runnable upstream prep script: `tool/upstream_flutter_patch.sh`.
- [x] `app build --stock-build` for patched Flutter.
- [x] Upstream PR opened: https://github.com/flutter/flutter/pull/197161
- [ ] Upstream PR accepted.
- [x] Verified locally on macOS, iOS, and Android with and without `--stock-build`.
- [ ] Verify Linux and Windows on their native hosts/CI (not buildable from macOS).

Patch details: [stock-build-integration.md](./stock-build-integration.md).

## 2. Kernel symbol renaming

- [x] Optional `protection.rename_internal_symbols` and `--rename-symbols`.
- [x] Public API names preserved.
- [x] AST reference and dynamic-invocation rewriting.
- [x] Symbol map at `.dart_tool/dart_sdk_protector/symbol_map.json`.
- [x] Fixture verifies renamed internal names and successful consumer AOT.
- [x] Automated regression test.
- [x] Full kernel AST transformer with vendored `package:kernel`. Details: [kernel-ast-transformer.md](./kernel-ast-transformer.md).
- [ ] String-literal protection — deferred; technically doable, but only raises reverse-engineering effort.

Details and limits: [protection.md](./protection.md).

## 3. Vendor CI and private registry

- [x] Release workflow template: `examples/vendor_ci/.github/workflows/release.yml`.
- [x] Local release script: `examples/vendor_ci/scripts/release.sh`.
- [x] Signed build, strict verification, private-registry publish.
- [x] Reproducible timestamp and Flutter version matrix template.
- [ ] Exercise against a real private registry in CI — doable; blocked on registry credentials, not code.
- [x] Document each registry's credential setup: [private-registry.md](./private-registry.md).

Guides: [ci.md](./ci.md), [publishing.md](./publishing.md), and [private-registry.md](./private-registry.md).


## 4. Plugin SDK support

- [x] Plugin-aware packaging preserves `flutter.plugin` and `flutter.assets`.
- [x] Copies `android/`, `ios/`, `macos/`, `linux/`, `windows/`, `web/`, assets, fonts, and hooks.
- [x] Plugin fixture verifies native files are packaged and `lib/src/` is excluded.
- [ ] Native Android/iOS device/emulator run with a real JNI or Pigeon plugin.
- [x] External-type imports in generated public stubs.
- [x] Packaging coverage for `hook/build.dart`, JNI, and Pigeon placeholders.

Details: [plugin-sdks.md](./plugin-sdks.md).

## Acceptance criteria

- A consumer can use stock `flutter build` with the upstreamed option.
- Internal symbols are renamed while public API names remain stable.
- A vendor pipeline builds, signs, verifies, and publishes per supported Flutter line.
- A consumer builds from a private registry without vendor source.
- End-to-end documentation and tests exist.
