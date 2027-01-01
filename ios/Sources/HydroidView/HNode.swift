import CHydroidView
import UIKit

/// Where a view has what it had to yield to others.
@MainActor private var yieldingKey: UInt8 = 0

/// The view of the core behind a view of UIKit, which owns it: an `HView`, or the view that is in an
/// `HNativeView`, which the core only sees as a view with a size.
@MainActor
final class HNode {
  let handle: OpaquePointer
  private(set) weak var view: UIView?
  private(set) var children: [HNode] = []
  private weak var parent: HNode?
  /// Those last set or read, to give back the same object.
  private var params: HViewGroup.LayoutParams?
  /// The size a native view came to its group with, for one that has no other.
  private var originalSize = CGSize.zero
  /// The size it last had from a group.
  private var placedSize: CGSize?
  /// It has not got its place in the group yet, so any size it has is its own.
  private var isNew = false
  /// It has come to another place since the last layout, with the view around it or as that is no
  /// longer gone, and may have another safe area there.
  private var hasOtherPlace = false
  /// Whether it was gone as the core last told of it.
  private var wasGone = false
  /// What it had before `giveRoom()`, until it gets its place.
  private var former: (bounds: CGRect, center: CGPoint, insets: UIEdgeInsets, ofApp: UIEdgeInsets)?
  /// Its center in that room.
  private var centerWithRoom = CGPoint.zero
  /// Where its content began as it got that room.
  private var originWithRoom = CGPoint.zero
  /// The safe area it was last measured with, and the margins if it has those of the layout, for one
  /// that was new then.
  private var insetsAsMeasured: [UIEdgeInsets]?
  /// The same for the first measure since they were compared with those of its place. The layout may
  /// have been asked for its height with these.
  private var insetsAsFirstMeasured: [UIEdgeInsets]?
  /// How often those only grew since a view was new in the layout.
  private var growths = 0
  /// How much larger than it wants to be it is, so that it reaches into all of the safe area, until it
  /// has the insets or for a few layouts.
  private var excess: (size: CGSize, insets: [UIEdgeInsets], layouts: Int)?

  /// What was hidden in the stacks of the view as `noteHiddenInStacks()` last looked.
  private var hiddenInStacks: Set<ObjectIdentifier> = []

  /// Whether something may have been shown in one of them since the view was measured.
  private var mayHaveShown = false

  /// The views in this one that have another resistance than the app gave them.
  private var yielding: [Yielding] = []

  /// How much less each that wraps its lines has than the one before, if they have the same. Half of
  /// that if there is only one.
  private var resistanceStep: Float = 0

  /// The view has this itself, so that it is known if the view goes from one node to another.
  @MainActor
  private final class Yielding {
    weak var view: UIView?
    /// Of the app.
    let own: UILayoutPriority
    let given: UILayoutPriority

    init(view: UIView, own: UILayoutPriority, given: UILayoutPriority) {
      self.view = view
      self.own = own
      self.given = given
    }

    static func of(_ view: UIView) -> Yielding? {
      objc_getAssociatedObject(view, &yieldingKey) as? Yielding
    }
  }

  /// The size it was last measured with where there was no limit for its height, in pixels.
  private var lastFreeSize: (width: Int32, height: Int32)?
  /// Whether it had another height for another width since it was last asked to be laid out again.
  private var hadOtherHeightForWidth = false

  /// The views that are being measured, those whose stacks are asked for their size, which may
  /// measure what is in them, and those that get or lose a child. No stack around one is to be asked
  /// for its size, as that would measure it again, and in between have it take its subviews once more.
  private static var busy: [UIView?] = []

  /// The roots whose layouts are running, the innermost one last.
  private static var layingOut: [HNode] = []

  private static func whileBusy(_ view: UIView?, _ body: () -> Void) {
    busy.append(view)
    body()
    busy.removeLast()
  }

  /// Whether the view or one in it is being measured, or gets or loses a child.
  static func isBusy(in view: UIView) -> Bool {
    busy.contains { $0?.isDescendant(of: view) == true }
  }

  /// For a root to measure or lay out itself in.
  func whileLayingOut(_ body: () -> Void) {
    HNode.layingOut.append(self)
    body()
    HNode.layingOut.removeLast()
  }

  /// Whether a layout of the tree the view is in is running, which moves views about without that
  /// being a request for another. One in a view of UIKit in that tree is in a tree of its own.
  static func isLayingOut(_ view: UIView) -> Bool {
    let root = HNode.root(of: view)
    return layingOut.contains { $0.view === root }
  }

  /// The view the tree of the core that `view` is in begins with.
  static func root(of view: UIView) -> UIView {
    var root = view
    while root.isInHydroidGroup, let group = root.superview { root = group }
    return root
  }

  init(view: UIView, kind: hydroid_view_kind) {
    _ = HNode.setLocaleLayoutDirection
    self.view = view
    // The context is only known once the node is there.
    let box = UnsafeMutablePointer<Unmanaged<HNode>?>.allocate(capacity: 1)
    box.initialize(to: nil)
    context = box
    handle = withUnsafePointer(to: HNode.callbacks) { hydroid_view_create(kind, $0, box) }
    box.pointee = Unmanaged.passUnretained(self)
  }

  deinit {
    hydroid_view_destroy(handle)
    context.deallocate()
  }

  private let context: UnsafeMutablePointer<Unmanaged<HNode>?>

  /// The direction of the language the app is in.
  static let isLocaleRtl: Bool = {
    let language = Bundle.main.preferredLocalizations.first ?? "en"
    return Locale.characterDirection(forLanguage: language) == .rightToLeft
  }()

  private static let setLocaleLayoutDirection: Void =
    hydroid_view_set_locale_layout_direction(isLocaleRtl)

  private static func from(_ context: UnsafeMutableRawPointer?) -> HNode? {
    context?.assumingMemoryBound(to: Unmanaged<HNode>?.self).pointee?.takeUnretainedValue()
  }

