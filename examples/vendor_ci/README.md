# Vendor CI and Private Registry Workflow

Reference release pipeline for a proprietary SDK vendor.

Copy the workflow and adjust:

- CLI installation method;
- Flutter version matrix;
- package version per supported Dart/Flutter line;
- registry URL and credentials;
- signing key secrets.

## Files

| File | Purpose |
| --- | --- |
| `.github/workflows/release.yml` | Tagged release pipeline |
| `protector.yaml` | Build configuration template |
| `scripts/release.sh` | Local/CI release script |

## Required secrets

- `SIGNING_PRIVATE_KEY` — base64 Ed25519 private key
- `SIGNING_PUBLIC_KEY` — base64 Ed25519 public key
- `PRIVATE_REGISTRY_URL` — e.g. `https://packages.example.com`
- `PRIVATE_REGISTRY_TOKEN` — registry token

## Flow

```text
tag
 |
 v
Flutter matrix
 |
 v
build + sign (+ optional symbol renaming)
 |
 v
verify checksums + signature
 |
 v
publish to private registry
 |
 v
upload package artifact
```

## Important

Kernel artifacts are tied to the Dart compiler version. Build and publish a
separate package version for every supported Flutter/Dart stable line.

Do not share one package version across incompatible SDK versions.
