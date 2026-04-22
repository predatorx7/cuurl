import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // Show the title centered in the title bar. No toolbar is attached, so
    // AppKit centers the title automatically.
    self.title = "cuUrl"
    self.titleVisibility = .visible
    self.titlebarAppearsTransparent = false
    self.toolbar = nil

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }
}
