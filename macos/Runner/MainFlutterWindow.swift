import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    // 引擎在 viewWillAppear 启动。
    // 须在 Dart 握手前挂通道。
    DocumentsBridge.shared.attach(controller: flutterViewController)

    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  override func close() {
    // 关窗前重置文档通道。
    DocumentsBridge.shared.reset()
    super.close()
  }
}
