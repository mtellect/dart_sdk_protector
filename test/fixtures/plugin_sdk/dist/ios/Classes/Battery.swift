import Foundation
import Flutter
import UIKit

/// Native iOS implementation of the Pigeon-generated `BatteryApi` protocol.
final class BatteryImplementation: BatteryApi {
  func getBatteryLevel() async throws -> Int64 {
    UIDevice.current.isBatteryMonitoringEnabled = true
    let level = UIDevice.current.batteryLevel
    guard level >= 0 else {
      return -1
    }
    return Int64(level * 100)
  }
}
