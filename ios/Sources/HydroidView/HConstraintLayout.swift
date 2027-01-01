import CHydroidView
import UIKit

/// `androidx.constraintlayout.widget.ConstraintLayout`: each subview says what its sides are
/// connected to, which is a side of the layout or of another subview. Those are known by their
/// `viewId`. These are not the constraints of UIKit, and the layout does not need any.
open class HConstraintLayout: HViewGroup {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT }

  /// The least width of the layout with its padding. `minimumWidth` has no effect here, as in
  /// Android, and `minimumHeight` neither.
  public var minWidth: Int32 {
    get { node[HYDROID_VIEW_CONSTRAINT_MIN_WIDTH] }
    set { node[HYDROID_VIEW_CONSTRAINT_MIN_WIDTH] = newValue }
  }

  public var minHeight: Int32 {
    get { node[HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT] }
    set { node[HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT] = newValue }
  }

  public var maxWidth: Int32 {
    get { node[HYDROID_VIEW_CONSTRAINT_MAX_WIDTH] }
    set { node[HYDROID_VIEW_CONSTRAINT_MAX_WIDTH] = newValue }
  }

  public var maxHeight: Int32 {
    get { node[HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT] }
    set { node[HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT] = newValue }
  }

  /// Of a line: a vertical one has a horizontal position.
  public enum Orientation: Int32, Sendable {
    case horizontal = 0
    case vertical = 1
  }

  /// Where the views of a chain are.
  public enum ChainStyle: Int32, Sendable {
    /// With the same space before, between and after them.
    case spread = 0
    /// With the same space between them, and none before and after.
    case spreadInside = 1
    /// Together.
    case packed = 2
  }

  /// How large a subview of size `matchConstraint` is.
  public enum MatchConstraint: Int32, Sendable {
    /// What its connections leave.
    case spread = 0
    /// As large as it wants, but no more than its connections leave.
    case wrap = 1
    /// A part of the layout.
    case percent = 2
  }

  /// In which directions a subview counts for the size of a layout that wraps its content.
  public enum WrapBehavior: Int32, Sendable {
    case included = 0
    case horizontalOnly = 1
    case verticalOnly = 2
    case skipped = 3
  }

  /// `ConstraintLayout.LayoutParams`.
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    /// A width or a height: what the connections leave.
    public static let matchConstraint: Int32 = 0
    /// The layout, as what a side is connected to.
    public static let parentId: Int32 = 0

    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_CONSTRAINT, width, height))
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_CONSTRAINT, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    private subscript(attr: hydroid_view_constraint_attr) -> Int32 {
      get { hydroid_view_params_get_constraint(handle, attr) }
      set { hydroid_view_params_set_constraint(handle, attr, newValue) }
    }

    /// For what has a value that says it is not set.
    private subscript(attr: hydroid_view_constraint_attr, unset: Int32) -> Int32? {
      get { self[attr] == unset ? nil : self[attr] }
      set { self[attr] = newValue ?? unset }
    }

    private subscript(float attr: hydroid_view_constraint_attr) -> Float {
      get { hydroid_view_params_get_constraint_float(handle, attr) }
      set { hydroid_view_params_set_constraint_float(handle, attr, newValue) }
    }

    /// For what is not set as -1.
    private subscript(optional attr: hydroid_view_constraint_attr) -> Float? {
      get { self[float: attr] == -1 ? nil : self[float: attr] }
      set { self[float: attr] = newValue ?? -1 }
    }

    // MARK: Connections
    //
    // Each is the `viewId` of another subview, `parentId`, or `HView.noId`. One of the start or the end
    // takes the place of all those of the left and the right.

    public var leftToLeft: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT] }
      set { self[HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT] = newValue }
    }

    public var leftToRight: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT] }
      set { self[HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT] = newValue }
    }

    public var rightToLeft: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_RIGHT_TO_LEFT] }
      set { self[HYDROID_VIEW_CONSTRAINT_RIGHT_TO_LEFT] = newValue }
    }

    public var rightToRight: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_RIGHT_TO_RIGHT] }
      set { self[HYDROID_VIEW_CONSTRAINT_RIGHT_TO_RIGHT] = newValue }
    }

    public var startToStart: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_START_TO_START] }
      set { self[HYDROID_VIEW_CONSTRAINT_START_TO_START] = newValue }
    }

    public var startToEnd: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_START_TO_END] }
      set { self[HYDROID_VIEW_CONSTRAINT_START_TO_END] = newValue }
    }

    public var endToStart: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_END_TO_START] }
      set { self[HYDROID_VIEW_CONSTRAINT_END_TO_START] = newValue }
    }

    public var endToEnd: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_END_TO_END] }
      set { self[HYDROID_VIEW_CONSTRAINT_END_TO_END] = newValue }
    }

    public var topToTop: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP] }
      set { self[HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP] = newValue }
    }

    public var topToBottom: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM] }
      set { self[HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM] = newValue }
    }

    public var bottomToTop: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_TOP] }
      set { self[HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_TOP] = newValue }
    }

    public var bottomToBottom: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_BOTTOM] }
      set { self[HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_BOTTOM] = newValue }
    }

    /// To another subview, and instead of the top and the bottom.
    public var baselineToBaseline: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BASELINE] }
      set { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BASELINE] = newValue }
    }

    public var baselineToTop: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_TOP] }
      set { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_TOP] = newValue }
    }

    public var baselineToBottom: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BOTTOM] }
      set { self[HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BOTTOM] = newValue }
    }

    /// Puts the center of the view `circleRadius` away from that of another one, at `circleAngle`.
    public var circleConstraint: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_CIRCLE] }
      set { self[HYDROID_VIEW_CONSTRAINT_CIRCLE] = newValue }
    }

    public var circleRadius: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS] }
      set { self[HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS] = newValue }
    }

    /// In degrees, clockwise from the top.
    public var circleAngle: Float {
      get { self[float: HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE] }
      set { self[float: HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE] = newValue }
    }

    // MARK: Margins

    public var baselineMargin: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN] }
      set { self[HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN] = newValue }
    }

    /// The margin to a view that is gone, where that is not the same.
    public var goneLeftMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN, .min] = newValue }
    }

    public var goneTopMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_TOP_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_TOP_MARGIN, .min] = newValue }
    }

    public var goneRightMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_RIGHT_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_RIGHT_MARGIN, .min] = newValue }
    }

    public var goneBottomMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_BOTTOM_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_BOTTOM_MARGIN, .min] = newValue }
    }

    public var goneStartMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_START_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_START_MARGIN, .min] = newValue }
    }

    public var goneEndMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_END_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_END_MARGIN, .min] = newValue }
    }

    public var goneBaselineMargin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN, .min] }
      set { self[HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN, .min] = newValue }
    }

    // MARK: Position

    /// Where between two connections, from 0 to 1.
    public var horizontalBias: Float {
      get { self[float: HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS] }
      set { self[float: HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS] = newValue }
    }

    public var verticalBias: Float {
      get { self[float: HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS] }
      set { self[float: HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS] = newValue }
    }

    /// Views that are connected to each other both ways are a chain, which has the style of its first.
    public var horizontalChainStyle: ChainStyle {
      get { ChainStyle(rawValue: self[HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE]) ?? .spread }
      set { self[HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE] = newValue.rawValue }
    }

    public var verticalChainStyle: ChainStyle {
      get { ChainStyle(rawValue: self[HYDROID_VIEW_CONSTRAINT_VERTICAL_CHAIN_STYLE]) ?? .spread }
      set { self[HYDROID_VIEW_CONSTRAINT_VERTICAL_CHAIN_STYLE] = newValue.rawValue }
    }

    /// How much of the space of a chain a view of size `matchConstraint` gets, next to the others.
    public var horizontalWeight: Float? {
      get { self[optional: HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT] }
      set { self[optional: HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT] = newValue }
    }

    public var verticalWeight: Float? {
      get { self[optional: HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT] }
      set { self[optional: HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT] = newValue }
    }

    // MARK: Size

    /// The width and the height, as "16:9". "W,16:9" and "H,16:9" say which one goes by the other.
    public var dimensionRatio: String? {
      get {
        let ratio = String(cString: hydroid_view_params_get_dimension_ratio(handle))
        return ratio.isEmpty ? nil : ratio
      }
      set { hydroid_view_params_set_dimension_ratio(handle, newValue ?? "") }
    }

    /// For a size of `matchConstraint`, as the ones below.
    public var matchConstraintDefaultWidth: MatchConstraint {
      get {
        MatchConstraint(rawValue: self[HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_WIDTH]) ?? .spread
      }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_WIDTH] = newValue.rawValue }
    }

    public var matchConstraintDefaultHeight: MatchConstraint {
      get {
        MatchConstraint(rawValue: self[HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_HEIGHT]) ?? .spread
      }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_HEIGHT] = newValue.rawValue }
    }

    /// No limit for 0, or `wrapContent`.
    public var matchConstraintMinWidth: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_MATCH_MIN_WIDTH] }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_MIN_WIDTH] = newValue }
    }

    public var matchConstraintMinHeight: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_MATCH_MIN_HEIGHT] }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_MIN_HEIGHT] = newValue }
    }

    public var matchConstraintMaxWidth: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_MATCH_MAX_WIDTH] }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_MAX_WIDTH] = newValue }
    }

    public var matchConstraintMaxHeight: Int32 {
      get { self[HYDROID_VIEW_CONSTRAINT_MATCH_MAX_HEIGHT] }
      set { self[HYDROID_VIEW_CONSTRAINT_MATCH_MAX_HEIGHT] = newValue }
    }

    /// From 0 to 1.
    public var matchConstraintPercentWidth: Float {
      get { self[float: HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH] }
      set { self[float: HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH] = newValue }
    }

    public var matchConstraintPercentHeight: Float {
      get { self[float: HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT] }
      set { self[float: HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT] = newValue }
    }

    /// Whether the connections limit a size of `wrapContent`.
    public var constrainedWidth: Bool {
      get { self[HYDROID_VIEW_CONSTRAINT_CONSTRAINED_WIDTH] != 0 }
      set { self[HYDROID_VIEW_CONSTRAINT_CONSTRAINED_WIDTH] = newValue ? 1 : 0 }
    }

    public var constrainedHeight: Bool {
      get { self[HYDROID_VIEW_CONSTRAINT_CONSTRAINED_HEIGHT] != 0 }
      set { self[HYDROID_VIEW_CONSTRAINT_CONSTRAINED_HEIGHT] = newValue ? 1 : 0 }
    }

    public var wrapBehaviorInParent: WrapBehavior {
      get {
        WrapBehavior(rawValue: self[HYDROID_VIEW_CONSTRAINT_WRAP_BEHAVIOR_IN_PARENT]) ?? .included
      }
      set { self[HYDROID_VIEW_CONSTRAINT_WRAP_BEHAVIOR_IN_PARENT] = newValue.rawValue }
    }

    // MARK: Guidelines
    //
    // Any of the first three makes a line of the view (see `HGuideline`), which needs an `orientation`.

    /// Where the line is, as a part of the layout.
    public var guidePercent: Float? {
      get { self[optional: HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT] }
      set { self[optional: HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT] = newValue }
    }

    /// From the start or the top.
    public var guideBegin: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GUIDE_BEGIN, -1] }
      set { self[HYDROID_VIEW_CONSTRAINT_GUIDE_BEGIN, -1] = newValue }
    }

    /// From the end or the bottom.
    public var guideEnd: Int32? {
      get { self[HYDROID_VIEW_CONSTRAINT_GUIDE_END, -1] }
      set { self[HYDROID_VIEW_CONSTRAINT_GUIDE_END, -1] = newValue }
    }

    public var orientation: Orientation? {
      get { Orientation(rawValue: self[HYDROID_VIEW_CONSTRAINT_ORIENTATION]) }
      set { self[HYDROID_VIEW_CONSTRAINT_ORIENTATION] = newValue?.rawValue ?? -1 }
    }

    /// Whether the start is on the right in a layout that goes from right to left.
    public var guidelineUseRtl: Bool {
      get { self[HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL] != 0 }
      set { self[HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL] = newValue ? 1 : 0 }
    }
  }
}
