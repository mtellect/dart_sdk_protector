# Licensing Extensibility

- **Phase:** 4
- **Status:** Reference implementation
- **Contract:** `lib/src/licensing/license_gate.dart`
- **Example:** [`examples/licensing/`](../examples/licensing)

---

## 1. Position

Licensing is optional and vendor-defined.

- The protector core does not require a licensing backend.
- The protected package build does not inject licensing code.
- Vendors may implement their own `LicenseGate`.
- The example client/server is a reference implementation, not a production entitlement service.

Client-side checks are **advisory**. A determined user can patch a client application. High-value authorization, usage limits, revocation, and entitlement decisions must be enforced by a vendor-controlled backend.

---

## 2. Contract

```dart
abstract interface class LicenseGate {
  Future<LicenseStatus> initialize({
    required String licenseKey,
    Map<String, String> metadata = const {},
  });

  Future<LicenseStatus> status();

  Future<LicenseEntitlement?> entitlement(String feature);

  Future<bool> isEntitled(String feature);

  Future<LicenseStatus> refresh();

  Future<void> dispose();
}
```

States:

- `uninitialized`
- `active`
- `offlineGrace`
- `expired`
- `revoked`
- `invalid`

Errors:

- `LicenseException`
- `LicenseExpiredException`
- `LicenseRevokedException`
- `LicenseValidationException`

The contract is exported from `package:dart_sdk_protector/licensing.dart` and is dependency-free.

---

## 3. Configuration

`protector.yaml` supports:

```yaml
licensing:
  mode: vendor-defined   # none | vendor-defined | example
  validation: remote      # none | remote | offline
  endpoint: https://licenses.example.com
  grace_period_hours: 72
```

The values are recorded in `metadata/sdk_manifest.json` under `licensing`. They are descriptive; the tool does not generate or call licensing code automatically.

---

## 4. Example Client

Location: [`examples/licensing/`](../examples/licensing)

```dart
final gate = ExampleLicenseGate(
  baseUrl: Uri.parse('https://licenses.example.com'),
  publicKeyBase64: '<vendor Ed25519 public key>',
  appId: 'com.example.app',
  deviceId: 'device-id',
  cache: FileLicenseCache(File('/secure/cache/license.token')),
);

final status = await gate.initialize(licenseKey: 'CUSTOMER_LICENSE_KEY');
if (status.state == LicenseState.active) {
  if (await gate.isEntitled('pro')) {
    // Run protected operation.
  }
}
```

The example provides:

- signed license tokens;
- expiration handling;
- offline grace period;
- cached entitlement state;
- refresh;
- revocation-aware validation;
- Ed25519 token verification.

Run the example:

```bash
cd examples/licensing
dart pub get
dart test
dart run bin/license_server.dart
```

The server prints its URL, public key, demo license key, and admin key. The demo license is `DEMO-LICENSE-KEY`.

---

## 5. Example Server

Endpoints:

| Method | Path | Purpose |
| --- | --- | --- |
| GET | `/health` | Health check |
| POST | `/v1/licenses/activate` | Activate a license key and bind a device |
| POST | `/v1/licenses/validate` | Validate and refresh a signed token |
| POST | `/v1/licenses/refresh` | Alias for validate |
| POST | `/v1/licenses/revoke` | Revoke a license (requires `x-admin-key`) |

Token format:

```text
base64url(payload-json).base64url(ed25519-signature)
```

The payload includes license ID, app ID, device ID, entitlements, issue/expiry timestamps, grace period, revocation flag, and key ID.

The example server uses in-memory records. Production deployments need durable storage, authentication, rate limiting, audit logging, and a proper key-management system.

---

## 6. Server-Side Enforcement

The example server demonstrates the minimum backend responsibilities:

- validate license ownership and app identity;
- enforce activation/device limits;
- return signed entitlement tokens;
- revoke licenses;
- make revocation observable through validation/refresh.

Sensitive operations should be checked against the backend, not only the local `LicenseGate`.

---

## 7. Integration Guidance

An SDK may:

1. accept a `LicenseGate` implementation from the host application, or
2. include an optional licensing module with its own transport and cache, or
3. keep licensing entirely outside the protected SDK.

The protector build pipeline does not require any of these choices.

---

## 8. Verification

Root project:

```bash
dart analyze
dart test
```

Licensing example:

```bash
cd examples/licensing
dart analyze
dart test
```

The example tests cover activation, entitlement checks, revocation, offline grace, expiration, and cached offline fallback.
