import CHydroidView
import UIKit
import XCTest

@testable import HydroidView

private let wrap = HViewGroup.LayoutParams.wrapContent

/// Whether each property is the one of the core that it is named after. What they do is compared
/// with Android by `HGoldenTests`, which also sets those that cannot be read from the core.
@MainActor
final class HPropertiesTests: XCTestCase {
  private typealias Params = HViewGroup.LayoutParams
  private typealias Path<Root, Value> = ReferenceWritableKeyPath<Root, Value>

  /// Sets a property that has another value until then, and compares what the core and the property
  /// have after it.
  private func check<Root, Value: Equatable, Raw: Equatable>(
    _ object: Root, _ path: Path<Root, Value>, _ value: Value, is raw: Raw, line: UInt,
    in core: () -> Raw
  ) {
    XCTAssertNotEqual(object[keyPath: path], value, line: line)
    XCTAssertNotEqual(core(), raw, line: line)
    object[keyPath: path] = value
    XCTAssertEqual(core(), raw, line: line)
    XCTAssertEqual(object[keyPath: path], value, line: line)
  }

  private func check<View: HView, Value: Equatable>(
    _ view: View, _ path: Path<View, Value>, _ value: Value, _ attr: hydroid_view_attr,
    _ raw: Int32, line: UInt = #line
  ) {
    check(view, path, value, is: raw, line: line) { view.node[attr] }
  }

  private func check<P: Params, Value: Equatable>(
    _ params: P, _ path: Path<P, Value>, _ value: Value, _ attr: hydroid_view_params_attr,
    _ raw: Int32, line: UInt = #line
  ) {
    check(params, path, value, is: raw, line: line) { params[attr] }
  }

  func testSetsTheOnesOfAView() {
    let view = HView()
    check(view, \.minimumWidth, 7, HYDROID_VIEW_MINIMUM_WIDTH, 7)
    check(view, \.minimumHeight, 8, HYDROID_VIEW_MINIMUM_HEIGHT, 8)
    check(view, \.viewId, 9, HYDROID_VIEW_ID, 9)
    check(view, \.visibility, .gone, HYDROID_VIEW_VISIBILITY, 8)
    check(view, \.layoutDirection, .rtl, HYDROID_VIEW_RAW_LAYOUT_DIRECTION, 1)
    view.setPadding(1, 2, 3, 4)
    XCTAssertEqual(
      [view.paddingLeft, view.paddingTop, view.paddingRight, view.paddingBottom], [1, 2, 3, 4])
  }

  func testSetsTheOnesOfLayouts() {
    check(HFrameLayout(), \.measureAllChildren, true, HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN, 1)

    let linear = HLinearLayout()
    linear.addSubview(UIView())
    linear.addSubview(UIView())
    check(linear, \.orientation, .vertical, HYDROID_VIEW_LINEAR_ORIENTATION, 1)
    check(linear, \.gravity, .center, HYDROID_VIEW_LINEAR_GRAVITY, 0x11)
    check(linear, \.isBaselineAligned, false, HYDROID_VIEW_LINEAR_BASELINE_ALIGNED, 0)
    check(
      linear, \.baselineAlignedChildIndex, 1, HYDROID_VIEW_LINEAR_BASELINE_ALIGNED_CHILD_INDEX, 1)
    check(
      linear, \.isMeasureWithLargestChildEnabled, true,
      HYDROID_VIEW_LINEAR_MEASURE_WITH_LARGEST_CHILD, 1)
    check(linear, \.weightSum, 2.5, is: 2.5, line: #line) {
      hydroid_view_get_float(linear.node.handle, HYDROID_VIEW_LINEAR_WEIGHT_SUM)
    }

    let relative = HRelativeLayout()
    check(relative, \.gravity, .center, HYDROID_VIEW_RELATIVE_GRAVITY, 0x11)
    check(relative, \.ignoreGravity, 7, HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY, 7)

    let grid = HGridLayout()
    check(grid, \.orientation, .vertical, HYDROID_VIEW_GRID_ORIENTATION, 1)
    check(grid, \.rowCount, 3, HYDROID_VIEW_GRID_ROW_COUNT, 3)
    check(grid, \.columnCount, 4, HYDROID_VIEW_GRID_COLUMN_COUNT, 4)
    check(grid, \.useDefaultMargins, true, HYDROID_VIEW_GRID_USE_DEFAULT_MARGINS, 1)
    check(grid, \.alignmentMode, .bounds, HYDROID_VIEW_GRID_ALIGNMENT_MODE, 0)
    check(grid, \.isRowOrderPreserved, false, HYDROID_VIEW_GRID_ROW_ORDER_PRESERVED, 0)
    check(grid, \.isColumnOrderPreserved, false, HYDROID_VIEW_GRID_COLUMN_ORDER_PRESERVED, 0)
  }

