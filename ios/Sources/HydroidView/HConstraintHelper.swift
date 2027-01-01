import CHydroidView
import UIKit

/// `androidx.constraintlayout.widget.ConstraintHelper`: a subview of an `HConstraintLayout` that does
/// something with other subviews of it. It draws nothing and takes no touches. Use one of its
/// subclasses.
open class HConstraintHelper: HView {
  override class var kind: hydroid_view_kind {
    preconditionFailure("Use an HBarrier, an HGroup or an HFlow")
  }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    startUp()
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    startUp()
  }

  private func startUp() {
    isUserInteractionEnabled = false
    isHidden = visibility != .visible
  }

  /// The `viewId`s of the views it is about.
  public var referencedIds: [Int32] = [] {
    didSet {
      hydroid_view_helper_set_referenced_ids(
        node.handle, referencedIds, Int32(referencedIds.count))
      node.forgetHeights()
    }
  }

  /// Adds a view, and gives it a `viewId` where it has none.
  public func addView(_ view: HView) {
    if view === self { return }
    if view.viewId == HView.noId { view.viewId = HView.generateViewId() }
    referencedIds.append(view.viewId)
  }

  public func removeView(_ view: HView) {
    if let index = referencedIds.firstIndex(of: view.viewId) { referencedIds.remove(at: index) }
  }
}

/// `androidx.constraintlayout.widget.Group`: the views it is about have its visibility.
open class HGroup: HConstraintHelper {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_CONSTRAINT_GROUP }
}

/// `androidx.constraintlayout.widget.Barrier`: a line at the farthest of one side of the views it is
/// about, that other views can be connected to.
open class HBarrier: HConstraintHelper {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_BARRIER }

  /// The side, with the values of `Barrier`.
  public enum Side: Int32, Sendable {
    case left = 0
    case right = 1
    case top = 2
    case bottom = 3
    case start = 5
    case end = 6
  }

  /// `Barrier.setType`.
  public var side: Side {
    get { Side(rawValue: node[HYDROID_VIEW_BARRIER_TYPE]) ?? .left }
    set { node[HYDROID_VIEW_BARRIER_TYPE] = newValue.rawValue }
  }

  /// Whether views that are gone count, which they do unless this is off.
  public var allowsGoneWidget: Bool {
    get { node[HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET] != 0 }
    set { node[HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET] = newValue ? 1 : 0 }
  }

  /// From the views to the line.
  public var margin: Int32 {
    get { node[HYDROID_VIEW_BARRIER_MARGIN] }
    set { node[HYDROID_VIEW_BARRIER_MARGIN] = newValue }
  }
}

/// `androidx.constraintlayout.helper.widget.Flow`: places the views it is about one after the other,
/// in one line or in as many as they need. Its padding is around them, and they get its visibility
/// when that is set.
open class HFlow: HConstraintHelper {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_FLOW }

  public typealias Orientation = HConstraintLayout.Orientation
  public typealias ChainStyle = HConstraintLayout.ChainStyle

  public enum WrapMode: Int32, Sendable {
    /// All in one line.
    case none = 0
    /// Each line is a chain.
    case chain = 1
    /// In rows and columns that are aligned.
    case aligned = 2
    /// As `chain`, but a line that is full counts anew for `maxElementsWrap`.
    case chainNew = 3
  }

  public enum HorizontalAlign: Int32, Sendable {
    case start = 0
    case end = 1
    case center = 2
  }

  public enum VerticalAlign: Int32, Sendable {
    case top = 0
    case bottom = 1
    case center = 2
    case baseline = 3
  }

  private func send(_ attr: hydroid_view_flow_attr, _ value: Int32) {
    hydroid_view_flow_set_int(node.handle, attr, value)
    node.forgetHeights()
  }

  private func send(_ attr: hydroid_view_flow_attr, _ value: Float) {
    hydroid_view_flow_set_float(node.handle, attr, value)
    node.forgetHeights()
  }

  /// The way the lines go.
  public var orientation: Orientation = .horizontal {
    didSet { send(HYDROID_VIEW_FLOW_ORIENTATION, orientation.rawValue) }
  }

  public var wrapMode: WrapMode = .none {
    didSet { send(HYDROID_VIEW_FLOW_WRAP_MODE, wrapMode.rawValue) }
  }

  /// The most views in a line. No limit for 0 and less.
  public var maxElementsWrap: Int32 = -1 {
    didSet { send(HYDROID_VIEW_FLOW_MAX_ELEMENTS_WRAP, maxElementsWrap) }
  }

  /// Between two views.
  public var horizontalGap: Int32 = 0 {
    didSet { send(HYDROID_VIEW_FLOW_HORIZONTAL_GAP, horizontalGap) }
  }

  public var verticalGap: Int32 = 0 {
    didSet { send(HYDROID_VIEW_FLOW_VERTICAL_GAP, verticalGap) }
  }

  /// Of the views of a column.
  public var horizontalAlign: HorizontalAlign = .center {
    didSet { send(HYDROID_VIEW_FLOW_HORIZONTAL_ALIGN, horizontalAlign.rawValue) }
  }

  /// Of the views of a row.
  public var verticalAlign: VerticalAlign = .center {
    didSet { send(HYDROID_VIEW_FLOW_VERTICAL_ALIGN, verticalAlign.rawValue) }
  }

  public var horizontalStyle: ChainStyle = .spread {
    didSet { send(HYDROID_VIEW_FLOW_HORIZONTAL_STYLE, horizontalStyle.rawValue) }
  }

  public var verticalStyle: ChainStyle = .spread {
    didSet { send(HYDROID_VIEW_FLOW_VERTICAL_STYLE, verticalStyle.rawValue) }
  }

  /// Of the first line, where that has another one.
  public var firstHorizontalStyle: ChainStyle? = nil {
    didSet { send(HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_STYLE, firstHorizontalStyle?.rawValue ?? -1) }
  }

  public var firstVerticalStyle: ChainStyle? = nil {
    didSet { send(HYDROID_VIEW_FLOW_FIRST_VERTICAL_STYLE, firstVerticalStyle?.rawValue ?? -1) }
  }

  /// Of the last line, where that has another one.
  public var lastHorizontalStyle: ChainStyle? = nil {
    didSet { send(HYDROID_VIEW_FLOW_LAST_HORIZONTAL_STYLE, lastHorizontalStyle?.rawValue ?? -1) }
  }

  public var lastVerticalStyle: ChainStyle? = nil {
    didSet { send(HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE, lastVerticalStyle?.rawValue ?? -1) }
  }

  public var horizontalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_HORIZONTAL_BIAS, horizontalBias) }
  }

  public var verticalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_VERTICAL_BIAS, verticalBias) }
  }

  /// For the `firstHorizontalStyle`.
  public var firstHorizontalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_BIAS, firstHorizontalBias) }
  }

  /// For the `firstVerticalStyle`.
  public var firstVerticalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_FIRST_VERTICAL_BIAS, firstVerticalBias) }
  }

  /// For the `lastHorizontalStyle`.
  public var lastHorizontalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_LAST_HORIZONTAL_BIAS, lastHorizontalBias) }
  }

  /// For the `lastVerticalStyle`.
  public var lastVerticalBias: Float = 0.5 {
    didSet { send(HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS, lastVerticalBias) }
  }
}
