import 'package:example_sdk/example_sdk.dart';
import 'package:flutter/widgets.dart';

void main() {
  runApp(const ExampleConsumerApp());
}

class ExampleConsumerApp extends StatelessWidget {
  const ExampleConsumerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final sdk = ExampleSDK();
    final result = sdk.processData(7);
    final token = sdk.createToken('consumer-demo');

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Result: $result'),
            Text('Token: $token'),
          ],
        ),
      ),
    );
  }
}
