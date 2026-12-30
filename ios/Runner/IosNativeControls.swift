import Flutter
import UIKit
import Symbols
import CoreText
import SwiftUI

final class IosIconButtonFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger; super.init() }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    IosIconButtonView(frame: frame, id: viewId, messenger: messenger, configuration: args as? [String: Any] ?? [:])
  }
}

private final class IosIconButtonHost: UIView {
  let button = UIButton(type: .system)
  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    addSubview(button)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func layoutSubviews() {
    super.layoutSubviews()
    button.frame = bounds
  }
}

private final class IosIconButtonView: NSObject, FlutterPlatformView {
  private let host: IosIconButtonHost
  private var button: UIButton { host.button }
  private let channel: FlutterMethodChannel
  private var symbol: String?
  private var appearance: NSDictionary?
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    host = IosIconButtonHost(frame: frame)
    channel = FlutterMethodChannel(name: "ecjtu/ios_icon_button/\(id)", binaryMessenger: messenger)
    super.init()
    button.addTarget(self, action: #selector(pressed), for: .touchUpInside)
    update(configuration)
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "snapshot" {
        guard let button = self?.button else { result(nil); return }
        self?.host.layoutIfNeeded()
        button.setNeedsLayout()
        button.layoutIfNeeded()
        let alpha = button.alpha
        button.alpha = 1
        let image = UIGraphicsImageRenderer(size: button.bounds.size).image { context in
          button.layer.render(in: context.cgContext)
        }
        button.alpha = alpha
        result(image.pngData().map { FlutterStandardTypedData(bytes: $0) })
        return
      }
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented); return
      }
      self?.update(values); result(nil)
    }
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { host }
  private func update(_ values: [String: Any]) {
    button.alpha = values["visible"] as? Bool == false ? 0
      : CGFloat((values["opacity"] as? NSNumber)?.doubleValue ?? 1)
    button.isUserInteractionEnabled = button.alpha > 0.01
    host.isUserInteractionEnabled = button.isUserInteractionEnabled
    button.accessibilityElementsHidden = button.alpha <= 0.01
    var visual = values
    visual.removeValue(forKey: "opacity")
    visual.removeValue(forKey: "visible")
    let nextAppearance = visual as NSDictionary
    guard appearance?.isEqual(to: visual) != true else { return }
    appearance = nextAppearance
    button.overrideUserInterfaceStyle = values["dark"] as? Bool == true ? .dark : .light
    button.isEnabled = values["enabled"] as? Bool == true
    button.accessibilityLabel = values["label"] as? String
    var config = UIButton.Configuration.plain()
    if #available(iOS 26.0, *), values["glass"] as? Bool == true { config = .glass() }
    config.cornerStyle = .capsule
    config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
    let raw = (values["color"] as? NSNumber)?.uint32Value ?? 0xFF0475CC
    config.baseForegroundColor = UIColor(red: CGFloat((raw >> 16) & 255) / 255,
      green: CGFloat((raw >> 8) & 255) / 255, blue: CGFloat(raw & 255) / 255, alpha: 1)
    let newSymbol = values["symbol"] as? String ?? "ellipsis"
    let symbolConfiguration = UIImage.SymbolConfiguration(
      pointSize: CGFloat((values["symbolSize"] as? NSNumber)?.doubleValue ?? 17), weight: .regular)
    config.preferredSymbolConfigurationForImage = symbolConfiguration
    config.image = values["menuOnly"] as? Bool == true ? nil : UIImage(systemName: newSymbol,
      withConfiguration: symbolConfiguration)
    button.imageView?.contentMode = .scaleAspectFit
    if #available(iOS 26.0, *), !UIAccessibility.isReduceMotionEnabled {
      config.symbolContentTransition = UISymbolContentTransition(.replace, options: .default)
    }
    button.configuration = config
    if let titles = values["menu"] as? [String], !titles.isEmpty {
      let selected = values["selected"] as? Int ?? -1
      let symbols = values["menuSymbols"] as? [String] ?? []
      button.menu = UIMenu(children: titles.enumerated().map { index, title in
        let image = symbols.indices.contains(index) ? UIImage(systemName: symbols[index]) : nil
        return UIAction(title: title, image: image, state: index == selected ? .on : .off) { [weak self] _ in
          guard let self, self.appearance?["menu"] as? [String] == titles,
                self.button.isEnabled else { return }
          self.channel.invokeMethod("select", arguments: index)
        }
      })
      button.showsMenuAsPrimaryAction = true
    } else {
      button.menu = nil
      button.showsMenuAsPrimaryAction = false
    }
    // On iOS 26 the configuration owns the symbol transition.
    if #available(iOS 26.0, *) {
      symbol = newSymbol
      return
    }
    if symbol != nil, symbol != newSymbol, #available(iOS 17.0, *),
      !UIAccessibility.isReduceMotionEnabled, let image = config.image {
      button.imageView?.setSymbolImage(image, contentTransition: .replace)
    }
    symbol = newSymbol
  }
  @objc private func pressed() {
    if button.menu == nil { channel.invokeMethod("press", arguments: nil) }
  }
}

final class IosSwitchFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger; super.init() }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    if #available(iOS 26.0, *) {
      return IosGlassSwitchView(frame: frame, id: viewId, messenger: messenger, configuration: args as? [String: Any] ?? [:])
    }
    return IosSwitchView(frame: frame, id: viewId, messenger: messenger, configuration: args as? [String: Any] ?? [:])
  }
}

// SwiftUI owns the iOS 26 switch style and its glass transition. Older OSes
// retain UISwitch; no hand-painted thumb, stretching or fixed track geometry.
@available(iOS 26.0, *)
private final class GlassSwitchModel: ObservableObject {
  @Published var value = false
  @Published var enabled = true
  @Published var tint = Color.accentColor
  var reduceMotion = false
  var onChange: ((Bool) -> Void)?
}

@available(iOS 26.0, *)
private struct GlassSwitch: View {
  @ObservedObject var model: GlassSwitchModel
  var body: some View {
    Toggle("", isOn: Binding(get: { model.value }, set: { value in
      // Toggle owns the system's interaction and glass animation. Do not
      // start a second animation transaction while its tracking is active.
      guard model.value != value else { return }
      model.value = value
      model.onChange?(value)
    }))
      .labelsHidden().toggleStyle(.switch).tint(model.tint)
      .disabled(!model.enabled).fixedSize().ignoresSafeArea()
  }
}

@available(iOS 26.0, *)
final class IosGlassHost<Content: View>: UIView {
  let controller: UIHostingController<Content>
  init(frame: CGRect, content: Content) {
    controller = UIHostingController(rootView: content)
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    controller.view.isOpaque = false
    controller.view.backgroundColor = .clear
    controller.sizingOptions = .intrinsicContentSize
    controller.safeAreaRegions = []
    addSubview(controller.view)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    if window != nil && controller.parent == nil {
      var candidate: UIResponder? = next
      while let current = candidate {
        if let parent = current as? UIViewController {
          parent.addChild(controller)
          controller.didMove(toParent: parent)
          break
        }
        candidate = current.next
      }
    } else if window == nil && controller.parent != nil {
      // A Flutter platform view may be reparented within the same frame.
      DispatchQueue.main.async { [weak self, controller] in
        guard self?.window == nil, controller.parent != nil else { return }
        controller.willMove(toParent: nil)
        controller.removeFromParent()
      }
    }
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    controller.view.frame = bounds
  }
}

