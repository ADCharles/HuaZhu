import Flutter
import HuaZhuBackdrop
import UIKit
import Darwin
import Security

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate, UIDocumentPickerDelegate {
  private var platformChannel: FlutterMethodChannel?
  private var headerLayoutProbe: IosHeaderLayoutProbe?
  private var keyboardToolbar: IosKeyboardToolbar?
  private var documentChannel: FlutterMethodChannel?
  private var documentResult: FlutterResult?
  private var documentTemporary: URL?
  private var menuChannel: FlutterMethodChannel?
  private let systemMenu = IosSystemMenuPresenter()
  private let textMenu = IosTextMenuPresenter()
  private var textMenuChannel: FlutterMethodChannel?
  override func application(_ app: UIApplication, open url: URL,
                            options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    if SceneDelegate.isPaymentReturn(url) { return true }
    return super.application(app, open: url, options: options)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.applicationRegistrar
    if #unavailable(iOS 26.0) {
      let messenger = registrar.messenger()
      registrar.register(GlassFactory(messenger), withId: "huazhu/backdrop")
      FlutterMethodChannel(name: "huazhu/backdrop", binaryMessenger: messenger)
        .setMethodCallHandler { call, result in
          if call.method == "supported" { result(true) }
          else { result(FlutterMethodNotImplemented) }
        }
    }
    registrar.register(IosNavigationBarFactory(messenger: registrar.messenger()), withId: "ecjtu/ios_navigation")
    var switchGesturePolicy = FlutterPlatformViewGestureRecognizersBlockingPolicyEager
    #if HZ_FLUTTER_NATIVE_TOUCHES
    if #available(iOS 26.0, *) {
      switchGesturePolicy = FlutterPlatformViewGestureRecognizersBlockingPolicyDoNotBlockGesture
    }
    #endif
    registrar.register(IosSwitchFactory(messenger: registrar.messenger()),
      withId: "ecjtu/ios_switch", gestureRecognizersBlockingPolicy: switchGesturePolicy)
    if #available(iOS 26.0, *) {
      registrar.register(IosGlassControlFactory(messenger: registrar.messenger()),
        withId: "huazhu/ios_glass")
    }
    registrar.register(IosIconButtonFactory(messenger: registrar.messenger()), withId: "ecjtu/ios_icon_button")
    registrar.register(IosTextFieldFactory(messenger: registrar.messenger()), withId: "ecjtu/ios_text_field")
    registrar.register(IosSearchNavigationFactory(messenger: registrar.messenger()), withId: "ecjtu/ios_search_navigation")
    let textMenus = FlutterMethodChannel(name: "ecjtu/ios_text_menu", binaryMessenger: registrar.messenger())
    textMenuChannel = textMenus
    textMenus.setMethodCallHandler { [weak self] call, result in
      if call.method == "dismiss" {
        self?.textMenu.dismiss(id: (call.arguments as? [String: Any])?["id"] as? String)
        result(nil); return
      }
      guard call.method == "show", let args = call.arguments as? [String: Any],
        let items = args["items"] as? [String], let x = args["x"] as? Double,
        let y = args["y"] as? Double, let width = args["width"] as? Double,
        let height = args["height"] as? Double else { result(FlutterMethodNotImplemented); return }
      guard let self = self else { result(nil); return }
      self.textMenu.show(id: args["id"] as? String, items: items, rect: CGRect(x: x, y: y, width: width, height: height),
        dark: args["dark"] as? Bool == true, view: self.foregroundRootController?.view, result: result)
    }
    let platform = FlutterMethodChannel(name: "ecjtu/ios_platform", binaryMessenger: registrar.messenger())
    platformChannel = platform
    keyboardToolbar = IosKeyboardToolbar(
      windowProvider: { [weak self] in self?.foregroundRootController?.view.window },
      onDismiss: { [weak platform] in platform?.invokeMethod("keyboardDismissed", arguments: nil) },
      onFocus: { [weak platform] forward in platform?.invokeMethod("keyboardFocus", arguments: forward) },
      onInset: { [weak platform] height in
        platform?.invokeMethod("keyboardAccessoryHeight", arguments: height)
      })
    platform.setMethodCallHandler { [weak self] call, result in
      if call.method == "presentGlassAlert", #available(iOS 26.0, *) {
        guard let host = self?.foregroundRootController,
              let values = call.arguments as? [String: Any] else { result(false); return }
        IosGlassControlFactory.presentAlert(values, from: host, result: result)
        return
      }
      if call.method == "sharePage" {
        guard var host = self?.foregroundRootController,
              let address = call.arguments as? String,
              let url = URL(string: address) else { result(nil); return }
        while let next = host.presentedViewController { host = next }
        let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        if let popover = share.popoverPresentationController {
          popover.sourceView = host.view
          popover.sourceRect = CGRect(x: host.view.bounds.midX, y: host.view.bounds.maxY - 76,
                                      width: 1, height: 1)
        }
        host.present(share, animated: true)
        result(nil)
        return
      }
      if call.method == "captureSurface" {
        guard let root = self?.foregroundRootController?.view,
              root.window != nil, let values = call.arguments as? [String: NSNumber],
              let x = values["x"], let y = values["y"],
              let width = values["width"], let height = values["height"] else {
          result(nil); return
        }
        let rect = CGRect(x: x.doubleValue, y: y.doubleValue,
          width: width.doubleValue, height: height.doubleValue).intersection(root.bounds)
        guard !rect.isEmpty, !rect.isNull, !rect.isInfinite else { result(nil); return }
        // Read the current hierarchy without resizing any live platform view.
        // This image exists only while a Flutter modal covers that surface.
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(root.window?.screen.scale ?? 2, 2)
        format.preferredRange = .standard
        format.opaque = true
        var captured = false
        let image = UIGraphicsImageRenderer(size: rect.size, format: format).image { context in
          context.cgContext.translateBy(x: -rect.minX, y: -rect.minY)
          captured = root.drawHierarchy(in: root.bounds, afterScreenUpdates: false)
        }
        guard captured, let cgImage = image.cgImage else { result(nil); return }
        // Avoid PNG compression on UIKit's main thread and PNG decoding in Dart.
        // The underlay remains a private, in-memory snapshot until modal dismissal.
        DispatchQueue.global(qos: .userInitiated).async {
          let width = cgImage.width, height = cgImage.height
          let rowBytes = width * 4
          var bytes = Data(count: rowBytes * height)
          let copied = bytes.withUnsafeMutableBytes { storage -> Bool in
            guard let bitmap = CGContext(data: storage.baseAddress,
              width: width, height: height, bitsPerComponent: 8,
              bytesPerRow: rowBytes, space: CGColorSpaceCreateDeviceRGB(),
              bitmapInfo: CGBitmapInfo.byteOrder32Big.rawValue |
                CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            bitmap.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
          }
          DispatchQueue.main.async {
            if copied {
              result(["bytes": FlutterStandardTypedData(bytes: bytes),
                "width": width, "height": height, "rowBytes": rowBytes])
            } else { result(nil) }
          }
        }
        return
      }
      if call.method == "finishStartup" {
        if let scene = self?.foregroundRootController?.view.window?.windowScene?.delegate as? SceneDelegate {
          scene.finishStartup { result(nil) }
        } else {
          result(nil)
        }
        return
      }
      if call.method == "setAppearance", let mode = call.arguments as? String {
        let style: UIUserInterfaceStyle = mode == "dark" ? .dark
          : mode == "light" ? .light : .unspecified
        if let window = self?.foregroundRootController?.view.window {
          if let scene = window.windowScene?.delegate as? SceneDelegate {
            scene.applyAppearance(style)
          } else {
            window.overrideUserInterfaceStyle = style
            window.rootViewController?.overrideUserInterfaceStyle = style
          }
        }
        result(nil)
        return
      }
      if call.method == "setKeyboardAppearance",
        let values = call.arguments as? [String: Any],
        let accent = values["accent"] as? NSNumber {
        self?.keyboardToolbar?.updateAppearance(dark: values["dark"] as? Bool == true,
          accent: accent.uint32Value)
        result(nil)
        return
      }
      guard call.method == "getInfo" else { result(FlutterMethodNotImplemented); return }
      DispatchQueue.main.async { self?.installHeaderLayoutProbe() }
      #if DEBUG || targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("--ios-native-input-preview") {
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
          guard let root = self?.foregroundRootController, root.presentedViewController == nil else { return }
          let preview = UINavigationController(rootViewController: IosNativeInputPreview())
          preview.modalPresentationStyle = .fullScreen
          root.present(preview, animated: false)
        }
      }
      #endif
      let info = Bundle.main.infoDictionary ?? [:]
      let sdk = info["DTSDKName"] as? String ?? ""
      let sdkMajor = Int(sdk.filter { $0.isNumber || $0 == "." }.split(separator: ".").first ?? "0") ?? 0
      var nativeTabs = false
      if #available(iOS 26.0, *) { nativeTabs = sdkMajor >= 26 }
      let groups = self?.keychainGroups(info) ?? (current: "", legacy: "")
      result(["systemVersion": UIDevice.current.systemVersion,
              "sdkVersion": sdk, "nativeTabs": nativeTabs,
              "isPad": UIDevice.current.userInterfaceIdiom == .pad,
              "keychainGroup": groups.current,
              "legacyKeychainGroup": groups.legacy,
              "version": info["CFBundleShortVersionString"] as? String ?? "",
              "build": info["CFBundleVersion"] as? String ?? ""])
    }
    let menu = FlutterMethodChannel(name: "ecjtu/ios_menu", binaryMessenger: registrar.messenger())
    menuChannel = menu
    menu.setMethodCallHandler { [weak self] call, result in
      guard call.method == "show",
        let args = call.arguments as? [String: Any],
        let items = args["items"] as? [String],
        let selected = args["selected"] as? Int,
        let x = args["x"] as? Double, let y = args["y"] as? Double,
        let width = args["width"] as? Double, let height = args["height"] as? Double
      else { result(FlutterError(code: "bad_args", message: nil, details: nil)); return }
      guard let self = self else { result(nil); return }
      self.systemMenu.show(
        items: items,
        selected: selected,
        rect: CGRect(x: x, y: y, width: max(width, 1), height: max(height, 1)),
        dark: args["dark"] as? Bool == true,
        accent: (args["accent"] as? NSNumber)?.uint32Value ?? 0xFF007AFF,
        viewProvider: { self.foregroundRootController?.view },
        result: result)
    }
    let files = FlutterMethodChannel(name: "ecjtu/ios_files", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    documentChannel = files
    files.setMethodCallHandler { [weak self] call, result in
      guard call.method == "saveDocument" else { result(FlutterMethodNotImplemented); return }
      guard let self = self, self.documentResult == nil,
        let args = call.arguments as? [String: Any], let bytes = args["bytes"] as? FlutterStandardTypedData,
        let name = args["name"] as? String, !name.isEmpty else {
          result(FlutterError(code: "save_unavailable", message: "文件暂时无法保存", details: nil)); return
      }
      let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
      do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent((name as NSString).lastPathComponent)
        try bytes.data.write(to: file, options: .atomic)
        guard var presenter = self.foregroundRootController else { throw NSError(domain: "save", code: 1) }
        while let next = presenter.presentedViewController { presenter = next }
        self.documentTemporary = directory
        self.documentResult = result
        let picker: UIDocumentPickerViewController
        if #available(iOS 14.0, *) {
          picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
        } else {
          picker = UIDocumentPickerViewController(url: file, in: .exportToService)
        }
        picker.delegate = self
        presenter.present(picker, animated: true)
      } catch {
        try? FileManager.default.removeItem(at: directory)
        result(FlutterError(code: "save_failed", message: "文件暂时无法保存", details: nil))
      }
    }
  }


  private func installHeaderLayoutProbe() {
    guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad,
          headerLayoutProbe == nil, let view = foregroundRootController?.view else { return }
    let probe = IosHeaderLayoutProbe()
    probe.translatesAutoresizingMaskIntoConstraints = false
    probe.isUserInteractionEnabled = false
    probe.accessibilityElementsHidden = true
    probe.onInsets = { [weak self] left, right in
      self?.platformChannel?.invokeMethod("headerSafeInsets", arguments: ["left": left, "right": right])
    }
    view.addSubview(probe)
    NSLayoutConstraint.activate([
      probe.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      probe.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      probe.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      probe.heightAnchor.constraint(equalToConstant: 53)
    ])
    headerLayoutProbe = probe
  }

  private var foregroundRootController: UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
      .filter { $0.session.role == .windowApplication }
    let active = scenes.first { $0.activationState == .foregroundActive }
      ?? scenes.first { $0.activationState == .foregroundInactive }
    return active?.windows.first(where: { $0.isKeyWindow })?.rootViewController
      ?? window?.rootViewController
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    completeDocumentSave(urls.first?.path)
  }
  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { completeDocumentSave(nil) }
  private func completeDocumentSave(_ path: String?) {
    let result = documentResult
    documentResult = nil
    if let directory = documentTemporary { try? FileManager.default.removeItem(at: directory) }
    documentTemporary = nil
    result?(path)
  }

  // Re-signing changes the granted access groups but does not expand our Info.plist.
  // Let Security select the actual default group; never infer a Team ID from the IPA.
  private func keychainGroups(_ info: [String: Any]) -> (current: String, legacy: String) {
    func resolvedGroup(_ requested: String? = nil) -> String? {
      if let requested = requested, requested.isEmpty || requested.contains("$") { return nil }
      // CopyMatching reports item-not-found even for an unauthorized group.
      // Only adding a scoped, empty probe can verify the signing entitlement.
      let identity: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "ecjtu.keychain.signing-group",
        kSecAttrAccount as String: UUID().uuidString]
      var query = identity
      if let requested = requested { query[kSecAttrAccessGroup as String] = requested }
      query[kSecValueData as String] = Data()
      query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      query[kSecReturnAttributes as String] = true
      var attributes: CFTypeRef?
      guard SecItemAdd(query as CFDictionary, &attributes) == errSecSuccess else { return nil }
      let group = (attributes as? [String: Any])?[kSecAttrAccessGroup as String] as? String ?? ""
      var deletion = identity
      if !group.isEmpty { deletion[kSecAttrAccessGroup as String] = group }
      SecItemDelete(deletion as CFDictionary)
      return group.isEmpty ? nil : group
    }
    // The probe contains no credentials, and is deleted by its random account.
    // Do not inspect, delete or replace any existing passwords or AI keys.
    guard let actualDefault = resolvedGroup() else { return ("", "") }
    let configured = info["ECJTUKeychainGroup"] as? String ?? ""
    let current = configured == actualDefault ? actualDefault
      : resolvedGroup(configured) ?? actualDefault
    return (current, "")
  }
}

