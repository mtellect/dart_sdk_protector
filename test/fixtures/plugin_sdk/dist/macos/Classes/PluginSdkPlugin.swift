import AppKit
import FlutterMacOS

public class PluginSdkPlugin: NSObject, FlutterPlugin {
  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(
      name: "plugin_sdk",
      binaryMessenger: registrar.messenger
    )
    let instance = PluginSdkPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)

    // Wire up the Pigeon-exposed native battery API.
    BatteryApiSetup.setUp(
      binaryMessenger: registrar.messenger,
      api: BatteryImplementation()
    )
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    if call.method == "getPlatformVersion" {
      let version = ProcessInfo.processInfo.operatingSystemVersion
      result("macOS \(version.majorVersion).\(version.minorVersion)")
    } else {
      result(FlutterMethodNotImplemented)
    }
  }
}
