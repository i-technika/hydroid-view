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
  /// invisible one does.
  public var visibility: HVisibility {
    get { HVisibility(rawValue: hydroidNode[HYDROID_VIEW_VISIBILITY]) ?? .visible }
    set {
      isHidden = newValue != .visible
      hydroidNode[HYDROID_VIEW_VISIBILITY] = newValue.rawValue
    }
  }

  /// Has the view measured and laid out again. An `HView` calls it by itself. For another view in an
  /// `HViewGroup` it has to be called when the view wants another size, as with a new text, or
  /// `setNeedsLayout()` on the group.
  public func requestLayout() {
    hydroid_view_request_layout(hydroidNode.handle)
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