/// 原生 iOS 菜单：使用系统 UIMenu，动画、液态玻璃和滚动都由系统负责。
final class IosSystemMenuPresenter {
  private var button: UIButton?
  private var pending: FlutterResult?

  func show(items: [String], selected: Int, rect: CGRect,
            dark: Bool, accent: UInt32,
            viewProvider: @escaping () -> UIView?,
            result: @escaping FlutterResult) {
    guard let view = viewProvider(), !items.isEmpty else { result(nil); return }
    dismiss()
    let button = UIButton(frame: CGRect(
      x: rect.midX, y: rect.midY, width: 1, height: 1))
    button.backgroundColor = .clear
    button.overrideUserInterfaceStyle = dark ? .dark : .light
    button.tintColor = UIColor(
      red: CGFloat((accent >> 16) & 255) / 255,
      green: CGFloat((accent >> 8) & 255) / 255,
      blue: CGFloat(accent & 255) / 255,
      alpha: 1)
    button.showsMenuAsPrimaryAction = true
    button.menu = UIMenu(children: items.enumerated().map { index, title in
      UIAction(title: title, state: index == selected ? .on : .off) { [weak self] _ in
        self?.finish(index)
      }
    })
    view.addSubview(button)
    self.button = button
    pending = result
    if #available(iOS 17.4, *) {
      button.performPrimaryAction()
    } else {
      button.sendActions(for: .menuActionTriggered)
    }
  }

  private func finish(_ index: Int) {
    let result = pending
    pending = nil
    button?.removeFromSuperview()
    button = nil
    result?(index)
  }

  private func dismiss() {
    pending?(nil)
    pending = nil
    button?.removeFromSuperview()
    button = nil
  }
}