@available(iOS 26.0, *)
private final class IosGlassSwitchView: NSObject, FlutterPlatformView {
  private let model = GlassSwitchModel()
  private let host: IosGlassHost<GlassSwitch>
  private let channel: FlutterMethodChannel
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    host = IosGlassHost(frame: frame, content: GlassSwitch(model: model))
    channel = FlutterMethodChannel(name: "ecjtu/ios_switch/\(id)", binaryMessenger: messenger)
    super.init()
    model.onChange = { [weak self] value in self?.channel.invokeMethod("change", arguments: value) }
    update(configuration, animated: false)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented); return
      }
      self?.update(values, animated: true)
      result(nil)
    }
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { host }
  private func update(_ values: [String: Any], animated: Bool) {
    let dark = values["dark"] as? Bool == true
    host.overrideUserInterfaceStyle = dark ? .dark : .light
    let raw = (values["accent"] as? NSNumber)?.uint32Value ?? 0xFF0475CC
    let tint = Color(red: Double((raw >> 16) & 255) / 255,
      green: Double((raw >> 8) & 255) / 255, blue: Double(raw & 255) / 255)
    model.reduceMotion = values["reduceMotion"] as? Bool == true
    var transaction = Transaction(animation: animated && values["reduceMotion"] as? Bool != true && !UIAccessibility.isReduceMotionEnabled ? .easeOut(duration: 0.18) : nil)
    transaction.disablesAnimations = transaction.animation == nil
    withTransaction(transaction) {
      let requested = values["value"] as? Bool == true
      let enabled = values["enabled"] as? Bool == true
      // Flutter echoes the value Toggle has already committed. Only publish
      // actual changes, preserving the system control's current transaction.
      if model.value != requested { model.value = requested }
      if model.enabled != enabled { model.enabled = enabled }
      if model.tint != tint { model.tint = tint }
    }
    let size = host.controller.sizeThatFits(in: CGSize(width: 200, height: 44))
    if size.width > 0 { channel.invokeMethod("width", arguments: Double(size.width)) }
  }
}

private final class SwitchContainer: UIView {
  let control = UISwitch()
  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    addSubview(control)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func layoutSubviews() {
    super.layoutSubviews()
    let size = control.sizeThatFits(.zero)
    if control.bounds.size != size { control.bounds.size = size }
    let center = CGPoint(x: bounds.midX, y: bounds.midY)
    if control.center != center { control.center = center }

  }
}

private final class IosSwitchView: NSObject, FlutterPlatformView {
  private let container: SwitchContainer
  private let channel: FlutterMethodChannel
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    container = SwitchContainer(frame: frame)
    channel = FlutterMethodChannel(name: "ecjtu/ios_switch/\(id)", binaryMessenger: messenger)
    super.init()
    container.control.addTarget(self, action: #selector(changed), for: .valueChanged)
    update(configuration, animated: false)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented); return
      }
      self?.update(values, animated: true)
      result(nil)
    }
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { container }
  private func update(_ values: [String: Any], animated: Bool) {
    let dark = values["dark"] as? Bool == true
    container.overrideUserInterfaceStyle = dark ? .dark : .light
    // UIKit glass needs a real backing surface within its own composition tree.
    // A transparent host samples Flutter's interleaved overlay surfaces instead.
    container.backgroundColor = dark ? UIColor(white: 0.098, alpha: 1) : .white
    container.control.isEnabled = values["enabled"] as? Bool == true
    if let accent = values["accent"] as? NSNumber {
      let value = accent.uint32Value
      container.control.onTintColor = UIColor(red: CGFloat((value >> 16) & 255) / 255,
        green: CGFloat((value >> 8) & 255) / 255, blue: CGFloat(value & 255) / 255, alpha: 1)
    }
    let requested = values["value"] as? Bool == true
    if container.control.isOn != requested {
      container.control.setOn(requested,
        animated: animated && (values["reduceMotion"] as? Bool != true) && !UIAccessibility.isReduceMotionEnabled)
    }
    channel.invokeMethod("width", arguments: Double(container.control.sizeThatFits(.zero).width))
  }
  @objc private func changed() { channel.invokeMethod("change", arguments: container.control.isOn) }
}

/// UIEditMenuInteraction is available from iOS 16 and uses the current OS design.
final class IosTextMenuPresenter: NSObject, UIEditMenuInteractionDelegate {
  private var interaction: UIEditMenuInteraction?
  private var anchorView: UIView?
  private var pending: FlutterResult?
  private var titles: [String] = []
  private var anchor = CGRect.zero
  private var requestID: String?

  func show(id: String?, items: [String], rect: CGRect, dark: Bool, view: UIView?, result: @escaping FlutterResult) {
    dismiss()
    guard let view = view, !items.isEmpty else { result(nil); return }
    let host = UIView(frame: view.bounds)
    host.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    host.isUserInteractionEnabled = false
    host.overrideUserInterfaceStyle = dark ? .dark : .light
    view.addSubview(host)
    let interaction = UIEditMenuInteraction(delegate: self)
    host.addInteraction(interaction)
    self.interaction = interaction
    anchorView = host
    requestID = id
    titles = items
    anchor = rect.intersection(view.bounds)
    pending = result
    interaction.presentEditMenu(with: UIEditMenuConfiguration(identifier: nil,
      sourcePoint: CGPoint(x: anchor.midX, y: anchor.midY)))
  }
  func editMenuInteraction(_ interaction: UIEditMenuInteraction, menuFor configuration: UIEditMenuConfiguration,
                          suggestedActions: [UIMenuElement]) -> UIMenu? {
    UIMenu(children: titles.enumerated().map { index, title in
      UIAction(title: title) { [weak self] _ in self?.finish(index) }
    })
  }
  func editMenuInteraction(_ interaction: UIEditMenuInteraction, targetRectFor configuration: UIEditMenuConfiguration) -> CGRect { anchor }
  func editMenuInteraction(_ interaction: UIEditMenuInteraction, willDismissMenuFor configuration: UIEditMenuConfiguration,
                          animator: UIEditMenuInteractionAnimating) {
    animator.addCompletion { [weak self, weak interaction] in
      guard self?.interaction === interaction else { return }
      self?.finish(nil)
    }
  }
  func dismiss(id: String? = nil) {
    if let id = id, id != requestID { return }
    interaction?.dismissMenu()
    finish(nil)
  }
  private func finish(_ index: Int?) {
    let result = pending
    pending = nil
    interaction = nil
    anchorView?.removeFromSuperview()
    anchorView = nil
    result?(index)
  }
}