  func testSetsTheOnesOfATable() {
    let table = HTableLayout()
    check(table, \.isShrinkAllColumns, true, HYDROID_VIEW_TABLE_SHRINK_ALL, 1)
    check(table, \.isStretchAllColumns, true, HYDROID_VIEW_TABLE_STRETCH_ALL, 1)

    let columns = HTableLayout()
    columns.setColumnCollapsed(1, true)
    columns.setColumnShrinkable(2, true)
    columns.setColumnStretchable(3, true)
    for column in Int32(0)..<5 {
      let isSet = [
        HYDROID_VIEW_TABLE_COLLAPSED, HYDROID_VIEW_TABLE_SHRINKABLE, HYDROID_VIEW_TABLE_STRETCHABLE,
      ].map { hydroid_view_table_get_column(columns.node.handle, $0, column) }
      XCTAssertEqual(isSet, [column == 1, column == 2, column == 3])
      XCTAssertEqual(columns.isColumnCollapsed(column), isSet[0])
      XCTAssertEqual(columns.isColumnShrinkable(column), isSet[1])
      XCTAssertEqual(columns.isColumnStretchable(column), isSet[2])
    }
  }

  func testSetsTheOnesOfAConstraintLayoutAndItsHelpers() {
    let layout = HConstraintLayout()
    check(layout, \.minWidth, 5, HYDROID_VIEW_CONSTRAINT_MIN_WIDTH, 5)
    check(layout, \.minHeight, 6, HYDROID_VIEW_CONSTRAINT_MIN_HEIGHT, 6)
    check(layout, \.maxWidth, 7, HYDROID_VIEW_CONSTRAINT_MAX_WIDTH, 7)
    check(layout, \.maxHeight, 8, HYDROID_VIEW_CONSTRAINT_MAX_HEIGHT, 8)

    let placeholder = HPlaceholder()
    check(placeholder, \.contentId, 7, HYDROID_VIEW_PLACEHOLDER_CONTENT_ID, 7)
    check(placeholder, \.emptyVisibility, .gone, HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY, 8)

    let barrier = HBarrier()
    check(barrier, \.side, .end, HYDROID_VIEW_BARRIER_TYPE, 6)
    check(barrier, \.allowsGoneWidget, false, HYDROID_VIEW_BARRIER_ALLOWS_GONE_WIDGET, 0)
    check(barrier, \.margin, 7, HYDROID_VIEW_BARRIER_MARGIN, 7)
  }

  func testSetsTheOnesOfLayoutParams() {
    let plain = Params(width: wrap, height: wrap)
    check(plain, \.width, 7, HYDROID_VIEW_PARAMS_WIDTH, 7)
    check(plain, \.height, 8, HYDROID_VIEW_PARAMS_HEIGHT, 8)

    let margin = HViewGroup.MarginLayoutParams(width: wrap, height: wrap)
    check(margin, \.leftMargin, 1, HYDROID_VIEW_PARAMS_LEFT_MARGIN, 1)
    check(margin, \.topMargin, 2, HYDROID_VIEW_PARAMS_TOP_MARGIN, 2)
    check(margin, \.rightMargin, 3, HYDROID_VIEW_PARAMS_RIGHT_MARGIN, 3)
    check(margin, \.bottomMargin, 4, HYDROID_VIEW_PARAMS_BOTTOM_MARGIN, 4)
    margin.setMargins(5, 6, 7, 8)
    XCTAssertEqual(
      [margin.leftMargin, margin.topMargin, margin.rightMargin, margin.bottomMargin], [5, 6, 7, 8])
    let relative = HViewGroup.MarginLayoutParams(width: wrap, height: wrap)
    check(relative, \.marginStart, 5, HYDROID_VIEW_PARAMS_MARGIN_START, 5)
    check(relative, \.marginEnd, 6, HYDROID_VIEW_PARAMS_MARGIN_END, 6)

    check(
      HFrameLayout.LayoutParams(width: wrap, height: wrap), \.gravity, .center,
      HYDROID_VIEW_PARAMS_GRAVITY, 0x11)

    let linear = HLinearLayout.LayoutParams(width: wrap, height: wrap)
    check(linear, \.gravity, .center, HYDROID_VIEW_PARAMS_GRAVITY, 0x11)
    check(linear, \.weight, 2.5, is: 2.5, line: #line) {
      hydroid_view_params_get_float(linear.handle, HYDROID_VIEW_PARAMS_WEIGHT)
    }

    let cell = HTableRow.LayoutParams(width: wrap, height: wrap)
    check(cell, \.column, 2, HYDROID_VIEW_PARAMS_COLUMN, 2)
    check(cell, \.span, 3, HYDROID_VIEW_PARAMS_SPAN, 3)
  }

