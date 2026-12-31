import CHydroidView
import UIKit

private var nodeKey: UInt8 = 0

/// What a parent does with a view, with the values of `android.view.View`.
public enum HVisibility: Int32 {
  case visible = 0
  /// Not on the screen, but in the layout.
  case invisible = 4
  /// Neither on the screen nor in the layout.
  case gone = 8
}

/// What an `HViewGroup` asks of its subviews and they of it. An `HView` has all of this and more, and
/// any other view only matters to it while it is in one. All sizes are in pixels.
extension UIView {
  /// What the view asks of its parent. Set it again after a change to it.
  public var layoutParams: HViewGroup.LayoutParams? {
    get { hydroidNode.layoutParams }
    set { hydroidNode.layoutParams = newValue }
  }

  /// This also sets `isHidden`. A view that only has `isHidden` set still takes up its room, as an
  /// invisible one does. In a `UIStackView` or a card in a layout it calls `requestLayout()` as well.
  public var visibility: HVisibility {
    get { HVisibility(rawValue: hydroidNode[HYDROID_VIEW_VISIBILITY]) ?? .visible }
    set {
      let stub = self as? HViewStub
      if let stub = stub, stub.passOn(newValue) { return }
      let old = (visibility: visibility, isHidden: isHidden)
      hydroidNode[HYDROID_VIEW_VISIBILITY] = newValue.rawValue
      // The app may have set this one on its own, and an HGuideline is gone whatever is set.
      isHidden = visibility != .visible
      if let stub = stub, newValue != .gone { stub.inflate() }
      // A stack in a layout has another size then. A group asks for it itself, and so does an `HView`,
      // but only as it is gone or no longer is, where a stack has no room for one that is invisible.
      if superview is HViewGroup { return }
      if isHidden != old.isHidden || (visibility != old.visibility && !(self is HView)) {
        requestLayout()
      }
    }
  }

  /// The number other views know this one by, or `HView.noId`. `tag` is not used for it.
  public var viewId: Int32 {
    get { existingNode?[HYDROID_VIEW_ID] ?? HView.noId }
    set { hydroidNode[HYDROID_VIEW_ID] = newValue }
  }

  /// The view with this `viewId`: this one, or the first in it.
  public func findViewById(_ id: Int32) -> UIView? {
    if id == HView.noId { return nil }
    if viewId == id { return self }
    for subview in subviews {
      if let found = subview.findViewById(id) { return found }
    }
    return nil
  }

  /// Has the view measured and laid out again. An `HView` calls it by itself. For another view in an
  /// `HViewGroup`, or in a view of UIKit that is in one, it has to be called when the view wants
  /// another size, as with a new text, or `setNeedsLayout()` on the group.
  public func requestLayout() {
    // The group measures the view that is right in it, such as a card with this one.
    if !(self is HView) && !(superview is HViewGroup) && requestLayoutOfEnclosingGroup() { return }
    noteHiddenInStacks()
    hydroid_view_request_layout(hydroidNode.handle)
    hydroidNode.forgetHeights()
  }

  /// For a view that is asked for its size next.
  func noteHiddenInStacks() {
    // This may be the only time that is in the animation something was hidden in. One that takes no
    // time or is of SwiftUI has no duration here. Only `action(for:forKey:)` tells of those, but
    // UIKit then waits for that action to run, and the animation never ends. An `HView` in the stack
    // may ask for this as it is measured, which would have the stacks asked again, and so on.
    if !HNode.isLayingOut(self) && !HNode.isBusy(in: self) {
      hydroidNode.noteHiddenInStacks(evenIfSame: UIView.inheritedAnimationDuration > 0)
    }
  }

  /// For an `HViewGroup` to call on its subviews in `onMeasure`.
  public func measure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    hydroidNode.measure(widthSpec, heightSpec)
  }

  /// The width `measure` came to.
  public var measuredWidth: Int32 { hydroidNode.measuredWidth }

  /// The height `measure` came to.
  public var measuredHeight: Int32 { hydroidNode.measuredHeight }

  /// Whether the view got less than it wants, as `View.getMeasuredState`.
  public var measuredState: Int32 { hydroidNode[HYDROID_VIEW_MEASURED_STATE] }

  /// For an `HViewGroup` to call on its subviews in `onLayout`, with where they go in it.
  public func layout(_ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32) {
    hydroidNode.layout(left, top, right, bottom)
  }

  private var existingNode: HNode? {
    if let view = self as? HView { return view.node }
    return objc_getAssociatedObject(self, &nodeKey) as? HNode
  }

  var hydroidNode: HNode {
    if let node = existingNode { return node }
    let node = HNode(view: self, kind: HYDROID_VIEW_KIND_VIEW)
    objc_setAssociatedObject(self, &nodeKey, node, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    return node
  }

  /// Pixels per point.
  var pixelScale: CGFloat {
    let scale = traitCollection.displayScale
    return scale > 0 ? scale : UIScreen.main.scale
  }
}
