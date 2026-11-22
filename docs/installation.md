# Installation

`dart_sdk_protector` is a Dart CLI package.

## Requirements

- Dart SDK `>=3.14.0 <4.0.0`
- Flutter `>=3.50.0` for the Flutter target and consumer build integration
- Flutter engine artifacts available locally:

  ```bash
  flutter precache
  ```

- The platform toolchain needed for the consumer target (Android SDK, Xcode, etc.)

## Activate from this repository

The package currently has `publish_to: none`, so activate it from source:

```bash
git clone <repository-url>
cd dart_sdk_protector
dart pub get
dart pub global activate --source path .
```

Ensure the pub global executable directory is on `PATH`:

```bash
export PATH="$HOME/.pub-cache/bin:$PATH"
```

On Windows, the directory is typically:

```text
%LOCALAPPDATA%\Pub\Cache\bin
```

To verify:

```bash
dart_sdk_protector --help
dart_sdk_protector doctor
```

## Run without activating

From the repository root:

```bash
dart run bin/dart_sdk_protector.dart build --config protector.yaml
```

If you are outside the repository, use the global executable or:

```bash
dart pub global run dart_sdk_protector build --config /path/to/protector.yaml
```

## Activate from a hosted registry

If the package is published to a registry:

```bash
dart pub global activate dart_sdk_protector
# or a private registry
dart pub global activate dart_sdk_protector --hosted-url https://packages.example.com
```

## Update

Re-run the same activation command. For a path activation:

```bash
dart pub global activate --source path /path/to/dart_sdk_protector
```

## Uninstall

```bash
dart pub global deactivate dart_sdk_protector
```

## Shell completion

```bash
dart_sdk_protector completion --shell bash
dart_sdk_protector completion --shell zsh
dart_sdk_protector completion --shell fish
```

## Version alignment

Use the same Dart/Flutter SDK for:

- activating the CLI,
- building the protected package,
- building the consumer application.

Kernel artifacts are tied to the Dart compiler version. See [versioning.md](./versioning.md).
