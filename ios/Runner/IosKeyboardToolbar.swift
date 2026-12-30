import UIKit

final class IosKeyboardToolbar: NSObject {
  private static weak var current: IosKeyboardToolbar?
  private var nativeToolbars: [WeakToolbar] = []
  private final class WeakToolbar {
    weak var value: UIToolbar?
    init(_ value: UIToolbar) { self.value = value }
  }

  static func installAccessory(on editor: UIView) {
    guard UIDevice.current.userInterfaceIdiom != .pad, let owner = current else { return }
    let accessory = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 44))
    accessory.autoresizingMask = [.flexibleWidth]
    accessory.items = owner.toolbar.items?.map { item in
      if item.action == #selector(finish) {
        return UIBarButtonItem(title: "完成", style: .done, target: owner, action: #selector(finish))
      }
      if item.action == #selector(previousField) {
        return UIBarButtonItem(image: UIImage(systemName: "chevron.up"), style: .plain,
          target: owner, action: #selector(previousField))
      }
      if item.action == #selector(nextField) {
        return UIBarButtonItem(image: UIImage(systemName: "chevron.down"), style: .plain,
          target: owner, action: #selector(nextField))
      }
      return UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
    }
    accessory.overrideUserInterfaceStyle = owner.toolbar.overrideUserInterfaceStyle
    accessory.tintColor = owner.toolbar.tintColor
    if let text = editor as? UITextView { text.inputAccessoryView = accessory }
    else if let field = editor as? UITextField { field.inputAccessoryView = accessory }
    owner.nativeToolbars.removeAll { $0.value == nil }
    owner.nativeToolbars.append(WeakToolbar(accessory))
  }

  private let windowProvider: () -> UIWindow?
  private let onDismiss: () -> Void
  private let onFocus: (Bool) -> Void
  private let onInset: (Double) -> Void
  private let toolbar = UIToolbar()
  private weak var host: UIWindow?
  private weak var contentHost: UIView?
  private var constraints: [NSLayoutConstraint] = []
  private var reportedInset = 0.0

  init(windowProvider: @escaping () -> UIWindow?,
       onDismiss: @escaping () -> Void, onFocus: @escaping (Bool) -> Void, onInset: @escaping (Double) -> Void) {
    self.windowProvider = windowProvider
    self.onDismiss = onDismiss
    self.onFocus = onFocus
    self.onInset = onInset
    super.init()
    Self.current = self
    toolbar.translatesAutoresizingMaskIntoConstraints = false
    toolbar.isHidden = true
    let previous = UIBarButtonItem(image: UIImage(systemName: "chevron.up"), style: .plain,
      target: self, action: #selector(previousField))
    previous.accessibilityLabel = "上一个输入框"
    let next = UIBarButtonItem(image: UIImage(systemName: "chevron.down"), style: .plain,
      target: self, action: #selector(nextField))
    next.accessibilityLabel = "下一个输入框"
    toolbar.items = [previous, next,
      UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
      UIBarButtonItem(title: "完成", style: .done, target: self, action: #selector(finish))
    ]
    NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
      name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)),
      name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden),
      name: UIResponder.keyboardWillHideNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(keyboardHidden),
      name: UIApplication.willResignActiveNotification, object: nil)
  }

  deinit { NotificationCenter.default.removeObserver(self) }

  func updateAppearance(dark: Bool, accent: UInt32) {
    toolbar.overrideUserInterfaceStyle = dark ? .dark : .light
    toolbar.tintColor = UIColor(red: CGFloat((accent >> 16) & 255) / 255,
      green: CGFloat((accent >> 8) & 255) / 255,
      blue: CGFloat(accent & 255) / 255, alpha: 1)
    nativeToolbars.removeAll { $0.value == nil }
    for entry in nativeToolbars {
      entry.value?.overrideUserInterfaceStyle = toolbar.overrideUserInterfaceStyle
      entry.value?.tintColor = toolbar.tintColor
    }
  }

  private func attach(to window: UIWindow) {
    guard host !== window else { return }
    NSLayoutConstraint.deactivate(constraints)
    toolbar.removeFromSuperview()
    host = window
    let content = window.rootViewController?.view ?? window
    // Keep the toolbar outside FlutterView's custom accessibility container,
    // while following the root content view's live keyboard layout guide.
    contentHost = window
    window.addSubview(toolbar)
    let keyboard = content.keyboardLayoutGuide
    keyboard.followsUndockedKeyboard = true
    constraints = [
      toolbar.leadingAnchor.constraint(equalTo: keyboard.leadingAnchor),
      toolbar.trailingAnchor.constraint(equalTo: keyboard.trailingAnchor),
      toolbar.bottomAnchor.constraint(equalTo: keyboard.topAnchor),
      toolbar.heightAnchor.constraint(equalToConstant: 44)
    ]
    NSLayoutConstraint.activate(constraints)
  }

  private func firstResponder(in view: UIView) -> UIView? {
    if view.isFirstResponder { return view }
    for child in view.subviews {
      if let responder = firstResponder(in: child) { return responder }
    }
    return nil
  }

  private func reportInset(_ value: Double) {
    guard value != reportedInset else { return }
    reportedInset = value
    onInset(value)
  }

  @objc private func keyboardChanged(_ notification: Notification) {
    guard UIDevice.current.userInterfaceIdiom != .pad else { keyboardHidden(); return }
    guard let window = windowProvider(), !window.isHidden,
      let value = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue,
      (notification.userInfo?[UIResponder.keyboardIsLocalUserInfoKey] as? NSNumber)?.boolValue != false
    else { keyboardHidden(); return }
    let frame = window.convert(value.cgRectValue, from: window.screen.coordinateSpace)
    let overlap = window.bounds.intersection(frame)
    guard !overlap.isNull, overlap.height > 1,
      let responder = firstResponder(in: window) else { keyboardHidden(); return }
    // WKWebView already supplies its own native completion accessory.
    guard responder.inputAccessoryView == nil else { keyboardHidden(); return }
    // iPad 妙控键盘只显示底部快捷键条（约 44pt），不是软键盘。
    // 这时不再叠加自定义“完成”条，避免页面先上跳再下移。
    let softwareKeyboard = overlap.height > 60
    guard softwareKeyboard else {
      attach(to: window)
      toolbar.isHidden = true
      contentHost?.bringSubviewToFront(toolbar)
      reportInset(0)
      return
    }
    // 键盘动画会连续发多帧：只在“未显示→显示”时上报一次 44pt，
    // 中途帧不再来回改写 inset，避免正文上下抖。
    attach(to: window)
    if toolbar.isHidden {
      toolbar.isHidden = false
      contentHost?.bringSubviewToFront(toolbar)
      reportedInset = -1
    }
    let docked = abs(frame.maxY - window.bounds.maxY) < 1 &&
      overlap.width >= window.bounds.width - 1
    reportInset(docked ? 44 : 0)
    contentHost?.layoutIfNeeded()
  }

  @objc private func keyboardHidden() {
    toolbar.isHidden = true
    reportInset(0)
  }

  @objc private func previousField() { onFocus(false) }
  @objc private func nextField() { onFocus(true) }

  @objc private func finish() {
    windowProvider()?.endEditing(true)
    onDismiss()
    keyboardHidden()
  }
}
