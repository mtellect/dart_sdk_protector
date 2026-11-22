# Example Consumer App

This is a minimal Flutter app that consumes [`../basic_sdk`](../basic_sdk).

It imports only the public entrypoint:

```dart
import 'package:example_sdk/example_sdk.dart';
```

It does not import `package:example_sdk/src/...`.

## 1. Build the protected SDK first

From the repository root:

```bash
cd examples/basic_sdk
flutter pub get
cd ../..
dart run bin/dart_sdk_protector.dart build --config examples/basic_sdk/protector.yaml
```

## 2. Generate host platform files

The example keeps only the shared Flutter code. Generate the platform folders you need:

```bash
cd examples/consumer_app
flutter create --platforms=android,macos .
flutter pub get
```

## 3. Register and build

From the repository root:

```bash
dart run bin/dart_sdk_protector.dart app init --project examples/consumer_app
dart run bin/dart_sdk_protector.dart app build --project examples/consumer_app -- \
  flutter build macos --release
```

Android:

```bash
dart run bin/dart_sdk_protector.dart app build --project examples/consumer_app -- \
  flutter build apk --release
```

Release/profile AOT is supported. Debug/hot reload is intentionally rejected; see [consumer integration](../../docs/consumer-integration.md).

If you applied the Flutter tool patch, add `--stock-build`:

```bash
dart run bin/dart_sdk_protector.dart app build --project examples/consumer_app --stock-build -- \
  flutter build macos --release
```
