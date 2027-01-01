import CHydroidView
import UIKit

/// `android.view.View` as a `UIView`. It works wherever a view of UIKit does:
///
/// - In an `HViewGroup`, which measures it and puts it in its place. All children of one are `HView`s,
///   and an `HNativeView` is one for any other view.
/// - In any other view, by its frame or by constraints. It then measures and lays out itself, and
///   everything in it, for the size it gets. Its size for constraints and `sizeThatFits(_:)` is what
///   it measures as.
///
/// All sizes are in pixels, as in Android.
open class HView: UIView {
  /// What the core has for this class.
  class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_VIEW }

  /// Whether it lays out what the core has as its children.
  var isGroup: Bool { false }

  /// Whether a subview is one of those.
  func places(_ subview: UIView) -> Bool { false }

  private(set) lazy var node = HNode(view: self, kind: type(of: self).kind)

  /// The height UIKit has for this view, and the width in pixels that was for. An app may read the
  /// `intrinsicContentSize` for another width in between, as may a stack of UIKit, and what they
  /// get is not what the constraints go by.
  ///
  /// It may not be this where an app gives a view with constraints another frame, right after the
  /// first `intrinsicContentSize` since a request. UIKit then asks with the width of that frame. If
  /// the width from the constraints needs the height that was read, UIKit is not told, and keeps the
  /// one for that frame until the next request.
  private var told: (forWidth: Int32, height: Int32)?

  /// Whether UIKit is to ask for the size again. It only does so after it is told that the one it
  /// has is invalid, so this is for the first `intrinsicContentSize` after that. It also asks once
  /// in the layout after constraints are to place a view that had a frame.
  private var isToldNext = true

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
    node.forgetHeights()
  }

  public func setPaddingRelative(_ start: Int32, _ top: Int32, _ end: Int32, _ bottom: Int32) {
    hydroid_view_set_padding_relative(node.handle, start, top, end, bottom)
    node.forgetHeights()
  }

  /// With the values of `View.LAYOUT_DIRECTION_*`.
  public enum LayoutDirection: Int32, Sendable {
    case ltr = 0
    case rtl = 1
    /// That of the closest `HViewGroup` around the view, also through views of UIKit, or the
    /// `effectiveUserInterfaceLayoutDirection` where there is none. In a view of UIKit its own
    /// `semanticContentAttribute` comes first.
    case inherit = 2
    case locale = 3
  }

  /// The direction as it was set.
  public var layoutDirection: LayoutDirection {
    get { LayoutDirection(rawValue: node[HYDROID_VIEW_RAW_LAYOUT_DIRECTION]) ?? .inherit }
    set {
      node[HYDROID_VIEW_RAW_LAYOUT_DIRECTION] = newValue.rawValue
      HView.requestLayoutOfRoots(in: self)
    }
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

  // MARK: - For onMeasure

  /// The bits of what `resolveSizeAndState` gives that are the size.
  public static let measuredSizeMask: Int32 = 0x00FF_FFFF
  /// Those that are the state.
  public static let measuredStateMask = Int32(bitPattern: 0xFF00_0000)
  /// The state of a size that is less than the view wants.
  public static let measuredStateTooSmall: Int32 = 0x0100_0000
  /// How much further to the right the state of the height is in `measuredState`. The one of a child
  /// is to be shifted back by this for `resolveSizeAndState`.
  public static let measuredHeightStateShift: Int32 = 16

  /// What a view that wants `size` gets of `spec`, with `childMeasuredState`. It also has
  /// `measuredStateTooSmall` where a spec that is `atMost` a size has less than that.
  public static func resolveSizeAndState(
    _ size: Int32, _ spec: HMeasureSpec, _ childMeasuredState: Int32 = 0
  ) -> Int32 {
    hydroid_view_resolve_size_and_state(size, spec.rawValue, childMeasuredState)
  }

  /// The same without a state.
  public static func resolveSize(_ size: Int32, _ spec: HMeasureSpec) -> Int32 {
    resolveSizeAndState(size, spec) & measuredSizeMask
  }

  /// `size` where `spec` has no limit, and all it has otherwise.
  public static func getDefaultSize(_ size: Int32, _ spec: HMeasureSpec) -> Int32 {
    hydroid_view_get_default_size(size, spec.rawValue)
  }

  /// The `measuredState` of two views together.
  public static func combineMeasuredStates(_ first: Int32, _ second: Int32) -> Int32 {
    first | second
  }

  /// The least width `onMeasure` is to ask for. There is no background with a size of its own here,
  /// so it is the `minimumWidth`.
  public var suggestedMinimumWidth: Int32 { minimumWidth }

  /// The least height `onMeasure` is to ask for.
  public var suggestedMinimumHeight: Int32 { minimumHeight }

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
  private var isLayoutRoot: Bool { !isInHydroidGroup }

  /// The layout of this view is running, or another one was asked for during it.
  private enum Pass { case running, runningAndRequested }
  private var pass: Pass?

  /// This view is measured for its layout, which comes right after that.
  private var isMeasuringForLayout = false

  private func measureForLayout(_ width: HMeasureSpec, _ height: HMeasureSpec) {
    isMeasuringForLayout = true
    node.whileLayingOut { node.measure(width, height) }
    isMeasuringForLayout = false
  }

  func onRootLayoutRequested() {
    guard isLayoutRoot else { return }
    if pass != nil {
      pass = .runningAndRequested
      return
    }
    // It does nothing then, as in Android. UIKit would ask for the size again for each one, and so
    // forever where a view has others in it each time.
    if isMeasuringForLayout { return }
    // One in a measure is no news, as it may come with each of them.
    if !HNode.isLayingOut(self) {
      widthChanges = 0
      keptWidth = nil
    }
    super.setNeedsLayout()
    invalidateIntrinsicContentSize()
    // There may be a list in it now.
    updateYieldsHeightLater()
    requestLayoutOfEnclosingGroup()
  }

  /// Whether this view is a root that has others get their places now.
  var isPlacing: Bool { pass != nil }

  /// The cell of a table or a collection view that this view is in, or its header or footer.
  private var enclosingCell: UIView? {
    var outer = superview
    while let view = outer {
      if view is UITableViewCell || view is UITableViewHeaderFooterView
        || view is UICollectionReusableView
      {
        return view
      }
      outer = view.superview
    }
    return nil
  }

  /// A cell that sizes itself did so with the height for another width, and only does it again when
  /// it is told.
  private func invalidateSizeOfEnclosingCell() {
    guard #available(iOS 16, *), let cell = enclosingCell else { return }
    // The cell of a collection view would be seen to grow otherwise.
    UIView.performWithoutAnimation { cell.invalidateIntrinsicContentSize() }
  }

  /// Whether the cell has another height than the one it would have now. One with the right height is
  /// not to be told, as UIKit only listens the first two times in a list, and the app may need those.
  private var isEnclosingCellWrong: Bool {
    /// The separator of a table takes a pixel.
    func differs(_ height: CGFloat, _ other: CGFloat) -> Bool {
      abs(height - other) * pixelScale > 1.5
    }
    // Where this view has the height it wants there is no need to ask the cell, which takes longer.
    guard let cell = enclosingCell,
      differs(sizeInCell(for: bounds.width).height, bounds.height),
      let height = heightInList(of: cell)
    else { return false }
    return differs(height, cell.bounds.height)
  }

  /// The height the list would give the cell now, or nil if it does not go by the cell. It may be
  /// something else in the cell that says it, or a constraint on this view, or the app.
  private func heightInList(of cell: UIView) -> CGFloat? {
    var list = cell.superview
    while let view = list, !(view is UITableView), !(view is UICollectionView) {
      list = view.superview
    }
    if let table = list as? UITableView, let cell = cell as? UITableViewCell {
      let own = table.indexPath(for: cell).flatMap {
        table.delegate?.tableView?(table, heightForRowAt: $0)
      }
      if (own ?? table.rowHeight) != UITableView.automaticDimension { return nil }
    }
    // Its layout may have a height for it, or the class of the cell. Asked by the view, which has the
    // layout prepare first where that is invalid. A copy, as the layout may still use its own, which
    // may be of a class of the app.
    if let view = list as? UICollectionView, let cell = cell as? UICollectionViewCell,
      let path = view.indexPath(for: cell),
      let attributes = view.layoutAttributesForItem(at: path)?.copy()
        as? UICollectionViewLayoutAttributes
    {
      attributes.size = cell.bounds.size
      return cell.preferredLayoutAttributesFitting(attributes).size.height
    }
    return cell.systemLayoutSizeFitting(
      CGSize(width: cell.bounds.width, height: 0), withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel
    ).height
  }

  /// What says the height of this view in a cell, where there is one.
  private var sizer: HCellSizer?

  /// This view is asked for its size without what is around it, where the sizer is.
  private var isFittingAlone = false

  /// Whether this view got its sizer after it was laid out elsewhere, and was not laid out since. The
  /// cell may have its size already, with the height this view had for the width there.
  private var hasNewSizer = false

  private var hasSizer: Bool { sizer != nil && sizer?.superview === superview }

  /// Whether constraints place this view in a cell. That asks the views right in it for their size
  /// without what is next to them, but a header or footer is asked itself.
  private var needsSizer: Bool {
    guard isLayoutRoot && !translatesAutoresizingMaskIntoConstraints, let cell = enclosingCell
    else { return false }
    return superview !== cell || !(cell is UITableViewCell || cell is UICollectionViewCell)
  }

  private func updateSizer() {
    let needsSizer = self.needsSizer
    if needsSizer == hasSizer && needsSizer == (sizer != nil) { return }
    sizer?.removeFromSuperview()
    sizer = needsSizer ? HCellSizer(for: self) : nil
    hasNewSizer = needsSizer && hasWidth && bounds.width > 0
    isToldNext = true
    super.invalidateIntrinsicContentSize()
  }

  /// An app may still be about to say that constraints place the view.
  private func updateSizerLater() {
    // It may have left the cell in the view it is in.
    if sizer != nil && (!hasSizer || enclosingCell == nil) { updateSizer() }
    if isLayoutRoot && enclosingCell != nil { setNeedsUpdateConstraints() }
  }

  /// Whether the app has set the priorities of the height of this view itself.
  private var isOfApp = (hugging: false, resistance: false)

  /// Whether this view gives way to what is above or below it in a view of UIKit.
  private var yieldsHeight = false

  /// A list, as a table, takes what is left of the height. In UIKit it has no height of its own, but
  /// this view has that of all its content, or none. What is next to this view would give way to
  /// that as well, or take the room of the list.
  private func updateYieldsHeight() {
    let yields = isLayoutRoot && node.hasList
    if yields == yieldsHeight { return }
    yieldsHeight = yields
    let hugging = (own: UILayoutPriority.defaultLow, yielding: UILayoutPriority(1))
    let resistance = (own: UILayoutPriority.defaultHigh, yielding: UILayoutPriority.defaultLow)
    // A storyboard may have given it another one, without this view being told.
    if !isOfApp.hugging
      && contentHuggingPriority(for: .vertical) == (yields ? hugging.own : hugging.yielding)
    {
      super.setContentHuggingPriority(yields ? hugging.yielding : hugging.own, for: .vertical)
    }
    if !isOfApp.resistance
      && contentCompressionResistancePriority(for: .vertical)
        == (yields ? resistance.own : resistance.yielding)
    {
      super.setContentCompressionResistancePriority(
        yields ? resistance.yielding : resistance.own, for: .vertical)
    }
    sizer?.takePriorities()
  }

  /// Only one that constraints place, as UIKit has all in this view go by them otherwise.
  private func updateYieldsHeightLater() {
    if isLayoutRoot && !translatesAutoresizingMaskIntoConstraints { setNeedsUpdateConstraints() }
  }

  open override func updateConstraints() {
    updateYieldsHeight()
    updateSizer()
    super.updateConstraints()
  }

  open override func invalidateIntrinsicContentSize() {
    isToldNext = true
    super.invalidateIntrinsicContentSize()
    sizer?.invalidateIntrinsicContentSize()
  }

  open override var translatesAutoresizingMaskIntoConstraints: Bool {
    // UIKit asks for the size in the next layout then, without being told that it is invalid.
    willSet { if newValue != translatesAutoresizingMaskIntoConstraints { isToldNext = true } }
    didSet { updateYieldsHeightLater() }
  }

  open override func setContentHuggingPriority(
    _ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis
  ) {
    if axis == .vertical { isOfApp.hugging = true }
    super.setContentHuggingPriority(priority, for: axis)
    sizer?.takePriorities()
  }

  open override func setContentCompressionResistancePriority(
    _ priority: UILayoutPriority, for axis: NSLayoutConstraint.Axis
  ) {
    if axis == .vertical { isOfApp.resistance = true }
    super.setContentCompressionResistancePriority(priority, for: axis)
    sizer?.takePriorities()
  }

  open override func systemLayoutSizeFitting(
    _ size: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
    verticalFittingPriority vertical: UILayoutPriority
  ) -> CGSize {
    func fitting() -> CGSize {
      super.systemLayoutSizeFitting(
        size, withHorizontalFittingPriority: horizontal, verticalFittingPriority: vertical)
    }
    updateSizer()
    if !hasSizer { return fitting() }
    isFittingAlone = true
    super.invalidateIntrinsicContentSize()
    defer {
      isFittingAlone = false
      super.invalidateIntrinsicContentSize()
    }
    return fitting()
  }

  /// The size in a cell that gives this view so much width. That is more than any screen has where
  /// it is to say how wide it wants to be.
  func sizeInCell(for width: CGFloat) -> CGSize {
    updateInheritedDirection()
    let scale = pixelScale
    let widthSpec =
      width < 100_000
      ? HMeasureSpec(size: width.nearestPixels(scale), mode: .exactly) : .unspecified
    giveRoomBeforeLayout()
    node.whileLayingOut { node.measure(widthSpec, .unspecified) }
    var size = CGSize(
      width: CGFloat(node.measuredWidth) / scale, height: CGFloat(node.measuredHeight) / scale)
    let getter = #selector(getter: UIView.intrinsicContentSize)
    if HNode.lastOverride(of: getter, in: self) != HView.self {
      // One of the app may have another height, and may get that from the one here.
      sizeForSizer = CGSize(
        width: intrinsicSide(node.measuredWidth, .horizontal) / scale,
        height: intrinsicSide(node.measuredHeight, .vertical) / scale)
      let height = intrinsicContentSize.height
      sizeForSizer = nil
      leavesHeightToConstraints = height < 0
      size.height = max(height, 0)
    }
    return size
  }

  /// Whether a class of the app had no height in the last `sizeInCell(for:)`.
  private(set) var leavesHeightToConstraints = false

  /// What `intrinsicContentSize` is while the sizer asks for it.
  private var sizeForSizer: CGSize?

  /// The direction this view had when it was last laid out by itself.
  private var wasLaidOutRtl = false

  private func updateInheritedDirection() {
    hydroid_view_set_inherited_layout_direction(node.handle, inheritsRtl)
  }

  /// From what is set on the groups around the view, as their own directions may only be found out
  /// once they are measured.
  private var inheritsRtl: Bool {
    var view: HView = self
    while !view.isLayoutRoot || view.semanticContentAttribute == .unspecified {
      guard let group = view.enclosingGroup else { break }
      switch group.layoutDirection {
      case .ltr: return false
      case .rtl: return true
      case .locale: return HNode.isLocaleRtl
      case .inherit: view = group
      }
    }
    return view.effectiveUserInterfaceLayoutDirection == .rightToLeft
  }

  private var enclosingGroup: HView? {
    var outer = superview
    while let view = outer {
      if let group = view as? HView, group.isGroup { return group }
      outer = view.superview
    }
    return nil
  }

  /// Those in views of UIKit in this one, which look for their direction as they are laid out.
  static func requestLayoutOfRoots(in view: UIView) {
    for subview in view.subviews {
      if let root = subview as? HView, root.isLayoutRoot { root.requestLayout() }
      requestLayoutOfRoots(in: subview)
    }
  }

  /// Those that were new as this view was measured, and have more room than they want until it is laid
  /// out.
  private var viewsWithRoom: [HNode] = []

  private func giveRoomToNewViews() -> Bool {
    let newViews = node.newViews
    for new in newViews { new.giveRoom() }
    viewsWithRoom += newViews
    return !newViews.isEmpty
  }

  /// For one that is asked for its size before it is laid out. Only in a window, where a layout comes
  /// after that and they get their place, or are as they were.
  private func giveRoomBeforeLayout() {
    if window != nil && giveRoomToNewViews() { super.setNeedsLayout() }
  }

  private func takeRoom() {
    for view in viewsWithRoom { view.takeRoom() }
    viewsWithRoom = []
  }

  /// Those that go by their safe area, after a layout with a new one of them that was not for that,
  /// and how often they were measured again for it since.
  private var newViews: (nodes: [HNode], rounds: Int) = ([], 0)

  /// Whether none of them has another safe area than it was measured with.
  private var hasSettled = false

  /// How often they got another one after a layout, and whether they did since the last.
  private var lateInsets = (count: 0, isNoted: false)

  /// Whether this is the last layout for them, where the others did not come to an end.
  private var isLastForInsets = false

  private func startNoting(_ nodes: [HNode]) {
    for node in nodes { node.forgetGrowths() }
    newViews = (nodes, 0)
    lateInsets.count = 0
    isLastForInsets = false
  }

  /// One that is measured again for the safe area in its place may have those below it move, and they
  /// may have another one then. That may not end where the height of one has it go from one to the
  /// other, or where the app moves it after each layout.
  ///
  /// They may still get another one in the same event, as this view may only have the height for what
  /// they need in the next layout, in a scroll view. An app may also move one after the layout. It is
  /// measured with what it has at the end of the event then, and not for where this view has it.
  private func noteSafeAreas() {
    // One may have gone to another layout since, which sees to it then.
    newViews.nodes.removeAll { $0.view.map { HNode.root(of: $0) } !== self }
    for new in newViews.nodes { new.updateInsets() }
    let changes = newViews.nodes
      .filter { !isLastForInsets && (newViews.rounds < 10 || $0.hasExcess) }
      .filter { $0.noteSafeArea() }
    if !changes.isEmpty { newViews.rounds += 1 }
    hasSettled = changes.isEmpty
    if !hasSettled || newViews.nodes.isEmpty { return }
    DispatchQueue.main.async { [weak self] in
      guard let self = self, self.hasSettled else { return }
      let others = self.isLastForInsets ? [] : self.newViews.nodes.filter { $0.hasOtherInsets }
      if others.isEmpty { return self.startNoting([]) }
      self.isLastForInsets = true
      self.hasSettled = false
      for node in others { node.view?.requestHydroidLayout() }
    }
  }

  /// UIKit may only give one the margins of the layout after the layout, and nothing has it measured
  /// again then.
  func noteNewInsets() {
    if isInLayoutSubviews || newViews.nodes.isEmpty || isLastForInsets { return }
    // That does not end either where the app moves one to another place after each layout.
    if lateInsets.isNoted || lateInsets.count == 20 { return }
    lateInsets = (lateInsets.count + 1, true)
    super.setNeedsLayout()
  }

  private var isInLayoutSubviews = false

  open override func layoutSubviews() {
    super.layoutSubviews()
    if isGroup { node.keepPlaces() }
    guard isLayoutRoot else { return }
    lateInsets.isNoted = false
    isInLayoutSubviews = true
    defer { isInLayoutSubviews = false }
    // Nothing tells this view that one it is in has gone to or from a cell in the same window.
    let hadSizer = hasSizer
    updateSizer()
    let isNewInCell = (hasSizer && !hadSizer) || hasNewSizer
    hasNewSizer = false
    if isNewInCell && isEnclosingCellWrong { invalidateSizeOfEnclosingCell() }
    updateInheritedDirection()
    let scale = pixelScale
    let width = bounds.width.nearestPixels(scale)
    let height = bounds.height.nearestPixels(scale)
    let widthSpec = HMeasureSpec(size: width, mode: .exactly)
    // An animation is to begin with the size they had.
    if UIView.inheritedAnimationDuration > 0 { takeRoom() }
    if width > 0 { _ = giveRoomToNewViews() }

    // The height was for another width, which matters to what wraps its lines. A sizer knows the
    // width from the start.
    if let last = told, last.forWidth != width, !hasSizer {
      measureForLayout(widthSpec, .unspecified)
      let height = heightToTell(node.measuredHeight, for: width)
      told = (width, height)
      if height != last.height {
        invalidateIntrinsicContentSize()
        // For the layout that this one is in, which may be the only one in an animation. Without it
        // UIKit may end that with the height from before. Not where the view around this one gives
        // it a frame, which may go by the height, as that may then lay out both forever.
        if !translatesAutoresizingMaskIntoConstraints { superview?.setNeedsLayout() }
        requestLayoutOfEnclosingGroup()
        invalidateSizeOfEnclosingCell()
      }
    }
    hasWidth = true
    /// Whether another one was requested during it.
    func layOut() -> Bool {
      measureForLayout(widthSpec, HMeasureSpec(size: height, mode: .exactly))
      pass = .running
      node.whileLayingOut { node.layout(0, 0, width, height) }
      defer { pass = nil }
      return pass == .runningAndRequested
    }
    if layOut() {
      // A view that has its place already may ask for another one as the others get theirs. As on
      // Android it gets that at once, but one that asks again has to wait, as it may do so forever.
      // So has the size of this view, or UIKit would lay it out again for each new one.
      if layOut() {
        DispatchQueue.main.async { [weak self] in self?.onRootLayoutRequested() }
      } else {
        invalidateIntrinsicContentSize()
        requestLayoutOfEnclosingGroup()
      }
    }
    // A new one may have moved the others.
    if node.noteOtherPlaces() || !viewsWithRoom.isEmpty { startNoting(node.viewsWithInsets) }
    takeRoom()
    noteSafeAreas()
    if isLayoutRtl != wasLaidOutRtl {
      wasLaidOutRtl = isLayoutRtl
      HView.requestLayoutOfRoots(in: self)
    }
  }

  /// How often this view had to have a height for another width since the last request.
  private var widthChanges = 0

  /// The same since the last event, whatever was requested.
  private var widthChangesInEvent = 0

  /// The width for which UIKit has a greater height than this view needs.
  private var keptWidth: Int32?

  /// Those that had a height for another width while one tries again, or nil when none does.
  private static var changedInTry: [HView]?

  /// Where constraints have the width go by the height, each height may lead to a width that needs
  /// another one, and UIKit would lay it out forever. As a label of UIKit it is to keep the greater
  /// height then, whatever the width. An app may set many widths in one event as well, so this is
  /// not for the first ones, and it tries again after the event. Those are 50 widths, or 500 with
  /// requests in between, so one that measures more than that in an event may have too great a
  /// height. After 1000 it has no other height at all, which may then be too small as well. No width
  /// may be right for one that gets higher as it gets wider, and it would grow up to the limit of
  /// UIKit.
  ///
  /// A view around this one may try a narrow width in each of its layouts, and then give it a wider
  /// one. That does not end by itself either, and this view keeps the height for the narrow one.
  private func heightToTell(_ height: Int32, for width: Int32) -> Int32 {
    guard !translatesAutoresizingMaskIntoConstraints, !hasSizer, let last = told
    else { return height }
    if width != last.forWidth {
      widthChanges += 1
      widthChangesInEvent += 1
      if widthChangesInEvent == 1 {
        if HView.changedInTry != nil {
          HView.changedInTry?.append(self)
        } else {
          DispatchQueue.main.async { [weak self] in self?.endWidthChanges() }
        }
      }
      keptWidth = nil
    }
    if widthChanges > 50 || widthChangesInEvent > 500 { keptWidth = width }
    if widthChangesInEvent > 1000 { return last.height }
    return keptWidth == nil ? height : max(height, last.height)
  }

  /// Has the height it needs, unless the layout does not end with that. It is laid out here, as an
  /// app may give it another width before UIKit does so, and it could not tell the two apart then.
  /// What keeps a greater height after this does so for good, and does not try again.
  private func endWidthChanges() {
    widthChanges = 0
    widthChangesInEvent = 0
    guard keptWidth != nil, HView.changedInTry == nil else { return }
    HView.changedInTry = []
    keptWidth = nil
    requestLayout()
    var outermost: UIView = self
    while let outer = outermost.superview { outermost = outer }
    var changes: Int
    repeat {
      changes = widthChangesInEvent
      outermost.layoutIfNeeded()
    } while widthChangesInEvent != changes
    for view in HView.changedInTry ?? [] {
      view.widthChanges = 0
      view.widthChangesInEvent = 0
    }
    HView.changedInTry = nil
  }

  open override var intrinsicContentSize: CGSize {
    guard isLayoutRoot else { return super.intrinsicContentSize }
    if let size = sizeForSizer { return size }
    updateInheritedDirection()
    let scale = pixelScale
    let most = preferredMaxLayoutWidth.pixels(scale)
    let widthSpec =
      most > 0 ? HMeasureSpec(size: most, mode: .atMost) : HMeasureSpec.unspecified
    giveRoomBeforeLayout()
    node.whileLayingOut { node.measure(widthSpec, .unspecified) }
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
    node.whileLayingOut { node.measure(exactWidth, .unspecified) }
    var height = node.measuredHeight
    // UIKit has no height for a view with a frame, so there this is the last one that was read.
    if isToldNext || translatesAutoresizingMaskIntoConstraints {
      // The width of one that is only asked for its size is that of its content. That is not one
      // the constraints came to, however often it changes.
      if bounds.width > 0 { height = heightToTell(height, for: forWidth) }
      told = (forWidth, height)
      isToldNext = false
    } else if let last = told, forWidth == keptWidth {
      height = last.height
    }
    return CGSize(
      width: intrinsicSide(width, .horizontal) / scale,
      height: hasSizer && !isFittingAlone
        ? UIView.noIntrinsicMetric : intrinsicSide(height, .vertical) / scale)
  }

  /// Whether the view is as large as it wants even where that is nothing, and does not leave its size
  /// to the constraints then.
  func hasSizeOfNothing(along axis: NSLayoutConstraint.Axis) -> Bool { self is HViewGroup }

  private func intrinsicSide(_ pixels: Int32, _ axis: NSLayoutConstraint.Axis) -> CGFloat {
    pixels == 0 && !hasSizeOfNothing(along: axis)
      ? UIView.noIntrinsicMetric * pixelScale : CGFloat(pixels)
  }

  /// The size the view needs where it is to be `size.width` wide, as that of a `UILabel`: as high as
  /// that makes it, whatever `size.height` is. It is only wider if something in it may be cut then, and
  /// nothing in it may have another height for another width.
  open override func sizeThatFits(_ size: CGSize) -> CGSize {
    guard isLayoutRoot else { return super.sizeThatFits(size) }
    updateInheritedDirection()
    giveRoomBeforeLayout()
    let scale = pixelScale
    func measure(_ widthSpec: HMeasureSpec) -> CGSize {
      node.whileLayingOut { node.measure(widthSpec, .unspecified) }
      return CGSize(
        width: CGFloat(node.measuredWidth) / scale, height: CGFloat(node.measuredHeight) / scale)
    }
    let pixels = (size.width * scale).rounded(.down)
    // As the views of UIKit, with no limit where there is no width.
    guard pixels > 0 && pixels < 0x3FFF_FFFF else { return measure(.unspecified) }
    let limited = measure(HMeasureSpec(size: Int32(pixels), mode: .atMost))
    // Not all layouts say in their state that something in them has no room, and some say so where
    // all of it has. But then they take all there is.
    if node.measuredWidth < Int32(pixels) { return limited }
    let natural = measure(.unspecified)
    return natural.width > limited.width && !node.mayChangeHeightWithWidth ? natural : limited
  }

  open override func didMoveToSuperview() {
    super.didMoveToSuperview()
    node.leaveFormerGroup()
    updateSizerLater()
    updateYieldsHeightLater()
    if superview != nil && isLayoutRoot { requestLayout() }
  }

  /// A view of UIKit around this one may have come to a group with another direction. Nothing tells
  /// of it where that goes from one to the other in the same window without leaving the first.
  open override func didMoveToWindow() {
    super.didMoveToWindow()
    // No layout is to come.
    if window == nil { takeRoom() }
    updateSizerLater()
    if isLayoutRoot && layoutDirection == .inherit && inheritsRtl != isLayoutRtl { requestLayout() }
  }

  open override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    if previous?.displayScale != traitCollection.displayScale
      || previous?.layoutDirection != traitCollection.layoutDirection
      || previous?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory
      || previous?.legibilityWeight != traitCollection.legibilityWeight
    {
      requestLayoutOfContent()
      // In a layout that is lost if this view is still to get its place in it.
      if HNode.isLayingOut(self) {
        DispatchQueue.main.async { [weak self] in self?.requestLayoutOfContent() }
      }
    }
  }

  /// Has the view measured and laid out again. It calls this itself where it knows of a change, which
  /// it does not for what a class of the app has in it.
  public func requestLayout() {
    // One that is no group may have stacks in it all the same, of which it does not know.
    if !isGroup && !HNode.isLayingOut(self) {
      for subview in subviews where HNode.hasStacks(subview) { subview.noteHiddenInStacks() }
    }
    requestHydroidLayout()
  }

  /// What is in this view may want another size, and not tell of it.
  func requestLayoutOfContent() { requestLayout() }

  /// Before each measure, for one that has the core know of its subviews.
  func matchSubviewsIfNeeded() {}
}

extension UIView {
  /// The view of UIKit this one is in may be in an `HNativeView`, and have a new size as well. So may
  /// an `HView` that is no group, but has a size by what is in it. Returns whether there is one.
  @discardableResult
  func requestLayoutOfEnclosingGroup() -> Bool {
    var inner: UIView = self
    while let outer = inner.superview {
      if let around = outer as? HView {
        let isChild = around.places(inner)
        // What is only over its children does not count for its size.
        if around.isGroup && !isChild { return false }
        let view = isChild ? inner : outer
        // As that one is measured it would forget it for the root, but not for the groups in
        // between. Those would not tell the root of the next one then.
        let isPlacing = (HNode.root(of: view) as? HView)?.isPlacing == true
        if isPlacing || !HNode.isLayingOut(view) {
          // It does not know of the stacks in it.
          if view !== inner { inner.noteHiddenInStacks() }
          view.requestHydroidLayout()
        }
        return true
      }
      inner = outer
    }
    return false
  }
}