  private static let callbacks = hydroid_view_callbacks(
    on_measure: { context, width, height in
      guard let node = HNode.from(context) else { return }
      HNode.whileBusy(node.view) {
        node.onMeasure(HMeasureSpec(rawValue: width), HMeasureSpec(rawValue: height))
      }
    },
    on_layout: { context, changed, left, top, right, bottom in
      HNode.from(context)?.onLayout(changed, left, top, right, bottom)
    },
    on_size_changed: { context, width, height, oldWidth, oldHeight in
      (HNode.from(context)?.view as? HView)?.onSizeChanged(width, height, oldWidth, oldHeight)
    },
    get_baseline: { context in HNode.from(context)?.baseline ?? -1 },
    on_visibility_changed: { context in
      guard let node = HNode.from(context) else { return }
      let visibility = node[HYDROID_VIEW_VISIBILITY]
      node.view?.isHidden = visibility != HVisibility.visible.rawValue
      let isGone = visibility == HVisibility.gone.rawValue
      if node.wasGone && !isGone { node.forgetPlace() }
      node.wasGone = isGone
    },
    on_frame_changed: { context in HNode.from(context)?.applyFrame() },
    on_root_layout_requested: { context in
      (HNode.from(context)?.view as? HView)?.onRootLayoutRequested()
    })

  // MARK: - Attributes

  subscript(attr: hydroid_view_attr) -> Int32 {
    get { hydroid_view_get_int(handle, attr) }
    set {
      hydroid_view_set_int(handle, attr, newValue)
      forgetHeights()
    }
  }

  /// Whether those the core has are of an `HNativeView`, which needs some for each view and does not go
  /// by them. They are not to go with the view to a group then.
  private var hasOnlyGivenParams = false

  func giveParams(_ params: HViewGroup.LayoutParams) {
    layoutParams = params
    hasOnlyGivenParams = true
  }

  var layoutParams: HViewGroup.LayoutParams? {
    get {
      if hasOnlyGivenParams { return nil }
      guard let current = hydroid_view_get_layout_params(handle) else { return nil }
      if let params = params, hydroid_view_params_same(params.handle, current) {
        hydroid_view_params_destroy(current)
        return params
      }
      params = HViewGroup.LayoutParams.wrap(current)
      return params
    }
    set {
      guard let newValue = newValue else { return }
      params = newValue
      hasOnlyGivenParams = false
      hydroid_view_set_layout_params(handle, newValue.handle)
      forgetHeights()
    }
  }

  // MARK: - Children

  func insert(_ child: HNode, at index: Int) {
    if child.parent !== self { child.didArrive() }
    // The view may have come to another group on its way in, and the core has it only in one.
    child.parent?.remove(child)
    // That may be this one, which then has one less.
    let place = min(index, children.count)
    child.parent = self
    children.insert(child, at: place)
    // The core has this layout requested before it has the child.
    HNode.whileBusy(view) { hydroid_view_group_add(handle, child.handle, Int32(place)) }
    forgetHeights()
  }

  /// UIKit does not tell a group that a view leaves which was added to it on its way to another
  /// view, by its own `willMove(toSuperview:)` for one.
  func leaveFormerGroup() {
    if let parent = parent, view?.superview !== parent.view { parent.remove(self) }
  }

  /// The view has come to a group, and not only to another place in it.
  private func didArrive() {
    isNew = true
    insetsAsFirstMeasured = nil
    forgetPlace()
    noteOriginalSize()
    // The app may have given that of one another size on the way.
    if view is HNativeView { for child in children { child.didArrive() } }
  }

  /// It comes to another place, by itself or with the view around it, or was gone until now. It may
  /// still have the safe area of its former one, and a size that was for that.
  private func forgetPlace() {
    growths = 0
    if hasExcess {
      excess = nil
      view?.requestHydroidLayout()
    }
    if insetsAsMeasured != nil { hasOtherPlace = true }
    for child in children { child.forgetPlace() }
  }

  /// Whether a view in this one has come to another place since this was last asked. One that is gone
  /// is yet to come to it.
  func noteOtherPlaces() -> Bool {
    var hasAny = hasOtherPlace
    hasOtherPlace = false
    for child in children where child[HYDROID_VIEW_VISIBILITY] != HVisibility.gone.rawValue {
      if child.noteOtherPlaces() { hasAny = true }
    }
    return hasAny
  }

  private func noteOriginalSize() {
    // One that comes again as it was placed has not got a size of its own since.
    if isNew, let size = view?.bounds.size, size != placedSize {
      originalSize = size
      placedSize = nil
    }
  }

  func remove(_ child: HNode) {
    guard let index = children.firstIndex(where: { $0 === child }) else { return }
    children.remove(at: index)
    child.parent = nil
    child.orderResistance(of: [])
    child.takeRoom()
    // The view may still be among the subviews.
    HNode.whileBusy(view) { hydroid_view_group_remove(handle, child.handle) }
    forgetHeights()
  }

  // MARK: - Layout

  func measure(_ width: HMeasureSpec, _ height: HMeasureSpec) {
    hydroid_view_measure(handle, width.rawValue, height.rawValue)
  }

  func layout(_ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32) {
    hydroid_view_layout(handle, left, top, right, bottom)
  }

  var measuredWidth: Int32 { self[HYDROID_VIEW_MEASURED_WIDTH_AND_STATE] & 0xFF_FFFF }
  var measuredHeight: Int32 { self[HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE] & 0xFF_FFFF }

  /// Whether this view or one in it that is not gone may have another height for another width, as a
  /// text that wraps its lines and a picture that keeps its proportions do. What the core measured
  /// last does not tell: it knows the size of a group for a width it had before, and does not measure
  /// what is in the group again then.
  var mayChangeHeightWithWidth: Bool {
    if self[HYDROID_VIEW_VISIBILITY] == HVisibility.gone.rawValue { return false }
    if hadOtherHeightForWidth { return true }
    if let view = view, !(view is HView), HNode.hasLines(view) { return true }
    return children.contains { $0.mayChangeHeightWithWidth }
  }

  /// Whether there is a text in the view that may have more than one line.
  private static func hasLines(_ view: UIView) -> Bool {
    if let label = view as? UILabel { return label.numberOfLines != 1 }
    if view is UITextView { return true }
    if view is UIControl && isOfUIKit(type(of: view)) { return false }
    // One that is hidden in a layout still has its room there if it is not gone.
    if let group = view as? HView, group.isGroup {
      return group.node.children.contains { child in
        child[HYDROID_VIEW_VISIBILITY] != HVisibility.gone.rawValue
          && child.view.map { hasLines($0) } == true
      }
    }
    return view.subviews.contains {
      (view is HView ? ($0 as? HView)?.visibility != .gone : !$0.isHidden) && hasLines($0)
    }
  }

