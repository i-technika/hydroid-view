import CHydroidView
import UIKit

private var nodeKey: UInt8 = 0

/// What a parent does with a view, with the values of `android.view.View`.
public enum HVisibility: Int32, Sendable {
  case visible = 0
  /// Not on the screen, but in the layout.
  case invisible = 4
  /// Neither on the screen nor in the layout.
  case gone = 8
}

/// What an `HViewGroup` asks of its children and they of it. All sizes are in pixels.
extension HView {
  /// What the view asks of its parent. Set it again after a change to it.
  public var layoutParams: HViewGroup.LayoutParams? {
    get { node.layoutParams }
    set { node.layoutParams = newValue }
  }

  /// This also sets `isHidden`. A view that only has `isHidden` set still takes up its room, as an
  /// invisible one does. In a `UIStackView` or a card in a layout it calls `requestLayout()` as well.
  public var visibility: HVisibility {
    get { HVisibility(rawValue: node[HYDROID_VIEW_VISIBILITY]) ?? .visible }
    set {
      let stub = self as? HViewStub
      if let stub = stub, stub.passOn(newValue) { return }
      let (wasHidden, wasGone) = (isHidden, visibility == .gone)
      node[HYDROID_VIEW_VISIBILITY] = newValue.rawValue
      if wasGone && newValue != .gone { node.forgetPlace() }
      // The app may have set this one on its own, and an HGuideline is gone whatever is set.
      isHidden = visibility != .visible
      if let stub = stub, newValue != .gone { stub.inflate() }
      // A stack in a layout has another size then. A group asks for it itself.
      if !isInHydroidGroup && isHidden != wasHidden { requestLayout() }
    }
  }

  /// The number other views know this one by, or `HView.noId`. It has to be greater than 0, which is
  /// no view, as in Android, or the parent in an `HConstraintLayout`. `tag` is not used for it.
  public var viewId: Int32 {
    get { node[HYDROID_VIEW_ID] }
    set { node[HYDROID_VIEW_ID] = newValue }
  }

  /// The view with this `viewId`: this one, or the first in it, also in views of UIKit in it.
  public func findViewById(_ id: Int32) -> HView? {
    id == HView.noId ? nil : HView.find(id, in: self)
  }

  private static func find(_ id: Int32, in view: UIView) -> HView? {
    if let view = view as? HView, view.viewId == id { return view }
    for subview in view.subviews {
      if let found = find(id, in: subview) { return found }
    }
    return nil
  }

  /// For an `HViewGroup` to call on its children in `onMeasure`.
  public func measure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    node.measure(widthSpec, heightSpec)
  }

  /// The width `measure` came to.
  public var measuredWidth: Int32 { node.measuredWidth }

  /// The height `measure` came to.
  public var measuredHeight: Int32 { node.measuredHeight }

  /// Whether the view got less than it wants, as `View.getMeasuredState`.
  public var measuredState: Int32 { node[HYDROID_VIEW_MEASURED_STATE] }

  /// For an `HViewGroup` to call on its children in `onLayout`, with where they go in it.
  public func layout(_ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32) {
    node.layout(left, top, right, bottom)
  }
}

/// What the views of UIKit around an `HView` and in an `HNativeView` need. None of it is public, as
/// every view of an app would have it.
extension UIView {
  /// Whether an `HView` lays out this view: it is a child of an `HViewGroup`, or the view of an
  /// `HNativeView`.
  var isInHydroidGroup: Bool { (superview as? HView)?.places(self) == true }

  /// `HView.requestLayout()`, which goes for the closest `HView` around a view of UIKit, or the view
  /// of an `HNativeView` around it.
  func requestHydroidLayout() {
    if !(self is HView) && !isInHydroidGroup && requestLayoutOfEnclosingGroup() { return }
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

  var hydroidNode: HNode {
    if let view = self as? HView { return view.node }
    if let node = objc_getAssociatedObject(self, &nodeKey) as? HNode { return node }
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
