import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var updaterChannel: FlutterMethodChannel?

  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
    let targetScreen = screen ?? self.screen ?? NSScreen.main
    guard let visible = targetScreen?.visibleFrame else {
      return super.constrainFrameRect(frameRect, to: screen)
    }
    var constrained = frameRect
    let maxW = visible.width
    let maxH = visible.height
    constrained.size.width = min(max(constrained.size.width, min(720, maxW)), maxW)
    constrained.size.height = min(max(constrained.size.height, min(560, maxH)), maxH)
    if constrained.maxX > visible.maxX {
      constrained.origin.x = visible.maxX - constrained.size.width
    }
    if constrained.minX < visible.minX {
      constrained.origin.x = visible.minX
    }
    if constrained.maxY > visible.maxY {
      constrained.origin.y = visible.maxY - constrained.size.height
    }
    if constrained.minY < visible.minY {
      constrained.origin.y = visible.minY
    }
    return constrained
  }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    let targetScreen = self.screen ?? NSScreen.main
    let visibleFrame = targetScreen?.visibleFrame
      ?? NSRect(x: 0, y: 0, width: 1280, height: 820)

    let initialWidth: CGFloat = min(1024, max(min(760, visibleFrame.width), visibleFrame.width * 0.85))
    let initialHeight: CGFloat = min(840, max(min(580, visibleFrame.height), visibleFrame.height * 0.90))
    let windowX = visibleFrame.minX + (visibleFrame.width - initialWidth) / 2.0
    let windowY = visibleFrame.minY + (visibleFrame.height - initialHeight) / 2.0
    let windowFrame = NSRect(x: windowX, y: windowY, width: initialWidth, height: initialHeight)

    self.isRestorable = false
    self.showsResizeIndicator = true
    self.styleMask.insert(.resizable)
    self.minSize = NSSize(width: min(720, visibleFrame.width), height: min(560, visibleFrame.height))
    self.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
    self.setFrame(windowFrame, display: true)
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
