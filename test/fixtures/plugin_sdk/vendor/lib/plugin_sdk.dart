library plugin_sdk;

import 'src/business_logic.dart';

class PluginSdk {
  String process(String input) => SecretBusinessLogic().run(input);
}