#if DEBUG || targetEnvironment(simulator)
/// Isolated visual preview; never installed as an application settings entry.
final class IosNativeInputPreview: UIViewController {
  private let stack = UIStackView()
  override func viewDidLoad() {
    super.viewDidLoad()
    title = "原生输入框预览"
    view.backgroundColor = .white
    view.tintColor = UIColor(red: 4/255, green: 117/255, blue: 204/255, alpha: 1)
    navigationItem.rightBarButtonItem = UIBarButtonItem(title: "完成", style: .done,
      target: self, action: #selector(close))
    let scroll = UIScrollView()
    scroll.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(scroll)
    stack.axis = .vertical; stack.spacing = 18
    stack.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)
    NSLayoutConstraint.activate([
      scroll.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      scroll.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      scroll.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
      scroll.bottomAnchor.constraint(equalTo: view.keyboardLayoutGuide.topAnchor),
      stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 22),
      stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -22),
      stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 24),
      stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -24),
      stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor, constant: -44)
    ])
    label("UIKit · 单行输入")
    let field = UITextField()
    field.borderStyle = .roundedRect; field.placeholder = "请输入内容"
    field.font = .preferredFont(forTextStyle: .body)
    field.accessibilityIdentifier = "preview-single-line"
    field.heightAnchor.constraint(equalToConstant: 44).isActive = true
    stack.addArrangedSubview(field)
    label("UIKit · 密码输入")
    let password = UITextField(); password.borderStyle = .roundedRect
    password.isSecureTextEntry = true; password.placeholder = "请输入密码"
    password.heightAnchor.constraint(equalToConstant: 44).isActive = true
    stack.addArrangedSubview(password)
    label("UIKit · 搜索")
    let search = UISearchBar(); search.placeholder = "搜索"; search.searchBarStyle = .minimal
    search.heightAnchor.constraint(equalToConstant: 52).isActive = true
    stack.addArrangedSubview(search)
    label("UIKit · 多行输入")
    let text = UITextView(); text.font = .preferredFont(forTextStyle: .body)
    text.text = "这是一段用于查看光标、选择和编辑菜单的示例文字。"
    text.backgroundColor = .secondarySystemBackground
    text.layer.cornerRadius = 10; text.textContainerInset = UIEdgeInsets(top: 12,left: 10,bottom: 12,right: 10)
    text.heightAnchor.constraint(equalToConstant: 112).isActive = true
    stack.addArrangedSubview(text)
    label("系统开关 · 未设置滑块颜色、未缩放")
    let row = UIStackView(); row.distribution = .equalSpacing
    for on in [false, true] {
      let control = UISwitch(); control.isOn = on; control.onTintColor = view.tintColor
      control.sizeToFit()
      print("NATIVE_SWITCH_GEOMETRY intrinsic=\(control.intrinsicContentSize) fitted=\(control.sizeThatFits(.zero)) actual=\(control.bounds.size)")
      let host = UIView(); host.heightAnchor.constraint(equalToConstant: 48).isActive = true
      host.widthAnchor.constraint(equalToConstant: 90).isActive = true
      host.addSubview(control); control.center = CGPoint(x: 45,y: 24)
      row.addArrangedSubview(host)
    }
    stack.addArrangedSubview(row)
  }
  private func label(_ text: String) {
    let label = UILabel(); label.text = text; label.numberOfLines = 0
    label.font = .preferredFont(forTextStyle: .subheadline); label.textColor = .secondaryLabel
    stack.addArrangedSubview(label)
  }
  @objc private func close() { dismiss(animated: true) }
}
#endif

final class IosTextFieldFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger; super.init() }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    IosTextFieldView(frame: frame, id: viewId, messenger: messenger, configuration: args as? [String: Any] ?? [:])
  }
}

private final class NativePasteTextView: UITextView {
  private let hint = UILabel()
  var placeholder = "" { didSet { setNeedsLayout() } }
  var centerSingleLineInk = false { didSet { setNeedsLayout() } }
  override init(frame: CGRect, textContainer: NSTextContainer?) {
    super.init(frame: frame, textContainer: textContainer)
    hint.isUserInteractionEnabled = false
    hint.accessibilityElementsHidden = true
    hint.textColor = .placeholderText
    hint.numberOfLines = 0
    addSubview(hint)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func layoutSubviews() {
    super.layoutSubviews()
    hint.text = placeholder
    hint.font = font
    hint.isHidden = !text.isEmpty
    let width = max(0, bounds.width - textContainerInset.left - textContainerInset.right)
    let size = hint.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
    var hintY = textContainerInset.top
    if centerSingleLineInk, let font = font {
      let displayed = text.isEmpty ? placeholder : (text ?? "")
      let line = CTLineCreateWithAttributedString(NSAttributedString(
        string: displayed, attributes: [.font: font]))
      let ink = CTLineGetImageBounds(line, nil)
      layoutManager.ensureLayout(for: textContainer)
      let used = layoutManager.usedRect(for: textContainer)
      if !displayed.contains("\n"), used.height <= font.lineHeight + 1,
          size.height <= font.lineHeight + 1 {
        let baseline = text.isEmpty || layoutManager.numberOfGlyphs == 0
          ? font.ascender : layoutManager.location(forGlyphAt: 0).y
        let inset = max(0, bounds.height / 2 - baseline + ink.midY)
        if abs(textContainerInset.top - inset) > 0.25 {
          textContainerInset = UIEdgeInsets(top: inset, left: 0,
            bottom: max(0, bounds.height - inset - font.lineHeight), right: 0)
        }
        hintY = bounds.height / 2 - font.ascender + ink.midY
          - (size.height - font.lineHeight) / 2
      } else if abs(textContainerInset.top - 4) > 0.25 {
        textContainerInset = UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0)
        hintY = 4
      }
    }
    hint.frame = CGRect(x: textContainerInset.left, y: hintY, width: width, height: size.height)
  }
  var pasteImage: ((Data) -> Void)?
  override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
    if action == #selector(paste(_:)), pasteImage != nil, UIPasteboard.general.hasImages { return true }
    return super.canPerformAction(action, withSender: sender)
  }
  override func paste(_ sender: Any?) {
    if let pasteImage = pasteImage, let bytes = UIPasteboard.general.image?.pngData() { pasteImage(bytes) }
    else { super.paste(sender) }
  }
}

private final class NativeEditorHost: UIView {
  var editor: UIView?
  var onLayout: (() -> Void)?
  private var searchMaterial: UIVisualEffectView?
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    guard let editor = editor else { return super.point(inside: point, with: event) }
    return editor.frame.contains(point)
  }
  func installSearchMaterial() {
    guard #available(iOS 26.0, *) else { return }
    let effect = UIGlassEffect(style: .regular)
    effect.isInteractive = true
    let material = UIVisualEffectView(effect: effect)
    material.isUserInteractionEnabled = false
    material.cornerConfiguration = .capsule()
    insertSubview(material, at: 0)
    searchMaterial = material
    // Keep the system's full optical rim and soft, centered shadow. A shape
    // mask clips that lighting into an outline and cuts the halo at the edges.
    // The glass view owns its material and rim; a second search-field fill
    // would flatten the material and make two competing outlines.
    (editor as? UISearchTextField)?.backgroundColor = .clear
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    let inset: CGFloat = searchMaterial == nil ? 0 : min(6, bounds.height / 2)
    let rect = bounds.insetBy(dx: 0, dy: inset)
    searchMaterial?.frame = rect
    if editor is UISearchTextField {
      editor?.layer.cornerRadius = rect.height / 2
      editor?.layer.borderWidth = searchMaterial == nil ? 0.5 : 0
      editor?.layer.borderColor = UIColor.separator.cgColor
    }
    if editor?.frame != rect { editor?.frame = rect }
    layer.shadowOpacity = 0
    onLayout?()
  }
}

