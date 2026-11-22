import 'package:my_sdk/my_sdk.dart';

void main() {
  print('=== STARTING CONSUMER APP TEST ===');
  final sdk = MySDK();
  final token = sdk.computeSecretToken("client_request_payload");
  print('COMPUTED TOKEN: $token');
  final result = sdk.processData(7);
  print('COMPUTED RESULT: $result');
  assert(token.contains('PROPRIETARY_SALT'));
  print('=== CONSUMER APP TEST SUCCESSFUL ===');
}
