import CHydroidView
import UIKit

/// `android.view.View` as a `UIView`. It works wherever a view of UIKit does:
///
/// - In an `HViewGroup`, which measures it and puts it in its place.
/// - In any other view, by its frame or by constraints. It then measures and lays out itself, and
///   everything in it, for the size it gets. Its size for constraints and `sizeThatFits(_:)` is what
///   it measures as.
///
/// All sizes are in pixels, as in Android.
open class HView: UIView {
  /// What the core has for this class.
  class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_VIEW }

  private(set) lazy var node = HNode(view: self, kind: type(of: self).kind)

  /// The pixels the last `intrinsicContentSize` was for, and what it was.
  private var intrinsic: (forWidth: Int32, height: Int32)?

  public override init(frame: CGRect) {
    super.init(frame: frame)
    _ = node
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    _ = node
  }

  /// The `viewId` of a view that has none.
  public static let noId: Int32 = -1

  private static var lastGeneratedId: Int32 = 0x3FFF_FFFF

  /// A `viewId` this has not given out before, from 0x40000000 on. The ones below are for the app to
  /// choose, and those of resources, from 0x7F000000 on, are far above.
  public static func generateViewId() -> Int32 {
    lastGeneratedId += 1
    return lastGeneratedId
  }

  // MARK: - Attributes

  /// The least width the view wants.
  public var minimumWidth: Int32 {
    get { node[HYDROID_VIEW_MINIMUM_WIDTH] }
    set { node[HYDROID_VIEW_MINIMUM_WIDTH] = newValue }
  }

  /// The least height the view wants.
  public var minimumHeight: Int32 {
    get { node[HYDROID_VIEW_MINIMUM_HEIGHT] }
    set { node[HYDROID_VIEW_MINIMUM_HEIGHT] = newValue }
  }

  public var paddingLeft: Int32 { node[HYDROID_VIEW_PADDING_LEFT] }
  public var paddingTop: Int32 { node[HYDROID_VIEW_PADDING_TOP] }
  public var paddingRight: Int32 { node[HYDROID_VIEW_PADDING_RIGHT] }
  public var paddingBottom: Int32 { node[HYDROID_VIEW_PADDING_BOTTOM] }
  public var paddingStart: Int32 { isLayoutRtl ? paddingRight : paddingLeft }
  public var paddingEnd: Int32 { isLayoutRtl ? paddingLeft : paddingRight }

  public func setPadding(_ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32) {
    hydroid_view_set_padding(node.handle, left, top, right, bottom)
  }

  public func setPaddingRelative(_ start: Int32, _ top: Int32, _ end: Int32, _ bottom: Int32) {
    hydroid_view_set_padding_relative(node.handle, start, top, end, bottom)
  }

  /// With the values of `View.LAYOUT_DIRECTION_*`.
  public enum LayoutDirection: Int32 {
    case ltr = 0
    case rtl = 1
    /// That of the `HViewGroup` the view is in, or the `effectiveUserInterfaceLayoutDirection` of one
    /// that is in no such group.
    case inherit = 2
    case locale = 3
  }

  /// The direction as it was set.
  public var layoutDirection: LayoutDirection {
    get { LayoutDirection(rawValue: node[HYDROID_VIEW_RAW_LAYOUT_DIRECTION]) ?? .inherit }
    set { node[HYDROID_VIEW_RAW_LAYOUT_DIRECTION] = newValue.rawValue }
  }

  /// Whether the view goes from right to left. The view has to be measured for one that is inherited.
  public var isLayoutRtl: Bool {
    node[HYDROID_VIEW_LAYOUT_DIRECTION] == LayoutDirection.rtl.rawValue
  }

  // MARK: - To override

  /// Decides the size of the view. One that overrides it has to call `setMeasuredDimension` or
  /// `super`.
  open func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    hydroid_view_base_on_measure(node.handle, widthSpec.rawValue, heightSpec.rawValue)
  }

  /// Puts the subviews in their places. The sides are those of the view in its parent.
  open func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    hydroid_view_base_on_layout(node.handle, changed, left, top, right, bottom)
  }

  /// The view has another size than before.
  open func onSizeChanged(
    _ width: Int32, _ height: Int32, _ oldWidth: Int32, _ oldHeight: Int32
  ) {}

  /// From the top of the view to the baseline of its text, or -1.
  open var baseline: Int32 { hydroid_view_base_get_baseline(node.handle) }

  /// For `onMeasure` to call with the size it comes to.
  public func setMeasuredDimension(_ width: Int32, _ height: Int32) {
    hydroid_view_set_measured_dimension(node.handle, width, height)
  }

  // MARK: - In a view that is not an HViewGroup

  /// The most the `intrinsicContentSize` is wide, in points, or 0 for no limit, as that of `UILabel`.
  /// Until the view is laid out its height is that for this width, where it would be the one of
  /// lines that do not wrap. It does nothing in an `HViewGroup`.
  public var preferredMaxLayoutWidth: CGFloat = 0 {
    didSet {
      guard preferredMaxLayoutWidth != oldValue else { return }
      hasWidth = preferredMaxLayoutWidth <= 0
      requestLayout()
    }
  }

  /// Whether the width the view has counts for its height, and not `preferredMaxLayoutWidth`: there
  /// is none, or the view was laid out since it was set.
  private var hasWidth = true

  /// Whether no `HViewGroup` lays out this view, so it has to do it itself.
  private var isLayoutRoot: Bool { !(superview is HViewGroup) }

  func onRootLayoutRequested() {
    guard isLayoutRoot else { return }
    super.setNeedsLayout()
    invalidateIntrinsicContentSize()
    requestLayoutOfEnclosingGroup()
  }

  /// The view of UIKit this one is in may be in an `HViewGroup`, and have a new size as well.
  private func requestLayoutOfEnclosingGroup() {
    var inner: UIView = self
    while let outer = inner.superview {
      if outer is HViewGroup { return inner.requestLayout() }
      inner = outer
    }
  }

  /// A cell that sizes itself did so with the height for another width, and only does it again when
  /// it is told.
  private func invalidateSizeOfEnclosingCell() {
    guard #available(iOS 16, *) else { return }
    var outer = superview
    while let view = outer {
      if view is UITableViewCell || view is UICollectionViewCell {
        // The cell of a collection view would be seen to grow otherwise.
        return UIView.performWithoutAnimation { view.invalidateIntrinsicContentSize() }
      }
      outer = view.superview
    }
  }

  private func updateInheritedDirection() {
    hydroid_view_set_inherited_layout_direction(
      node.handle, effectiveUserInterfaceLayoutDirection == .rightToLeft)
  }

  open override func layoutSubviews() {
    super.layoutSubviews()
    guard isLayoutRoot else { return }
    updateInheritedDirection()
    let scale = pixelScale
    let width = bounds.width.nearestPixels(scale)
    let height = bounds.height.nearestPixels(scale)
    let widthSpec = HMeasureSpec(size: width, mode: .exactly)

    // The height was for another width, which matters to what wraps its lines.
    if let last = intrinsic, last.forWidth != width {
      HNode.whileLayingOut { node.measure(widthSpec, .unspecified) }
      intrinsic = (width, node.measuredHeight)
      if node.measuredHeight != last.height {
        invalidateIntrinsicContentSize()
        requestLayoutOfEnclosingGroup()
        invalidateSizeOfEnclosingCell()
      }
    }
    hasWidth = true
    HNode.whileLayingOut {
      node.measure(widthSpec, HMeasureSpec(size: height, mode: .exactly))
      node.layout(0, 0, width, height)
    }
  }

  open override var intrinsicContentSize: CGSize {
    guard isLayoutRoot else { return super.intrinsicContentSize }
    updateInheritedDirection()
    let scale = pixelScale
    let most = preferredMaxLayoutWidth.pixels(scale)
    let widthSpec =
      most > 0 ? HMeasureSpec(size: most, mode: .atMost) : HMeasureSpec.unspecified
    HNode.whileLayingOut { node.measure(widthSpec, .unspecified) }
    let width = node.measuredWidth
    var forWidth = width
    if hasWidth && bounds.width > 0 {
      forWidth = bounds.width.nearestPixels(scale)
    } else if most > 0 {
      forWidth = most
    }
    // Even if that is the width it came to, as what fills it may have been measured before that was
    // known, and still have the height for less.
    let exactWidth = HMeasureSpec(size: forWidth, mode: .exactly)
    HNode.whileLayingOut { node.measure(exactWidth, .unspecified) }
    let height = node.measuredHeight
    intrinsic = (forWidth, height)
    return CGSize(width: intrinsicSide(width) / scale, height: intrinsicSide(height) / scale)
  }

  /// A view with nothing in it leaves its size to the constraints.
  private func intrinsicSide(_ pixels: Int32) -> CGFloat {
    pixels == 0 && !(self is HViewGroup)
      ? UIView.noIntrinsicMetric * pixelScale : CGFloat(pixels)
  }

  open override func sizeThatFits(_ size: CGSize) -> CGSize {
    guard isLayoutRoot else { return super.sizeThatFits(size) }
    updateInheritedDirection()
    let scale = pixelScale
    // As the views of UIKit, with no limit where there is no size.
    func spec(_ side: CGFloat) -> HMeasureSpec {
      let pixels = (side * scale).rounded(.down)
      return pixels > 0 && pixels < 0x3FFF_FFFF
        ? HMeasureSpec(size: Int32(pixels), mode: .atMost) : .unspecified
    }
    HNode.whileLayingOut { node.measure(spec(size.width), spec(size.height)) }
    return CGSize(
      width: CGFloat(node.measuredWidth) / scale, height: CGFloat(node.measuredHeight) / scale)
  }

  open override func didMoveToSuperview() {
    super.didMoveToSuperview()
    if superview != nil && isLayoutRoot { requestLayout() }
  }

  open override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    if previous?.displayScale != traitCollection.displayScale
      || previous?.layoutDirection != traitCollection.layoutDirection
    {
      requestLayout()
    }
  }
}