// Flutter asset family names are aliases, not UIKit PostScript font names.
enum NativeEditorFonts {
  private static var names: [String: String] = [:]
  static func font(family: String?, size: CGFloat, weight: Int = 400) -> UIFont {
    let nativeWeight: UIFont.Weight = weight >= 800 ? .heavy : weight >= 700 ? .bold
      : weight >= 600 ? .semibold : weight >= 500 ? .medium : weight <= 300 ? .light : .regular
    guard let family = family else { return .systemFont(ofSize: size, weight: nativeWeight) }
    let face = weight >= 800 ? "Heavy" : weight >= 600 ? "Bold" : weight >= 500 ? "Medium" : "Regular"
    let key = family + ":" + face
    if let name = names[key], let font = UIFont(name: name, size: size) { return font }
    let assets = ["LXGWWenKai": "assets/fonts/LXGWWenKai-Regular.ttf",
                  "NotoSansSC": "assets/fonts/NotoSansSC-\(weight >= 600 ? "Bold" : "Regular").ttf"]
    if let asset = assets[family],
       let url = Bundle.main.url(forResource: FlutterDartProject.lookupKey(forAsset: asset), withExtension: nil),
       let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
       let descriptor = descriptors.first,
       let name = CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      names[key] = name
      if let font = UIFont(name: name, size: size) { return font }
    }
    let font = UIFont(name: family, size: size) ?? .systemFont(ofSize: size, weight: nativeWeight)
    if weight >= 600, let descriptor = font.fontDescriptor.withSymbolicTraits(.traitBold) {
      return UIFont(descriptor: descriptor, size: size)
    }
    return font
  }
}

