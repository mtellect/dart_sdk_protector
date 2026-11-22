# Private Registry Setup

This guide covers the vendor side of publishing protected packages.

`dart_sdk_protector publish` ultimately invokes:

```bash
dart pub publish --server <registry-url>
```

Credentials are handled by Dart's pub token store, not by `dart_sdk_protector`.

## 1. Generic pub-compatible registry

```bash
dart pub token add https://packages.example.com

dart_sdk_protector publish \
  --config protector.yaml \
  --server https://packages.example.com
```

Or set it in `protector.yaml`:

```yaml
distribution:
  publish_server: https://packages.example.com
```

In CI:

```yaml
env:
  PRIVATE_REGISTRY_URL: https://packages.example.com
  PRIVATE_REGISTRY_TOKEN: ${{ secrets.PRIVATE_REGISTRY_TOKEN }}

steps:
  - run: |
      printf '%s' "$PRIVATE_REGISTRY_TOKEN" | \
        dart pub token add "$PRIVATE_REGISTRY_URL"
```

## 2. JFrog Artifactory

Typical Dart registry URL:

```text
https://<host>/artifactory/api/pub/<repository>
```

Create a scoped token or use a dedicated deployment user in Artifactory, then:

```bash
dart pub token add https://<host>/artifactory/api/pub/<repository>

dart_sdk_protector publish \
  --config protector.yaml \
  --server https://<host>/artifactory/api/pub/<repository>
```

Store the token in CI as `ARTIFACTORY_PUB_TOKEN`.

## 3. Cloudsmith

Typical Dart registry URL:

```text
https://dart.cloudsmith.io/<org>/<repo>/
```

Use a Cloudsmith API key scoped to the repository:

```bash
dart pub token add https://dart.cloudsmith.io/<org>/<repo>/

dart_sdk_protector publish \
  --config protector.yaml \
  --server https://dart.cloudsmith.io/<org>/<repo>/
```

Store the API key in CI as `CLOUDSMITH_API_KEY`.

## 4. Custom/self-hosted registry

Requirements:

- a pub-compatible publish endpoint;
- package version listing;
- tarball storage;
- token authentication;
- optional TLS;
- retention/immutability policy for released versions.

Configure:

```bash
dart pub token add https://registry.example.com
```

Then use `--server` or `distribution.publish_server`.

## 5. CI workflow

Use [`examples/vendor_ci`](../examples/vendor_ci/README.md) as the template.

The important sequence is:

```text
write signing keys
    |
dart pub token add
    |
build + sign
    |
verify strict + signature
    |
publish --server
```

## 6. Security notes

- Use a token scoped only to the target repository.
- Do not use a personal admin token for publishing.
- Store signing keys separately from registry tokens.
- Require signed packages and pin the public key in consumer CI.
- Keep released versions immutable in the registry.
- Never commit tokens or private keys.

## 7. Current limitation

The repository includes a vendor workflow template, but it has not been run
against a live private registry because no registry credentials are available in
this environment. The CLI path is the standard `dart pub publish --server` flow;
registry-specific validation belongs in the vendor's CI.
