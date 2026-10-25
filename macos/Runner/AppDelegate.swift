import Cocoa
import FlutterMacOS

/// 文档通道暂存 Finder 送来的文件。
/// Dart 就绪后，文档通道投递 open。
final class DocumentsBridge {
  static let shared = DocumentsBridge()

  private var pending: [[String: String]] = []
  private var channel: FlutterMethodChannel?
  /// Dart 调过 takePending 才置位。未就绪只入队。
  private var dartReady = false

  /// 在控制器可用时挂通道。重复调用无副作用。
  func attach(controller: FlutterViewController) {
    guard channel == nil else { return }
    let created = FlutterMethodChannel(
      name: "qfli_note/documents", binaryMessenger: controller.engine.binaryMessenger)
    created.setMethodCallHandler { [weak self] call, result in
      guard call.method == "takePending" else {
        result(FlutterMethodNotImplemented)
        return
      }
      guard let bridge = self else {
        result([])
        return
      }
      // takePending 就是 Dart 就绪信号。
      bridge.dartReady = true
      let list = bridge.pending
      bridge.pending.removeAll()
      result(list)
    }
    channel = created
  }

  /// 就绪后直推 open。
  /// 未就绪时暂存文档。
  func deliver(_ document: [String: String]) {
    if dartReady, let channel = channel {
      channel.invokeMethod("open", arguments: document)
    } else {
      pending.append(document)
    }
  }

  /// 重置时拆除通道。
  /// 重置时清除状态。
  /// 重复调用无副作用。
  func reset() {
    // 先摘处理器，旧 messenger 就不能再置就绪。
    channel?.setMethodCallHandler(nil)
    dartReady = false
    channel = nil
    pending.removeAll()
  }
}

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.isFileURL {
      DocumentsBridge.shared.deliver(["path": url.path, "name": url.lastPathComponent])
    }
  }
}
