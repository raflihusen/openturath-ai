import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var updaterChannel: FlutterMethodChannel?
  private let fixedWidth: CGFloat = 920

  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    let targetScreen = screen ?? self.screen ?? NSScreen.main
    guard let visible = targetScreen?.visibleFrame else {
      return super.constrainFrameRect(frameRect, to: screen)
    }
    let effectiveWidth = min(fixedWidth, visible.width)
    var constrained = frameRect
    constrained.size.width = effectiveWidth
    constrained.size.height = visible.height
    constrained.origin.y = visible.origin.y
    if constrained.maxX > visible.maxX {
      constrained.origin.x = visible.maxX - effectiveWidth
    }
    if constrained.minX < visible.minX {
      constrained.origin.x = visible.minX
    }
    return constrained
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    let targetScreen = self.screen ?? NSScreen.main
    let visibleFrame = targetScreen?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1280, height: 820)

    let fixedHeight: CGFloat = visibleFrame.height
    let effectiveWidth: CGFloat = min(fixedWidth, visibleFrame.width)
    let windowX = visibleFrame.minX + (visibleFrame.width - effectiveWidth) / 2.0
    let windowY = visibleFrame.origin.y
    let windowFrame = NSRect(x: max(visibleFrame.minX, windowX), y: windowY, width: effectiveWidth, height: fixedHeight)

    self.isRestorable = false
    self.showsResizeIndicator = false
    self.styleMask.remove(.resizable)
    self.styleMask.remove(.fullScreen)
    self.collectionBehavior = [.managed, .fullScreenNone]
    self.minSize = NSSize(width: effectiveWidth, height: fixedHeight)
    self.maxSize = NSSize(width: effectiveWidth, height: fixedHeight)
    self.setFrame(windowFrame, display: true)
    self.standardWindowButton(.zoomButton)?.isEnabled = false
    self.standardWindowButton(.zoomButton)?.isHidden = true
    self.title = "OpenTurath AI"

    updaterChannel = FlutterMethodChannel(name: "com.openturath.ai/updater",
      binaryMessenger: flutterViewController.engine.binaryMessenger)
    updaterChannel?.setMethodCallHandler { call, result in
      switch call.method {
      case "quitForUpdate":
        PendingCloseInstall.clear()
        result(true)
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(300)) {
          NSApp.terminate(nil)
        }
      case "armCloseInstall":
        if let args = call.arguments as? [String: Any],
           let exe = args["executable"] as? String,
           let cmdArgs = args["arguments"] as? [String],
           !exe.isEmpty {
          PendingCloseInstall.arm(executable: exe, arguments: cmdArgs)
          result(true)
        } else {
          result(false)
        }
      case "disarmCloseInstall":
        PendingCloseInstall.clear()
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    RegisterGeneratedPlugins(registry: flutterViewController)
    super.awakeFromNib()
  }
}
