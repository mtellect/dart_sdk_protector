import 'dart:async';
import 'dart:io';

import 'package:pricing_sdk/src/pricing_server.dart';

Future<void> main(List<String> args) async {
  final port = int.tryParse(
        Platform.environment['PRICING_SERVER_PORT'] ??
            (args.isNotEmpty ? args[0] : ''),
      ) ??
      8080;

  final server = PricingServer();
  await server.start(port: port);
  stdout.writeln('Pricing server listening at ${server.baseUri}');
  await Completer<void>().future;
}
