import Flutter
import UIKit

final class IosNavigationBarFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger
  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }
  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }
  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    IosNavigationBar(frame: frame, id: viewId, messenger: messenger,
                     configuration: args as? [String: Any] ?? [:])
  }
}

private final class NavigationContainer: UIView {
  let bar = UITabBar()
  var onHeightChanged: ((CGFloat) -> Void)?
  private var widthFactor: CGFloat = 1
  private var widthDuration: TimeInterval = 0

  func setWidthFactor(_ factor: CGFloat, duration: TimeInterval) {
    guard widthFactor != factor else { return }
    widthFactor = factor
    widthDuration = duration
    setNeedsLayout()
    layoutIfNeeded()
  }

  private var reportedHeight: CGFloat = 0
  private var measuredWidth: CGFloat = -1
  private var measuredSafeBottom: CGFloat = -1
  private var measuredHeight: CGFloat = 0
  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    clipsToBounds = false
    bar.isTranslucent = true
    bar.itemPositioning = .fill
    // This bar belongs to a phone-width pane, including inside a regular iPad window.
    // Use the public size-class override instead of letting UIKit choose inline items
    // from the enclosing window's regular width.
    if #available(iOS 17.0, *) {
      bar.traitOverrides.horizontalSizeClass = .compact
    }
    addSubview(bar)
  }
  required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    bar.frame.contains(point)
  }
  override func didMoveToWindow() {
    super.didMoveToWindow()
    setNeedsLayout()
  }
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    setNeedsLayout()
  }
  override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
    super.traitCollectionDidChange(previousTraitCollection)
    setNeedsLayout()
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    guard window != nil, bounds.width > 0 else { return }
    // Changing item count must not feed a transient fitting height back to
    // Flutter. Remeasure for window geometry, never for a four/two-item swap.
    if measuredWidth != bounds.width || measuredSafeBottom != safeAreaInsets.bottom || measuredHeight == 0 {
      let height = bar.sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height
      guard height.isFinite, height > 0 else { return }
      measuredWidth = bounds.width
      measuredSafeBottom = safeAreaInsets.bottom
      measuredHeight = height
    }
    let height = measuredHeight
    let width = bounds.width * widthFactor
    let target = CGRect(x: (bounds.width - width) / 2, y: bounds.height - height,
                        width: width, height: height)
    let duration = widthDuration
    widthDuration = 0
    if target != bar.frame {
      if duration > 0 && !bar.bounds.isEmpty && !UIAccessibility.isReduceMotionEnabled {
        UIView.animate(withDuration: duration, delay: 0,
                       options: [.beginFromCurrentState, .allowUserInteraction, .curveEaseOut]) {
          self.bar.frame = target
          self.bar.layoutIfNeeded()
        }
      } else {
        UIView.performWithoutAnimation { self.bar.frame = target }
      }
    }
    if abs(reportedHeight - height) > 0.5 {
      reportedHeight = height
      DispatchQueue.main.async { [weak self] in
        guard let self = self, self.reportedHeight == height else { return }
        self.onHeightChanged?(height)
      }
    }
  }
}

final class IosNavigationBar: NSObject, FlutterPlatformView, UITabBarDelegate {
  private let container: NavigationContainer
  private let channel: FlutterMethodChannel
  private var labels: [String] = []
  private var iconData: [Data] = []
  private var selectedIndex = 0
  private var appearanceDark: Bool?
  private var appearanceAccent: UInt32?
  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger,
       configuration: [String: Any]) {
    container = NavigationContainer(frame: frame)
    channel = FlutterMethodChannel(name: "ecjtu/ios_navigation/\(id)", binaryMessenger: messenger)
    super.init()
    container.bar.delegate = self
    container.onHeightChanged = { [weak self] height in
      self?.channel.invokeMethod("height", arguments: Double(height))
    }
    update(configuration)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let configuration = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(configuration)
      result(nil)
    }
  }
  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { container }
  private func update(_ configuration: [String: Any]) {
    selectedIndex = configuration["selectedIndex"] as? Int ?? selectedIndex
    let newLabels = configuration["labels"] as? [String] ?? labels
    let newIcons = (configuration["icons"] as? [Any])?.map {
      ($0 as? FlutterStandardTypedData)?.data ?? Data()
    } ?? iconData
    if labels != newLabels || iconData != newIcons {
      let animate = !labels.isEmpty && container.window != nil && !UIAccessibility.isReduceMotionEnabled
      // Keep the selected item identity across four/two-item changes. UIKit
      // otherwise removes it, temporarily selects item zero, then snaps back.
      let outgoingSelected = container.bar.selectedItem
      let reuseSelected = outgoingSelected.map { !newLabels.contains($0.accessibilityLabel ?? "") } ?? false
      labels = newLabels
      iconData = newIcons
      let items = labels.enumerated().map { index, label in
        let image = index < newIcons.count
          ? UIImage(data: newIcons[index], scale: 3)?.withRenderingMode(.alwaysTemplate) : nil
        let item = index == selectedIndex && reuseSelected
          ? outgoingSelected! : UITabBarItem(title: label, image: image, selectedImage: image)
        item.title = label
        item.image = image
        item.selectedImage = image
        item.tag = index
        item.accessibilityLabel = label
        return item
      }
      // UIKit owns the material, shadow and item transition as a single bar.
      container.bar.setItems(items, animated: animate)
      let factor = (configuration["widthFactor"] as? NSNumber)?.doubleValue ?? 1
      let milliseconds = (configuration["widthTransitionMs"] as? NSNumber)?.doubleValue ?? 280
      container.setWidthFactor(CGFloat(factor), duration: animate ? milliseconds / 1000 : 0)
      if items.indices.contains(selectedIndex) {
        container.bar.selectedItem = items[selectedIndex]
      }
    }
    let dark = configuration["dark"] as? Bool == true
    let accent = (configuration["accent"] as? NSNumber)?.uint32Value ?? 0xFF007AFF
    container.overrideUserInterfaceStyle = dark ? .dark : .light
    if appearanceDark != dark || appearanceAccent != accent {
      appearanceDark = dark
      appearanceAccent = accent
      let tint = UIColor(red: CGFloat((accent >> 16) & 255) / 255,
        green: CGFloat((accent >> 8) & 255) / 255,
        blue: CGFloat(accent & 255) / 255, alpha: 1)
      // 窄侧栏下默认自动布局会把标题压成一个字，强制四等分。
      container.bar.itemPositioning = .fill
      container.bar.tintColor = tint
    }
    selectedIndex = configuration["selectedIndex"] as? Int ?? selectedIndex
    if let items = container.bar.items, items.indices.contains(selectedIndex),
       container.bar.selectedItem !== items[selectedIndex] {
      UIView.performWithoutAnimation {
        container.bar.selectedItem = items[selectedIndex]
      }
    }
    container.setNeedsLayout()
  }

  func tabBar(_ tabBar: UITabBar, didSelect item: UITabBarItem) {
    guard let items = tabBar.items,
          let index = items.firstIndex(where: { $0 === item }),
          labels.indices.contains(index) else { return }
    selectedIndex = index
    #if DEBUG
    NSLog("[IosTabSelection] delegate index=%d count=%d", index, labels.count)
    #endif
    channel.invokeMethod("select", arguments: ["index": index, "labels": labels])
  }
}
