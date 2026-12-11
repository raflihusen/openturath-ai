import Cocoa
import CoreGraphics
import Darwin
import FlutterMacOS
import MachO

class MainFlutterWindow: NSWindow {
  private var updaterChannel: FlutterMethodChannel?
  private var screenSecurityChannel: FlutterMethodChannel?
  private var secureActive = false
  private var captureGuardTimer: Timer?
  private var lastCaptureFlag = false

  override func awakeFromNib() {
    #if !DEBUG
    Self.denyDebuggerAttachOnce()
    #endif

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
      switch call.method {
      case "setSecure":
        let args = call.arguments as? [String: Any]
        let enabled = (args?["enabled"] as? Bool) ?? false
        DispatchQueue.main.async {
          self?.applySecureWindow(enabled: enabled)
        }
        result(true)
      case "checkRuntimeIntegrity":
        result(Self.isRuntimeClean())
      case "checkCaptureState":
        let active = Self.hasActiveScreenRecordingProcess()
        DispatchQueue.main.async {
          self?.lastCaptureFlag = active
          self?.screenSecurityChannel?.invokeMethod("onScreenCaptureChanged", arguments: active)
        }
        result(active)
      default:
        result(FlutterMethodNotImplemented)
      }
    }

    RegisterGeneratedPlugins(registry: flutterViewController)
    super.awakeFromNib()
  }

  private func applySecureWindow(enabled: Bool) {
    secureActive = enabled
    self.sharingType = enabled ? .none : .readOnly
    captureGuardTimer?.invalidate()
    captureGuardTimer = nil
    if !enabled {
      if lastCaptureFlag {
        lastCaptureFlag = false
        screenSecurityChannel?.invokeMethod("onScreenCaptureChanged", arguments: false)
      }
      return
    }
    captureGuardTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
      self?.pollCaptureAndTamper()
    }
  }

  private func pollCaptureAndTamper() {
    guard secureActive else { return }
    var captured = false
    if self.sharingType != .none {
      self.sharingType = .none
      captured = true
    }
    if Self.hasActiveScreenRecordingProcess() {
      captured = true
    }
    if captured != lastCaptureFlag {
      lastCaptureFlag = captured
      screenSecurityChannel?.invokeMethod("onScreenCaptureChanged", arguments: captured)
    }
  }

  private static func hasActiveScreenRecordingProcess() -> Bool {
    // Catatan: self.sharingType = .none sudah memblokir capture OS secara native.
    // Jangan mengecek com.apple.screencaptureui di runningApplications karena macOS
    // membiarkan daemon tersebut hidup permanen di latar belakang setelah 1x dipakai.
    // Hanya deteksi proses CLI `screencapture` aktif atau jendela overlay rekaman nyata di layar.
    for app in NSWorkspace.shared.runningApplications {
      if let execName = app.executableURL?.lastPathComponent.lowercased(),
         execName == "screencapture" {
        return true
      }
    }
    if let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]] {
      for win in windows {
        let owner = (win[kCGWindowOwnerName as String] as? String ?? "").lowercased()
        let alpha = (win[kCGWindowAlpha as String] as? Double) ?? 1.0
        let bounds = win[kCGWindowBounds as String] as? [String: Any]
        let w = (bounds?["Width"] as? Double) ?? 0
        let h = (bounds?["Height"] as? Double) ?? 0
        if owner == "screencapture" {
          return true
        }
        if owner == "screencaptureui" && alpha > 0.05 && w >= 60 && h >= 40 {
          return true
        }
        let title = (win[kCGWindowName as String] as? String ?? "").lowercased()
        let recordingMarkers = [
          "screen recording",
          "perekaman layar",
          "تسجيل الشاشة",
        ]
        if owner == "control center" &&
            recordingMarkers.contains(where: { title.contains($0) }) {
          return true
        }
      }
    }
    return false
  }

  #if !DEBUG
  private static func denyDebuggerAttachOnce() {
    typealias PtraceFn = @convention(c) (CInt, pid_t, caddr_t?, CInt) -> CInt
    guard let handle = dlopen(nil, RTLD_NOW),
          let sym = dlsym(handle, "ptrace") else { return }
    let fn = unsafeBitCast(sym, to: PtraceFn.self)
    _ = fn(31, 0, nil, 0) // PT_DENY_ATTACH = 31
  }
  #endif

  private static func isRuntimeClean() -> Bool {
    // 1. Cek P_TRACED via sysctl
    var info = kinfo_proc()
    var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
    let rc = sysctl(&mib, UInt32(mib.count), &info, &size, nil, 0)
    if rc == 0 && (info.kp_proc.p_flag & P_TRACED) != 0 {
      return false
    }
    // 2. Cek injeksi library DYLD
    if let injected = ProcessInfo.processInfo.environment["DYLD_INSERT_LIBRARIES"],
       !injected.isEmpty {
      return false
    }
    // 3. Cek image Frida / Substrate / Cycript di ruang memori proses
    let count = _dyld_image_count()
    let blocked = ["frida", "substrate", "cycript", "libhooker", "sslkillswitch"]
    for i in 0..<count {
      if let cname = _dyld_get_image_name(i) {
        let lower = String(cString: cname).lowercased()
        if blocked.contains(where: { lower.contains($0) }) {
          return false
        }
      }
    }
    return true
  }
}
