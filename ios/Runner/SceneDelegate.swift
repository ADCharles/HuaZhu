import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var startupCover: UIView?
  private var startupShownAt: CFTimeInterval?
  private var startupDisplayLink: CADisplayLink?
  private var startupCompletion: (() -> Void)?

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    let style = Self.savedAppearance
    (scene as? UIWindowScene)?.windows.forEach { window in
      window.overrideUserInterfaceStyle = style
      window.rootViewController?.overrideUserInterfaceStyle = style
    }
    window?.overrideUserInterfaceStyle = style
    window?.rootViewController?.overrideUserInterfaceStyle = style
    super.scene(scene, willConnectTo: session, options: connectionOptions)
    window?.overrideUserInterfaceStyle = style
    window?.rootViewController?.overrideUserInterfaceStyle = style
    if let flutter = window?.rootViewController as? FlutterViewController {
      flutter.view.backgroundColor = UIColor(named: "LaunchBackground")
      flutter.splashScreenView?.overrideUserInterfaceStyle = style
      flutter.splashScreenView?.backgroundColor = UIColor(named: "LaunchBackground")
    }
    if let window = window,
       let cover = UIStoryboard(name: "LaunchScreen", bundle: nil)
         .instantiateInitialViewController()?.view {
      cover.overrideUserInterfaceStyle = style
      if let label = cover.viewWithTag(101) as? UILabel {
        let scale = min(1.18, max(0.86, min(window.bounds.width, window.bounds.height) / 360))
        label.font = NativeEditorFonts.font(family: "StartupSourceHanBold", size: 16 * scale, weight: 700)
      }
      cover.frame = window.bounds
      cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      cover.isAccessibilityElement = false
      cover.accessibilityElementsHidden = true
      window.addSubview(cover)
      startupCover = cover
      let displayLink = CADisplayLink(target: self, selector: #selector(startupDidDisplay))
      startupDisplayLink = displayLink
      displayLink.add(to: .main, forMode: .common)
    }
  }

  func applyAppearance(_ style: UIUserInterfaceStyle) {
    // Launch restoration overrides both levels. Reset both when the preference
    // changes, otherwise a saved dark controller defeats a system/light window.
    window?.overrideUserInterfaceStyle = style
    window?.rootViewController?.overrideUserInterfaceStyle = style
    startupCover?.overrideUserInterfaceStyle = style
    if let flutter = window?.rootViewController as? FlutterViewController {
      flutter.splashScreenView?.overrideUserInterfaceStyle = style
    }
  }

  static func isPaymentReturn(_ url: URL) -> Bool {
    guard let scheme = Bundle.main.object(forInfoDictionaryKey: "ECJTUPaymentReturnScheme") as? String else { return false }
    return url.scheme?.lowercased() == scheme.lowercased()
  }

  override func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    // A return only resumes the existing payment page. Its observer queries the
    // school order status; an external URL never establishes payment success.
    let other = URLContexts.filter { !Self.isPaymentReturn($0.url) }
    if !other.isEmpty { super.scene(scene, openURLContexts: Set(other)) }
  }

  @objc private func startupDidDisplay() {
    guard startupCover?.window != nil else { return }
    startupShownAt = CACurrentMediaTime()
    startupDisplayLink?.invalidate()
    startupDisplayLink = nil
    if let completion = startupCompletion {
      startupCompletion = nil
      finishStartup(completion: completion)
    }
  }

  func finishStartup(completion: @escaping () -> Void) {
    guard let cover = startupCover else { completion(); return }
    guard let shownAt = startupShownAt else {
      startupCompletion = completion
      return
    }
    let remaining = max(0, 2.1 - (CACurrentMediaTime() - shownAt))
    if remaining > 0 {
      DispatchQueue.main.asyncAfter(deadline: .now() + remaining) { [weak self] in
        self?.finishStartup(completion: completion)
      }
      return
    }
    startupCover = nil
    window?.layoutIfNeeded()
    UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.18,
      delay: 0, options: [.curveEaseOut, .beginFromCurrentState], animations: {
        cover.alpha = 0
      }, completion: { _ in
        cover.removeFromSuperview()
        completion()
      })
  }

  static var savedAppearance: UIUserInterfaceStyle {
    let preferences = UserDefaults.standard
    // Read the same local preference before Dart, including the active account.
    // No credentials or online session are needed to choose a launch color.
    var mode = preferences.string(forKey: "flutter.ecjtu.settings.theme_mode")
    if let raw = preferences.string(forKey: "flutter.ecjtu.auth.accounts"),
       let data = raw.data(using: .utf8),
       let accounts = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
       let active = accounts["activeId"] as? String, !active.isEmpty {
      let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_.!~*'()")
      if let encoded = active.addingPercentEncoding(withAllowedCharacters: allowed),
         let scoped = preferences.string(forKey:
           "flutter.ecjtu.settings.account.\(encoded).ecjtu.settings.theme_mode") {
        mode = scoped
      }
    }
    switch mode {
    case "dark": return .dark
    case "light": return .light
    default: return .unspecified
    }
  }
}
