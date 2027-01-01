import CHydroidView
import UIKit

/// `android.widget.GridLayout`: the subviews in the cells of a grid, whose rows and columns are as
/// large as what is in them.
open class HGridLayout: HViewGroup {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_GRID_LAYOUT }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    updateDefaultGap()
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    updateDefaultGap()
  }

  /// The space Android has between the views of a grid with default margins.
  private func updateDefaultGap() {
    node[HYDROID_VIEW_GRID_DEFAULT_GAP] = Int32((8 * pixelScale).rounded())
  }

  open override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    updateDefaultGap()
  }

  public enum Orientation: Int32, Sendable {
    case horizontal = 0
    case vertical = 1
  }

  /// Whether subviews without a cell of their own fill the rows one by one, or the columns.
  public var orientation: Orientation {
    get { Orientation(rawValue: node[HYDROID_VIEW_GRID_ORIENTATION]) ?? .horizontal }
    set { node[HYDROID_VIEW_GRID_ORIENTATION] = newValue.rawValue }
  }

  /// For `rowCount` and `columnCount`: as many as the subviews need.
  public static let undefined = Int32.min

  /// How many rows there are, for a grid that fills its columns one by one.
  public var rowCount: Int32 {
    get { node[HYDROID_VIEW_GRID_ROW_COUNT] }
    set { node[HYDROID_VIEW_GRID_ROW_COUNT] = newValue }
  }

  /// How many columns there are, for a grid that fills its rows one by one.
  public var columnCount: Int32 {
    get { node[HYDROID_VIEW_GRID_COLUMN_COUNT] }
    set { node[HYDROID_VIEW_GRID_COLUMN_COUNT] = newValue }
  }

  /// Whether a subview has margins where its params do not say.
  public var useDefaultMargins: Bool {
    get { node[HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS] != 0 }
    set { node[HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS] = newValue ? 1 : 0 }
  }

  /// What the alignments line up.
  public enum AlignmentMode: Int32, Sendable {
    case bounds = 0
    /// The subviews with their margins.
    case margins = 1
  }

  public var alignmentMode: AlignmentMode {
    get { AlignmentMode(rawValue: node[HYDROID_VIEW_GRID_ALIGNMENT_MODE]) ?? .margins }
    set { node[HYDROID_VIEW_GRID_ALIGNMENT_MODE] = newValue.rawValue }
  }

  /// Whether a row starts no higher than the one before it.
  public var isRowOrderPreserved: Bool {
    get { node[HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED] != 0 }
    set { node[HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED] = newValue ? 1 : 0 }
  }

  /// Whether a column starts no further left than the one before it.
  public var isColumnOrderPreserved: Bool {
    get { node[HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED] != 0 }
    set { node[HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED] = newValue ? 1 : 0 }
  }

  /// Where a view goes in its cells.
  public enum Alignment: Int32, Sendable {
    /// At the start of a column and on the baseline of a row. A view with a weight fills its cells.
    case undefined = 0
    case leading = 1
    case trailing = 2
    /// For columns.
    case left = 3
    /// For columns.
    case right = 4
    case center = 5
    /// For rows.
    case baseline = 6
    case fill = 7

    public static let top = Alignment.leading
    public static let bottom = Alignment.trailing
    public static let start = Alignment.leading
    public static let end = Alignment.trailing
  }

  /// `GridLayout.Spec`: the rows or the columns of a subview.
  public struct Spec: Equatable, Sendable {
    /// The first of them, or nil for those after the subview before.
    public var start: Int32?
    /// How many there are.
    public var size: Int32
    public var alignment: Alignment
    /// The share of the view in the room that is left.
    public var weight: Float

    public init(
      _ start: Int32? = nil, size: Int32 = 1, alignment: Alignment = .undefined, weight: Float = 0
    ) {
      self.start = start
      self.size = size
      self.alignment = alignment
      self.weight = weight
    }

    fileprivate init(_ spec: hydroid_view_grid_spec) {
      self.init(
        spec.start == .min ? nil : spec.start, size: spec.size,
        alignment: Alignment(rawValue: spec.alignment) ?? .undefined, weight: spec.weight)
    }

    fileprivate var core: hydroid_view_grid_spec {
      hydroid_view_grid_spec(
        start: start ?? .min, size: size, alignment: alignment.rawValue, weight: weight)
    }
  }

  /// `GridLayout.LayoutParams`.
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_GRID, width, height))
    }

    /// As large as the view itself wants.
    public convenience init(_ rowSpec: Spec, _ columnSpec: Spec) {
      self.init(width: LayoutParams.wrapContent, height: LayoutParams.wrapContent)
      self.rowSpec = rowSpec
      self.columnSpec = columnSpec
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_GRID, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    public var rowSpec: Spec {
      get { Spec(hydroid_view_params_get_grid_spec(handle, false)) }
      set { hydroid_view_params_set_grid_spec(handle, false, newValue.core) }
    }

    public var columnSpec: Spec {
      get { Spec(hydroid_view_params_get_grid_spec(handle, true)) }
      set { hydroid_view_params_set_grid_spec(handle, true, newValue.core) }
    }

    /// Sets the alignments of both specs.
    public func setGravity(_ gravity: HGravity) {
      self[HYDROID_VIEW_PARAMS_GRAVITY] = gravity.rawValue
    }
  }
}
