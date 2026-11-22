import 'package:flutter/widgets.dart';
import 'package:my_sdk/my_sdk.dart';

void main() {
  runApp(const ConsumerApp());
}

class ConsumerApp extends StatelessWidget {
  const ConsumerApp({super.key});

  @override
  Widget build(BuildContext context) {
    final sdk = MySDK();
    final token = sdk.computeSecretToken("client_request_payload");
    final result = sdk.processData(7);

    return Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: Text(
          'Token: $token\nResult: $result',
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
