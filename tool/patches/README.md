# Flutter Tool Patch: Protected SDK Build Option

- **Target:** Flutter 3.50.0
- **File:** `flutter-3.50-protected-sdk-build.patch`
- **Status:** Proposal; not applied to the active Flutter SDK

## What it changes

Flutter already exposes `--frontend-server-starter-path` on `flutter run` and
`flutter test`. This patch registers the same option for normal build commands:

- Android: `build apk`, `build appbundle`, `build aar`
- Apple: `build ios`, `build macos`
- Desktop: `build linux`, `build windows`

No compiler or engine behavior changes. Existing `BuildInfo` propagation then
passes the path to Gradle, Xcode, or the Flutter build system.

## Verify

```bash
FR="${FLUTTER_ROOT:-$(dirname "$(dirname "$(readlink -f "$(command -v flutter)")")")}"
git -C "$FR" apply --check \
  "$PWD/tool/patches/flutter-3.50-protected-sdk-build.patch"
```

Or use the helper:

```bash
./tool/apply_flutter_patch.sh check
./tool/apply_flutter_patch.sh apply
./tool/apply_flutter_patch.sh revert
```

`apply` and `revert` rebuild the Flutter tool snapshot, which is required for the
running `flutter` command to see the source change.

## Consumer command after applying

```bash
dart_sdk_protector app build --stock-build -- \
  flutter build apk --release
```

## Upstream proposal

Suggested commit title:

```text
[flutter_tools] expose frontend-server-starter-path on build commands
```

Suggested PR body:

> This registers the existing `frontendServerStarterPath` option on Android,
> Apple, and desktop build option bundles. The value is already propagated by
> `BuildInfo` to Gradle/Xcode/the build system. This makes custom front-end
> server integration usable with normal `flutter build` commands without a
> wrapper or environment-variable workaround.

## Test plan

1. Apply the patch to a disposable Flutter 3.50 checkout.
2. Build a consumer app with a custom starter path for Android and macOS.
3. Confirm the kernel snapshot target uses the starter and the app contains the
   protected implementation.
4. Run the Flutter tools unit tests for the affected option bundles:

   ```bash
   cd packages/flutter_tools
   dart test test/general.shard/runner/options/build_info_options_bundle_test.dart
   ```