private final class IosTextFieldView: NSObject, FlutterPlatformView, UITextFieldDelegate, UITextViewDelegate {
  private let host: NativeEditorHost
  private let channel: FlutterMethodChannel
  private let field: UITextField?
  private let textView: NativePasteTextView?
  private let search: UISearchTextField?
  private var updating = false
  private var measuring = false
  private var measuredWidth: CGFloat = 0
  private var needsTextMeasure = true
  private var lastEdit: NSDictionary?
  private var returnAction = "done"
  private var bridgeReady = false
  private var reportedReady = false
  private var lastHeight: CGFloat = 0
  private var lastBaseline: CGFloat = -1
  private var lastCaret: CGRect?
  private var lastFontSize: CGFloat = 0
  private var lastFontFamily: String?
  private var lastFontWeight: Int?
  private var requestedFocus = false
  private var focusRevision = 0
  private var enabled = true
  private var readOnly = false
  private var input: UITextInput { textView ?? search ?? field! }
  private var responder: UIView { textView ?? search ?? field! }
  private var text: String {
    get { textView?.text ?? search?.text ?? field?.text ?? "" }
    set { if let textView = textView { textView.text = newValue }
      else if let search = search { search.text = newValue } else { field?.text = newValue } }
  }
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    host = NativeEditorHost(frame: frame)
    channel = FlutterMethodChannel(name: "ecjtu/ios_text_field/\(id)", binaryMessenger: messenger)
    let multiline = configuration["multiline"] as? Bool == true
    let isSearch = configuration["search"] as? Bool == true
    textView = multiline ? NativePasteTextView() : nil
    search = isSearch ? UISearchTextField() : nil
    field = !multiline && !isSearch ? UITextField() : nil
    super.init()
    host.backgroundColor = .clear
    host.isOpaque = false
    host.clipsToBounds = !isSearch
    let editor: UIView = textView ?? search ?? field!
    host.editor = editor; host.addSubview(editor)
    IosKeyboardToolbar.installAccessory(on: editor)
    if isSearch { host.installSearchMaterial() }
    field?.delegate = self
    field?.borderStyle = .none
    field?.addTarget(self, action: #selector(fieldEdited), for: .editingChanged)
    search?.delegate = self
    search?.addTarget(self, action: #selector(fieldEdited), for: .editingChanged)
    search?.layer.shadowOpacity = 0
    search?.borderStyle = .none
    textView?.delegate = self
    textView?.contentInsetAdjustmentBehavior = .never
    textView?.backgroundColor = .clear
    textView?.textContainerInset = UIEdgeInsets(top: 4, left: 0, bottom: 4, right: 0)
    textView?.textContainer.lineFragmentPadding = 0
    host.onLayout = { [weak self] in self?.measure() }
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let args = call.arguments as? [String: Any] else { result(FlutterMethodNotImplemented); return }
      self?.update(args); result(nil)
    }
    update(configuration)
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { host }
  private func color(_ raw: UInt32) -> UIColor {
    UIColor(red: CGFloat((raw >> 16) & 255) / 255, green: CGFloat((raw >> 8) & 255) / 255,
      blue: CGFloat(raw & 255) / 255, alpha: CGFloat((raw >> 24) & 255) / 255)
  }
  private func update(_ args: [String: Any]) {
    updating = true
    defer { updating = false }
    if args["listening"] as? Bool == true && !bridgeReady {
      bridgeReady = true
      lastHeight = 0
    }
    host.overrideUserInterfaceStyle = args["dark"] as? Bool == true ? .dark : .light
    host.tintColor = color((args["accent"] as? NSNumber)?.uint32Value ?? 0xFF0475CC)
    enabled = args["enabled"] as? Bool != false
    readOnly = args["readOnly"] as? Bool == true
    field?.isEnabled = enabled
    search?.isUserInteractionEnabled = enabled && !readOnly
    if textView?.isEditable != (enabled && !readOnly) { textView?.isEditable = enabled && !readOnly }
    if textView?.isSelectable != enabled { textView?.isSelectable = enabled }
    let secure = args["secure"] as? Bool == true
    if field?.isSecureTextEntry != secure { field?.isSecureTextEntry = secure }
    textView?.placeholder = args["placeholder"] as? String ?? ""
    let centerInk = args["centerSingleLineInk"] as? Bool == true
    if textView?.centerSingleLineInk != centerInk { textView?.centerSingleLineInk = centerInk }
    field?.placeholder = args["placeholder"] as? String
    search?.placeholder = args["placeholder"] as? String
    responder.accessibilityLabel = args["label"] as? String
    if let textView = textView {
      let scrollEnabled = args["scrollEnabled"] as? Bool != false
      if textView.isScrollEnabled != scrollEnabled {
        textView.isScrollEnabled = scrollEnabled
        needsTextMeasure = true
      }
    }
    let fontSize = CGFloat((args["fontSize"] as? NSNumber)?.doubleValue ?? 16)
    let family = args["fontFamily"] as? String
    let weight = (args["fontWeight"] as? NSNumber)?.intValue ?? 400
    if fontSize != lastFontSize || family != lastFontFamily || weight != lastFontWeight {
      let font = NativeEditorFonts.font(family: family, size: fontSize, weight: weight)
      field?.font = font; textView?.font = font; search?.font = font
      lastFontSize = fontSize; lastFontFamily = family; lastFontWeight = weight
      needsTextMeasure = true
    }
    let foreground = color((args["color"] as? NSNumber)?.uint32Value ?? 0xFF191919)
    field?.textColor = foreground; textView?.textColor = foreground; search?.textColor = foreground
    let alignment: NSTextAlignment = args["alignment"] as? String == "center" ? .center
      : args["alignment"] as? String == "right" || args["alignment"] as? String == "end" ? .right : .left
    field?.textAlignment = alignment; textView?.textAlignment = alignment
    returnAction = args["action"] as? String ?? "done"
    let action: UIReturnKeyType = returnAction == "search" ? .search : returnAction == "next" ? .next
      : returnAction == "send" ? .send : returnAction == "go" ? .go : returnAction == "newline" ? .default : .done
    var keyboard: UIKeyboardType = .default
    if let values = args["keyboard"] as? [String: Any], let name = values["name"] as? String {
      if name.contains("number") { keyboard = values["decimal"] as? Bool == true || values["signed"] as? Bool == true ? .numbersAndPunctuation : .numberPad }
      else if name.contains("email") { keyboard = .emailAddress }
      else if name.contains("url") { keyboard = .URL }
      else if name.contains("phone") { keyboard = .phonePad }
      else if name.contains("visiblePassword") { keyboard = .asciiCapable }
    }
    let capital: UITextAutocapitalizationType = args["capitalization"] as? String == "words" ? .words
      : args["capitalization"] as? String == "sentences" ? .sentences : args["capitalization"] as? String == "characters" ? .allCharacters : .none
    let correction: UITextAutocorrectionType = args["autocorrect"] as? Bool == true ? .default : .no
    // Reapplying input traits on every selection/focus callback can make UIKit
    // reconfigure the keyboard during the hand-off to another native field.
    let spelling: UITextSpellCheckingType = args["suggestions"] as? Bool == false ? .no : .default
    for editor in [field, search].compactMap({ $0 }) {
      if editor.keyboardType != keyboard { editor.keyboardType = keyboard }
      if editor.returnKeyType != action { editor.returnKeyType = action }
      if editor.autocapitalizationType != capital { editor.autocapitalizationType = capital }
      if editor.autocorrectionType != correction { editor.autocorrectionType = correction }
      if editor.spellCheckingType != spelling { editor.spellCheckingType = spelling }
    }
    if let editor = textView {
      if editor.keyboardType != keyboard { editor.keyboardType = keyboard }
      if editor.returnKeyType != action { editor.returnKeyType = action }
      if editor.autocapitalizationType != capital { editor.autocapitalizationType = capital }
      if editor.autocorrectionType != correction { editor.autocorrectionType = correction }
      if editor.spellCheckingType != spelling { editor.spellCheckingType = spelling }
    }
    let hints = args["autofill"] as? [String] ?? []
    let content: UITextContentType? = hints.contains("password") ? .password : hints.contains("username") ? .username
      : hints.contains("oneTimeCode") ? .oneTimeCode : hints.contains("email") ? .emailAddress : nil
    if field?.textContentType != content { field?.textContentType = content }
    if textView?.textContentType != content { textView?.textContentType = content }
    if let textView = textView {
      if args["pasteImages"] as? Bool == true {
        textView.pasteImage = { [weak self] data in self?.channel.invokeMethod("image", arguments: FlutterStandardTypedData(bytes: data)) }
      } else { textView.pasteImage = nil }
    }
    let nextText = args["text"] as? String ?? ""
    if input.markedTextRange == nil {
      if text != nextText { text = nextText; needsTextMeasure = true }
      if let start = args["start"] as? Int, let end = args["end"] as? Int, start >= 0, end >= 0 {
        let length = (nextText as NSString).length
        if let from = input.position(from: input.beginningOfDocument, offset: min(start,length)),
          let to = input.position(from: input.beginningOfDocument, offset: min(end,length)) {
          let current = input.selectedTextRange
          let currentStart = current.map { input.offset(from: input.beginningOfDocument, to: $0.start) }
          let currentEnd = current.map { input.offset(from: input.beginningOfDocument, to: $0.end) }
          if currentStart != min(start, length) || currentEnd != min(end, length) {
            input.selectedTextRange = input.textRange(from: from, to: to)
          }
        }
      }
    }
    let focused = args["focused"] as? Bool == true
    let acknowledgedFocus = args["focusRevision"] as? Int ?? 0
    if acknowledgedFocus >= focusRevision && requestedFocus != focused {
      requestedFocus = focused
      let revision = focusRevision
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.focusRevision == revision,
              self.requestedFocus == focused else { return }
        if focused && self.enabled && !self.readOnly { self.responder.becomeFirstResponder() }
        else if self.responder.isFirstResponder { self.responder.resignFirstResponder() }
      }
    }
    if textView != nil { measure() }
  }
  private func emitEdit() {
    guard !updating else { return }
    var start = (text as NSString).length, end = start
    if let range = input.selectedTextRange {
      start = input.offset(from: input.beginningOfDocument, to: range.start)
      end = input.offset(from: input.beginningOfDocument, to: range.end)
    }
    var composingStart = -1, composingEnd = -1
    if let range = input.markedTextRange {
      composingStart = input.offset(from: input.beginningOfDocument, to: range.start)
      composingEnd = input.offset(from: input.beginningOfDocument, to: range.end)
    }
    let edit: NSDictionary = ["text": text, "start": start, "end": end,
      "composingStart": composingStart, "composingEnd": composingEnd]
    if lastEdit != edit {
      lastEdit = edit
      channel.invokeMethod("edit", arguments: edit)
    }
    measure()
  }
  private func measure() {
    guard bridgeReady, !measuring, host.bounds.width > 0, host.bounds.height > 0 else { return }
    measuring = true
    defer { measuring = false }
    host.layoutIfNeeded()
    if !reportedReady {
      reportedReady = true
      // Height precedes ready so Flutter can settle the composer before reveal.
      DispatchQueue.main.async { [weak self] in self?.channel.invokeMethod("ready", arguments: nil) }
    }
    if let field = field, let font = field.font {
      let textRect = field.isEditing ? field.editingRect(forBounds: field.bounds)
        : field.textRect(forBounds: field.bounds)
      let baseline = textRect.midY + (font.ascender + font.descender) / 2
      if abs(lastBaseline - baseline) > 0.25 {
        lastBaseline = baseline
        channel.invokeMethod("baseline", arguments: Double(baseline))
      }
    }
    reportCaret()
    guard let textView = textView else { return }
    let width = host.bounds.width
    guard needsTextMeasure || measuredWidth != width else { return }
    measuredWidth = width
    needsTextMeasure = false
    let height = textView.sizeThatFits(CGSize(width:host.bounds.width,height:.greatestFiniteMagnitude)).height
    guard abs(lastHeight-height) > 0.5 else { return }
    lastHeight = height
    channel.invokeMethod("height",arguments:Double(height))
  }
  private func reportCaret() {
    guard bridgeReady, responder.isFirstResponder,
          host.bounds.width > 0, host.bounds.height > 0,
          let selection = input.selectedTextRange else { return }
    let caret = responder.convert(input.caretRect(for: selection.end), to: host)
    guard !caret.isNull, caret.origin.x.isFinite, caret.origin.y.isFinite else { return }
    let normalized = CGRect(x: caret.minX / host.bounds.width,
      y: caret.minY / host.bounds.height,
      width: caret.width / host.bounds.width, height: caret.height / host.bounds.height)
    if lastCaret != normalized {
      lastCaret = normalized
      channel.invokeMethod("caret", arguments: ["x": normalized.minX, "y": normalized.minY,
        "width": normalized.width, "height": normalized.height])
    }
  }
  private func focus(_ focused: Bool) {
    requestedFocus = focused
    if search == nil { host.layer.borderColor = UIColor.separator.cgColor }
    if !updating {
      focusRevision += 1
      channel.invokeMethod("focus", arguments: ["focused": focused, "revision": focusRevision])
    }
    if focused { lastCaret = nil; reportCaret() }
  }
  func textFieldShouldBeginEditing(_ textField: UITextField) -> Bool { enabled && !readOnly }
  func textFieldDidBeginEditing(_ textField: UITextField) { focus(true) }
  func textFieldDidEndEditing(_ textField: UITextField) { focus(false) }
  func textFieldDidChangeSelection(_ textField: UITextField) { emitEdit() }
  func textFieldShouldReturn(_ textField: UITextField) -> Bool { channel.invokeMethod("submit",arguments:nil);return false }
  @objc private func fieldEdited() { emitEdit() }
  func textViewDidBeginEditing(_ textView: UITextView) { focus(true) }
  func textViewDidEndEditing(_ textView: UITextView) { focus(false) }
  func textViewDidChange(_ textView: UITextView) {
    needsTextMeasure = true
    textView.setNeedsLayout()
    emitEdit()
  }
  func textViewDidChangeSelection(_ textView: UITextView) { emitEdit() }
  func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
    if text == "\n" && returnAction != "newline" { channel.invokeMethod("submit",arguments:nil);return false }
    return true
  }

}

