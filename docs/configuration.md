# Configuration Reference

`protector.yaml` is read by `build`, `verify`, `publish`, and `app` commands.

```yaml
name: my_proprietary_sdk
entrypoint: lib/my_sdk.dart
output: dist

api:
  include:
    - "lib/my_sdk.dart"
  exclude:
    - "lib/src/internal/**"
  annotation: ProtectedSDKPublic
  treat_underscore_as_private: true

protection:
  strategy: kernel
  embed_source_text: false
  strip_debug_metadata: true
  split_by_target: true
  rename_internal_symbols: false
  generated_paths:
    - flutter_scene_generated

compatibility:
  dart_sdk: ">=3.14.0 <4.0.0"
  flutter_sdk: ">=3.50.0"

distribution:
  format: protected
  registry:
    type: pub           # pub or private
    url: https://pub.dev  # or https://packages.example.com
  package:
    include_docs: true  # default: true
    include_examples: false  # default: false
  publish_server: https://packages.example.com

signing:
  enabled: false
  key_id: vendor-key-1
  private_key: ""
  public_key: ""

licensing:
  mode: none                 # none | vendor-defined | example
  validation: none           # none | remote | offline
  endpoint: https://licenses.example.com
  grace_period_hours: 72
```

## Fields

| Field | Meaning |
| --- | --- |
| `name` | Package name; must match `pubspec.yaml`. |
| `entrypoint` | Public API entrypoint under `lib/`. |
| `output` | Protected package output directory. |
| `api.include` / `api.exclude` | Public API path filters. |
| `api.annotation` | Optional explicit public annotation. |
| `api.treat_underscore_as_private` | Treat `_name` as private. |
| `protection.strategy` | `kernel` in this release. |
| `protection.embed_source_text` | Must remain `false` for protected distribution. |
| `protection.strip_debug_metadata` | Disables debug symbol/metadata emission. |
| `protection.rename_internal_symbols` | Kernel AST renaming of internal classes and private/internal members while preserving public API names. |
| `protection.generated_paths` | Package-relative directories written by build hooks or code generators during a consumer build (e.g. `flutter_scene_generated`). They are excluded from checksums and strict verification; `lib/`, `metadata/`, and `kernel/` are reserved and rejected. |
| `compatibility.dart_sdk` | Required Dart SDK range. |
| `compatibility.flutter_sdk` | Required Flutter SDK range. |
| `distribution.publish_server` | Optional private registry URL. |
| `distribution.registry.type` | Registry type: `pub` or `private`. |
| `distribution.registry.url` | Registry URL (e.g., https://pub.dev or https://packages.example.com). |
| `distribution.package.name` | Package name for publishing. |
| `signing.enabled` | Sign the manifest with Ed25519. |
| `signing.private_key` / `public_key` | Key files (base64 or hex). |
| `licensing.*` | Descriptive metadata; licensing is optional. |

## Reproducible builds

Set `SOURCE_DATE_EPOCH` to a Unix timestamp to pin the manifest creation time:

```bash
SOURCE_DATE_EPOCH=1763769600 dart_sdk_protector build
```

The kernel and manifest content must otherwise be identical for reproducible output.
