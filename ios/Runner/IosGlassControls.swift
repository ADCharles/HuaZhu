import Flutter
import UIKit
import SwiftUI

@available(iOS 26.0, *)
final class IosGlassControlFactory: NSObject, FlutterPlatformViewFactory {
  private let messenger: FlutterBinaryMessenger

  init(messenger: FlutterBinaryMessenger) {
    self.messenger = messenger
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    FlutterStandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier id: Int64, arguments args: Any?) -> FlutterPlatformView {
    IosGlassControl(frame: frame, id: id, messenger: messenger, values: args as? [String: Any] ?? [:])
  }

  static func presentAlert(_ values: [String: Any], from root: UIViewController,
                           result: @escaping FlutterResult, afterDismissal: Bool = false) {
    guard let title = values["title"] as? String, let action = values["action"] as? String else {
      result(false)
      return
    }
    var presenter = root
    while let next = presenter.presentedViewController { presenter = next }
    if presenter.isBeingDismissed, !afterDismissal, let transition = presenter.transitionCoordinator {
      transition.animate(alongsideTransition: nil) { _ in
        presentAlert(values, from: root, result: result, afterDismissal: true)
      }
      return
    }
    guard presenter.viewIfLoaded?.window != nil, !(presenter is UIAlertController),
          !presenter.isBeingDismissed else {
      result(false)
      return
    }
    let alert = UIAlertController(title: title, message: values["message"] as? String, preferredStyle: .alert)
    alert.overrideUserInterfaceStyle = values["dark"] as? Bool == true ? .dark : .light
    if let cancel = values["cancel"] as? String {
      alert.addAction(UIAlertAction(title: cancel, style: .cancel) { _ in result(false) })
    }
    let destructive = values["destructive"] as? Bool == true
    alert.addAction(UIAlertAction(title: action, style: destructive ? .destructive : .default) { _ in
      result(true)
    })
    presenter.present(alert, animated: true)
  }
}

@available(iOS 26.0, *)
private final class IosGlassControl: NSObject, FlutterPlatformView, UIContextMenuInteractionDelegate {
  private let channel: FlutterMethodChannel
  private let host: UIView
  private var toolbar: ToolbarModel?
  private var popover: PopoverModel?
  private var values: [String: Any] = [:]
  private var startingValue: Float?
  private var lastPreview: Int?

