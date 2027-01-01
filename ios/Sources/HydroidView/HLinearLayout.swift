import CHydroidView
import UIKit

/// `android.widget.LinearLayout`: the subviews in a row or a column.
open class HLinearLayout: HViewGroup {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_LINEAR_LAYOUT }

  public enum Orientation: Int32, Sendable {
    case horizontal = 0
    case vertical = 1
  }

  public convenience init(_ orientation: Orientation) {
    self.init(frame: .zero)
    self.orientation = orientation
  }

  public var orientation: Orientation {
    get { Orientation(rawValue: node[HYDROID_VIEW_LINEAR_ORIENTATION]) ?? .horizontal }
    set { node[HYDROID_VIEW_LINEAR_ORIENTATION] = newValue.rawValue }
  }

  /// Where the subviews go, all of them along the layout and each of them across it.
  public var gravity: HGravity {
    get { HGravity(rawValue: node[HYDROID_VIEW_LINEAR_GRAVITY]) }
    set { node[HYDROID_VIEW_LINEAR_GRAVITY] = newValue.rawValue }
  }

  /// What the weights are shares of. The sum of them where it is not above 0.
  public var weightSum: Float {
    get { hydroid_view_get_float(node.handle, HYDROID_VIEW_LINEAR_WEIGHT_SUM) }
    set {
      hydroid_view_set_float(node.handle, HYDROID_VIEW_LINEAR_WEIGHT_SUM, newValue)
      node.forgetHeights()
    }
  }

  /// Whether a row puts the texts of its subviews on one line.
  public var isBaselineAligned: Bool {
    get { node[HYDROID_VIEW_LINEAR_BASELINE_ALIGNED] != 0 }
    set { node[HYDROID_VIEW_LINEAR_BASELINE_ALIGNED] = newValue ? 1 : 0 }
  }

  /// The index of the subview whose baseline is that of the layout, or -1 for none. The subview has
  /// to be there already.
  public var baselineAlignedChildIndex: Int32 {
    get { node[HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX] }
    set { node[HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX] = newValue }
  }

  /// Whether those with a weight are all at least as large as the largest of them.
  public var isMeasureWithLargestChildEnabled: Bool {
    get { node[HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD] != 0 }
    set { node[HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD] = newValue ? 1 : 0 }
  }

  /// `LinearLayout.LayoutParams`.
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_LINEAR, width, height))
    }

    public convenience init(width: Int32, height: Int32, weight: Float) {
      self.init(width: width, height: height)
      self.weight = weight
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_LINEAR, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    /// The share of the view in the room that is left.
    public var weight: Float {
      get { hydroid_view_params_get_float(handle, HYDROID_VIEW_PARAMS_WEIGHT) }
      set { hydroid_view_params_set_float(handle, HYDROID_VIEW_PARAMS_WEIGHT, newValue) }
    }

    /// Where the view goes across the layout. That of the layout where it is `unspecified`.
    public var gravity: HGravity {
      get { HGravity(rawValue: self[HYDROID_VIEW_PARAMS_GRAVITY]) }
      set { self[HYDROID_VIEW_PARAMS_GRAVITY] = newValue.rawValue }
    }
  }
}
