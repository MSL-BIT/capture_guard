import Flutter
import Testing
import UIKit

@testable import capture_guard

@MainActor
struct RunnerTests {
  private func makeWindow() throws -> (UIWindow, UIViewController) {
    let scene = try #require(
      UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    window.layoutIfNeeded()
    return (window, controller)
  }

  /// Fails on iOS versions that build secure text fields differently.
  @Test func secureCanvasExists() {
    #expect(SecureContainerView(placeholder: PlaceholderView()) != nil)
  }

  /// Reads the private flag that keeps a layer out of captures. Only for tests.
  @Test func canvasIsHiddenFromCaptures() throws {
    let (window, controller) = try makeWindow()
    defer { window.isHidden = true }
    let plugin = CaptureGuardPlugin(registrar: nil)
    try plugin.protect(controller.view)

    let canvas = try #require(controller.view.superview?.superview)
    let mask = canvas.layer.value(forKey: "disableUpdateMask") as? Int
    #expect((mask ?? 0) != 0)
    #expect(
      (canvas.superview?.layer.value(forKey: "disableUpdateMask") as? Int ?? 0) == 0)
  }

  @Test func protectsAndRestores() throws {
    let (window, controller) = try makeWindow()
    defer { window.isHidden = true }
    let view = try #require(controller.view)
    let parent = try #require(view.superview)
    let frame = view.frame
    let plugin = CaptureGuardPlugin(registrar: nil)

    try plugin.protect(view)
    let container = try #require(plugin.container)
    #expect(container.isProtecting(view))
    #expect(container.superview === parent)
    #expect(view.convert(view.bounds, to: parent) == frame)
    #expect(window.hitTest(CGPoint(x: 50, y: 200), with: nil) === view)

    // Protecting twice changes nothing.
    try plugin.protect(view)
    #expect(plugin.container === container)

    try plugin.disable()
    #expect(view.superview === parent)
    #expect(view.frame == frame)
    #expect(container.superview == nil)
  }

  /// UIKit puts the presenter's view back directly into its old superview.
  @Test(arguments: [false, true], [UIModalPresentationStyle.fullScreen, .pageSheet])
  func staysProtectedAfterPresentation(
    animated: Bool, style: UIModalPresentationStyle
  ) async throws {
    let (window, controller) = try makeWindow()
    defer { window.isHidden = true }
    let plugin = CaptureGuardPlugin(registrar: nil)
    try plugin.protect(controller.view)

    for _ in 0..<2 {
      let modal = UIViewController()
      modal.modalPresentationStyle = style
      await withCheckedContinuation { done in
        controller.present(modal, animated: animated) { done.resume() }
      }
      await withCheckedContinuation { done in
        controller.dismiss(animated: animated) { done.resume() }
      }
      // What a frame drawn now would contain.
      CATransaction.flush()
      #expect(plugin.container?.isProtecting(controller.view) == true)
      #expect(controller.view.convert(controller.view.bounds, to: nil) == window.bounds)
    }
    try plugin.disable()
    #expect(controller.view.window === window)
  }

  @Test func recoversWhenMovedWithinTheWindow() async throws {
    let (window, controller) = try makeWindow()
    defer { window.isHidden = true }
    let plugin = CaptureGuardPlugin(registrar: nil)
    let parent = try #require(controller.view.superview)
    try plugin.protect(controller.view)

    parent.addSubview(controller.view)
    #expect(plugin.container?.isProtecting(controller.view) == false)
    await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    #expect(plugin.container?.isProtecting(controller.view) == true)
    #expect(parent.subviews.count { $0 is SecureContainerView } == 1)
  }

  @Test func keepsBothPlaceholdersApart() throws {
    let plugin = CaptureGuardPlugin(registrar: nil)
    let png = { (color: UIColor) in
      FlutterStandardTypedData(
        bytes: UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).pngData {
          color.setFill()
          $0.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
        })
    }
    try plugin.setPlaceholder(png: png(.red), pixelRatio: 1)
    #expect(plugin.cover.image == nil)
    try plugin.setAppSwitcherPlaceholder(png: png(.blue), pixelRatio: 2)
    #expect(plugin.placeholder.image?.scale == 1)
    #expect(plugin.cover.image?.scale == 2)

    try plugin.disable()
    #expect(plugin.placeholder.image == nil)
    #expect(plugin.cover.image == nil)
  }

  @Test func failsWithoutView() {
    let plugin = CaptureGuardPlugin(registrar: nil)
    #expect(throws: PigeonError.self) {
      try plugin.enable(
        backgroundColor: 0, appSwitcherColor: nil, coverWhenInactive: true, message: nil)
    }
  }
}
