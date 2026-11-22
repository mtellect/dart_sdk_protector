import 'dart:async';
import 'dart:io';

import 'package:dart_sdk_protector_licensing_example/license_server.dart';

Future<void> main(List<String> args) async {
  final rawPort =
      Platform.environment['LICENSE_SERVER_PORT'] ??
      (args.isNotEmpty ? args[0] : '');
  final port = int.tryParse(rawPort) ?? 8080;

  final server = LicenseServer(
    adminKey: Platform.environment['LICENSE_ADMIN_KEY'] ?? 'dev-admin-key',
    records: [
      LicenseRecord(
        licenseKey: 'DEMO-LICENSE-KEY',
        licenseId: 'license-demo-001',
        entitlements: const ['pro', 'reports'],
        expiresAt: DateTime.now().toUtc().add(const Duration(days: 365)),
        gracePeriodHours: 72,
        maxDevices: 2,
      ),
    ],
  );

  await server.start(port: port);
  stdout.writeln('License server listening at ${server.baseUri}');
  stdout.writeln('Public key: ${server.publicKeyBase64}');
  stdout.writeln('Demo license key: DEMO-LICENSE-KEY');
  stdout.writeln('Admin key: ${server.adminKey}');

  await Completer<void>().future;
}