// Apple WWDC25 “Build a UIKit app for the new iPadOS”, 13:04:
// use a horizontally corner-adaptive guide for toolbar content. Its geometry
// follows real window controls, rotation and interactive resizing.
private final class IosHeaderLayoutProbe: UIView {
  var onInsets: ((Double, Double) -> Void)?
  private var lastInsets = UIEdgeInsets.zero
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    setNeedsLayout()
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    guard #available(iOS 26.0, *), window != nil else { return }
    let insets = edgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
    guard insets != lastInsets else { return }
    lastInsets = insets
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.lastInsets == insets else { return }
      self.onInsets?(Double(insets.left), Double(insets.right))
    }
  }
}


private final class GlassFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(_ messenger: FlutterBinaryMessenger) { self.messenger = messenger }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    GlassView(frame, viewId, args as? [String: Any] ?? [:], messenger)
  }
}

private final class GlassContainerView: UIView {
  let content: UIViewController

  init(frame: CGRect, content: UIViewController) {
    self.content = content
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false
    content.view.backgroundColor = .clear
    content.view.isOpaque = false
    content.view.frame = bounds
    content.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
  }

  required init?(coder: NSCoder) { return nil }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    var responder: UIResponder? = window == nil ? nil : next
    while let current = responder, !(current is UIViewController) { responder = current.next }
    let parent = responder as? UIViewController
    if content.parent === parent && content.view.superview === self && parent != nil { return }
    if content.parent != nil {
      content.willMove(toParent: nil)
      content.view.removeFromSuperview()
      content.removeFromParent()
    }
    if let parent {
      parent.addChild(content)
      content.view.frame = bounds
      addSubview(content.view)
      content.didMove(toParent: parent)
    }
  }
}

