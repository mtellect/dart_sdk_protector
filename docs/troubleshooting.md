# Troubleshooting

## `dart_sdk_protector: command not found`

Activate the CLI and add the pub global bin directory to `PATH`:

```bash
dart pub global activate --source path /path/to/dart_sdk_protector
export PATH="$HOME/.pub-cache/bin:$PATH"
```

Or run it directly:

```bash
dart pub global run dart_sdk_protector --help
dart run /path/to/dart_sdk_protector/bin/dart_sdk_protector.dart --help
```

See [installation.md](./installation.md).

## `Missing .dart_tool/package_config.json`

Run `flutter pub get` or `dart pub get` in the project before building.

## `Could not locate gen_snapshot`

Run `flutter precache` and verify the Flutter installation. Flutter 3.50 uses architecture-specific names such as `gen_snapshot_arm64`.

## `Debug/incremental builds are not supported`

Protected debug builds are intentionally rejected in this release. Use `--release` or `--profile`, or an unprotected development package.

## `Import of internal SDK library is not allowed`

Use only the public import URIs listed in the SDK's `metadata/api.json`. Public imports are usually the SDK entrypoint.

## `Package does not support target "flutter"`

Rebuild the protected package with the Flutter target, then refresh the consumer with `flutter pub get`.

## `Missing LICENSE`

Add a `LICENSE` file to the vendor project root before publishing. The build copies it into `dist/`.

## `Checksum mismatch` / `Manifest signature verification failed`

Do not edit package files after building. Rebuild the package and verify with the pinned public key.

## `Manifest is not signed`

Sign the vendor build with `keygen` and `--signing-key`, then verify with `--public-key`.
