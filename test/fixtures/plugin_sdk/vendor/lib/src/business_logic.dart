import 'dart:convert';
import 'dart:typed_data';

class SecretBusinessLogic {
  static const String _salt = 'PLUGIN_FIXTURE_SALT';

  String run(String input) => '$_salt:${input.toUpperCase()}';

  Uint8List runBytes(Uint8List input) =>
      Uint8List.fromList(utf8.encode(run(utf8.decode(input))));
}
