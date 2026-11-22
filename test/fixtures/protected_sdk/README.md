# Protected SDK Integration Fixture

Internal fixture used by packaging, publishing, and consumer integration tests.

- `vendor/` — minimal vendor SDK project
- `dist/` — prebuilt protected package used as a stable fixture

The vendor fixture needs a package config:

```bash
cd test/fixtures/protected_sdk/vendor
flutter pub get
```

CI runs this before the test suite. The `.dart_tool/` directory is generated and ignored.