  init(frame: CGRect, id: Int64, messenger: FlutterBinaryMessenger, values: [String: Any]) {
    channel = FlutterMethodChannel(name: "huazhu/ios_glass/\(id)", binaryMessenger: messenger)
    let kind = values["kind"] as? String
    switch kind {
    case "popover":
      let model = PopoverModel()
      popover = model
      host = IosGlassHost(frame: frame, content: PopoverAnchor(model: model))
    case "toolbar":
      let model = ToolbarModel(values)
      toolbar = model
      host = IosGlassHost(frame: frame, content: NativeToolbar(model: model))
    case "segment":
      host = UISegmentedControl(frame: frame)
    case "slider":
      host = UISlider(frame: frame)
    case "context":
      host = UIView(frame: frame)
    default:
      let effect = UIGlassEffect(style: .regular)
      effect.isInteractive = values["interactive"] as? Bool == true
      let panel = UIVisualEffectView(effect: effect)
      panel.frame = frame
      panel.isUserInteractionEnabled = effect.isInteractive
      host = panel
    }
    super.init()
    host.isOpaque = false
    popover?.event = { [weak self] name, index in
      self?.channel.invokeMethod(name, arguments: index)
    }
    toolbar?.select = { [weak self] index in
      self?.channel.invokeMethod("select", arguments: index)
    }
    if let segments = host as? UISegmentedControl {
      segments.addTarget(self, action: #selector(selected(_:)), for: .valueChanged)
    } else if let slider = host as? UISlider {
      slider.minimumValue = 90
      slider.maximumValue = 130
      slider.isContinuous = true
      slider.addTarget(self, action: #selector(begin(_:)), for: .touchDown)
      slider.addTarget(self, action: #selector(changed(_:)), for: .valueChanged)
      slider.addTarget(self, action: #selector(commit(_:)), for: [.touchUpInside, .touchUpOutside])
      slider.addTarget(self, action: #selector(cancel(_:)), for: .touchCancel)
    } else if kind == "context" {
      host.addInteraction(UIContextMenuInteraction(delegate: self))
    }
    update(values)
    channel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "update", let next = call.arguments as? [String: Any] else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.update(next)
      result(nil)
    }
  }

  deinit { channel.setMethodCallHandler(nil) }
  func view() -> UIView { host }

  private func update(_ next: [String: Any]) {
    host.overrideUserInterfaceStyle = next["dark"] as? Bool == true ? .dark : .light
    if let popover {
      popover.update(next)
    } else if let toolbar {
      toolbar.update(next)
    } else if let panel = host as? UIVisualEffectView {
      let interactive = next["interactive"] as? Bool == true
      if panel.isUserInteractionEnabled != interactive {
        let glass = UIGlassEffect(style: .regular)
        glass.isInteractive = interactive
        panel.isUserInteractionEnabled = interactive
        panel.effect = glass
      }
      if let radius = next["radius"] as? NSNumber {
        panel.cornerConfiguration = .uniformCorners(radius: .fixed(CGFloat(radius.doubleValue)))
      } else {
        panel.cornerConfiguration = .capsule()
      }
    } else if let segments = host as? UISegmentedControl {
      let labels = next["labels"] as? [String] ?? []
      if labels != (values["labels"] as? [String] ?? []) {
        segments.removeAllSegments()
        for (i, label) in labels.enumerated() {
          segments.insertSegment(withTitle: label, at: i, animated: false)
        }
      }
      let index = next["value"] as? Int ?? -1
      if labels.indices.contains(index), segments.selectedSegmentIndex != index {
        segments.selectedSegmentIndex = index
      }
      segments.isEnabled = next["enabled"] as? Bool == true
    } else if let slider = host as? UISlider {
      slider.accessibilityLabel = next["label"] as? String
      if startingValue == nil, let value = next["value"] as? NSNumber {
        slider.value = value.floatValue
        slider.accessibilityValue = "\(Int(slider.value.rounded()))%"
      }
    }
    values = next
  }

  @objc private func selected(_ sender: UISegmentedControl) {
    channel.invokeMethod("select", arguments: sender.selectedSegmentIndex)
  }

  @objc private func begin(_ slider: UISlider) {
    startingValue = slider.value
    lastPreview = Int(slider.value.rounded())
    channel.invokeMethod("start", arguments: lastPreview)
  }

  @objc private func changed(_ slider: UISlider) {
    let value = Int(slider.value.rounded())
    slider.accessibilityValue = "\(value)%"
    // VoiceOver changes a slider without starting a touch sequence.
    if startingValue == nil {
      commit(slider)
    } else if lastPreview != value {
      lastPreview = value
      channel.invokeMethod("preview", arguments: value)
    }
  }

  @objc private func commit(_ slider: UISlider) {
    slider.value = slider.value.rounded()
    startingValue = nil
    channel.invokeMethod("commit", arguments: Int(slider.value))
  }

  @objc private func cancel(_ slider: UISlider) {
    guard let original = startingValue else { return }
    slider.value = original
    slider.accessibilityValue = "\(Int(original.rounded()))%"
    startingValue = nil
    channel.invokeMethod("cancel", arguments: Int(original.rounded()))
  }

  func contextMenuInteraction(_ interaction: UIContextMenuInteraction,
                              configurationForMenuAtLocation location: CGPoint) -> UIContextMenuConfiguration? {
    guard let labels = values["labels"] as? [String], !labels.isEmpty,
          let identity = values["identity"] as? String else { return nil }
    let symbols = values["symbols"] as? [String] ?? []
    let danger = values["destructive"] as? Int
    let title = values["label"] as? String ?? ""
    return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
      var children = [UIMenuElement]()
      for (index, label) in labels.enumerated() {
        let icon = symbols.indices.contains(index) ? UIImage(systemName: symbols[index]) : nil
        let action = UIAction(title: label, image: icon,
                              attributes: index == danger ? .destructive : []) { [weak self] _ in
          guard let self, self.values["identity"] as? String == identity,
                (self.values["labels"] as? [String]) == labels else { return }
          self.channel.invokeMethod("select", arguments: index)
        }
        if index == danger {
          children.append(UIMenu(title: "", options: .displayInline, children: [action]))
        } else {
          children.append(action)
        }
      }
      return UIMenu(title: title, children: children)
    }
  }
}

@available(iOS 26.0, *)
final class ToolbarModel: ObservableObject {
  struct Item: Equatable, Identifiable {
    let id: Int
    let symbol: String
    let label: String
    let enabled: Bool
  }

  @Published private(set) var items: [Item] = []
  @Published private(set) var tint = Color.primary
  @Published private(set) var progress: Int?
  let browser: Bool
  let plain: Bool
  let collapsible: Bool
  var select: ((Int) -> Void)?

  init(_ values: [String: Any]) {
    collapsible = values["visible"] != nil
    browser = values["browser"] as? Bool == true
    plain = values["plain"] as? Bool == true
    update(values)
  }

  func update(_ values: [String: Any]) {
    let symbols = values["symbols"] as? [String] ?? []
    let labels = values["labels"] as? [String] ?? []
    let enabled = values["enabled"] as? [Bool] ?? []
    guard symbols.count == labels.count, labels.count == enabled.count else { return }
    // The trailing action keeps its identity when a leading action appears.
    let next = symbols.indices.map { index in
      Item(id: browser ? index : symbols.count - 1 - index, symbol: symbols[index],
           label: labels[index], enabled: enabled[index])
    }
    if let argb = (values["color"] as? NSNumber)?.uint32Value {
      let color = Color(red: Double(argb >> 16 & 255) / 255,
                        green: Double(argb >> 8 & 255) / 255,
                        blue: Double(argb & 255) / 255,
                        opacity: Double(argb >> 24) / 255)
      if color != tint { tint = color }
    }
    let percent = values["progress"] as? Int
    if percent != progress { progress = percent }
    let shown = (values["visible"] as? Bool) == false ? [] : next
    if items != shown { items = shown }
  }
}

@available(iOS 26.0, *)
struct NativeToolbar: View {
  @ObservedObject var model: ToolbarModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Namespace private var group
  @Namespace private var shapes

  @ViewBuilder
  private func glyph(_ symbol: String) -> some View {
    if symbol == "huazhu.ai" {
      Image("HuaZhuAI").renderingMode(.template).resizable().frame(width: 23, height: 23)
    } else {
      Image(systemName: symbol).font(model.plain ? .subheadline : .body)
    }
  }

  private func action(_ item: ToolbarModel.Item) -> some View {
    Button {
      if let index = model.items.firstIndex(of: item), item.enabled { model.select?(index) }
    } label: {
      ZStack {
        glyph(item.symbol)
          .id(item.symbol)
          .transition(.blurReplace)
      }
      .foregroundStyle(item.enabled ? model.tint : Color(uiColor: .tertiaryLabel))
      .frame(width: model.plain ? 34 : 44, height: model.plain ? 34 : 44)
      .contentShape(Rectangle())
    }
    .accessibilityLabel(Text(item.label))
    .buttonStyle(.plain)
    .disabled(!item.enabled)
    .glassEffect(model.plain ? .identity : .regular.interactive(), in: .capsule)
    .glassEffectUnion(id: groupID(item), namespace: group)
    .glassEffectID(item.id, in: shapes)
  }

  private func groupID(_ item: ToolbarModel.Item) -> Int {
    guard model.browser else { return 0 }
    switch item.id {
    case 0, 1: return 0
    case 2: return 1
    default: return 2
    }
  }

  var body: some View {
    GlassEffectContainer {
      HStack(spacing: 4) {
        ForEach(model.items) { item in
          if model.browser && (item.id == 2 || item.id == 3) {
            Spacer(minLength: 0)
          }
          if model.collapsible {
            action(item).glassEffectTransition(.materialize)
          } else {
            action(item)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .trailing)
    .animation(reduceMotion ? nil : .default, value: model.items.map(\.symbol))
    .overlay(alignment: .top) {
      if model.browser, let progress = model.progress {
        ProgressView(value: Double(max(0, min(100, progress))), total: 100)
          .progressViewStyle(.linear)
          .offset(y: -4)
          .allowsHitTesting(false)
      }
    }
  }
}

@available(iOS 26.0, *)
private final class PopoverModel: ObservableObject {
  struct Row: Identifiable, Equatable {
    let id: Int
    let title: String
    let subtitle: String
    let symbol: String
  }
  @Published var rows: [Row] = []
  @Published var label = ""
  @Published var details: [String] = []
  @Published var search: String?
  @Published var selected = -1
  @Published var destructive = -1
  @Published var enabled = true
  var event: ((String, Int) -> Void)?

  func update(_ values: [String: Any]) {
    let labels = values["labels"] as? [String] ?? []
    let subtitles = values["subtitles"] as? [String] ?? []
    let symbols = values["symbols"] as? [String] ?? []
    label = values["label"] as? String ?? ""
    search = values["search"] as? String
    selected = values["value"] as? Int ?? -1
    destructive = values["destructive"] as? Int ?? -1
    enabled = values["enabled"] as? Bool == true
    details = values["details"] as? [String] ?? []
    rows = labels.indices.map { index in
      Row(id: index, title: labels[index],
          subtitle: subtitles.indices.contains(index) ? subtitles[index] : "",
          symbol: symbols.indices.contains(index) ? symbols[index] : "")
    }
  }
}

@available(iOS 26.0, *)
private struct PopoverAnchor: View {
  @ObservedObject var model: PopoverModel
  @State private var presented = false
  @State private var selection: PopoverModel.Row?

  var body: some View {
    Button {
      selection = nil
      presented = true
      model.event?("open", 0)
    } label: {
      Color.clear.contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel(Text(model.label))
    .disabled(!model.enabled)
    .popover(isPresented: $presented) {
      PopoverList(model: model) { row in
        selection = row
        presented = false
      }
      .presentationCompactAdaptation(.popover)
      .onDisappear {
        model.event?("close", 0)
        if let row = selection, model.rows.contains(row) {
          selection = nil
          model.event?("select", row.id)
        }
      }
    }
  }
}

@available(iOS 26.0, *)
private struct PopoverList: View {
  @ObservedObject var model: PopoverModel
  let choose: (PopoverModel.Row) -> Void
  @State private var query = ""
  @ScaledMetric private var rowHeight: CGFloat = 48

  private var rows: [PopoverModel.Row] {
    if query.isEmpty { return model.rows }
    return model.rows.filter {
      $0.title.localizedCaseInsensitiveContains(query) ||
        $0.subtitle.localizedCaseInsensitiveContains(query)
    }
  }

  private var list: some View {
    ScrollViewReader { proxy in
      List {
        if !model.details.isEmpty {
          Section {
            ForEach(model.details.indices, id: \.self) { i in
              Text(model.details[i]).font(.subheadline).foregroundStyle(.secondary)
            }
          } header: { Text(model.label) }
        }
        ForEach(rows) { row in
          Button(role: row.id == model.destructive ? .destructive : nil) { choose(row) } label: {
            HStack {
              if !row.symbol.isEmpty { Image(systemName: row.symbol) }
              VStack(alignment: .leading) {
                Text(row.title).lineLimit(2)
                if !row.subtitle.isEmpty {
                  Text(row.subtitle).font(.caption).foregroundStyle(.secondary)
                }
              }
              Spacer()
              if row.id == model.selected { Image(systemName: "checkmark") }
            }
            .contentShape(Rectangle())
          }
          .id(row.id)
        }
      }
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .onAppear { proxy.scrollTo(model.selected, anchor: .center) }
      .onChange(of: model.rows) { _, _ in
        if query.isEmpty { proxy.scrollTo(model.selected, anchor: .center) }
      }
    }
  }

  var body: some View {
    let count = min(5, max(1, model.rows.count)) + model.details.count
    let height = rowHeight * CGFloat(count) + (model.search != nil ? 74 : 18)
    Group {
      if let search = model.search {
        NavigationStack {
          list.navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                        prompt: Text(search))
        }
      } else {
        list
      }
    }
    .frame(idealWidth: 300, idealHeight: min(height, 460))
    .presentationSizing(.fitted)
  }
}
