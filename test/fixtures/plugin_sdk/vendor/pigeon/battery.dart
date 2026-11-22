// Copyright 2026 the dart_sdk_protector project authors. All rights reserved.
// Use of this source code is governed by a BSD-style license that can be
// found in the LICENSE file.

import 'package:pigeon/pigeon.dart';

@ConfigurePigeon(
  PigeonOptions(
    dartOut: 'lib/src/battery_api.g.dart',
    dartOptions: DartOptions(),
    kotlinOut:
        'android/src/main/kotlin/com/example/plugin_sdk/BatteryApi.g.kt',
    kotlinOptions: KotlinOptions(package: 'com.example.plugin_sdk'),
    swiftOut: [
      'ios/Classes/BatteryApi.g.swift',
      'macos/Classes/BatteryApi.g.swift',
    ],
    swiftOptions: SwiftOptions(),
  ),
)

// Host API exposed natively on each platform and consumed by the plugin through
// Pigeon-generated type-safe bindings. The Dart binding is compiled into the
// protected kernel (under lib/src/) while the host-language implementations
// remain visible native code.
@HostApi()
abstract class BatteryApi {
  /// Returns the current battery level as a percentage (0-100), or -1 when the
  /// host cannot report a battery level.
  @async
  int getBatteryLevel();
}