/// A navigation controller contained in the course heading. UIKit owns both the
/// inactive search button and the active search transition; Flutter never moves
/// or resizes the editor while it animates.
final class IosSearchNavigationFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) { self.messenger = messenger; super.init() }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol { FlutterStandardMessageCodec.sharedInstance() }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64, arguments args: Any?) -> FlutterPlatformView {
    IosSearchNavigationView(frame: frame, id: viewId, messenger: messenger,
      configuration: args as? [String: Any] ?? [:])
  }
}

// Public UISearchBar is contained in its own row, with business actions outside.
private final class SearchNavigationHost: UIView {
  let surface = UIView()
  var measuredContent: (() -> CGRect?)?
  var mayAlignContent: (() -> Bool)?
  private var horizontalAdjustment: CGFloat = 0
  private var widthAdjustment: CGFloat = 0
  private var alignmentNeeded = true
  private var previousSize = CGSize.zero
  func requestContentAlignment() {
    alignmentNeeded = true
    setNeedsLayout()
  }
  var onReady: (() -> Void)?
  var paintInset: CGFloat = 64
  var contentStartInset: CGFloat = 0
  var closeAction: UIButton? {
    didSet { if let action = closeAction { surface.addSubview(action) }; setNeedsLayout() }
  }
  let navigation: UINavigationController
  init(frame: CGRect, root: UIViewController) {
    navigation = UINavigationController(rootViewController: root)
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    surface.isOpaque = false
    surface.backgroundColor = .clear
    navigation.view.isOpaque = false
    addSubview(surface)
    clipsToBounds = false
    navigation.view.clipsToBounds = false
    surface.addSubview(navigation.view)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    guard !surface.isHidden, surface.alpha > 0.01, isUserInteractionEnabled else { return false }
    return bounds.contains(point)
  }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    attachIfNeeded()
    // Platform views can detach briefly while Flutter recomposes. A transient
    // detach must not dismiss the search controller or interrupt its keyboard.
    if window == nil {
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.window == nil, self.navigation.parent != nil else { return }
        self.navigation.beginAppearanceTransition(false, animated: false)
        self.navigation.willMove(toParent: nil)
        self.navigation.removeFromParent()
        self.navigation.endAppearanceTransition()
      }
    }
  }

  private func attachIfNeeded() {
    if window != nil && navigation.parent == nil {
      var candidate: UIResponder? = next
      while let current = candidate {
        if let parent = current as? UIViewController {
          navigation.view.removeFromSuperview()
          parent.addChild(navigation)
          parent.setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .compact), forChild: navigation)
          navigation.beginAppearanceTransition(true, animated: false)
          surface.addSubview(navigation.view)
          navigation.didMove(toParent: parent)
          navigation.endAppearanceTransition()
          setNeedsLayout()
          onReady?()
          break
        }
        candidate = current.next
      }
      if navigation.parent == nil, let parent = window?.rootViewController {
        navigation.view.removeFromSuperview()
        parent.addChild(navigation)
        parent.setOverrideTraitCollection(UITraitCollection(horizontalSizeClass: .compact), forChild: navigation)
        navigation.beginAppearanceTransition(true, animated: false)
        surface.addSubview(navigation.view)
        navigation.didMove(toParent: parent)
        navigation.endAppearanceTransition()
      }
    }
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    if previousSize != bounds.size {
      previousSize = bounds.size
      alignmentNeeded = true
    }
    // Only the embedded UIKit surface overflows. Enlarging the platform view
    // itself also enlarges FlutterTouchInterceptingView, which consumes nearby
    // scrolling even when this host's pointInside returns false.
    let paintBounds = bounds.insetBy(dx: -paintInset, dy: -paintInset)
    if surface.frame != paintBounds { surface.frame = paintBounds }
    let drawingBounds = surface.bounds
    attachIfNeeded()
    // UIKit reserves horizontal content margins around its integrated group.
    // Expand the navigation bounds so the visible group matches the Flutter
    // content edges. The extra platform paint area retains the native zoom.
    let margin: CGFloat = 16
    // Older iPadOS omits Cancel; its standard fallback occupies the same row.
    // iPadOS 26 uses the integrated search action without this extra slot.
    let trailing: CGFloat = closeAction == nil ? 0 : 44
    closeAction?.frame = CGRect(x: drawingBounds.width - paintInset - 34,
      y: paintInset + (drawingBounds.height - 2 * paintInset - 34) / 2, width: 34, height: 34)
    let contentHeight = max(1, drawingBounds.height - 2 * paintInset)
    // Integrated search still needs UIKit's full navigation layout for its
    // native transition. Center that container around the 44pt content slot;
    // its extra height is drawing allowance, not Flutter layout spacing.
    let navigationHeight: CGFloat
    if #available(iOS 26.0, *) { navigationHeight = max(64, contentHeight) }
    else { navigationHeight = contentHeight }
    var frame = CGRect(x: paintInset - margin + contentStartInset + horizontalAdjustment,
      y: paintInset + (contentHeight - navigationHeight) / 2,
      width: max(1, drawingBounds.width - 2 * paintInset + 2 * margin - contentStartInset - trailing + widthAdjustment),
      height: navigationHeight)
    UIView.performWithoutAnimation {
      if navigation.view.frame != frame { navigation.view.frame = frame }
      navigation.view.layoutIfNeeded()
    }
    // Integrated search changes its own margins when Cancel is removed. Align
    // the public control's real edges, rather than assuming a fixed UIKit inset.
    if alignmentNeeded && mayAlignContent?() == true {
      alignmentNeeded = false
      // One correction after presentation/resize. Repeated synchronous layout
      // passes fight UISearchController's own animation on the main thread.
      for _ in 0..<1 {
        guard let content = measuredContent?(), content.width > 80 else { break }
        let dx = paintInset + contentStartInset - content.minX
        let dw = drawingBounds.width - 2 * paintInset - contentStartInset - trailing - content.width
        guard abs(dx) > 0.25 || abs(dw) > 0.25 else { break }
        // UISearchBar can briefly report presentation geometry while UIKit
        // changes its integrated group. Never feed that window-sized rectangle
        // back into the next transition as an unbounded accumulated offset.
        let nextHorizontal = min(2 * margin, max(-2 * margin, horizontalAdjustment + dx))
        let nextWidth = min(4 * margin, max(-4 * margin, widthAdjustment + dw))
        let appliedX = nextHorizontal - horizontalAdjustment
        let appliedWidth = nextWidth - widthAdjustment
        guard abs(appliedX) > 0.25 || abs(appliedWidth) > 0.25 else { break }
        horizontalAdjustment = nextHorizontal
        widthAdjustment = nextWidth
        frame.origin.x += appliedX
        frame.size.width = max(1, frame.width + appliedWidth)
        UIView.performWithoutAnimation {
          navigation.view.frame = frame
        }
      }
    }
    onReady?()
  }
}

