# Consumer Integration

- **Phase:** 3
- **Status:** Implemented
- **Related:** [feasibility.md](./feasibility.md), [protection.md](./protection.md)

---

## 1. Commands

```bash
# Register protected packages and generate the shim
dart_sdk_protector app init --project /path/to/consumer_app

# Release/profile build with protected kernels linked
dart_sdk_protector app build --project /path/to/consumer_app -- flutter build apk --release
dart_sdk_protector app build --project /path/to/consumer_app -- flutter build macos --release

# Validate without running Flutter
dart_sdk_protector app build --project /path/to/consumer_app --dry-run -- apk --release

# Remove generated shim state
dart_sdk_protector app build --project /path/to/consumer_app --clean
```

`app init` and `app build` write:

```text
.dart_sdk_protector/
├── consumer_config.json
└── frontend_server_starter.dart
```

The configuration file records the protected packages and their kernel artifacts. The starter is a self-contained Dart script because Flutter launches it with the engine Dart binary before the consumer package graph is fully available.

---

## 2. What `app build` Validates

1. Protected packages are discovered from `.dart_tool/package_config.json`.
2. Each package manifest, checksums, public API hash, and artifact are verified.
3. SDK compatibility constraints are checked.
4. Manifest dependencies are checked against `pubspec.lock` when available.
5. Consumer imports are checked against each package's public import allowlist.
6. The shim is regenerated.
7. Flutter runs with the necessary kernel-injection configuration.

Internal imports are rejected before Flutter starts:

```text
lib/main.dart:2: Import of internal SDK library is not allowed:
package:my_sdk/src/secret_logic.dart. Allowed imports: package:my_sdk/my_sdk.dart
```

---

## 3. How Kernel Injection Works

Flutter's build commands do not all expose `--frontend-server-starter-path` directly. The integration uses the supported build-system inputs:

| Command | Injection mechanism |
| --- | --- |
| `flutter build apk` / `appbundle` / `aar` | Gradle project property `frontend-server-starter-path` |
| `flutter build macos` / `ios` | `FRONTEND_SERVER_STARTER_PATH` environment variable read by the Xcode backend |
| `flutter build linux` / `windows` | `FRONTEND_SERVER_STARTER_PATH` environment variable |
| `flutter run` / `flutter test` | `--frontend-server-starter-path` CLI option |
| `flutter build bundle` | Not supported by this shim |
| `flutter build web` | Not supported; kernel artifacts are not consumed by dart2js/dart2wasm. Tracked in [#5](https://github.com/mtellect/dart_sdk_protector/issues/5). |

For release/profile AOT builds the starter performs:

1. **Phase 1:** compile the consumer app against imported vendor kernels using a temporary package config that omits protected SDK packages.
2. **Component assembly:** append vendor kernel components to the phase-1 kernel. Phase 1 intentionally excludes imported libraries from its own output.
3. **Phase 2:** run the frontend server with `--from-dill=<combined>` and `--aot --tfa` to produce the whole-program AOT kernel.
4. Flutter's normal `gen_snapshot` step consumes that kernel.

The temporary package config and combined kernel are removed after the compile.

---

## 4. Patched Flutter / Stock Build

The repository includes a small Flutter 3.50 tool patch that exposes `--frontend-server-starter-path` on build commands:

```bash
dart_sdk_protector app build --stock-build -- flutter build apk --release
```

Without the patch, use the default Gradle/environment wiring. See [stock-build-integration.md](./stock-build-integration.md).

## 5. Direct Xcode/Gradle Builds

If a consumer builds directly without `dart_sdk_protector app build`, they must provide the starter themselves.

Android/Gradle:

```bash
./gradlew assembleRelease \
  -Pfrontend-server-starter-path=/abs/path/.dart_sdk_protector/frontend_server_starter.dart
```

Xcode:

```bash
FRONTEND_SERVER_STARTER_PATH=/abs/path/.dart_sdk_protector/frontend_server_starter.dart \
  xcodebuild ...
```

Also set:

```bash
DART_SDK_PROTECTOR_CONFIG=/abs/path/.dart_sdk_protector/consumer_config.json
```

The starter also reads `consumer_config.json` from its own directory, so setting the config environment variable is usually optional.

---

## 6. Debug and Hot Reload

The protected SDK's implementation is supplied by a precompiled module. Flutter's resident compiler uses `--incremental`, which is incompatible with `--import-dill`, and appending a full kernel to an incremental output produces duplicate platform components.

Phase 3 therefore rejects incremental/debug compiles in the starter with a clear message:

```text
[dart_sdk_protector] Debug/incremental builds are not supported by this release.
Use a release/profile build or a vendor-provided debug artifact.
```

Recommended workflows:

- Use `flutter build <platform> --release` or `--profile` for protected verification.
- Use an unprotected dev/mock package for rapid UI iteration.
- Provide a vendor-approved debug artifact in a future version if hot reload support is required.

---

## 7. Verification Performed

- Consumer package discovery and manifest verification.
- Public import enforcement, including internal-import rejection.
- Flutter `kernel_snapshot_program` with the generated starter.
- AOT kernel inspection: contains `PROPRIETARY_SALT_DO_NOT_LEAK_XYZ123` and `STATUS_AUTHENTICATED_AND_VERIFIED`, no `Protected SDK stub`.
- `gen_snapshot` produced a 4.2 MB Mach-O dylib from the generated kernel.
- `dart analyze` clean and all tests passing.