  func testSetsTheRulesOfARelativeLayout() {
    let params = HRelativeLayout.LayoutParams(width: wrap, height: wrap)
    check(params, \.alignWithParent, true, HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT, 1)
    for rule in HRelativeLayout.Rule.allCases {
      params.addRule(rule)
      XCTAssertEqual(hydroid_view_params_get_rule(params.handle, rule.rawValue), -1)
      params.addRule(rule, 7)
      XCTAssertEqual(hydroid_view_params_get_rule(params.handle, rule.rawValue), 7)
      XCTAssertEqual(params.getRule(rule), 7)
      params.removeRule(rule)
      XCTAssertEqual(hydroid_view_params_get_rule(params.handle, rule.rawValue), 0)
    }
  }

  func testSetsTheSpecsOfAGrid() {
    let row = HGridLayout.Spec(1, size: 2, alignment: .trailing, weight: 0.5)
    let column = HGridLayout.Spec(3, size: 4, alignment: .right, weight: 1.5)
    let params = HGridLayout.LayoutParams(row, column)
    func spec(isColumn: Bool) -> [Float] {
      let spec = hydroid_view_params_get_grid_spec(params.handle, isColumn)
      return [Float(spec.start), Float(spec.size), Float(spec.alignment), spec.weight]
    }
    XCTAssertEqual(spec(isColumn: false), [1, 2, 2, 0.5])
    XCTAssertEqual(spec(isColumn: true), [3, 4, 4, 1.5])
    XCTAssertEqual(params.rowSpec, row)
    XCTAssertEqual(params.columnSpec, column)
    params.setGravity(.center)
    XCTAssertEqual(params.rowSpec.alignment, .center)
    XCTAssertEqual(params.columnSpec.alignment, .center)
  }

