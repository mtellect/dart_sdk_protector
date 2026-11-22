# Versioning and Compatibility

## Kernel compatibility

Dart kernel (`.dill`) is tied to the Dart compiler version. A kernel built on one Dart version is not guaranteed to load on another.

Vendors should publish artifacts per supported Flutter/Dart version, for example:

| Flutter | Dart | Artifact |
| --- | --- | --- |
| 3.50.x | 3.14.x | `kernel/flutter/my_sdk.dill` built with 3.50 |
| 3.47.x | 3.11.x | separate matrix build |

The manifest records the Dart and Flutter constraints. `app build` rejects incompatible packages.

## Manifest versions

- `schema_version`: manifest structure version.
- `api_version`: public API contract version.
- `format`: artifact format (`dart-kernel-module`).
- `public_api.hash`: canonical public API hash.

Keep `schema_version` stable for compatible additions. Bump it for breaking manifest changes.

## Public API stability

The generated stubs and `api.json` define the consumer contract. Breaking changes should increment `api_version` and the package version.

## Reproducible builds

Set `SOURCE_DATE_EPOCH` and use a stable signing key:

```bash
SOURCE_DATE_EPOCH=1763769600 dart_sdk_protector build \
  --signing-key keys/signing.key --signing-key-id vendor-key-1
```

## Signing key rotation

- Keep `key_id` in the manifest.
- Publish new artifacts with the new key ID.
- Keep the previous public key available for verifying older releases.
- Do not reuse a revoked private key.
