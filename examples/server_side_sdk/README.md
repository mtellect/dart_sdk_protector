# Server-Side SDK Example

This example demonstrates the recommended security boundary for high-value logic.

The protected SDK contains only a thin client:

```dart
final quote = await sdk.quote(sku: 'widget', quantity: 10);
```

The pricing rules, discounts, tax, and catalog live in the vendor-side server:

```text
examples/server_side_sdk/lib/src/pricing_server.dart
```

That server file is not exported and is not part of the consumer package. The `.dill` contains the client code, not the server-side pricing algorithm.

## Run the server

```bash
dart pub get
dart run bin/pricing_server.dart
```

## Test the client and server

```bash
dart test
```

## Build the protected client

From the repository root:

```bash
dart run bin/dart_sdk_protector.dart build --config examples/server_side_sdk/protector.yaml
dart run bin/dart_sdk_protector.dart verify --package examples/server_side_sdk/dist --strict
```

## Security note

Putting the algorithm in a `.dill` only removes source text. A determined consumer can inspect the kernel. For pricing, entitlement, fraud checks, or other sensitive decisions, keep the authoritative logic on the server as this example does.
