# Quick Start

## Install the CLI

From the repository:

```bash
dart pub get
dart pub global activate --source path .
export PATH="$HOME/.pub-cache/bin:$PATH"
dart_sdk_protector doctor
```

See [installation.md](./installation.md) for hosted activation, Windows PATH, updates, and uninstall.

## Vendor: protect and distribute an SDK

```bash
cd my_proprietary_sdk
dart_sdk_protector init
# edit protector.yaml and the public API
dart_sdk_protector analyze
dart_sdk_protector build
dart_sdk_protector verify --package dist
dart_sdk_protector publish --config protector.yaml --dry-run
```

A signed build:

```bash
dart_sdk_protector keygen --output keys
dart_sdk_protector build \
  --signing-key keys/signing.key \
  --signing-key-id vendor-key-1 \
  --rename-symbols
dart_sdk_protector verify --package dist --public-key keys/signing.pub \
  --require-signature --strict
```

## Consumer: use a protected SDK

```bash
cd my_flutter_app
flutter pub get
dart_sdk_protector app init
dart_sdk_protector app build -- flutter build macos --release
```

Android:

```bash
dart_sdk_protector app build -- flutter build apk --release
```

iOS:

```bash
dart_sdk_protector app build -- flutter build ios --release
```

## Important boundaries

- Release/profile AOT builds are supported.
- Debug/incremental builds are rejected because the resident compiler cannot safely import the protected kernel.
- Web is not supported by the kernel-module format.
- Client-side licensing is advisory; enforce sensitive decisions server-side.

For patched Flutter builds:

```bash
dart_sdk_protector app build --stock-build -- flutter build apk --release
```

See [consumer-integration.md](./consumer-integration.md), [publishing.md](./publishing.md), and [stock-build-integration.md](./stock-build-integration.md).
