library plugin_sdk;

import 'dart:typed_data';

import 'src/business_logic.dart';

class PluginSdk {
  String process(String input) => SecretBusinessLogic().run(input);

  Uint8List processBytes(Uint8List input) =>
      SecretBusinessLogic().runBytes(input);
}
