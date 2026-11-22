# Stock-Build Integration Proposal

- **Phase:** 6
- **Status:** Prototype patch, not applied to the system Flutter SDK
- **Patch:** [`tool/patches/flutter-3.50-protected-sdk-build.patch`](../tool/patches/flutter-3.50-protected-sdk-build.patch)
- **Tested against:** Flutter 3.50.0

---

## 1. Problem

Flutter exposes `--frontend-server-starter-path` on `flutter run` and `flutter test`, but not on normal build commands. The consumer shim therefore uses platform-specific fallbacks:

- Android: Gradle project property `frontend-server-starter-path`;
- macOS/iOS/Linux/Windows: `FRONTEND_SERVER_STARTER_PATH` environment variable;
- run/test: the CLI option.

A small Flutter tool change makes the protected workflow a normal build option.

---

## 2. Patch

The patch adds `BuildInfoOptions.frontendServerStarterPath` to the existing option bundles for:

- Android builds (`build apk`, `build appbundle`, `build aar`);
- Apple builds (`build ios`, `build macos`);
- desktop builds (`build linux`, `build windows`).

Flutter already carries this value through `BuildInfo`:

- Gradle receives `-Pfrontend-server-starter-path=...`;
- Xcode receives `FRONTEND_SERVER_STARTER_PATH`;
- the build system receives `FrontendServerStarterPath`.

The change is limited to option registration; no compiler or engine behavior changes.

Apply and verify:

```bash
FLUTTER_ROOT=$(dirname "$(dirname "$(readlink -f "$(which flutter)")")")
git -C "$FLUTTER_ROOT" apply --check \
  tool/patches/flutter-3.50-protected-sdk-build.patch
git -C "$FLUTTER_ROOT" apply \
  tool/patches/flutter-3.50-protected-sdk-build.patch
```

Or use the helper:

```bash
./tool/apply_flutter_patch.sh check
./tool/apply_flutter_patch.sh apply
./tool/apply_flutter_patch.sh revert
```

`apply` and `revert` invalidate and rebuild the Flutter tool snapshot. Editing the Flutter source alone is not enough because `flutter` normally runs the cached `flutter_tools.snapshot`.

Then:

```bash
dart_sdk_protector app build --stock-build -- flutter build apk --release
```

`app build` adds the starter flag directly instead of relying on the Gradle property or environment variable.

---

## 3. Verification Plan

1. Apply the patch to a disposable Flutter 3.50 checkout.
2. Run `flutter build macos --release --frontend-server-starter-path=<starter>`.
3. Confirm `kernel_snapshot_program` uses the starter and generates an app.dill containing the vendor implementation.
4. Repeat for Android and one desktop target.
5. Run the existing consumer tests without the Gradle/environment fallbacks.

The patch has been checked with `git apply --check` against Flutter 3.50.0. It has not been applied to the active system SDK.

---

## 4. Upstream Proposal

Suggested upstream change:

- register `frontendServerStarterPath` for build commands;
- document it as a hidden/verbose option;
- add a Flutter tools test that asserts the option is accepted by `build apk`, `build ios`, `build macos`, `build linux`, and `build windows`.

This is a small, isolated tool change. The alternative is a maintained Flutter fork; the patch is preferable while upstreaming.

Quick upstream script from an empty directory:

```bash
/path/to/dart_sdk_protector/tool/upstream_flutter_patch.sh \
  --dir ./flutter --ref 3.50.0
```

With an existing FVM Flutter checkout, use a git worktree instead of a full
clone:

```bash
FR=$(fvm flutter --version --machine | jq -r .flutterRoot)
/path/to/dart_sdk_protector/tool/upstream_flutter_patch.sh \
  --existing "$FR" --dir ./flutter-upstream --ref 3.50.0
```

Step-by-step upstream instructions: [`tool/patches/UPSTREAMING.md`](../tool/patches/UPSTREAMING.md).

---

## 5. Limitations

- The option remains hidden/non-public.
- `flutter build bundle` still needs a separate integration path.
- The patch does not make Flutter understand protected package manifests; it only exposes the existing starter hook.
- A future upstream design could discover protected packages from `package_config.json` automatically, but that is a larger change.
