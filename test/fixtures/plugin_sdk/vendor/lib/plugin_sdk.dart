library plugin_sdk;

import 'package:flutter/services.dart';

import 'src/battery.dart';
import 'src/business_logic.dart';

class PluginSdk {
  static const MethodChannel _channel = MethodChannel('plugin_sdk');
  final Battery _battery = Battery();

  Future<String?> getPlatformVersion() async {
    final version = await _channel.invokeMethod<String>('getPlatformVersion');
    return SecretBusinessLogic().run(version ?? 'unknown');
  }

  /// Returns the current battery level as a percentage (0-100), exposed through
  /// Pigeon-generated type-safe bindings to the host platform.
  Future<int> getBatteryLevel() async => _battery.getBatteryLevel();
}
