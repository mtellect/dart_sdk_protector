import 'package:cryptography/cryptography.dart';
import 'package:dart_sdk_protector/licensing.dart';
import 'package:dart_sdk_protector_licensing_example/license_client.dart';
import 'package:dart_sdk_protector_licensing_example/license_server.dart';
import 'package:test/test.dart';

void main() {
  group('example license flow', () {
    late SimpleKeyPair signingKey;
    late LicenseServer server;

    setUp(() async {
      signingKey = await Ed25519().newKeyPair();
      server = LicenseServer(
        adminKey: 'admin-test',
        signingKey: signingKey,
        records: [
          LicenseRecord(
            licenseKey: 'KEY-1',
            licenseId: 'license-1',
            entitlements: const ['pro', 'reports'],
            expiresAt: DateTime.now().toUtc().add(const Duration(hours: 1)),
            gracePeriodHours: 2,
            maxDevices: 2,
          ),
        ],
      );
      await server.start(port: 0);
    });

    tearDown(() async {
      await server.close();
    });

    test('activates entitlements and enforces revocation', () async {
      final gate = ExampleLicenseGate(
        baseUrl: server.baseUri,
        publicKeyBase64: server.publicKeyBase64,
        appId: 'consumer-app',
        deviceId: 'device-1',
        cache: MemoryLicenseCache(),
      );
      addTearDown(gate.dispose);

      final status = await gate.initialize(licenseKey: 'KEY-1');
      expect(status.state, equals(LicenseState.active));
      expect(await gate.isEntitled('pro'), isTrue);
      expect(await gate.isEntitled('enterprise'), isFalse);

      await gate.refresh();
      expect(server.revoke('KEY-1'), isTrue);

      final revoked = await gate.refresh();
      expect(revoked.state, equals(LicenseState.revoked));
      expect(await gate.isEntitled('pro'), isFalse);
    });

    test('uses offline grace and then expires using the local clock', () async {
      final clock = _FakeClock(DateTime.now().toUtc());
      final gate = ExampleLicenseGate(
        baseUrl: server.baseUri,
        publicKeyBase64: server.publicKeyBase64,
        appId: 'consumer-app',
        deviceId: 'device-1',
        cache: MemoryLicenseCache(),
        now: () => clock.current,
      );
      addTearDown(gate.dispose);

      expect(
        (await gate.initialize(licenseKey: 'KEY-1')).state,
        LicenseState.active,
      );

      clock.advance(const Duration(hours: 2));
      final grace = await gate.status();
      expect(grace.state, equals(LicenseState.offlineGrace));
      expect(await gate.isEntitled('pro'), isTrue);

      clock.advance(const Duration(hours: 3));
      final expired = await gate.status();
      expect(expired.state, equals(LicenseState.expired));
      expect(await gate.isEntitled('pro'), isFalse);
    });

    test('falls back to the cached entitlement when offline', () async {
      final cache = MemoryLicenseCache();
      final online = ExampleLicenseGate(
        baseUrl: server.baseUri,
        publicKeyBase64: server.publicKeyBase64,
        appId: 'consumer-app',
        deviceId: 'device-1',
        cache: cache,
      );
      addTearDown(online.dispose);
      expect(
        (await online.initialize(licenseKey: 'KEY-1')).state,
        LicenseState.active,
      );

      await server.close();

      final offline = ExampleLicenseGate(
        baseUrl: Uri.parse('http://127.0.0.1:1'),
        publicKeyBase64: server.publicKeyBase64,
        appId: 'consumer-app',
        deviceId: 'device-1',
        cache: cache,
        requestTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(offline.dispose);

      final status = await offline.initialize(licenseKey: 'KEY-1');
      expect(status.isUsable, isTrue);
      expect(await offline.isEntitled('reports'), isTrue);
    });
  });
}

class _FakeClock {
  DateTime current;

  _FakeClock(this.current);

  void advance(Duration duration) {
    current = current.add(duration);
  }
}
