import 'dart:convert';
import 'dart:io';

/// Vendor-side pricing service.
///
/// This is intentionally not exported from `pricing_sdk.dart`; it is the
/// server-side implementation that never ships in the protected SDK.
class PricingServer {
  final Map<String, int> _catalog;
  HttpServer? _server;

  PricingServer({Map<String, int>? catalog})
    : _catalog = catalog ?? const {'widget': 2500, 'gadget': 4200, 'service': 9000};

  Future<void> start({int port = 8080, InternetAddress? address}) async {
    _server = await HttpServer.bind(address ?? InternetAddress.loopbackIPv4, port);
    _server!.listen(_handle, onError: (Object error) {});
  }

  Uri get baseUri {
    final server = _server;
    if (server == null) throw StateError('Server is not started.');
    return Uri(
      scheme: 'http',
      host: server.address.address,
      port: server.port,
    );
  }

  Future<void> close() async {
    await _server?.close(force: true);
    _server = null;
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method != 'POST' || request.uri.path != '/v1/quote') {
        return _json(request, 404, {'error': 'not_found'});
      }

      final body = await utf8.decoder.bind(request).join();
      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        return _json(request, 400, {'error': 'invalid_json'});
      }

      final sku = decoded['sku']?.toString();
      final quantity = (decoded['quantity'] as num?)?.toInt();
      if (sku == null || quantity == null || quantity <= 0) {
        return _json(request, 400, {'error': 'sku_and_quantity_required'});
      }

      final basePrice = _catalog[sku];
      if (basePrice == null) {
        return _json(request, 404, {'error': 'unknown_sku'});
      }

      // Proprietary vendor-side rules; not part of the protected client.
      final discountPercent = quantity >= 10 ? 15 : quantity >= 5 ? 8 : 0;
      final subtotal = basePrice * quantity;
      final discount = subtotal * discountPercent ~/ 100;
      final tax = (subtotal - discount) * 7 ~/ 100;

      return _json(request, 200, {
        'sku': sku,
        'quantity': quantity,
        'unit_price_cents': basePrice,
        'total_cents': subtotal - discount + tax,
        'currency': 'USD',
      });
    } catch (error) {
      return _json(request, 500, {'error': error.toString()});
    }
  }

  void _json(HttpRequest request, int status, Map<String, Object?> body) {
    request.response
      ..statusCode = status
      ..headers.contentType = ContentType.json
      ..write(jsonEncode(body));
    request.response.close();
  }
}
