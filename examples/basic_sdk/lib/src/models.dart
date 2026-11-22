class PublicResult {
  final int code;
  final String status;

  const PublicResult(this.code, this.status);

  @override
  String toString() => 'PublicResult(code: $code, status: $status)';
}