private final class GlassView: NSObject, FlutterPlatformView {
  private let channel: FlutterMethodChannel
  private let glass: IosGlass
  private let container: GlassContainerView

  init(_ frame: CGRect, _ id: Int64, _ args: [String: Any], _ messenger: FlutterBinaryMessenger) {
    let events = FlutterMethodChannel(name: "huazhu/backdrop/\(id)", binaryMessenger: messenger)
    channel = events
    let model = IosGlass(kind: args["kind"] as? String ?? "button", emit: { value in
      events.invokeMethod("change", arguments: value.doubleValue)
    })
    glass = model
    container = GlassContainerView(frame: frame, content: model.controller())
    super.init()
    update(args)
    events.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let data = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(data)
      result(nil)
    }
  }

  private func update(_ args: [String: Any]) {
    if let icons = args["icons"] as? [FlutterStandardTypedData] {
      glass.icons(images: icons.map { $0.data })
    }
    if let image = args["image"] as? FlutterStandardTypedData,
       let width = args["width"] as? NSNumber, let height = args["height"] as? NSNumber {
      glass.background(image: image.data, width: width.int32Value, height: height.int32Value)
    }
    guard let value = args["value"] as? NSNumber else { return }
    let dark = args["dark"] as? Bool ?? false
    container.content.overrideUserInterfaceStyle = dark ? .dark : .light
    glass.configure(value: value.doubleValue, dark: dark, enabled: args["enabled"] as? Bool ?? true,
                    labels: args["labels"] as? [String] ?? [],
                    tint: (args["tint"] as? NSNumber)?.int64Value ?? -1,
                    surface: (args["surface"] as? NSNumber)?.int64Value ?? -1,
                    radius: (args["radius"] as? NSNumber)?.doubleValue ?? 22,
                    bar: args["bar"] as? Bool ?? false, showIcons: args["showIcons"] as? Bool ?? false,
                    materialBlur: (args["materialBlur"] as? NSNumber)?.doubleValue ?? -1,
                    refractionHeight: (args["refractionHeight"] as? NSNumber)?.doubleValue ?? -1,
                    refractionAmount: (args["refractionAmount"] as? NSNumber)?.doubleValue ?? -1)
  }

  func view() -> UIView { container }
  deinit { channel.setMethodCallHandler(nil) }
}
