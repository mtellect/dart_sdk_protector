# Plugin SDK Support

- **Status:** Plugin-aware packaging and external stub imports implemented; device/emulator native runs pending
- **Related:** [protection.md](./protection.md), [kernel-ast-transformer.md](./kernel-ast-transformer.md)

---

## 1. Two supported shapes

### Normal package that uses a plugin

Recommended when the native capability already exists in a public plugin.

```text
my_sdk/                         # protected normal Dart package
├── lib/
│   ├── my_sdk.dart              # public wrappers
│   └── src/business_logic.dart  # protected
└── pubspec.yaml                 # depends on camera, maps, etc.
```

This is the simplest supported path. The plugin keeps its native folders and is
resolved normally by the consumer.

### Protected Flutter plugin

Used when the vendor owns native Android/iOS code.

```text
flutter_plugin_sdk/
├── lib/
│   ├── flutter_plugin_sdk.dart  # public API stubs in dist
│   └── src/                     # compiled into kernel, not shipped
├── android/                     # visible native code
├── ios/                         # visible native code
├── assets/                      # copied
├── hook/                        # copied, if present
└── pubspec.yaml                 # flutter.plugin preserved in dist
```

The Dart side is protected. Native platform code is visible by design.

## 2. What plugin-aware packaging preserves

`dart_sdk_protector` now detects `flutter.plugin` and preserves:

- `flutter.plugin` and its platform declarations;
- `flutter.assets`, fonts, and shaders;
- `android/`, `ios/`, `macos/`, `linux/`, `windows/`, `web/`;
- `assets/`, `fonts/`, `shaders/`, `hook/`;
- generated native files inside those directories.

It still excludes vendor `lib/` source and ships only public stubs plus the
protected kernel.

Native directories are included in checksums, signing, strict verification, and
package size checks.

## 3. Binding choices

| Need | Recommended |
| --- | --- |
| Android and iOS camera/maps/AR host APIs | Pigeon |
| Android-only Java/Kotlin, ARCore, direct JNI | JNIgen |
| Shared C/C++ library across platforms | FFIgen |
| ARKit | Swift/Objective-C plugin code, usually Pigeon |
| ARCore | Kotlin/Java, Pigeon or JNIgen |

Generated Dart bindings are compiled into the protected kernel. Native symbol
names, JNI class names, Pigeon host code, and FFI exported symbols remain
visible.

## 4. Public API rule

Public stubs now import external `package:` and `dart:` types used in the
vendor API, including re-exported names:

```dart
import 'package:camera/camera.dart';

class SecureCamera {
  CameraController get controller;
}
```

Wrapping generated bindings behind vendor-owned types is still the safer
default. Native symbol names remain visible even when the Dart wrappers are
protected.

### 4.1 Public library rewriting

The analyzer sees the library that **defines** a type, which is often a
`package:*/src/*` path. Generated stubs rewrite those imports to a public
library when the dependency exports the same symbols:

```text
package:camera/src/camera_controller.dart
  -> package:camera/camera.dart

package:camera_platform_interface/src/types/camera_description.dart
  -> package:camera_platform_interface/camera_platform_interface.dart
```

Resolution reads the vendor's `.dart_tool/package_config.json`, scans the
dependency's public `lib/` libraries (skipping `src/`), and follows direct and
transitive `export` directives with `show`/`hide` combinators.

If no public library provably covers every referenced symbol, the build keeps
the internal import and prints a warning naming the URI and symbols. That
warning is the signal to re-export the type from the dependency or wrap it in a
vendor-owned type. The rewrite is best-effort; it never guesses through a
partial export.

## 5. Verification

Current fixture:

```text
test/fixtures/plugin_sdk/
```

It verifies that a protected plugin package contains:

- `lib/plugin_sdk.dart` stub only, including `dart:typed_data` imports;
- no `lib/src/`;
- `android/` (including placeholder JNI), `ios/`/`macos/` (including a real Pigeon battery API),
  `hook/build.dart`, and `assets/`;
- `flutter.plugin` and `flutter.assets` in the distribution pubspec;
- valid checksums and strict package verification.

Analyzer coverage for missing stub context:

- `test/api/external_stub_imports_test.dart` builds a local package that
  defines `CameraController` under `lib/src/` and checks that generated stubs
  import the public barrel instead, plus a partial-export warning case.
- `test/api/public_import_resolver_test.dart` covers direct and transitive
  exports, relative exports, `show`/`hide`, root-library preference, and
  missing package config.

Still required, and not runnable from this repository's unit tests:

- Android device/emulator test with a real JNI or Pigeon plugin;
- iOS device/simulator test with Swift/Objective-C;
- FFIgen compile-and-link native-assets test against a C library.

Protected-consumer device coverage for the VTO engine (camera, MediaPipe,
`flutter_scene` hooks) is tracked in
[#6](https://github.com/mtellect/dart_sdk_protector/issues/6).

The fixture now ships a real Pigeon `BatteryApi` (macOS via IOKit, iOS via
`UIDevice`, Android via `BatteryManager`). It is exercised end to end by the
macOS consumer integration build in `test/consumer/plugin_app_build_integration_test.dart`,
which calls `PluginSdk().getBatteryLevel()` against the protected kernel.

## 6. Security boundary

Protected:

- Dart business logic;
- Dart wrappers;
- generated Dart bindings.

Visible:

- Kotlin/Java/Swift/Objective-C/C/C++;
- JNI names and descriptors;
- platform channel names;
- native symbols and libraries;
- assets and permissions.

Do not store long-lived secrets or authorization decisions in native code.
