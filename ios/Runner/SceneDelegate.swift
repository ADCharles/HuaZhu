import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  private var startupCover: UIView?
  private var startupShownAt: CFTimeInterval?
  private var startupDisplayLink: CADisplayLink?
  private var startupCompletions: [() -> Void] = []
  private var lastAppearance: UIUserInterfaceStyle = .unspecified
  private var appearanceObserver: NSObjectProtocol?

  deinit {
    if let appearanceObserver { NotificationCenter.default.removeObserver(appearanceObserver) }
  }

  override func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
                      options connectionOptions: UIScene.ConnectionOptions) {
    let style = Self.savedAppearance
    lastAppearance = style
    if appearanceObserver == nil {
      appearanceObserver = NotificationCenter.default.addObserver(
        forName: UserDefaults.didChangeNotification, object: UserDefaults.standard, queue: .main
      ) { [weak self] _ in
        guard let self else { return }
        let updated = Self.savedAppearance
        guard updated != self.lastAppearance else { return }
        self.lastAppearance = updated
        self.applyAppearance(updated)
      }
    }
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
    if let window = window, let flutter = window.rootViewController as? FlutterViewController,
       let cover = UIStoryboard(name: "LaunchScreen", bundle: nil)
         .instantiateInitialViewController()?.view {
      cover.overrideUserInterfaceStyle = style
      if let label = cover.viewWithTag(101) as? UILabel {
        let scale = min(1.18, max(0.86, min(window.bounds.width, window.bounds.height) / 360))
        label.font = NativeEditorFonts.font(family: "NotoSansSC", size: 16 * scale, weight: 700)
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
      if flutter.isDisplayingFlutterUI {
        finishStartup {}
      } else {
        flutter.setFlutterViewDidRenderCallback { [weak self] in
          self?.finishStartup {}
        }
      }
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

  @objc private func startupDidDisplay() {
    guard startupCover?.window != nil else { return }
    startupShownAt = CACurrentMediaTime()
    startupDisplayLink?.invalidate()
    startupDisplayLink = nil
    if !startupCompletions.isEmpty {
      let pending = startupCompletions
      startupCompletions.removeAll()
      finishStartup { pending.forEach { $0() } }
    }
  }

  func finishStartup(completion: @escaping () -> Void) {
    guard let cover = startupCover else { completion(); return }
    guard let shownAt = startupShownAt else {
      startupCompletions.append(completion)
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
    let defaults = UserDefaults.standard
    let mode = defaults.string(forKey: "flutter.huazhu.settings.theme_mode")
      ?? defaults.string(forKey: "flutter.theme")
    switch mode {
    case "dark": return .dark
    case "light": return .light
    default: return .unspecified
    }
  }
}
