import CHydroidView
import UIKit

/// `android.widget.TableLayout`: a column of `HTableRow`s, whose cells have the same widths in all of
/// them, and of other views, which are as wide as the table.
open class HTableLayout: HLinearLayout {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_TABLE_LAYOUT }

  /// Whether every column shrinks for the table to fit. As in Android it counts from the next layout
  /// on, and does not request one.
  public var isShrinkAllColumns: Bool {
    get { node[HYDROID_VIEW_TABLE_SHRINK_ALL] != 0 }
    set { node[HYDROID_VIEW_TABLE_SHRINK_ALL] = newValue ? 1 : 0 }
  }

  /// Whether every column stretches to fill the table. As in Android it counts from the next layout
  /// on, and does not request one.
  public var isStretchAllColumns: Bool {
    get { node[HYDROID_VIEW_TABLE_STRETCH_ALL] != 0 }
    set { node[HYDROID_VIEW_TABLE_STRETCH_ALL] = newValue ? 1 : 0 }
  }

  /// A collapsed column is gone.
  public func setColumnCollapsed(_ column: Int32, _ isCollapsed: Bool) {
    hydroid_view_table_set_column(node.handle, HYDROID_VIEW_TABLE_COLLAPSED, column, isCollapsed)
    node.forgetHeights()
  }

  public func isColumnCollapsed(_ column: Int32) -> Bool {
    hydroid_view_table_get_column(node.handle, HYDROID_VIEW_TABLE_COLLAPSED, column)
  }

  /// Lets a column be less wide than its cells for the table to fit.
  public func setColumnShrinkable(_ column: Int32, _ isShrinkable: Bool) {
    hydroid_view_table_set_column(node.handle, HYDROID_VIEW_TABLE_SHRINKABLE, column, isShrinkable)
    node.forgetHeights()
  }

  public func isColumnShrinkable(_ column: Int32) -> Bool {
    hydroid_view_table_get_column(node.handle, HYDROID_VIEW_TABLE_SHRINKABLE, column)
  }

  /// Lets a column be wider than its cells to fill the table.
  public func setColumnStretchable(_ column: Int32, _ isStretchable: Bool) {
    hydroid_view_table_set_column(
      node.handle, HYDROID_VIEW_TABLE_STRETCHABLE, column, isStretchable)
    node.forgetHeights()
  }

  public func isColumnStretchable(_ column: Int32) -> Bool {
    hydroid_view_table_get_column(node.handle, HYDROID_VIEW_TABLE_STRETCHABLE, column)
  }

  /// `TableLayout.LayoutParams`. The width is `matchParent`, whatever is asked for.
  open class LayoutParams: HLinearLayout.LayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_TABLE, width, height))
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_TABLE, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }
  }
}

/// `android.widget.TableRow`: the cells of a row of an `HTableLayout`.
open class HTableRow: HLinearLayout {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_TABLE_ROW }

  /// `TableRow.LayoutParams`.
  open class LayoutParams: HLinearLayout.LayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_TABLE_ROW, width, height))
    }

    /// As wide as the column and as high as the cell wants, in the column with this number.
    public convenience init(column: Int32) {
      self.init(width: LayoutParams.matchParent, height: LayoutParams.wrapContent)
      self.column = column
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_TABLE_ROW, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    /// The column of the cell, or -1 for the one after the cell before.
    public var column: Int32 {
      get { self[HYDROID_VIEW_PARAMS_COLUMN] }
      set { self[HYDROID_VIEW_PARAMS_COLUMN] = newValue }
    }

    /// How many columns the cell takes.
    public var span: Int32 {
      get { self[HYDROID_VIEW_PARAMS_SPAN] }
      set { self[HYDROID_VIEW_PARAMS_SPAN] = newValue }
    }
  }
}