  func testSetsTheOnesOfConstraintLayoutParams() {
    typealias Constraint = HConstraintLayout.LayoutParams
    let params = Constraint(width: wrap, height: wrap)
    func check<Value: Equatable>(
      _ path: Path<Constraint, Value>, _ value: Value, _ attr: hydroid_view_constraint_attr,
      _ raw: Int32, line: UInt = #line
    ) {
      self.check(params, path, value, is: raw, line: line) {
        hydroid_view_params_get_constraint(params.handle, attr)
      }
    }
    func check<Value: Equatable>(
      _ path: Path<Constraint, Value>, _ value: Value, _ attr: hydroid_view_constraint_attr,
      float raw: Float, line: UInt = #line
    ) {
      self.check(params, path, value, is: raw, line: line) {
        hydroid_view_params_get_constraint_float(params.handle, attr)
      }
    }

    check(\.leftToLeft, 11, HYDROID_VIEW_CONSTRAINT_LEFT_TO_LEFT, 11)
    check(\.leftToRight, 12, HYDROID_VIEW_CONSTRAINT_LEFT_TO_RIGHT, 12)
    check(\.rightToLeft, 13, HYDROID_VIEW_CONSTRAINT_RIGHT_TO_LEFT, 13)
    check(\.rightToRight, 14, HYDROID_VIEW_CONSTRAINT_RIGHT_TO_RIGHT, 14)
    check(\.startToStart, 15, HYDROID_VIEW_CONSTRAINT_START_TO_START, 15)
    check(\.startToEnd, 16, HYDROID_VIEW_CONSTRAINT_START_TO_END, 16)
    check(\.endToStart, 17, HYDROID_VIEW_CONSTRAINT_END_TO_START, 17)
    check(\.endToEnd, 18, HYDROID_VIEW_CONSTRAINT_END_TO_END, 18)
    check(\.topToTop, 19, HYDROID_VIEW_CONSTRAINT_TOP_TO_TOP, 19)
    check(\.topToBottom, 20, HYDROID_VIEW_CONSTRAINT_TOP_TO_BOTTOM, 20)
    check(\.bottomToTop, 21, HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_TOP, 21)
    check(\.bottomToBottom, 22, HYDROID_VIEW_CONSTRAINT_BOTTOM_TO_BOTTOM, 22)
    check(\.baselineToBaseline, 23, HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BASELINE, 23)
    check(\.baselineToTop, 24, HYDROID_VIEW_CONSTRAINT_BASELINE_TO_TOP, 24)
    check(\.baselineToBottom, 25, HYDROID_VIEW_CONSTRAINT_BASELINE_TO_BOTTOM, 25)
    check(\.circleConstraint, 26, HYDROID_VIEW_CONSTRAINT_CIRCLE, 26)
    check(\.circleRadius, 27, HYDROID_VIEW_CONSTRAINT_CIRCLE_RADIUS, 27)
    check(\.circleAngle, 28.5, HYDROID_VIEW_CONSTRAINT_CIRCLE_ANGLE, float: 28.5)

    check(\.baselineMargin, 31, HYDROID_VIEW_CONSTRAINT_BASELINE_MARGIN, 31)
    check(\.goneLeftMargin, 32, HYDROID_VIEW_CONSTRAINT_GONE_LEFT_MARGIN, 32)
    check(\.goneTopMargin, 33, HYDROID_VIEW_CONSTRAINT_GONE_TOP_MARGIN, 33)
    check(\.goneRightMargin, 34, HYDROID_VIEW_CONSTRAINT_GONE_RIGHT_MARGIN, 34)
    check(\.goneBottomMargin, 35, HYDROID_VIEW_CONSTRAINT_GONE_BOTTOM_MARGIN, 35)
    check(\.goneStartMargin, 36, HYDROID_VIEW_CONSTRAINT_GONE_START_MARGIN, 36)
    check(\.goneEndMargin, 37, HYDROID_VIEW_CONSTRAINT_GONE_END_MARGIN, 37)
    check(\.goneBaselineMargin, 38, HYDROID_VIEW_CONSTRAINT_GONE_BASELINE_MARGIN, 38)

    check(\.horizontalBias, 0.25, HYDROID_VIEW_CONSTRAINT_HORIZONTAL_BIAS, float: 0.25)
    check(\.verticalBias, 0.75, HYDROID_VIEW_CONSTRAINT_VERTICAL_BIAS, float: 0.75)
    check(\.horizontalChainStyle, .packed, HYDROID_VIEW_CONSTRAINT_HORIZONTAL_CHAIN_STYLE, 2)
    check(\.verticalChainStyle, .spreadInside, HYDROID_VIEW_CONSTRAINT_VERTICAL_CHAIN_STYLE, 1)
    check(\.horizontalWeight, 1.5, HYDROID_VIEW_CONSTRAINT_HORIZONTAL_WEIGHT, float: 1.5)
    check(\.verticalWeight, 2.5, HYDROID_VIEW_CONSTRAINT_VERTICAL_WEIGHT, float: 2.5)

    check(\.matchConstraintDefaultWidth, .wrap, HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_WIDTH, 1)
    check(\.matchConstraintDefaultHeight, .percent, HYDROID_VIEW_CONSTRAINT_MATCH_DEFAULT_HEIGHT, 2)
    check(\.matchConstraintMinWidth, 41, HYDROID_VIEW_CONSTRAINT_MATCH_MIN_WIDTH, 41)
    check(\.matchConstraintMinHeight, 42, HYDROID_VIEW_CONSTRAINT_MATCH_MIN_HEIGHT, 42)
    check(\.matchConstraintMaxWidth, 43, HYDROID_VIEW_CONSTRAINT_MATCH_MAX_WIDTH, 43)
    check(\.matchConstraintMaxHeight, 44, HYDROID_VIEW_CONSTRAINT_MATCH_MAX_HEIGHT, 44)
    check(
      \.matchConstraintPercentWidth, 0.25, HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_WIDTH,
      float: 0.25)
    check(
      \.matchConstraintPercentHeight, 0.75, HYDROID_VIEW_CONSTRAINT_MATCH_PERCENT_HEIGHT,
      float: 0.75)
    check(\.constrainedWidth, true, HYDROID_VIEW_CONSTRAINT_CONSTRAINED_WIDTH, 1)
    check(\.constrainedHeight, true, HYDROID_VIEW_CONSTRAINT_CONSTRAINED_HEIGHT, 1)
    check(\.wrapBehaviorInParent, .skipped, HYDROID_VIEW_CONSTRAINT_WRAP_BEHAVIOR_IN_PARENT, 3)

    check(\.guidePercent, 0.25, HYDROID_VIEW_CONSTRAINT_GUIDE_PERCENT, float: 0.25)
    check(\.guideBegin, 51, HYDROID_VIEW_CONSTRAINT_GUIDE_BEGIN, 51)
    check(\.guideEnd, 52, HYDROID_VIEW_CONSTRAINT_GUIDE_END, 52)
    check(\.orientation, .vertical, HYDROID_VIEW_CONSTRAINT_ORIENTATION, 1)
    check(\.guidelineUseRtl, false, HYDROID_VIEW_CONSTRAINT_GUIDELINE_USE_RTL, 0)

    params.dimensionRatio = "W,16:9"
    XCTAssertEqual(
      String(cString: hydroid_view_params_get_dimension_ratio(params.handle)), "W,16:9")
    XCTAssertEqual(params.dimensionRatio, "W,16:9")
  }
}
