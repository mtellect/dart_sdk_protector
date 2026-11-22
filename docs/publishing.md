# Publishing

## Preflight

`publish` validates the package before invoking pub:

```bash
dart_sdk_protector publish --config protector.yaml --dry-run
```

Preflight checks:

- manifest, checksums, artifact hashes, API hash, and source leakage;
- optional signature with a pinned public key;
- `LICENSE` (required);
- `README.md` and `CHANGELOG.md` (recommended);
- changelog version mention;
- package size and largest files;
- vendor dependency constraints against `pubspec.lock` when available.

## Private registry

```bash
dart_sdk_protector publish \
  --config protector.yaml \
  --server https://packages.example.com
```

The command runs the equivalent of:

```bash
dart pub publish --server https://packages.example.com
```

Use `--dry-run` for validation without uploading, and `--force` in CI after a successful preflight.

## Signed packages

```bash
dart_sdk_protector verify --package dist \
  --public-key keys/signing.pub --require-signature --strict
dart_sdk_protector publish --config protector.yaml \
  --require-signature --public-key keys/signing.pub
```

## CI

```bash
dart_sdk_protector build --config protector.yaml
dart_sdk_protector verify --package dist --strict --require-signature \
  --public-key keys/signing.pub
dart_sdk_protector publish --config protector.yaml --force \
  --server "$PRIVATE_REGISTRY_URL"
```

Publishing unsigned packages is allowed by the tool but produces a warning. Missing `LICENSE` is a preflight error.

Registry-specific credential setup: [private-registry.md](./private-registry.md).
