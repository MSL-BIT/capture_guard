import UIKit

/// Shows a content view on screen, but a placeholder in screenshots and
/// recordings.
///
/// iOS has no public API for this. It does leave out the contents of secure
/// text fields from any capture, so this view borrows the private subview in
/// which a secure `UITextField` draws its text and puts the content in there.
/// Whatever is behind that subview is what captures get to see.
final class SecureContainerView: UIView {
  private let placeholder: PlaceholderView
  private let canvas: UIView
  /// Holds the content inside of the canvas.
  private let slot = Slot()
  /// Keeps the canvas secure, so it has to stay alive.
  private let textField: UITextField

  /// Called when someone else takes the content out of the secure part.
  var onContentTaken: (() -> Void)? {
    get { slot.onContentTaken }
    set { slot.onContentTaken = newValue }
  }

  /// Fails if this iOS version builds secure text fields in an unknown way.
  init?(placeholder: PlaceholderView) {
    let textField = UITextField()
    textField.isSecureTextEntry = true
    textField.layoutIfNeeded()
    guard
      let canvas = textField.subviews.first(where: {
        String(describing: type(of: $0)).contains("CanvasView")
      })
    else { return nil }

    self.textField = textField
    self.canvas = canvas
    self.placeholder = placeholder
    super.init(frame: .zero)

    autoresizingMask = [.flexibleWidth, .flexibleHeight]
    canvas.subviews.forEach { $0.removeFromSuperview() }
    canvas.isUserInteractionEnabled = true
    addSubview(placeholder)
    canvas.addSubview(slot)
    addSubview(canvas)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  /// Whether `view` is inside the secure part.
  func isProtecting(_ view: UIView) -> Bool {
    return window != nil && view.superview === slot && slot.superview === canvas
      && canvas.superview === self && textField.isSecureTextEntry
  }

  /// Takes the place of `view` in its superview and moves it into the secure
  /// part.
  func wrap(_ view: UIView) {
    guard let parent = view.superview else { return }
    frame = view.frame
    // Join the window first, so that `view` never leaves it.
    parent.insertSubview(self, aboveSubview: view)
    layoutIfNeeded()
    slot.addSubview(view)
    view.frame = slot.bounds
  }

  /// Puts `view` back where it was and removes this view.
  func unwrap(_ view: UIView) {
    onContentTaken = nil
    if let parent = superview, view.superview === slot {
      parent.insertSubview(view, aboveSubview: self)
      view.frame = frame
    }
    removeFromSuperview()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    placeholder.frame = bounds
    canvas.frame = bounds
    slot.frame = canvas.bounds
    slot.subviews.forEach { $0.frame = slot.bounds }
  }

  private final class Slot: UIView {
    var onContentTaken: (() -> Void)?

    override func willRemoveSubview(_ subview: UIView) {
      super.willRemoveSubview(subview)
      onContentTaken?()
    }
  }
}

/// An invisible subview of the content that reports when it enters a window.
///
/// The report comes from the layout pass, so before the content is drawn.
final class WindowSentinel: UIView {
  var onEnterWindow: (() -> Void)?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isHidden = true
    isUserInteractionEnabled = false
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    setNeedsLayout()
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    if window != nil { onEnterWindow?() }
  }
}

/// The image shown in captures and in the app switcher.
final class PlaceholderView: UIView {
  private let imageView = UIImageView()

  var image: UIImage? {
    get { imageView.image }
    set { imageView.image = newValue }
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    autoresizingMask = [.flexibleWidth, .flexibleHeight]
    imageView.contentMode = .scaleAspectFit
    imageView.frame = bounds
    imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(imageView)
  }

  @available(*, unavailable)
  required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