  /// Keeps in mind whether the view has the same height for each width, with no limit for it.
  private func noteHeight(for heightSpec: HMeasureSpec) {
    guard heightSpec.mode == .unspecified && measuredWidth > 0 else { return }
    let size = (width: measuredWidth, height: measuredHeight)
    // One pixel may come from rounding.
    if let last = lastFreeSize, last.width != size.width, abs(last.height - size.height) > 1 {
      hadOtherHeightForWidth = true
    }
    lastFreeSize = size
  }

  /// For after a change that may have the view measured again: its content is another then, and so is
  /// that of the groups it is in. Without that, or in a layout, which takes no requests, the core
  /// may not measure it for a width it had before, and nothing would tell of its height for that. So
  /// it is with the groups around one that is gone, which has a request that they do not know of.
  func forgetHeights() {
    if let view = view, HNode.isLayingOut(view) { return }
    var node: HNode? = self
    while let current = node, current[HYDROID_VIEW_LAYOUT_REQUESTED] != 0 {
      current.hadOtherHeightForWidth = false
      current.lastFreeSize = nil
      node = current.parent
    }
  }

  private func onMeasure(_ width: HMeasureSpec, _ height: HMeasureSpec) {
    if let view = view as? HView {
      view.matchSubviewsIfNeeded()
      view.onMeasure(width, height)
    } else if let view = view {
      noteOriginalSize()
      // Before it or the view around it is in its place.
      if former != nil || insetsAsMeasured != nil {
        insetsAsMeasured = HNode.insetsOfPlace(of: view)
        if insetsAsFirstMeasured == nil { insetsAsFirstMeasured = insetsAsMeasured }
      }
      let size = measureNative(view, width, height)
      hydroid_view_set_measured_dimension(handle, size.width, size.height)
    } else {
      hydroid_view_base_on_measure(handle, width.rawValue, height.rawValue)
    }
    noteHeight(for: height)
  }

