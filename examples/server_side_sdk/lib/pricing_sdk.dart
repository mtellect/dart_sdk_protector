import 'dart:convert';

import 'package:http/http.dart' as http;

class PriceQuote {
  final String sku;
  final int quantity;
  final int unitPriceCents;
  final int totalCents;
  final String currency;

  const PriceQuote({
    required this.sku,
    required this.quantity,
    required this.unitPriceCents,
    required this.totalCents,
    required this.currency,
  });

  factory PriceQuote.fromJson(Map<String, dynamic> json) {
    return PriceQuote(
      sku: json['sku'] as String,
      quantity: (json['quantity'] as num).toInt(),
      unitPriceCents: (json['unit_price_cents'] as num).toInt(),
      totalCents: (json['total_cents'] as num).toInt(),
      currency: json['currency'] as String? ?? 'USD',
    );
  }
}

/// A thin protected client.
///
/// The discount, tax, and pricing rules live on the vendor backend. The
/// consumer app only receives the result.
class PricingSDK {
  final Uri baseUrl;
  final http.Client _client = http.Client();

  PricingSDK({required this.baseUrl});

  Future<PriceQuote> quote({required String sku, required int quantity}) async {
    final response = await _client.post(
      baseUrl.resolve('/v1/quote'),
      headers: const {'content-type': 'application/json'},
      body: jsonEncode({'sku': sku, 'quantity': quantity}),
    );

    if (response.statusCode != 200) {
      throw StateError(
        'Pricing service returned ${response.statusCode}: ${response.body}',
      );
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid pricing response.');
    }
    return PriceQuote.fromJson(decoded);
  }

  void close() {
    _client.close();
  }
}
