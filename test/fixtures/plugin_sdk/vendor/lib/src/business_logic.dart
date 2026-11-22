class SecretBusinessLogic {
  static const String _salt = 'PLUGIN_FIXTURE_SALT';

  String run(String input) => '$_salt:${input.toUpperCase()}';
}