  private func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    (view as? HView)?.onLayout(changed, left, top, right, bottom)
    // One that was somewhere else until now may be where it was in the core.
    for child in children where child[HYDROID_VIEW_VISIBILITY] != HVisibility.gone.rawValue {
      child.applyFrame()
    }
  }

  var baseline: Int32 {
    if let view = view as? HView { return view.baseline }
    guard let view = view else { return -1 }
    return nativeBaseline(view)
  }

  /// Puts the view where the core has it. One that no `HView` lays out is where what it is in puts it.
  private func applyFrame() {
    guard let view = view, view.isInHydroidGroup else { return }
    let scale = view.pixelScale
    let left = CGFloat(self[HYDROID_VIEW_LEFT])
    let top = CGFloat(self[HYDROID_VIEW_TOP])
    let size = CGSize(
      width: max(0, CGFloat(self[HYDROID_VIEW_RIGHT]) - left) / scale,
      height: max(0, CGFloat(self[HYDROID_VIEW_BOTTOM]) - top) / scale)
    noteOriginalSize()
    let hadNoPlace = isNew && view.bounds.size == .zero
    isNew = false
    let anchor = view.layer.anchorPoint
    let center = CGPoint(
      x: left / scale + size.width * anchor.x, y: top / scale + size.height * anchor.y)
    // Not the frame, which is not to be set on a view with a transform.
    if let start = formerStart(of: view) {
      former = nil
      // Right from all that room, not by way of no size, which is what that is there to avoid. So an
      // animation of SwiftUI, which nothing tells of, does not begin with it but with the place.
      UIView.performWithoutAnimation {
        view.bounds = CGRect(origin: start.origin, size: size)
        view.center = center
        HNode.begin(view, at: start)
      }
    } else {
      let start = (origin: view.bounds.origin, insets: HNode.contentInsets(of: view))
      if view.bounds.size != size { view.bounds.size = size }
      if view.center != center { view.center = center }
      // A text that was measured knows its content already, and UIKit does not have it begin below the
      // safe area then, which comes with the size.
      if hadNoPlace && size != .zero { HNode.begin(view, at: start) }
    }
    // Some views do not take all of it.
    placedSize = view.bounds.size
  }

  /// An app may have said that constraints place a view after it was added, as some libraries do for
  /// it. They only say its size here, and UIKit has it at the top left then.
  func keepPlaces() {
    for child in children {
      guard let view = child.view, !view.translatesAutoresizingMaskIntoConstraints else { continue }
      view.translatesAutoresizingMaskIntoConstraints = true
      if !child.isNew { child.applyFrame() }
    }
  }

  // MARK: - Native views

  private static let room = CGSize(width: 10_000, height: 10_000)

  /// Those in this view that are views of UIKit which may go by their safe area and have not got a
  /// place yet. Each comes after the `HNativeView` it is in if that is new as well.
  var newViews: [HNode] {
    children.flatMap { child -> [HNode] in
      if child[HYDROID_VIEW_VISIBILITY] == HVisibility.gone.rawValue { return [] }
      if child.view is HView {
        let inner = child.newViews
        guard !inner.isEmpty, let view = child.view as? HNativeView else { return inner }
        return child.isNew && view.bounds.size == .zero ? [child] + inner : inner
      }
      guard child.isNew, let view = child.view else { return [] }
      return HNode.wantsRoom(view) || HNode.mayGoByInsets(view) ? [child] : []
    }
  }

  /// Whether it has no size yet, and constraints in it.
  private static func wantsRoom(_ view: UIView) -> Bool {
    guard view.bounds.size == .zero, !view.subviews.isEmpty,
      lastOverride(of: #selector(UIView.sizeThatFits(_:)), in: view) == UIView.self
    else { return false }
    view.updateConstraintsIfNeeded()
    return !view.constraints.isEmpty
  }

  /// Whether its size may go by its safe area or its margins. That of a control or a plain view of
  /// UIKit does not, but that of a `UIListContentView` does. A long text in a `UITextView` would have
  /// its first lines under the bars if it was measured again at once.
  private static func mayGoByInsets(_ view: UIView) -> Bool {
    if view is UITextView { return false }
    let kind: UIView.Type = type(of: view)
    if !isOfUIKit(kind) { return true }
    if kind == UIView.self || kind == UIControl.self { return !view.subviews.isEmpty }
    return !(view is UILabel || view is UIImageView || view is UIControl)
  }

  /// Gives a new view more room than it wants for as long as it is measured, so that no label wraps
  /// its lines for it. What is required in it, as the padding of a card, does not fit in no size. In
  /// a window UIKit then drops one of the constraints, and may never come to an end as another view
  /// is measured. It has to keep to its frame, as with `translatesAutoresizingMaskIntoConstraints`
  /// off for that time UIKit holds it to the height it has when it is measured later. Not in an
  /// animation, which is to begin with the size it had.
  ///
  /// UIKit gives it no more of the safe area and of the margins of the layout than the `HNativeView` it
  /// is in has. A new one of those has no size yet, and is in the middle of the layout for that time,
  /// so that there is none of both. That is how UIKit begins as well, and it only has what it reaches
  /// into in its place then. With all of it from the start it could be higher just for that, and so
  /// reach into it.
  func giveRoom() {
    guard let view = view else { return }
    if UIView.inheritedAnimationDuration > 0 {
      // It is to be measured again all the same if it has others in its place.
      insetsAsMeasured = HNode.insetsOfPlace(of: view)
      return
    }
    if !(view is HNativeView) && !HNode.wantsRoom(view) {
      if insetsAsMeasured == nil { insetsAsMeasured = HNode.insetsOfPlace(of: view) }
      return
    }
    // It may have that room from an earlier measure, and not what it had before.
    if former != nil { return }
    let ofApp = (view as? UIScrollView)?.contentInset ?? .zero
    former = (view.bounds, view.center, HNode.contentInsets(of: view), ofApp)
    UIView.performWithoutAnimation {
      if !(view is HNativeView) {
        view.bounds.size = HNode.room
      } else if let outer = view.superview {
        // One with no size yet has it beside itself, or the margins of its corner would count.
        let size = outer.bounds.size
        view.center = CGPoint(
          x: size.width > 0 ? outer.bounds.midX : HNode.room.width,
          y: size.height > 0 ? outer.bounds.midY : HNode.room.height)
      }
    }
    originWithRoom = view.bounds.origin
    centerWithRoom = view.center
    // This is not a size of its own.
    placedSize = view.bounds.size
  }

  /// Has it as it was, if it got no place, so that it does not cover the others.
  func takeRoom() {
    guard let former = former, let view = view, let start = formerStart(of: view)
    else { return }
    self.former = nil
    // The app may have given it another one since.
    if view.bounds.size != placedSize { return }
    UIView.performWithoutAnimation {
      view.bounds = CGRect(origin: start.origin, size: former.bounds.size)
      if view.center == centerWithRoom { view.center = former.center }
      HNode.begin(view, at: start)
    }
    placedSize = view.bounds.size
  }

  /// Where the content of one with all that room began without it, and the insets that was for. A
  /// scroll view loses its offset with that room. It is that of the app if the app has set it since.
  private func formerStart(of view: UIView) -> (origin: CGPoint, insets: UIEdgeInsets)? {
    guard let former = former else { return nil }
    let ofApp = (view as? UIScrollView)?.contentInset ?? .zero
    /// Each way by itself, as the app may only have set the other.
    func start(
      _ now: CGFloat, _ withRoom: CGFloat, _ before: CGFloat, _ inset: CGFloat, added: CGFloat
    ) -> (origin: CGFloat, inset: CGFloat) {
      // UIKit moves it by what the app has added to its own insets since.
      if now == withRoom || abs(now - (withRoom - added)) < 0.01 { return (before, inset) }
      return (now, inset + added)
    }
    let now = view.bounds.origin
    let x = start(
      now.x, originWithRoom.x, former.bounds.minX, former.insets.left,
      added: ofApp.left - former.ofApp.left)
    let y = start(
      now.y, originWithRoom.y, former.bounds.minY, former.insets.top,
      added: ofApp.top - former.ofApp.top)
    var insets = former.insets
    insets.left = x.inset
    insets.top = y.inset
    return (CGPoint(x: x.origin, y: y.origin), insets)
  }

  /// Has the content as far from the insets of now as it was from those of then, but no further than
  /// to its end. UIKit does so as they or the size change, but not for what came with all that room.
  private static func begin(
    _ view: UIView, at start: (origin: CGPoint, insets: UIEdgeInsets)
  ) {
    guard let scroll = view as? UIScrollView else { return }
    let insets = contentInsets(of: view)
    let content = scroll.contentSize
    let last = CGPoint(
      x: max(content.width + insets.right - view.bounds.width, -insets.left),
      y: max(content.height + insets.bottom - view.bounds.height, -insets.top))
    let origin = CGPoint(
      x: min(start.origin.x + start.insets.left - insets.left, last.x),
      y: min(start.origin.y + start.insets.top - insets.top, last.y))
    if view.bounds.origin != origin { view.bounds.origin = origin }
  }

  private static func contentInsets(of view: UIView) -> UIEdgeInsets {
    (view as? UIScrollView)?.adjustedContentInset ?? .zero
  }

  /// Those in this view that have been new and may have another height for the safe area in their place.
  var viewsWithInsets: [HNode] {
    children.flatMap { child -> [HNode] in
      if child.view is HView { return child.viewsWithInsets }
      return child.insetsAsMeasured == nil ? [] : [child]
    }
  }

  /// Whether it is larger than it wants to be, which `noteSafeArea()` ends.
  var hasExcess: Bool { excess != nil }

  /// A view is new in the layout, which may move this one.
  func forgetGrowths() { growths = 0 }

  /// Whether it has other insets now than it was last measured with.
  var hasOtherInsets: Bool {
    guard let last = insetsAsMeasured, let view = view, parent != nil else { return false }
    return last != HNode.insetsOfPlace(of: view)
  }

  /// Has UIKit give it the safe area of where the `HNativeView` around it now is, which it only does
  /// as that is laid out. iOS 18 does so after the layout, or not at all if only the size of the
  /// layout is another one, and then nothing has the view measured again.
  func updateInsets() {
    // One that is in no group is the layout itself, and would be laid out in its own layout forever.
    guard let view = view, let outer = view.superview, outer !== HNode.root(of: view)
    else { return }
    // All of them each time would take long where an app adds hundreds one by one.
    if view.preservesSuperviewLayoutMargins || !HNode.hasInsets(view, of: outer) {
      outer.setNeedsLayout()
    }
    outer.layoutIfNeeded()
  }

  /// Whether the view has as much of the safe area of the one around it as it reaches into.
  private static func hasInsets(_ view: UIView, of outer: UIView) -> Bool {
    let (new, all) = (view.safeAreaInsets, outer.safeAreaInsets)
    let (frame, bounds) = (view.frame, outer.bounds)
    func isSame(_ inset: CGFloat, _ outer: CGFloat, _ distance: CGFloat) -> Bool {
      abs(inset - max(outer - distance, 0)) < 0.01
    }
    return isSame(new.top, all.top, frame.minY - bounds.minY)
      && isSame(new.left, all.left, frame.minX - bounds.minX)
      && isSame(new.bottom, all.bottom, bounds.maxY - frame.maxY)
      && isSame(new.right, all.right, bounds.maxX - frame.maxX)
  }

  /// What UIKit gives the view for the place it has. Its other margins are its own.
  private static func insetsOfPlace(of view: UIView) -> [UIEdgeInsets] {
    view.preservesSuperviewLayoutMargins
      ? [view.safeAreaInsets, view.layoutMargins] : [view.safeAreaInsets]
  }

  /// Measures the view again if it has another safe area or other margins of the layout in its place
  /// than it was measured with, and returns whether it does.
  func noteSafeArea() -> Bool {
    guard let last = insetsAsMeasured, let view = view, parent != nil else { return false }
    let new = HNode.insetsOfPlace(of: view)
    let first = insetsAsFirstMeasured ?? last
    insetsAsFirstMeasured = nil
    let old = first == new ? last : first
    if new == old && !hasExcess { return false }
    insetsAsMeasured = new
    view.requestHydroidLayout()
    if let excess = excess {
      // The layout only has the height for it in the next one, or in that after it on iOS 26.
      let hasAll = HNode.isAsMuch(new, as: excess.insets)
      let isOver = hasAll || excess.layouts == 2
      self.excess = isOver ? nil : (excess.size, excess.insets, excess.layouts + 1)
      // It may have that much more again if it still grows.
      if isOver { growths = hasAll ? 0 : 1 }
      return true
    }
    if HNode.isAsMuch(new, as: old) {
      growths += 1
      // One that ends a pixel below the edge would get a pixel more each time.
      if growths == 2 {
        let more = HNode.excess(of: view, from: old, to: new)
        if more.size != .zero { excess = more }
      }
    }
    return true
  }

  private static func isAsMuch(_ insets: [UIEdgeInsets], as others: [UIEdgeInsets]) -> Bool {
    insets.count == others.count
      && zip(insets, others).allSatisfy { insets, other in
        insets.top >= other.top && insets.left >= other.left && insets.bottom >= other.bottom
          && insets.right >= other.right
      }
  }

  /// What it may still get on the sides where it got more, as far as the views around it have it.
  private static func excess(
    of view: UIView, from old: [UIEdgeInsets], to new: [UIEdgeInsets]
  ) -> (size: CGSize, insets: [UIEdgeInsets], layouts: Int) {
    var most = [UIEdgeInsets](repeating: .zero, count: new.count)
    var size = CGSize.zero
    func reach(_ side: WritableKeyPath<UIEdgeInsets, CGFloat>, _ length: inout CGFloat) {
      var more: CGFloat = 0
      for index in new.indices where new[index][keyPath: side] > old[index][keyPath: side] {
        var outer = view.superview
        while let view = outer {
          let insets = index == 0 ? view.safeAreaInsets : view.layoutMargins
          most[index][keyPath: side] = max(most[index][keyPath: side], insets[keyPath: side])
          outer = view.superview
        }
        more = max(more, most[index][keyPath: side] - new[index][keyPath: side])
      }
      length += more
    }
    reach(\.top, &size.height)
    reach(\.bottom, &size.height)
    reach(\.left, &size.width)
    reach(\.right, &size.width)
    return (size, most, 0)
  }

  /// Whether there is a view in it that scrolls, and has no height that is fixed.
  var hasList: Bool {
    children.contains { child in
      if child[HYDROID_VIEW_VISIBILITY] == HVisibility.gone.rawValue { return false }
      if let params = child.layoutParams, params.height > 0 { return false }
      guard let view = child.view, !(view is HView) else { return child.hasList }
      guard let scroll = view as? UIScrollView, !(view is UITextView) || scroll.isScrollEnabled
      else { return false }
      return !scroll.constraints.contains {
        $0.isActive && $0.firstItem === scroll && $0.secondItem == nil
          && $0.firstAttribute == .height && $0.relation == .equal
      }
    }
  }

  private func measureNative(
    _ view: UIView, _ width: HMeasureSpec, _ height: HMeasureSpec
  ) -> (width: Int32, height: Int32) {
    if width.mode == .exactly && height.mode == .exactly {
      // It is laid out by UIKit all the same.
      let content = HNode.contentToMeasure(of: view)
      if HNode.isLaidOutByConstraints(content) {
        orderResistance(of: HNode.viewsWithResistance(in: content))
      }
      return (width.size, height.size)
    }
    let scale = view.pixelScale
    var fitting = naturalSize(
      of: view, width: width.points(scale), isWidthExact: width.mode == .exactly,
      height: height.points(scale))
    fitting.width += excess?.size.width ?? 0
    fitting.height += excess?.size.height ?? 0
    return (
      hydroid_view_resolve_size_and_state(fitting.width.pixels(scale), width.rawValue, 0),
      hydroid_view_resolve_size_and_state(fitting.height.pixels(scale), height.rawValue, 0)
    )
  }

  /// The view to ask for the size of `view`. One with a visual effect does not tell a label in it how
  /// wide it is as it is asked, so that has the height of a single line. The view with its content
  /// does. Constraints of the app that are on the outer one, and a size its class comes to, only go
  /// for that.
  private static func contentToMeasure(of view: UIView) -> UIView {
    guard let effect = view as? UIVisualEffectView else { return view }
    let sizes = [
      #selector(UIView.sizeThatFits(_:)),
      #selector(getter: UIView.intrinsicContentSize),
      #selector(
        UIView.systemLayoutSizeFitting(_:withHorizontalFittingPriority:verticalFittingPriority:)),
    ]
    guard sizes.allSatisfy({ isOfUIKit(lastOverride(of: $0, in: view)) }) else { return view }
    effect.updateConstraintsIfNeeded()
    let isConstrained = effect.constraints.contains { isOfApp($0) }
    return isConstrained || effect.contentView.constraints.isEmpty ? view : effect.contentView
  }

  /// Whether it has its size by the constraints in it or as a stack, and not by `sizeThatFits(_:)`.
  private static func isLaidOutByConstraints(_ view: UIView) -> Bool {
    view is UIStackView
      || lastOverride(of: #selector(UIView.sizeThatFits(_:)), in: view) == UIView.self
  }

  /// Whether the constraint is not one of those UIKit makes itself, as for a view that is placed by
  /// its frame. They have classes of their own, but so may those of a library.
  private static func isOfApp(_ constraint: NSLayoutConstraint) -> Bool {
    let own = type(of: constraint)
    let system = [Bundle(for: NSLayoutConstraint.self), Bundle(for: UIView.self)]
    return own == NSLayoutConstraint.self || !system.contains(Bundle(for: own))
  }

  /// The size the view wants, in points, where `width` and `height` are the most it can have.
  private func naturalSize(
    of outer: UIView, width: CGFloat?, isWidthExact: Bool, height: CGFloat?
  ) -> CGSize {
    let view = HNode.contentToMeasure(of: outer)
    /// The intrinsic size, or that which it came with.
    func ownSize() -> CGSize {
      let size = view.intrinsicContentSize
      return CGSize(
        width: size.width >= 0 ? size.width : originalSize.width,
        height: size.height >= 0 ? size.height : originalSize.height)
    }
    noteHiddenInStacks()
    if !(view is UIStackView) {
      let fitting = HNode.lastOverride(of: #selector(UIView.sizeThatFits(_:)), in: view)
      if fitting != UIView.self {
        var size = view.sizeThatFits(
          CGSize(
            width: width ?? .greatestFiniteMagnitude, height: height ?? .greatestFiniteMagnitude))
        // Some, as UISlider, take all there is, which is no size where there is no limit.
        let limit = CGFloat(HNode.maxMeasuredSize) / view.pixelScale
        if width == nil && size.width > limit { size.width = ownSize().width }
        if height == nil && size.height > limit { size.height = ownSize().height }
        return HNode.hasOwnIntrinsicSize(view, below: fitting)
          ? intrinsicSize(of: view, width: width, fitting: size) : size
      }
      view.updateConstraintsIfNeeded()
      // The solver would keep it at the size it has now.
      if view.constraints.isEmpty { return ownSize() }
    }

    let views = HNode.viewsWithResistance(in: view)
    orderResistance(of: views)

    // One laid out by constraints, or with an intrinsic size. What is required in it may need more
    // than the width. It has the height that its lines have in that width all the same.
    func solve(width: CGFloat?) -> CGSize {
      let size = view.systemLayoutSizeFitting(
        CGSize(width: width ?? 0, height: 0),
        withHorizontalFittingPriority: width == nil ? .fittingSizeLevel : .required,
        verticalFittingPriority: .fittingSizeLevel)
      return CGSize(width: width ?? size.width, height: size.height)
    }
    // One that is shown again in a stack may still have the height of a single line there. Nothing
    // says which were, so this is for all in a stack. Not each time, as UIKit may crash later, as a
    // view leaves the stack, where the labels also differ in their resistance.
    if mayHaveShown {
      mayHaveShown = false
      for label in HNode.labelsThatWrap(in: view) where HNode.isInStack(label, in: view) {
        label.invalidateIntrinsicContentSize()
      }
    }
    // What is next to one, such as a switch, often resists just as much, and either could give way
    // then. The text does, as its lines can wrap, but not before the next one that can wrap too. They
    // do not have less all the time, as more of their last lines are cut then, where UIKit lays them
    // out in another width than they were measured for. One that is the only one has, and still
    // gets less here: without a change UIKit may say the height of a single line for a new text.
    let texts = views.filter { $0.wraps && !($0.view is HView) }.map { $0.view }
    let resistance = texts.map { $0.contentCompressionResistancePriority(for: .horizontal) }
    for (text, priority) in zip(texts, resistance) {
      text.setContentCompressionResistancePriority(
        UILayoutPriority(max(priority.rawValue - resistanceStep / 2, 1)), for: .horizontal)
    }
    defer {
      for (text, priority) in zip(texts, resistance) {
        text.setContentCompressionResistancePriority(priority, for: .horizontal)
      }
    }
    let forLabels = sizeForWrappedLabels(of: view, width: width, isExact: isWidthExact) {
      solve(width: $0)
    }
    if let size = forLabels { return size }
    var size = solve(width: isWidthExact ? width : nil)
    if let width = width, size.width > width { size = solve(width: width) }
    return size == .zero ? originalSize : size
  }

  /// Has no two of the views that wrap their lines resist just as much. Either could give way then,
  /// and as the lines of both wrap for what they get, UIKit may go from one to the other forever as
  /// it lays them out. So the first of them resists the most, by so little that it is still the same
  /// to all others. If there is only one, it has half of that less than the app gave it. What is next
  /// to it, such as a switch, often resists just as much, and UIKit may have that give way as it lays
  /// them out, but not as it measures them. None of the views resists more than the width for which
  /// the one they are in is measured. That would be as wide as they need then, and the lines in it
  /// have the height for that. Those that are not among the views any more have what the app gave them
  /// again.
  private func orderResistance(of views: [(view: UIView, wraps: Bool)]) {
    if views.isEmpty && yielding.isEmpty { return }
    let former = yielding
    yielding = []
    // In steps, and for each the first one below that may be free.
    var below: [Int: Int] = [:]
    // Less than one in all, as the app may have given another view that much less.
    let count = views.filter { $0.wraps }.count
    let steps = Float(max(100, count + 1))
    resistanceStep = (count > 1 ? 1 : 0.5) / steps
    for (view, wraps) in views {
      let now = view.contentCompressionResistancePriority(for: .horizontal)
      let last = Yielding.of(view)
      // It is that of the app if the app has set it since.
      let own = last?.given == now ? last?.own ?? now : now
      let limit = wraps ? HNode.mostResistance : HNode.mostResistanceOfOthers
      var given = UILayoutPriority(min(own.rawValue, limit.rawValue))
      if wraps {
        let first = Int((given.rawValue * steps).rounded())
        var place = first
        while let next = below[place], Float(place) > steps { place = next }
        below[place] = place - 1
        below[first] = place - 1
        if count == 1 {
          given = UILayoutPriority(min(given.rawValue, max((Float(place) - 0.5) / steps, 1)))
        } else if place != first {
          given = UILayoutPriority(Float(place) / steps)
        }
      }
      if given != now { view.setContentCompressionResistancePriority(given, for: .horizontal) }
      let next = given == own ? nil : Yielding(view: view, own: own, given: given)
      if last != nil || next != nil {
        objc_setAssociatedObject(view, &yieldingKey, next, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
      }
      if let next = next { yielding.append(next) }
    }
    // Those it does not have any more, unless another node has seen to them since.
    for last in former {
      guard let view = last.view, Yielding.of(view) === last else { continue }
      objc_setAssociatedObject(view, &yieldingKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
      if view.contentCompressionResistancePriority(for: .horizontal) == last.given {
        view.setContentCompressionResistancePriority(last.own, for: .horizontal)
      }
    }
  }

  /// The size of a view that has labels in it with more text than they had room for, or nil if it has
  /// none. A label that was measured or laid out has the size of its lines as they were wrapped for
  /// the width of then, so it is given that of its text here.
  private func sizeForWrappedLabels(
    of view: UIView, width most: CGFloat?, isExact: Bool, solve: (CGFloat?) -> CGSize
  ) -> CGSize? {
    /// With the priority of the size of a label, which is never as strong as the width or a required
    /// constraint of the app, but stronger than all others if it is required. A label may have 0,
    /// which a constraint cannot.
    func like(_ priority: UILayoutPriority, _ limit: NSLayoutConstraint) -> NSLayoutConstraint {
      limit.priority = UILayoutPriority(
        max(min(priority.rawValue, HNode.mostResistance.rawValue), 1))
      return limit
    }
    func room(of label: UILabel, _ width: CGFloat) -> NSLayoutConstraint {
      like(
        label.contentCompressionResistancePriority(for: .horizontal),
        label.widthAnchor.constraint(greaterThanOrEqualToConstant: width))
    }
    func width(of label: UILabel, in most: CGFloat) -> CGFloat {
      label.sizeThatFits(CGSize(width: most, height: .greatestFiniteMagnitude)).width
    }
    // They say for which width they have wrapped their lines as their preferred one, where the app
    // has set none.
    let labels = HNode.labelsThatWrap(in: view).filter {
      $0.preferredMaxLayoutWidth > 0
        && width(of: $0, in: .greatestFiniteMagnitude) > $0.preferredMaxLayoutWidth
    }
    if labels.isEmpty { return nil }
    // They would hug the lines of then.
    let hugging = labels.map { $0.contentHuggingPriority(for: .horizontal) }
    for label in labels { label.setContentHuggingPriority(UILayoutPriority(1), for: .horizontal) }
    var rooms = labels.map { room(of: $0, width(of: $0, in: .greatestFiniteMagnitude)) }
    NSLayoutConstraint.activate(rooms)
    defer {
      NSLayoutConstraint.deactivate(rooms)
      for (label, priority) in zip(labels, hugging) {
        label.setContentHuggingPriority(priority, for: .horizontal)
      }
    }
    // They take what there is for them of a width that is known, and have the height for that.
    if isExact { return solve(most) }
    _ = solve(nil)
    NSLayoutConstraint.deactivate(rooms)
    // Now it says how much of that it got, or still what the app has set. Its lines may need less,
    // and hug that.
    rooms = zip(labels, hugging).flatMap { label, priority -> [NSLayoutConstraint] in
      let needed = width(of: label, in: label.preferredMaxLayoutWidth)
      return [
        room(of: label, needed),
        like(priority, label.widthAnchor.constraint(lessThanOrEqualToConstant: needed)),
      ]
    }
    NSLayoutConstraint.activate(rooms)
    // Also for the height, as not all of them are as wide as the view has them.
    let wanted = solve(nil).width
    return solve(min(wanted, most ?? wanted))
  }

  /// Has the stacks of a view of UIKit leave out what is hidden in them now. In an animation one only
  /// does so once it is measured itself or laid out. If the view around it is measured before that,
  /// it keeps the room for good. Not by a layout, as that may come back to the group that measures.
  /// Nothing says what was hidden or shown since the last time, if it is as it was then. So they can
  /// be asked anyway.
  func noteHiddenInStacks(evenIfSame: Bool = false) {
    guard let view = view, !(view is HView) else { return }
    let stacks = HNode.stacks(in: view)
    let hidden = Set(
      stacks.flatMap { $0.arrangedSubviews }.filter { $0.isHidden }.map { ObjectIdentifier($0) })
    if hidden == hiddenInStacks && !evenIfSame { return }
    hiddenInStacks = hidden
    mayHaveShown = true
    HNode.whileBusy(view) {
      for stack in stacks {
        _ = stack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
      }
    }
  }

  /// The stacks in the view and the view if it is one, the innermost ones first, as far down as
  /// `labelsThatWrap(in:)` looks.
  private static func stacks(in view: UIView) -> [UIStackView] {
    if view is HView || (view is UIControl && isOfUIKit(type(of: view))) { return [] }
    return view.subviews.flatMap { stacks(in: $0) } + [view].compactMap { $0 as? UIStackView }
  }

  static func hasStacks(_ view: UIView) -> Bool { !stacks(in: view).isEmpty }

  /// Whether there is a stack around the label, up to this view.
  private static func isInStack(_ label: UILabel, in view: UIView) -> Bool {
    var inner: UIView = label
    while inner !== view, let outer = inner.superview {
      if outer is UIStackView { return true }
      inner = outer
    }
    return false
  }

  /// The labels in the view that may have more than one line. Those in an `HView` are measured by
  /// that, and a control of UIKit does it itself.
  private static func labelsThatWrap(in view: UIView) -> [UILabel] {
    view.subviews.flatMap { subview -> [UILabel] in
      // It says the size of a view next to it, for each width.
      if subview is HCellSizer { return [] }
      if let label = subview as? UILabel { return label.numberOfLines != 1 ? [label] : [] }
      if subview is HView || (subview is UIControl && isOfUIKit(type(of: subview))) { return [] }
      return labelsThatWrap(in: subview)
    }
  }

  /// The views in the view, and whether they may wrap their lines: those labels, texts that do not
  /// scroll, and each `HView` that has a text in it which may have more than one line. Not what is in
  /// an `HView`, which measures that, or in a control of UIKit.
  private static func viewsWithResistance(in view: UIView) -> [(view: UIView, wraps: Bool)] {
    view.subviews.flatMap { subview -> [(view: UIView, wraps: Bool)] in
      if subview is HCellSizer { return [] }
      if let label = subview as? UILabel { return [(label, label.numberOfLines != 1)] }
      if let text = subview as? UITextView { return [(text, !text.isScrollEnabled)] }
      if subview is HView { return [(subview, hasLines(subview))] }
      if subview is UIControl && isOfUIKit(type(of: subview)) { return [(subview, false)] }
      return [(subview, false)] + viewsWithResistance(in: subview)
    }
  }

  /// The intrinsic size with its lines wrapped for `width`, as constraints have it, and that of
  /// `sizeThatFits(_:)` where there is none.
  private func intrinsicSize(of view: UIView, width: CGFloat?, fitting: CGSize) -> CGSize {
    var size = view.intrinsicContentSize
    if let width = width, size.width > width || size.width < 0 {
      if let label = view as? UILabel {
        let preferred = label.preferredMaxLayoutWidth
        label.preferredMaxLayoutWidth = width
        defer { label.preferredMaxLayoutWidth = preferred }
        size = label.intrinsicContentSize
      } else if size.width > width && size.height >= 0 {
        // It has the height for its own width, and as much more as the other size has by the limit.
        let most = CGFloat.greatestFiniteMagnitude
        let unlimited = view.sizeThatFits(CGSize(width: most, height: most))
        size.height += max(0, fitting.height - unlimited.height)
      }
    }
    // A scroll view may only have the size of its content once it is laid out, and a text has it for
    // the width of then.
    let content = (view as? UIScrollView)?.contentSize.height
    let hasNoHeight =
      size.height < 0 || (size.height == content && (size.height == 0 || view is UITextView))
    return CGSize(
      width: size.width < 0 ? fitting.width : size.width,
      height: hasNoHeight ? fitting.height : size.height)
  }

  /// The highest priority that a view which wraps its lines may have against the width for which a
  /// view with constraints is asked for its size, which is required.
  private static let mostResistance = UILayoutPriority(999.8)

  /// That of one which does not, and is to keep its size next to one that does.
  private static let mostResistanceOfOthers = UILayoutPriority(999.85)

  /// What the core has room for in a measured size, in pixels.
  private static let maxMeasuredSize: Int32 = 0xFF_FFFF

  /// Whether a class that is not of UIKit overrides `intrinsicContentSize` below the one that
  /// overrides `sizeThatFits(_:)`, which does not know of it.
  private static func hasOwnIntrinsicSize(_ view: UIView, below fitting: UIView.Type) -> Bool {
    let intrinsic = lastOverride(of: #selector(getter: UIView.intrinsicContentSize), in: view)
    return intrinsic != fitting && intrinsic.isSubclass(of: fitting)
      && !isOfUIKit(intrinsic)
  }

  private static func isOfUIKit(_ type: UIView.Type) -> Bool {
    Bundle(for: type) == Bundle(for: UIView.self)
  }

  /// The class that has the method the view uses for the selector.
  static func lastOverride(of selector: Selector, in view: UIView) -> UIView.Type {
    let method = view.method(for: selector)
    var result = type(of: view) as UIView.Type
    while let next = class_getSuperclass(result) as? UIView.Type,
      class_getMethodImplementation(next, selector) == method
    {
      result = next
    }
    return result
  }

  private func nativeBaseline(_ view: UIView) -> Int32 {
    let scale = view.pixelScale
    let height = CGFloat(measuredHeight) / scale
    let bounds = CGRect(x: 0, y: 0, width: CGFloat(measuredWidth) / scale, height: height)
    let offset: CGFloat
    switch view {
    case let label as UILabel:
      guard label.text?.isEmpty == false else { return -1 }
      offset = baseline(of: label, in: bounds)
    case let field as UITextField:
      guard let font = field.font else { return -1 }
      offset = (height - font.lineHeight) / 2 + font.ascender
    case let text as UITextView:
      guard let font = text.font else { return -1 }
      offset = text.textContainerInset.top + font.ascender
    case let button as UIButton:
      guard let baseline = baseline(ofTitleOf: button, in: bounds) else { return -1 }
      offset = baseline
    default: return -1
    }
    return Int32((offset * scale).rounded())
  }

  /// That of its first line. A label has its text in the middle.
  private func baseline(of label: UILabel, in rect: CGRect) -> CGFloat {
    let text = label.textRect(
      forBounds: CGRect(origin: .zero, size: rect.size),
      limitedToNumberOfLines: label.numberOfLines)
    return rect.minY + (rect.height - text.height) / 2 + label.font.ascender
  }

  private func baseline(ofTitleOf button: UIButton, in bounds: CGRect) -> CGFloat? {
    var title = CGRect.zero
    if #available(iOS 15, *), button.configuration != nil {
      // This has no rects to ask for, so the button has to have its size to tell.
      UIView.performWithoutAnimation {
        let size = button.bounds.size
        button.bounds.size = bounds.size
        // Has what a configurationUpdateHandler changes, which layoutSubviews() alone has not.
        _ = button.intrinsicContentSize
        // Not layoutIfNeeded(), which begins with the views around it, and those are being measured.
        button.layoutSubviews()
        if let label = button.titleLabel { title = label.convert(label.bounds, to: button) }
        button.bounds.size = size
        // An animation around this layout is to move the title from where it was.
        if size != bounds.size && size != .zero { button.layoutSubviews() }
      }
    } else {
      title = button.titleRect(forContentRect: button.contentRect(forBounds: bounds))
    }
    guard let label = button.titleLabel, label.text?.isEmpty == false else { return nil }
    return baseline(of: label, in: title)
  }
}

extension HMeasureSpec {
  /// The size, where there is one.
  fileprivate func points(_ scale: CGFloat) -> CGFloat? {
    mode == .unspecified ? nil : CGFloat(size) / scale
  }
}

extension CGFloat {
  /// The pixels that hold this many points, without one more for an error in the last digits.
  func pixels(_ scale: CGFloat) -> Int32 {
    (self * scale - 0.01).rounded(.up).inMeasureSpec
  }

  /// The pixels closest to this many points.
  func nearestPixels(_ scale: CGFloat) -> Int32 {
    (self * scale).rounded().inMeasureSpec
  }

  /// What there is room for in a measure spec.
  private var inMeasureSpec: Int32 {
    Int32(Swift.min(Swift.max(self, 0), 0x3FFF_FFFF))
  }
}