private final class IosSearchNavigationView: NSObject, FlutterPlatformView,
  UISearchResultsUpdating, UISearchControllerDelegate, UISearchBarDelegate {
  private let root = UIViewController()
  private let search = UISearchController(searchResultsController: nil)
  private let host: SearchNavigationHost
  private let channel: FlutterMethodChannel
  private var lastQuery = ""
  private var disposed = false
  private var lastAppearance: String?
  private var wantsFocus = false
  private var restoring = false
  private var restoringProgrammatically = false
  private var active = false
  private var visible = true
  private var revision = 0
  private var needsPresentation = false
  private var presentationScheduled = false
  private var searchTransitioning = false
  private var dismissing = false
  private var requestID = 0
  private var queryRevision = 0
  private var finishScheduled = false
  private var dismissalFadeComplete = false
  private var fadeOnClose = true
  private var dismissalGeneration = 0
  private var completedRequestID: Int?
  private var cancelledRequestID: Int?
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, configuration: [String: Any]) {
    host = SearchNavigationHost(frame: frame, root: root)
    channel = FlutterMethodChannel(name: "ecjtu/ios_search_navigation/\(id)", binaryMessenger: messenger)
    super.init()
    // A retained, initially inactive search must never paint its compact button
    // during the first attachment or while the parent navigation animates in.
    host.surface.isHidden = true
    host.surface.alpha = 0
    if UIDevice.current.userInterfaceIdiom == .pad, #unavailable(iOS 26.0) {
      let close = UIButton(type: .close)
      close.accessibilityLabel = NSLocalizedString("关闭搜索", comment: "Close search")
      close.accessibilityIdentifier = "system-search-close"
      close.addTarget(self, action: #selector(closeSearch), for: .touchUpInside)
      host.closeAction = close
    }
    root.definesPresentationContext = false
    host.navigation.definesPresentationContext = true
    root.navigationItem.largeTitleDisplayMode = .never
    root.navigationItem.searchController = search
    root.navigationItem.hidesSearchBarWhenScrolling = false
    if #available(iOS 26.0, *) {
      root.navigationItem.preferredSearchBarPlacement = .integrated
      root.navigationItem.searchBarPlacementAllowsToolbarIntegration = false
    } else {
      root.navigationItem.preferredSearchBarPlacement = .inline
    }
    search.obscuresBackgroundDuringPresentation = false
    search.hidesNavigationBarDuringPresentation = false
    search.automaticallyShowsCancelButton = true
    search.searchBar.searchBarStyle = .minimal
    search.searchBar.placeholder = "搜索课程"
    search.searchBar.searchTextField.accessibilityIdentifier = "course-system-search-field"
    search.searchBar.searchTextField.leftViewMode = .always
    search.searchResultsUpdater = self
    search.delegate = self
    search.searchBar.delegate = self
    host.navigation.navigationBar.prefersLargeTitles = false
    host.navigation.navigationBar.clipsToBounds = false
    host.mayAlignContent = { [weak self] in
      guard let self = self else { return false }
      return self.visible && self.active && !self.searchTransitioning
    }
    host.measuredContent = { [weak self] in
      guard let self = self else { return nil }
      let control: UIView = self.search.searchBar
      guard control.window != nil else { return nil }
      let rect = control.convert(control.bounds, to: self.host.surface)
      // iOS 26's integrated group has a 4pt optical rim outside UISearchBar.
      // Align the visible capsule, not only the narrower content view.
      if #available(iOS 26.0, *) { return rect.insetBy(dx: -4, dy: 0) }
      return rect
    }
    host.onReady = { [weak self] in
      self?.presentWhenReady()
      if let self = self, !self.active, self.visible, self.requestID > 0 {
        self.finishDismissal()
      }
    }
    update(configuration)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(nil); return }
      if call.method == "dispose" {
        self.disposed = true
        self.search.isActive = false
        self.host.navigation.view.endEditing(true)
        result(nil); return
      }
      guard call.method == "update", let values = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented); return
      }
      self.update(values)
      result(nil)
    }
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { host }
  private func update(_ values: [String: Any]) {
    let previousRequest = requestID
    fadeOnClose = values["fadeOnClose"] as? Bool ?? true
    requestID = (values["request"] as? NSNumber)?.intValue ?? requestID
    host.paintInset = (values["paintInset"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 64
    host.contentStartInset = (values["contentStartInset"] as? NSNumber).map { CGFloat($0.doubleValue) } ?? 0
    let dark = values["dark"] as? Bool == true
    let raw = (values["accent"] as? NSNumber)?.uint32Value ?? 0xFF0475CC
    let accent = UIColor(red: CGFloat((raw >> 16) & 255) / 255,
      green: CGFloat((raw >> 8) & 255) / 255, blue: CGFloat(raw & 255) / 255, alpha: 1)
    let appearanceKey = "\(dark)-\(raw)"
    if lastAppearance != appearanceKey {
      lastAppearance = appearanceKey
      host.overrideUserInterfaceStyle = dark ? .dark : .light
      root.view.backgroundColor = .clear
      host.tintColor = accent
      let appearance = UINavigationBarAppearance()
      appearance.configureWithTransparentBackground()
      appearance.backgroundColor = .clear
      appearance.shadowColor = .clear
      host.navigation.navigationBar.standardAppearance = appearance
      host.navigation.navigationBar.scrollEdgeAppearance = appearance
      host.navigation.navigationBar.compactAppearance = appearance
    }
    let title = values["title"] as? String ?? "搜索"
    if search.searchBar.placeholder != title { search.searchBar.placeholder = title }
    let query = values["query"] as? String ?? ""
    let acknowledgement = (values["queryRevision"] as? NSNumber)?.intValue ?? 0
    if !dismissing && !finishScheduled && acknowledgement >= queryRevision && search.searchBar.searchTextField.markedTextRange == nil {
      lastQuery = query
      if search.searchBar.text != query { search.searchBar.text = query }
    }
    synchronizeSearchAccessories()
    let requested = values["active"] as? Bool == true && cancelledRequestID != requestID
    let stateChanged = requested != active || previousRequest != requestID
    let nowVisible = values["visible"] as? Bool != false
    if active != requested || visible != nowVisible {
      #if DEBUG || targetEnvironment(simulator)
      NSLog("[IosSearchLifecycle] update request=%d active=%d visible=%d", requestID, requested ? 1 : 0, nowVisible ? 1 : 0)
      #endif
      revision += 1
      needsPresentation = requested && nowVisible
    }
    wantsFocus = values["focus"] as? Bool == true && nowVisible
      && (stateChanged || wantsFocus)
    restoring = !wantsFocus
    active = requested
    visible = nowVisible
    host.isUserInteractionEnabled = active && visible
    host.accessibilityElementsHidden = !active || !visible
    if !visible {
      host.surface.isHidden = true
      host.navigation.view.endEditing(true)
      wantsFocus = false
      // Retain the active controller while its owning page is covered. Ending
      // input is independent of cancelling the search and its current query.
    } else if !active {
      host.navigation.view.endEditing(true)
      if !host.surface.isHidden { beginDismissalFade() }
      if search.isActive { search.isActive = false }
      else if !searchTransitioning && (stateChanged || !host.surface.isHidden) { finishDismissal() }
    } else {
      host.surface.isHidden = false
      if needsPresentation && !searchTransitioning { host.surface.layer.removeAnimation(forKey: "opacity") }
      // Keep a first-mounted editor transparent until UIKit can actually start
      // presenting it. Later Flutter echoes must not cancel that animation.
      if stateChanged {
        finishScheduled = false
        completedRequestID = nil
        dismissalGeneration += 1
        dismissalFadeComplete = false
      }
      host.setNeedsLayout()
      presentWhenReady()
    }
  }
  private func presentWhenReady() {
    guard !disposed, !dismissing, needsPresentation, !presentationScheduled, active, visible,
      !search.isActive, host.window != nil, host.navigation.parent != nil,
      host.bounds.height > 25,
      host.bounds.width > 80 else { return }
    presentationScheduled = true
    let current = revision
    DispatchQueue.main.async { [weak self] in
      guard let self = self else { return }
      self.presentationScheduled = false
      guard !self.disposed, self.active, self.visible, self.revision == current,
        self.needsPresentation, !self.search.isActive else { return }
      // The navigation bar can be attached one frame before its root content.
      // UISearchController must present from a controller already in a window.
      self.host.navigation.view.layoutIfNeeded()
      guard self.root.viewIfLoaded?.window != nil else {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
          self?.presentWhenReady()
        }
        return
      }
      self.needsPresentation = false
      if self.restoring {
        self.restoringProgrammatically = true
        UIView.performWithoutAnimation { self.search.isActive = true }
        self.search.searchBar.resignFirstResponder()
      } else {
        self.search.isActive = true
        if self.wantsFocus { self.search.searchBar.becomeFirstResponder() }
      }
    }
  }
  private func synchronizeSearchAccessories() {
    // Preserve the system's own cancel/clear behavior. On iPadOS 26 integrated
    // search, UIKit uses its trailing field action to end the search session.
    search.searchBar.searchTextField.leftViewMode = .always
  }
  func updateSearchResults(for searchController: UISearchController) {
    synchronizeSearchAccessories()
    guard !disposed, active, visible, !dismissing, !finishScheduled,
      cancelledRequestID != requestID else { return }
    let query = searchController.searchBar.text ?? ""
    guard query != lastQuery else { return }
    lastQuery = query
    queryRevision += 1
    channel.invokeMethod("query", arguments: ["query": query, "revision": queryRevision, "request": requestID])
  }
  func willPresentSearchController(_ searchController: UISearchController) {
    searchTransitioning = true
    UIView.animate(withDuration: restoring || UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
      delay: 0, options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]) {
      self.host.surface.alpha = 1
    }
  }
  func didPresentSearchController(_ searchController: UISearchController) {
    searchTransitioning = false
    synchronizeSearchAccessories()
    host.requestContentAlignment()
    #if targetEnvironment(simulator)
    let field = search.searchBar.searchTextField
    NSLog("[IosSearchGeometry] bounds=%@ text=%@ left=%@ leftMode=%d clearMode=%d", NSCoder.string(for: field.bounds), NSCoder.string(for: field.editingRect(forBounds: field.bounds)), NSCoder.string(for: field.leftViewRect(forBounds: field.bounds)), field.leftViewMode.rawValue, field.clearButtonMode.rawValue)
    NSLog("[IosSearchGeometry] bar=%@ field=%@ host=%@", NSCoder.string(for: search.searchBar.convert(search.searchBar.bounds, to: host.surface)), NSCoder.string(for: field.convert(field.bounds, to: host.surface)), NSCoder.string(for: host.bounds))
    #endif
    if !active { search.isActive = false }
    if !wantsFocus || !visible { search.searchBar.resignFirstResponder() }
    wantsFocus = false
    restoringProgrammatically = false
  }
  func searchBarShouldBeginEditing(_ searchBar: UISearchBar) -> Bool {
    !restoringProgrammatically
  }
  func searchBarTextDidBeginEditing(_ searchBar: UISearchBar) {
    channel.invokeMethod("focus", arguments: true)
  }
  func searchBarTextDidEndEditing(_ searchBar: UISearchBar) {
    channel.invokeMethod("focus", arguments: false)
  }
  func willDismissSearchController(_ searchController: UISearchController) {
    #if DEBUG || targetEnvironment(simulator)
    NSLog("[IosSearchLifecycle] willDismissSearchController request=%d active=%d", requestID, active ? 1 : 0)
    #endif
    dismissing = true
    searchTransitioning = true
    if visible { beginDismissalFade() }
  }
  func didDismissSearchController(_ searchController: UISearchController) {
    #if DEBUG || targetEnvironment(simulator)
    NSLog("[IosSearchLifecycle] didDismissSearchController request=%d active=%d", requestID, active ? 1 : 0)
    #endif
    searchTransitioning = false
    dismissing = false
    guard !disposed else { return }
    // A rapid reopen belongs to a new request; don't let the old completion
    // cancel it, clear its query, or leave UIKit in a half-dismissed layout.
    if active && visible {
      needsPresentation = true
      DispatchQueue.main.async { [weak self] in self?.presentWhenReady() }
      return
    }
    finishDismissal()
  }
  private func beginDismissalFade() {
    guard !disposed, !finishScheduled else { return }
    finishScheduled = true
    dismissalGeneration += 1
    let generation = dismissalGeneration
    dismissalFadeComplete = false
    host.isUserInteractionEnabled = false
    host.accessibilityElementsHidden = true
    channel.invokeMethod("dismissing", arguments: ["request": requestID])
    // Fade and release the row while UISearchController dismisses, rather than
    // appending another animation after UIKit's completion.
    UIView.animate(withDuration: !fadeOnClose || UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
      delay: 0, options: [.beginFromCurrentState, .curveEaseOut, .allowUserInteraction]) {
      self.host.surface.alpha = 0
    } completion: { [weak self] _ in
      guard let self = self, !self.disposed, !self.active, self.dismissalGeneration == generation else { return }
      self.dismissalFadeComplete = true
      if !self.searchTransitioning { self.finishDismissal() }
    }
  }
  private func finishDismissal() {
    guard !disposed, !active, host.window != nil, completedRequestID != requestID else { return }
    if host.surface.isHidden && !searchTransitioning {
      dismissalFadeComplete = true
      finishScheduled = true
    }
    if !finishScheduled { beginDismissalFade(); return }
    guard dismissalFadeComplete, !searchTransitioning else { return }
    host.surface.isHidden = true
    finishScheduled = false
    completedRequestID = requestID
    if !lastQuery.isEmpty {
      lastQuery = ""
      search.searchBar.text = ""
      queryRevision += 1
      channel.invokeMethod("query", arguments: ["query": "", "revision": queryRevision, "request": requestID])
    }
    channel.invokeMethod("dismissed", arguments: ["request": requestID])
  }
  func searchBarSearchButtonClicked(_ searchBar: UISearchBar) {
    channel.invokeMethod("submit", arguments: searchBar.text ?? "")
    searchBar.resignFirstResponder()
  }
  @objc private func closeSearch() {
    #if targetEnvironment(simulator)
    NSLog("[IosSearchHit] external close")
    #endif
    searchBarCancelButtonClicked(search.searchBar)
  }
  func searchBarCancelButtonClicked(_ searchBar: UISearchBar) {
    #if targetEnvironment(simulator)
    NSLog("[IosSearchHit] cancel textCount=%d", (searchBar.text ?? "").count)
    #endif
    needsPresentation = false
    cancelledRequestID = requestID
    active = false
    channel.invokeMethod("active", arguments: ["request": requestID, "active": false])
    beginDismissalFade()
    search.isActive = false
    if !searchTransitioning { finishDismissal() }
  }
}
