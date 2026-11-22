import Foundation
import FlutterMacOS
import IOKit
import IOKit.ps

/// Native macOS implementation of the Pigeon-generated `BatteryApi` protocol.
///
/// Reads the battery level through IOKit power sources. Returns `-1` when no
/// battery (or no readable capacity) is available.
final class BatteryImplementation: BatteryApi {
  func getBatteryLevel() async throws -> Int64 {
    guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else {
      return -1
    }
    let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
    for source in sources {
      guard let description = IOPSGetPowerSourceDescription(info, source)?.takeRetainedValue() as? NSDictionary else {
        continue
      }
      let maxCapacity = (description[kIOPSMaxCapacityKey] as? Int) ?? 0
      let currentCapacity = (description[kIOPSCurrentCapacityKey] as? Int) ?? 0
      if maxCapacity > 0 {
        return Int64(currentCapacity * 100 / maxCapacity)
      }
    }
    return -1
  }
}
