import CHydroidView
import UIKit

/// A view of UIKit as an `HView`, for an `HViewGroup`, whose children are all `HView`s. It has the size
/// its view wants, with the padding around it, and the view fills it but for that padding.
///
/// It does not hear of a view that wants another size, as a label with a new text. Call
/// `requestLayout()` on this view then, also for a view further down in the one it has.
public class HNativeView: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_GROUP }
  override var isGroup: Bool { true }
  override func places(_ subview: UIView) -> Bool { subview === node.children.first?.view }

  /// The view the core has for this one. It may have left already, as UIKit does not tell of one that
  /// does on its way in, and another `HView` may have taken it from the core.
  private var native: UIView? {
    guard let view = node.children.first?.view, view.superview === self else { return nil }
    return view
  }

  /// The one that is being added in place of the one this view has.
  private weak var incoming: UIView?

  /// Those that were here as the app said which one its view is. They are never that by themselves.
  private let others = NSHashTable<UIView>.weakObjects()

  private var hadView = false

  /// Those that are being removed, and are still among the subviews.
  private var leaving: [HNode] = []

  public convenience init(_ view: UIView) {
    self.init(frame: .zero)
    nativeView = view
  }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    setUp()
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    setUp()
  }

  private func setUp() {
    autoresizesSubviews = false
    // UIKit only passes on the margins of a view to those right in it. So this one has those of the
    // layout, as far as they reach into it, and none of its own.
    preservesSuperviewLayoutMargins = true
    insetsLayoutMarginsFromSafeArea = false
    layoutMargins = .zero
  }

  /// The view of UIKit. It is the first subview that is added, also by a storyboard. Once that has left
  /// it is the last one that was added besides it, as by `UIView.transition(from:to:)`, or the next
  /// one that is. Other subviews are not laid out, and those that are here as this is set never are.
  ///
  /// So set this to nil before you take its view to another one if there are others here, as a badge.
  /// The last of those is taken for the new one else, and is removed as this is set.
  public var nativeView: UIView? {
    get {
      matchSubviewsIfNeeded()
      return native
    }
    set {
      let former = nativeView
      if newValue === former { return }
      for view in subviews where view.superview === self && view !== newValue { others.add(view) }
      if let view = newValue {
        incoming = view
        if let former = former {
          insertSubview(view, aboveSubview: former)
        } else {
          addSubview(view)
        }
        incoming = nil
      }
      // The new one may have taken it already.
      if former?.superview === self { former?.removeFromSuperview() }
    }
  }

  // MARK: - Subviews

  public override func didAddSubview(_ subview: UIView) {
    super.didAddSubview(subview)
    leaving.removeAll { $0.view === subview }
    // One that moves itself on its way in may come here again, or be in another view already.
    if subview === incoming && subview.superview === self { take(subview) }
    matchSubviewsIfNeeded()
    HView.requestLayoutOfRoots(in: subview)
  }

  public override func willRemoveSubview(_ subview: UIView) {
    super.willRemoveSubview(subview)
    if leaving.isEmpty {
      // Not this view, which UIKit may call as it is deallocated, when nothing can refer to it.
      DispatchQueue.main.async { [node] in (node.view as? HNativeView)?.finishLeaving() }
    }
    leaving.append(subview.hydroidNode)
    others.remove(subview)
    node.remove(subview.hydroidNode)
    matchSubviewsIfNeeded()
    HView.requestLayoutOfRoots(in: subview)
    if subview is HView { subview.setNeedsLayout() }
  }

  private func finishLeaving() {
    // One that was added to this view again on its way out may still be in it.
    let isBack = leaving.contains { $0.view?.superview === self }
    leaving = []
    if isBack { requestLayout() }
  }

  /// UIKit does not tell of all that come and go, as of those in a storyboard.
  override func matchSubviewsIfNeeded() {
    if native != nil { return }
    // Nor does it tell of all that leave.
    for view in others.allObjects where view.superview !== self { others.remove(view) }
    let views = subviews.filter { view in
      view.superview === self && !others.contains(view) && !leaving.contains { $0.view === view }
    }
    take(hadView ? views.last : views.first)
  }

  private func take(_ view: UIView?) {
    for child in node.children where view == nil || child.view !== view { node.remove(child) }
    guard let view = view, node.children.isEmpty else { return }
    hadView = true
    others.remove(view)
    let child = view.hydroidNode
    if child.layoutParams == nil {
      child.giveParams(
        HViewGroup.LayoutParams(
          width: HViewGroup.LayoutParams.matchParent, height: HViewGroup.LayoutParams.matchParent))
    }
    node.insert(child, at: 0)
    // This view places it, and not constraints.
    view.translatesAutoresizingMaskIntoConstraints = true
  }

  // MARK: - Layout

  public override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    (HNode.root(of: self) as? HView)?.noteNewInsets()
  }

  public override func layoutMarginsDidChange() {
    super.layoutMarginsDidChange()
    (HNode.root(of: self) as? HView)?.noteNewInsets()
  }

  public override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let horizontal = paddingLeft + paddingRight
    let vertical = paddingTop + paddingBottom
    var size = (width: horizontal, height: vertical)
    var state: Int32 = 0
    if let child = node.children.first {
      func less(_ spec: HMeasureSpec, _ padding: Int32) -> HMeasureSpec {
        HMeasureSpec(size: max(spec.size - padding, 0), mode: spec.mode)
      }
      child.measure(less(widthSpec, horizontal), less(heightSpec, vertical))
      size.width += child.measuredWidth
      size.height += child.measuredHeight
      state = child[HYDROID_VIEW_MEASURED_STATE]
    }
    setMeasuredDimension(
      HView.resolveSizeAndState(max(size.width, suggestedMinimumWidth), widthSpec, state),
      HView.resolveSizeAndState(
        max(size.height, suggestedMinimumHeight), heightSpec,
        state << HView.measuredHeightStateShift))
    // It fills this view then, and has its baseline elsewhere.
    if let child = node.children.first,
      suggestedMinimumWidth > size.width || suggestedMinimumHeight > size.height
    {
      child.measure(
        HMeasureSpec(size: max(measuredWidth - horizontal, 0), mode: .exactly),
        HMeasureSpec(size: max(measuredHeight - vertical, 0), mode: .exactly))
    }
  }

  override func hasSizeOfNothing(along axis: NSLayoutConstraint.Axis) -> Bool {
    guard let native = native else { return false }
    if let view = native as? HView { return view.hasSizeOfNothing(along: axis) }
    let size = native.intrinsicContentSize
    return (axis == .horizontal ? size.width : size.height) != UIView.noIntrinsicMetric
  }

  public override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    node.children.first?.layout(
      paddingLeft, paddingTop, max(right - left - paddingRight, paddingLeft),
      max(bottom - top - paddingBottom, paddingTop))
  }

  /// That of the text of a label, a field, a text or a button, or -1.
  public override var baseline: Int32 {
    guard let baseline = node.children.first?.baseline, baseline >= 0 else { return -1 }
    return paddingTop + baseline
  }

  public override func requestLayout() {
    guard let native = native else { return super.requestLayout() }
    let isRequested = node[HYDROID_VIEW_LAYOUT_REQUESTED] != 0
    if let view = native as? HView { view.requestLayout() } else { native.requestHydroidLayout() }
    // That one does not go on to what this view is in then, which may not know yet, as that of a new
    // view.
    if isRequested { super.requestLayout() }
  }

  /// Has the view measured in the next layout, whatever size it had for the same room.
  func forceLayout() {
    for node in [node] + node.children {
      hydroid_view_force_layout(node.handle)
      node.forgetHeights()
    }
  }

  // MARK: - Touches

  /// The view may take touches around it, as a small button does.
  public override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    if super.point(inside: point, with: event) { return true }
    guard let native = native else { return false }
    return native.point(inside: native.convert(point, from: self), with: event)
  }

  /// One that its view does not take is for what is behind this view, as if there were only the view.
  /// An app may still have something here that takes it.
  public override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
    let hit = super.hitTest(point, with: event)
    let takesTouches = gestureRecognizers?.isEmpty == false || !interactions.isEmpty
    return hit === self && !takesTouches ? nil : hit
  }
}
