import CHydroidView
import UIKit

/// `android.view.ViewStub`: the place of a view that is only made when it is needed, by `inflate()`
/// or by a `visibility` that is not `gone`. Until then it has no size and is gone.
open class HViewStub: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_VIEW_STUB }

  /// Makes the view.
  public var makeView: (() -> HView)?

  /// The `viewId` for the view, or `HView.noId` for the one it has.
  public var inflatedId: Int32 = HView.noId

  /// Called with the view once it is in its place.
  public var onInflate: ((HViewStub, HView) -> Void)?

  private weak var inflated: HView?
  private var isInflated = false

  public convenience init(_ makeView: @escaping () -> HView) {
    self.init(frame: .zero)
    self.makeView = makeView
  }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    isHidden = true
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    isHidden = true
  }

  /// Makes the view and puts it in the place of this one, which has to be in a view and leaves it.
  /// The view gets the layout params of this one, where it has any. Constraints to this one are not
  /// passed on.
  @discardableResult
  public func inflate() -> HView {
    guard let parent = superview else {
      preconditionFailure("An HViewStub has to be in a view, which it leaves once it is inflated")
    }
    guard let makeView = makeView else {
      preconditionFailure("An HViewStub needs makeView")
    }
    let view = makeView()
    if inflatedId != HView.noId { view.viewId = inflatedId }
    let index = parent.subviews.firstIndex(of: self) ?? parent.subviews.count
    let params = node.layoutParams
    if let group = parent as? HViewGroup {
      group.replace(self, with: view, params)
    } else if let wrapper = parent as? HNativeView, wrapper.nativeView === self {
      wrapper.nativeView = view
    } else if let stack = parent as? UIStackView,
      let place = stack.arrangedSubviews.firstIndex(of: self)
    {
      removeFromSuperview()
      stack.insertArrangedSubview(view, at: place)
    } else {
      removeFromSuperview()
      parent.insertSubview(view, at: index)
    }
    // A group does this itself, and a stack or a card in one has another size now too.
    if !(parent is HViewGroup) { view.requestLayout() }
    inflated = view
    isInflated = true
    self.makeView = nil
    onInflate?(self, view)
    return view
  }

  /// For `visibility`: passes it on to the view once there is one. Returns whether it did.
  func passOn(_ visibility: HVisibility) -> Bool {
    guard isInflated else { return false }
    inflated?.visibility = visibility
    return true
  }
}
