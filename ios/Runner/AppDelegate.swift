import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "QfliNoteDocuments") {
      DocumentsPlugin.register(with: registrar)
    }
  }
}

/// 冷启动时，桥接暂存「文件」App 送来的 Markdown。
/// Dart 通过 takePending 取走文档。
/// 桥接为沙箱外的安全作用域 URL 开启访问。
/// 桥接向 Dart 传递真实路径。
/// Dart 通过 dart:io 读写文档。
/// 桥接在引擎析构时释放访问权。
final class DocumentsPlugin: NSObject, FlutterPlugin, FlutterSceneLifeCycleDelegate {
  private var channel: FlutterMethodChannel?
  private var pending: [[String: String]] = []
  private var scoped: [URL] = []
  private var dartReady = false

  static func register(with registrar: FlutterPluginRegistrar) {
    let instance = DocumentsPlugin()
    let channel = FlutterMethodChannel(name: "qfli_note/documents", binaryMessenger: registrar.messenger())
    instance.channel = channel
    registrar.addMethodCallDelegate(instance, channel: channel)
    registrar.addApplicationDelegate(instance)
    if #available(iOS 13.0, *) {
      registrar.addSceneDelegate(instance)
    }
    // 发布实例后，引擎析构才回调 detach。
    registrar.publish(instance)
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard call.method == "takePending" else {
      result(FlutterMethodNotImplemented)
      return
    }
    // 只有 takePending 置就绪。此后打开事件直接投递。
    dartReady = true
    let list = pending
    pending.removeAll()
    result(list)
  }

  /// 就绪前先排队，避免冷启动丢文档。
  private func accept(_ url: URL) {
    guard url.isFileURL else { return }
    if url.startAccessingSecurityScopedResource() { scoped.append(url) }
    let doc = ["path": url.path, "name": url.lastPathComponent]
    if dartReady, let channel = channel {
      channel.invokeMethod("open", arguments: doc)
    } else {
      pending.append(doc)
    }
  }

  /// 只停止成功开启的作用域，各停一次。
  private func releaseScopes() {
    for url in scoped { url.stopAccessingSecurityScopedResource() }
    scoped.removeAll()
  }

  // iOS 12 及以下 / 未启用 Scene 时走 AppDelegate。
  func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    accept(url)
    return url.isFileURL
  }

  @available(iOS 13.0, *)
  func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions?) -> Bool {
    for context in connectionOptions?.urlContexts ?? [] {
      accept(context.url)
    }
    return false
  }

  @available(iOS 13.0, *)
  func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) -> Bool {
    for context in URLContexts {
      accept(context.url)
    }
    return !URLContexts.isEmpty
  }

  /// 引擎析构回调：清理通道、就绪标记与作用域。
  @objc(detachFromEngineForRegistrar:)
  func detachFromEngine(for registrar: FlutterPluginRegistrar) {
    // 先摘除方法调用处理器。随后释放通道。
    channel?.setMethodCallHandler(nil)
    channel = nil
    dartReady = false
    // 清除队列，避免后续投递失效路径。
    pending.removeAll()
    releaseScopes()
  }

  deinit {
    releaseScopes()
  }
}
