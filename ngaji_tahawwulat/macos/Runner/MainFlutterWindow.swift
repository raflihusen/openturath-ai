import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var updaterChannel: FlutterMethodChannel?
  private var screenSecurityChannel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController

    let targetScreen = self.screen ?? NSScreen.main
    let visibleFrame = targetScreen?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1280, height: 820)
    let defaultWidth = min(1160.0, visibleFrame.width)
    let defaultHeight = visibleFrame.height
    let windowX = visibleFrame.origin.x + (visibleFrame.width - defaultWidth) / 2.0
    let windowFrame = NSRect(x: windowX, y: visibleFrame.origin.y, width: defaultWidth, height: defaultHeight)

    self.isRestorable = false
    self.minSize = NSSize(width: 720, height: 640)
    self.setFrame(windowFrame, display: true)
    self.title = "Maktabah Fikih Tahawwulat"

    updaterChannel = FlutterMethodChannel(
      name: "id.openturath.ngajitahawwulat/updater",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    updaterChannel?.setMethodCallHandler { call, result in
      guard call.method == "quitForUpdate" else { result(FlutterMethodNotImplemented); return }
      result(true)
      DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(300)) {
        NSApp.terminate(nil)
      }
    }

    screenSecurityChannel = FlutterMethodChannel(
      name: "id.openturath.ngajitahawwulat/screen_security",
      binaryMessenger: flutterViewController.engine.binaryMessenger
    )
    screenSecurityChannel?.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setSecure" else { result(FlutterMethodNotImplemented); return }
      let args = call.arguments as? [String: Any]
      let enabled = (args?["enabled"] as? Bool) ?? false
      DispatchQueue.main.async {
        self?.sharingType = enabled ? .none : .readOnly
      }
      result(true)
    }

    RegisterGeneratedPlugins(registry: flutterViewController)
    super.awakeFromNib()
  }
}
