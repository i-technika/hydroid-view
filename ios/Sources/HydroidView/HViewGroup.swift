import CHydroidView
import UIKit

/// `android.view.ViewGroup` as a `UIView`: an `HView` that lays out its children, which are `HView`s as
/// well. They come and go with `addView(_:_:)` and `removeFromSuperview()`, or with `addSubview(_:)`
/// and the like, and their order is that of `subviews`. Constraints do not place them.
///
/// A view of UIKit goes in an `HNativeView`. One that is a subview of this view itself is no child and
/// not laid out: it is where its frame or its constraints have it, as a banner over the others.
open class HViewGroup: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_GROUP }
  override var isGroup: Bool { true }
  override func places(_ subview: UIView) -> Bool { subview is HView }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    autoresizesSubviews = false
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    autoresizesSubviews = false
  }

  /// Adds a view with `params`, or those it has.
  public func addView(_ view: HView, _ params: LayoutParams? = nil) {
    if let params = params { replaceParams(of: view, with: params) }
    addSubview(view)
  }

  /// Adds a view with `params`, or those it has, as the child at `index`. One that is in this view
  /// already leaves its place first.
  public func insertView(_ view: HView, at index: Int, _ params: LayoutParams? = nil) {
    if let params = params { replaceParams(of: view, with: params) }
    let others = node.children.filter { $0 !== view.node }
    if others.indices.contains(index), let next = others[index].view {
      insertSubview(view, belowSubview: next)
    } else {
      addSubview(view)
    }
  }

  /// Adds a view with `params` in the place of `stub`, also among the subviews that are no children.
  func replace(_ stub: HViewStub, with view: HView, _ params: LayoutParams?) {
    if let params = params { replaceParams(of: view, with: params) }
    let index = subviews.firstIndex(of: stub) ?? subviews.count
    stub.removeFromSuperview()
    insertSubview(view, at: index)
  }

  /// How many children there are. There may be more `subviews`.
  public var childCount: Int { node.children.count }

  /// The child at `index`, or nil if there is none.
  public func getChildAt(_ index: Int) -> HView? {
    node.children.indices.contains(index) ? node.children[index].view as? HView : nil
  }

  /// The index of a child, or -1.
  public func indexOfChild(_ view: HView) -> Int {
    node.children.firstIndex { $0 === view.node } ?? -1
  }

  private func replaceParams(of view: HView, with params: LayoutParams) {
    // The kind may not be the one of the parent it has until now.
    view.removeFromSuperview()
    view.layoutParams = params
  }

  // MARK: - Layout params, to override in a group with its own

  /// The params of a view that is added with none.
  open func generateDefaultLayoutParams() -> LayoutParams {
    .wrap(hydroid_view_group_generate_default_params(node.handle))
  }

  /// Params of the kind of this group with what it can take from those of another.
  open func generateLayoutParams(from params: LayoutParams) -> LayoutParams {
    let result = hydroid_view_group_generate_params(node.handle, params.handle)
    if hydroid_view_params_same(result, params.handle) {
      hydroid_view_params_destroy(result)
      return params
    }
    return .wrap(result)
  }

  /// Whether the params are of the kind of this group.
  open func checkLayoutParams(_ params: LayoutParams) -> Bool {
    hydroid_view_group_check_params(node.handle, params.handle)
  }

  // MARK: - For onMeasure

  /// The spec for a child that asks for `dimension` of a parent which has `spec` and `padding`.
  public static func getChildMeasureSpec(
    _ spec: HMeasureSpec, padding: Int32, dimension: Int32
  ) -> HMeasureSpec {
    HMeasureSpec(
      rawValue: hydroid_view_group_child_measure_spec(spec.rawValue, padding, dimension))
  }

  /// Measures a child by its layout params and the padding of this view.
  public func measureChild(
    _ child: HView, _ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec
  ) {
    hydroid_view_group_measure_child(
      node.handle, child.node.handle, widthSpec.rawValue, heightSpec.rawValue)
  }

  /// Measures a child by its layout params, which need to have margins, and the padding of this
  /// view and what others use of it.
  public func measureChildWithMargins(
    _ child: HView, _ widthSpec: HMeasureSpec, widthUsed: Int32, _ heightSpec: HMeasureSpec,
    heightUsed: Int32
  ) {
    hydroid_view_group_measure_child_with_margins(
      node.handle, child.node.handle, widthSpec.rawValue, widthUsed, heightSpec.rawValue,
      heightUsed)
  }

  // MARK: - Subviews

  /// The one that is being added after all others, unless it has the subviews change on its way.
  private weak var lastSubview: UIView?

  /// Those that are being removed. They are still among the subviews in `willRemoveSubview`, and
  /// nothing tells when they no longer are.
  private var leaving: [ObjectIdentifier: HNode] = [:]

  open override func addSubview(_ view: UIView) {
    // One that is in this view already only comes to the front.
    lastSubview = view.superview === self ? nil : view
    super.addSubview(view)
    lastSubview = nil
  }

  open override func didAddSubview(_ subview: UIView) {
    super.didAddSubview(subview)
    defer { HView.requestLayoutOfRoots(in: subview) }
    guard let child = subview as? HView else {
      noteOther(subview)
      return
    }
    leaving[ObjectIdentifier(child.node)] = nil
    // UIKit makes a new array of the subviews for each one that is added, which takes long in a view
    // with many. One that moves itself on its way in comes here again, and is not the last then.
    let isLast = child === lastSubview
    lastSubview = nil
    if isLast {
      insertNode(of: child, at: node.children.count)
    } else {
      // UIKit also tells of one that is here already and only comes to another place.
      matchSubviews()
    }
  }

  private static var otherClasses: Set<ObjectIdentifier> = []

  /// Nothing stops an app, and UIKit and other libraries do so as well. So it is no error, but one that
  /// was to be laid out would only be missing. Once for each class.
  private func noteOther(_ subview: UIView) {
    lastSubview = nil
    let other = type(of: subview)
    if HViewGroup.isInternal(other)
      || !HViewGroup.otherClasses.insert(ObjectIdentifier(other)).inserted
    {
      return
    }
    NSLog(
      "%@ was added to %@, which only lays out an HView. Put it in an HNativeView.",
      NSStringFromClass(other), NSStringFromClass(type(of: self)))
  }

  /// Whether it is one of UIKit itself that no app adds. A class of an app may have such a name too,
  /// just as it is private or in another type, and an app does add the view of a
  /// `UIHostingController`.
  static func isInternal(_ other: AnyClass) -> Bool {
    let name = NSStringFromClass(other)
    if name.contains("_UIHostingView") { return false }
    if name.hasPrefix("_Tt") {
      return Bundle(for: other).bundleIdentifier?.hasPrefix("com.apple.") == true
    }
    return name.hasPrefix("_")
  }

  open override func willRemoveSubview(_ subview: UIView) {
    super.willRemoveSubview(subview)
    lastSubview = nil
    defer { HView.requestLayoutOfRoots(in: subview) }
    guard let child = subview as? HView else { return }
    node.remove(child.node)
    noteLeaving(child.node)
    // It has it requested as well, but is still in this view and does not tell UIKit.
    child.setNeedsLayout()
  }

  private func noteLeaving(_ child: HNode) {
    if leaving.isEmpty {
      // Not this view, which UIKit may call as it is deallocated, when nothing can refer to it.
      DispatchQueue.main.async { [node] in (node.view as? HViewGroup)?.finishLeaving() }
    }
    leaving[ObjectIdentifier(child)] = child
  }

  private func finishLeaving() {
    // One that was added to this view again on its way out may still be in it.
    let isBack = leaving.values.contains { $0.view?.superview === self }
    leaving = [:]
    if isBack { requestLayout() }
  }

  /// Whether the core is to have it. Moves on the way of others can leave a view among the subviews
  /// of two, and it goes by its `superview` then.
  private func isChild(_ subview: HView) -> Bool {
    subview.superview === self
      && (leaving.isEmpty || leaving[ObjectIdentifier(subview.node)] == nil)
  }

  open override func bringSubviewToFront(_ view: UIView) {
    super.bringSubviewToFront(view)
    matchSubviews()
  }

  open override func sendSubviewToBack(_ view: UIView) {
    super.sendSubviewToBack(view)
    matchSubviews()
  }

  open override func exchangeSubview(at index1: Int, withSubviewAt index2: Int) {
    super.exchangeSubview(at: index1, withSubviewAt: index2)
    matchSubviews()
  }

  /// Before each measure, as UIKit does not tell of all changes where views are added to one group
  /// on their way to another.
  override func matchSubviewsIfNeeded() {
    let subviews = self.subviews.compactMap { $0 as? HView }
    let isSame =
      subviews.count == node.children.count
      && zip(subviews, node.children).allSatisfy { $0 === $1.view && isChild($0) }
    if !isSame { matchSubviews() }
  }

  /// Gives the core the subviews in the order they have.
  private func matchSubviews() {
    lastSubview = nil
    var index = 0
    for case let subview as HView in subviews where isChild(subview) {
      let child = subview.node
      if index >= node.children.count || node.children[index] !== child {
        insertNode(of: subview, at: index)
      }
      index += 1
    }
    for child in node.children.dropFirst(index) { node.remove(child) }
  }

  private func insertNode(of subview: HView, at index: Int) {
    let child = subview.node
    if let params = child.layoutParams {
      if !checkLayoutParams(params) { child.layoutParams = generateLayoutParams(from: params) }
    } else {
      child.layoutParams = generateDefaultLayoutParams()
    }
    // This view places it, and not constraints.
    subview.translatesAutoresizingMaskIntoConstraints = true
    node.insert(child, at: index)
  }

  /// Also measures the views of UIKit in its children again, which do not tell when they want another
  /// size.
  open override func setNeedsLayout() {
    super.setNeedsLayout()
    if !HNode.isLayingOut(self) { requestLayoutOfContent() }
  }

  override func requestLayoutOfContent() {
    for child in node.children { (child.view as? HNativeView)?.forceLayout() }
    requestLayout()
  }

  // MARK: - Layout params

  /// `ViewGroup.LayoutParams`: what a view asks of its parent. Set them on the view again after a
  /// change.
  open class LayoutParams {
    /// As large as the parent, less its padding.
    public static let matchParent: Int32 = -1
    /// As large as the view itself wants.
    public static let wrapContent: Int32 = -2

    let handle: OpaquePointer

    public init(width: Int32, height: Int32) {
      handle = hydroid_view_params_create(HYDROID_VIEW_PARAMS_PLAIN, width, height)
    }

    init(owned: OpaquePointer) {
      handle = owned
    }

    deinit {
      hydroid_view_params_destroy(handle)
    }

    /// In pixels, or `matchParent` or `wrapContent`.
    public var width: Int32 {
      get { self[HYDROID_VIEW_PARAMS_WIDTH] }
      set { self[HYDROID_VIEW_PARAMS_WIDTH] = newValue }
    }

    /// In pixels, or `matchParent` or `wrapContent`.
    public var height: Int32 {
      get { self[HYDROID_VIEW_PARAMS_HEIGHT] }
      set { self[HYDROID_VIEW_PARAMS_HEIGHT] = newValue }
    }

    subscript(attr: hydroid_view_params_attr) -> Int32 {
      get { hydroid_view_params_get_int(handle, attr) }
      set { hydroid_view_params_set_int(handle, attr, newValue) }
    }

    /// The object for params of the core, which it takes over.
    static func wrap(_ params: OpaquePointer) -> LayoutParams {
      switch hydroid_view_params_get_kind(params) {
      case HYDROID_VIEW_PARAMS_FRAME: return HFrameLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_LINEAR: return HLinearLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_RELATIVE: return HRelativeLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_TABLE: return HTableLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_TABLE_ROW: return HTableRow.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_GRID: return HGridLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_CONSTRAINT: return HConstraintLayout.LayoutParams(owned: params)
      case HYDROID_VIEW_PARAMS_MARGIN: return MarginLayoutParams(owned: params)
      default: return LayoutParams(owned: params)
      }
    }
  }

  /// `ViewGroup.MarginLayoutParams`: layout params with margins.
  open class MarginLayoutParams: LayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_MARGIN, width, height))
    }

    /// The size, and the margins too where `source` has them.
    public init(_ source: LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_MARGIN, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    public var leftMargin: Int32 {
      get { self[HYDROID_VIEW_PARAMS_LEFT_MARGIN] }
      set { self[HYDROID_VIEW_PARAMS_LEFT_MARGIN] = newValue }
    }

    public var topMargin: Int32 {
      get { self[HYDROID_VIEW_PARAMS_TOP_MARGIN] }
      set { self[HYDROID_VIEW_PARAMS_TOP_MARGIN] = newValue }
    }

    public var rightMargin: Int32 {
      get { self[HYDROID_VIEW_PARAMS_RIGHT_MARGIN] }
      set { self[HYDROID_VIEW_PARAMS_RIGHT_MARGIN] = newValue }
    }

    public var bottomMargin: Int32 {
      get { self[HYDROID_VIEW_PARAMS_BOTTOM_MARGIN] }
      set { self[HYDROID_VIEW_PARAMS_BOTTOM_MARGIN] = newValue }
    }

    /// Setting this or `marginEnd` takes the place of both the left and the right margin.
    public var marginStart: Int32 {
      get { self[HYDROID_VIEW_PARAMS_MARGIN_START] }
      set { self[HYDROID_VIEW_PARAMS_MARGIN_START] = newValue }
    }

    public var marginEnd: Int32 {
      get { self[HYDROID_VIEW_PARAMS_MARGIN_END] }
      set { self[HYDROID_VIEW_PARAMS_MARGIN_END] = newValue }
    }

    /// A `marginStart` or `marginEnd` that is set takes the place of the left and the right one
    /// again once the params are set on a view.
    public func setMargins(_ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32) {
      hydroid_view_params_set_margins(handle, left, top, right, bottom)
    }
  }
}
