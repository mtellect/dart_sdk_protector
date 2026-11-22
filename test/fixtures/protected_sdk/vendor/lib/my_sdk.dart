library my_sdk;

import 'src/secret_logic.dart';

export 'src/secret_logic.dart' show PublicResult;

class MySDK {
  final SecretLogic _logic = SecretLogic();

  String computeSecretToken(String input) {
    return _logic.obfuscatedHash(input);
  }

  PublicResult processData(int value) {
    return _logic.heavyAlgorithm(value);
  }
}
