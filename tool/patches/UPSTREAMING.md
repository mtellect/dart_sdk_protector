# Upstreaming the Flutter Tool Patch

The patch targets Flutter 3.50.0 but upstream PRs must be based on current
`flutter/flutter` master. Expect to rebase or regenerate the patch.

## Quick path

From an empty directory:

```bash
/path/to/dart_sdk_protector/tool/upstream_flutter_patch.sh \
  --dir ./flutter --ref 3.50.0
```

If Flutter 3.50 is already installed through FVM, create a lightweight git
worktree instead of cloning:

```bash
FR=$(fvm flutter --version --machine | jq -r .flutterRoot)
/path/to/dart_sdk_protector/tool/upstream_flutter_patch.sh \
  --existing "$FR" --dir ./flutter-upstream --ref 3.50.0
```

For local patch testing against the active FVM SDK, use
`tool/apply_flutter_patch.sh apply` / `revert` instead; it patches and rebuilds
the installed tool snapshot.

Drop `--ref 3.50.0` for a PR based on `upstream/master`. Add `--commit`,
`--push`, or `--pr` when ready.

## 1. Fork and branch

```bash
gh repo fork flutter/flutter --clone
cd flutter
git checkout master
git pull --ff-only
git checkout -b expose-frontend-server-starter-path
```

## 2. Apply the patch

```bash
git apply --check /path/to/dart_sdk_protector/tool/patches/flutter-3.50-protected-sdk-build.patch
git apply /path/to/dart_sdk_protector/tool/patches/flutter-3.50-protected-sdk-build.patch
```

If context drifted:

```bash
git apply -3 /path/to/dart_sdk_protector/tool/patches/flutter-3.50-protected-sdk-build.patch
```

Resolve conflicts and keep the change limited to option-bundle registration plus
the unit test.

## 3. Test

```bash
cd packages/flutter_tools
dart test test/general.shard/runner/options/build_info_options_bundle_test.dart
```

Also exercise the option on a disposable consumer app:

```bash
flutter build apk --release \
  --frontend-server-starter-path=/tmp/frontend_server_starter.dart
```

The starter must be a valid Flutter frontend-server starter.

## 4. Commit and push

```bash
git add packages/flutter_tools/lib/src/runner/options/common_options.dart \
  packages/flutter_tools/test/general.shard/runner/options/build_info_options_bundle_test.dart
git commit -m "[flutter_tools] expose frontend-server-starter-path on build commands"
git push -u origin expose-frontend-server-starter-path
```

## 5. Open the PR

```bash
gh pr create --repo flutter/flutter \
  --base master \
  --title "[flutter_tools] expose frontend-server-starter-path on build commands" \
  --body-file PR_BODY.md
```

Suggested PR body:

> This registers the existing `frontendServerStarterPath` option on Android,
> Apple, and desktop build option bundles. `BuildInfo` already propagates the
> value to Gradle, Xcode, and the build system; this only exposes it on normal
> `flutter build` commands.
>
> This enables custom front-end-server integrations without a wrapper or
> platform-specific environment-variable workaround.
>
> Tests: `packages/flutter_tools/test/general.shard/runner/options/build_info_options_bundle_test.dart`

## Notes

- Follow Flutter's contributor guide and CLA requirements.
- Keep the public surface minimal: no new compiler or engine behavior.
- Do not include consumer-specific tooling in the upstream PR.
- If maintainers prefer a different option name or bundle placement, adapt the
  patch; `dart_sdk_protector app build --stock-build` only needs the resulting
  Flutter build option.
