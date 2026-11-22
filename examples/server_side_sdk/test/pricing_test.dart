import 'package:pricing_sdk/pricing_sdk.dart';
import 'package:pricing_sdk/src/pricing_server.dart';
import 'package:test/test.dart';

void main() {
  test('quotes are computed by the server', () async {
    final server = PricingServer();
    await server.start(port: 0);
    addTearDown(server.close);

    final sdk = PricingSDK(baseUrl: server.baseUri);
    addTearDown(sdk.close);

    final quote = await sdk.quote(sku: 'widget', quantity: 10);

    expect(quote.sku, equals('widget'));
    expect(quote.quantity, equals(10));
    expect(quote.unitPriceCents, equals(2500));
    expect(quote.totalCents, greaterThan(0));
    expect(quote.currency, equals('USD'));
  });
}
