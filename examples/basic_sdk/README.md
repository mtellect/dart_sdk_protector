# Basic Protected SDK

This example shows the core model:

- `ExampleSDK` is public.
- `processData` and `createToken` are public methods.
- `Engine` and its algorithms are internal and are not exported.
- Consumers receive generated stubs, not `lib/src/engine.dart`.

## Build

```bash
flutter pub get
dart_sdk_protector build --config protector.yaml
dart_sdk_protector verify --package dist --strict
```

The output layout:

```text
dist/
├── lib/example_sdk.dart
├── kernel/flutter/example_sdk.dill
└── metadata/
```

`dist/lib/example_sdk.dart` contains only public signatures. The implementation is compiled into `dist/kernel/flutter/example_sdk.dill`.

## Inspect the public surface

```bash
cat dist/lib/example_sdk.dart
cat dist/metadata/api.json
```

## Important

Do not put real secrets in this SDK. A kernel module removes source text, but string literals and members remain inspectable. Sensitive authorization belongs on a vendor backend.

See the repository's [protection notes](../../docs/protection.md) and [constraints](../../CONSTRAINTS.md).
