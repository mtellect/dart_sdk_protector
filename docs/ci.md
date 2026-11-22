# CI

The repository workflow runs:

- `dart pub get`
- `flutter pub get` in `test/fixtures/protected_sdk/vendor`
- `dart analyze`
- `dart test`
- licensing example `dart pub get`, `dart analyze`, `dart test`
- protected spike SDK build and strict verification

Machine-readable output:

```bash
dart_sdk_protector --json verify --package dist
dart_sdk_protector --json publish --config protector.yaml --dry-run
```

JSON events are written to stdout; warnings/errors are JSON lines on stderr.

Recommended vendor pipeline:

```bash
dart_sdk_protector build --config protector.yaml
dart_sdk_protector verify --package dist --strict --require-signature \
  --public-key keys/signing.pub
dart_sdk_protector publish --config protector.yaml --force \
  --server "$PRIVATE_REGISTRY_URL"
```

Use `SOURCE_DATE_EPOCH` and a stable signing key for reproducible, verifiable artifacts.
