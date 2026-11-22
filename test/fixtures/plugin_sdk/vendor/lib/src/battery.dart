library plugin_sdk.src.battery;

import 'battery_api.g.dart';

/// Vendor-owned wrapper around the Pigeon-generated [BatteryApi] binding.
///
/// The generated binding lives under `lib/src/` so it is compiled into the
/// protected kernel but not shipped as source in the distribution stubs.
class Battery {
  Battery() : _api = BatteryApi();

  final BatteryApi _api;

  /// Returns the current battery level as a percentage (0-100), or -1 when the
  /// host cannot report a battery level.
  Future<int> getBatteryLevel() async => _api.getBatteryLevel();
}
