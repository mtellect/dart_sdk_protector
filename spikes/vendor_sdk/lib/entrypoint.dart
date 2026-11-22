// Synthetic compile entrypoint for the vendor SDK
import 'package:my_sdk/my_sdk.dart';

void main() {
  // Reference public API symbols so they are retained
  final sdk = MySDK();
  sdk.computeSecretToken('test');
}
