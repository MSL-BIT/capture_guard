import Flutter
import UIKit

public class CaptureGuardPlugin: NSObject, FlutterPlugin, CaptureGuardHostApi {
  private weak var registrar: FlutterPluginRegistrar?
  /// Shown in captures.
  let placeholder = PlaceholderView()
  /// Shown on top of everything while the app is inactive.
  let cover = PlaceholderView()
  private(set) var container: SecureContainerView?
  private weak var protectedView: UIView?
  private let sentinel = WindowSentinel()
  private var coverWhenInactive = false

  public static func register(with registrar: FlutterPluginRegistrar) {
    let instance = CaptureGuardPlugin(registrar: registrar)
    CaptureGuardHostApiSetup.setUp(binaryMessenger: registrar.messenger(), api: instance)
  }

  init(registrar: FlutterPluginRegistrar?) {
    self.registrar = registrar
    super.init()
    sentinel.onEnterWindow = { [weak self] in self?.restoreProtection() }
    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(sceneWillDeactivate),
      name: UIScene.willDeactivateNotification, object: nil)
    center.addObserver(
      self, selector: #selector(sceneDidActivate),
      name: UIScene.didActivateNotification, object: nil)
  }

  // MARK: - CaptureGuardHostApi

  func enable(
    backgroundColor: Int64, appSwitcherColor: Int64?, coverWhenInactive: Bool, message: String?
  ) throws {
    guard let view = registrar?.viewController?.viewIfLoaded else {
      throw PigeonError(
        code: "no_view", message: "The Flutter view is not loaded yet.", details: nil)
    }
    try protect(view)
    placeholder.backgroundColor = UIColor(argb: backgroundColor)
    cover.backgroundColor = UIColor(argb: appSwitcherColor ?? backgroundColor)
    self.coverWhenInactive = coverWhenInactive
  }

  func setPlaceholder(png: FlutterStandardTypedData?, pixelRatio: Double) throws {
    placeholder.image = png.flatMap { UIImage(data: $0.data, scale: pixelRatio) }
  }

  func setAppSwitcherPlaceholder(png: FlutterStandardTypedData?, pixelRatio: Double) throws {
    cover.image = png.flatMap { UIImage(data: $0.data, scale: pixelRatio) }
  }

  func disable() throws {
    if let view = protectedView { container?.unwrap(view) }
    container = nil
    protectedView = nil
    sentinel.removeFromSuperview()
    cover.removeFromSuperview()
    coverWhenInactive = false
    placeholder.image = nil
    cover.image = nil
  }

  // MARK: - Protection

  func protect(_ view: UIView) throws {
    if let container = container, container.isProtecting(view) { return }
    guard view.superview != nil, view.window != nil else {
      throw PigeonError(
        code: "no_view", message: "The Flutter view is not on screen yet.", details: nil)
    }
    if let old = container, let oldView = protectedView { old.unwrap(oldView) }
    container = nil

    guard let new = SecureContainerView(placeholder: placeholder) else {
      throw PigeonError(
        code: "unsupported",
        message: "Screenshots cannot be blocked on iOS \(UIDevice.current.systemVersion).",
        details: nil)
    }
    new.wrap(view)
    guard new.isProtecting(view) else {
      new.unwrap(view)
      throw PigeonError(
        code: "failed", message: "The Flutter view could not be protected.", details: nil)
    }
    container = new
    protectedView = view
    if sentinel.superview !== view { view.insertSubview(sentinel, at: 0) }
    new.onContentTaken = { [weak self] in
      // Runs before the next frame is drawn. If the view has no window by then,
      // the sentinel takes over once it has one.
      RunLoop.main.perform(inModes: [.common]) { self?.restoreProtection() }
    }
  }

  /// Protects the view again if UIKit took it out of the container.
  ///
  /// This happens when a full-screen presentation on top of it is dismissed:
  /// UIKit then puts the view back directly into its original superview.
  private func restoreProtection() {
    guard let view = protectedView, view.window != nil else { return }
    do {
      try protect(view)
    } catch {
      NSLog("capture_guard: the protection was lost: \(error)")
    }
  }

  @objc private func sceneWillDeactivate(_ notification: Notification) {
    guard coverWhenInactive, let window = protectedView?.window,
      notification.object as? UIScene === window.windowScene
    else { return }
    cover.frame = window.bounds
    window.addSubview(cover)
  }

  @objc private func sceneDidActivate(_ notification: Notification) {
    guard let window = protectedView?.window,
      notification.object as? UIScene === window.windowScene
    else { return }
    cover.removeFromSuperview()
    restoreProtection()
  }
}

extension UIColor {
  /// Creates a color from a 0xAARRGGBB value.
  fileprivate convenience init(argb: Int64) {
    self.init(
      red: CGFloat((argb >> 16) & 0xFF) / 255,
      green: CGFloat((argb >> 8) & 0xFF) / 255,
      blue: CGFloat(argb & 0xFF) / 255,
      alpha: CGFloat((argb >> 24) & 0xFF) / 255)
  }
}
