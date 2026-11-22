// Stubs for consumer analysis and IDE
library my_sdk;

class PublicResult {
  final int code;
  final String status;

  const PublicResult(this.code, this.status);

  @override
  String toString() => throw UnimplementedError('Protected SDK stub');
}

class MySDK {
  String computeSecretToken(String input) => throw UnimplementedError('Protected SDK stub');
  PublicResult processData(int value) => throw UnimplementedError('Protected SDK stub');
}
