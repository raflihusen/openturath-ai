import Cocoa
import FlutterMacOS

enum PendingCloseInstall {
  private static var executable: String?
  private static var arguments: [String] = []

  static func arm(executable: String, arguments: [String]) {
    self.executable = executable
    self.arguments = arguments
  }

  static func clear() {
    executable = nil
    arguments = []
  }

  static func launchIfArmed() {
    guard let exe = executable, !exe.isEmpty else { return }
    let args = arguments
    clear()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: exe)
    process.arguments = args
    try? process.run()
  }
}

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationWillTerminate(_ notification: Notification) {
    PendingCloseInstall.launchIfArmed()
    super.applicationWillTerminate(notification)
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
