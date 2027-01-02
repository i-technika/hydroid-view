import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent

/// A view whose content has a width that changes, in pixels.
private class ContentView: HView {
  var contentWidth: Int32 = 40

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    setMeasuredDimension(widthSpec.mode == .exactly ? widthSpec.size : contentWidth, 10)
  }
}

@MainActor
final class HLayoutsTests: XCTestCase {
  private let scale = UIView().pixelScale

  /// A view of UIKit that keeps the size it has, in pixels.
  private func box(_ width: CGFloat, _ height: CGFloat) -> HView {
    HNativeView(UIView(frame: CGRect(x: 0, y: 0, width: width / scale, height: height / scale)))
  }

  private func setSize(_ view: UIView, _ width: CGFloat, _ height: CGFloat) {
    view.frame = CGRect(x: 0, y: 0, width: width / scale, height: height / scale)
  }

  private func assertFrame(
    _ view: UIView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let frame = view.frame
    let actual = [frame.minX, frame.minY, frame.width, frame.height].map { $0 * scale }
    for (actual, expected) in zip(actual, [x, y, width, height]) {
      XCTAssertEqual(actual, expected, accuracy: 0.01, "\(frame)", file: file, line: line)
    }
  }

  func testKeepsTheStartMarginAsAllFourAreSet() {
    let row = HLinearLayout(.horizontal)
    let box = HView()
    let params = HLinearLayout.LayoutParams(width: 10, height: 10)
    params.marginStart = 20
    row.addView(box, params)
    params.setMargins(1, 2, 3, 4)
    box.layoutParams = params
    XCTAssertEqual(params.leftMargin, 20)
    XCTAssertEqual(params.topMargin, 2)
    XCTAssertEqual(params.rightMargin, 0)
    XCTAssertEqual(params.bottomMargin, 4)
  }

  func testHasNoBaselineChildWithMinusOne() {
    let column = HLinearLayout(.vertical)
    column.addSubview(box(10, 10))
    column.baselineAlignedChildIndex = 0
    XCTAssertEqual(column.baselineAlignedChildIndex, 0)
    column.baselineAlignedChildIndex = -1
    XCTAssertEqual(column.baselineAlignedChildIndex, -1)
  }

  // MARK: - HRelativeLayout

  func testLaysOutByRules() {
    let layout = HRelativeLayout()
    setSize(layout, 300, 300)
    let title = box(100, 20)
    let icon = box(30, 30)
    title.viewId = HView.generateViewId()
    let atEnd = HRelativeLayout.LayoutParams(width: wrap, height: wrap)
    atEnd.addRule(.alignParentEnd)
    let below = HRelativeLayout.LayoutParams(width: wrap, height: wrap)
    below.addRule(.below, title.viewId)
    below.addRule(.alignLeft, title.viewId)
    layout.addView(icon, below)
    layout.addView(title, atEnd)
    layout.layoutIfNeeded()
    assertFrame(title, 200, 0, 100, 20)
    assertFrame(icon, 200, 20, 30, 30)

    XCTAssertEqual(below.getRule(.below), title.viewId)
    // The layout has resolved the end, as Android does.
    XCTAssertEqual(atEnd.getRule(.alignParentEnd), 0)
    XCTAssertEqual(atEnd.getRule(.alignParentRight), -1)
    below.removeRule(.alignLeft)
    XCTAssertEqual(below.getRule(.alignLeft), 0)
    icon.layoutParams = below
    layout.layoutIfNeeded()
    assertFrame(icon, 0, 20, 30, 30)
  }

  func testHasTheRulesOfTheCore() {
    let params = HRelativeLayout.LayoutParams(width: 1, height: 1)
    for rule in HRelativeLayout.Rule.allCases {
      XCTAssertEqual(params.getRule(rule), 0)
      params.addRule(rule, 7)
      XCTAssertEqual(params.getRule(rule), 7)
    }
  }

  func testFindsViewsById() {
    let layout = HFrameLayout()
    let card = UIView()
    let label = HNativeView(UILabel())
    label.viewId = 12
    card.addSubview(label)
    let wrapper = HNativeView(card)
    layout.addSubview(wrapper)
    XCTAssertTrue(layout.findViewById(12) === label)
    XCTAssertNil(layout.findViewById(13))
    XCTAssertNil(layout.findViewById(HView.noId))
    XCTAssertEqual(wrapper.viewId, HView.noId)
    XCTAssertNotEqual(HView.generateViewId(), HView.generateViewId())
  }

  // MARK: - HTableLayout

  func testHearsOfACellThatChangesAfterSizeThatFits() {
    let table = HTableLayout()
    table.setColumnStretchable(0, true)
    let row = HTableRow()
    let first = ContentView()
    let second = ContentView()
    row.addSubview(first)
    row.addSubview(second)
    table.addSubview(row)
    setSize(table, 300, 100)
    table.layoutIfNeeded()
    XCTAssertEqual(second.frame.width * scale, 40, accuracy: 0.01)

    let size = table.sizeThatFits(CGSize(width: 250 / scale, height: 1000 / scale))
    second.contentWidth = 80
    second.requestLayout()
    table.frame.size = size
    table.layoutIfNeeded()
    XCTAssertEqual(second.frame.width * scale, 80, accuracy: 0.01)
  }

  func testLaysOutATable() throws {
    let table = HTableLayout()
    setSize(table, 200, 100)
    let cells = [[box(20, 10), box(30, 10)], [box(50, 20), box(10, 20)]]
    let rows = cells.map { cells -> HTableRow in
      let row = HTableRow()
      cells.forEach(row.addSubview)
      table.addSubview(row)
      return row
    }
    table.setColumnStretchable(1, true)
    table.layoutIfNeeded()
    assertFrame(rows[1], 0, 10, 200, 20)
    assertFrame(cells[0][0], 0, 0, 50, 10)
    assertFrame(cells[0][1], 50, 0, 150, 10)
    assertFrame(cells[1][1], 50, 0, 150, 20)
    XCTAssertTrue(cells[0][0].layoutParams is HTableRow.LayoutParams)
    XCTAssertTrue(rows[0].layoutParams is HTableLayout.LayoutParams)

    table.setColumnCollapsed(0, true)
    table.layoutIfNeeded()
    XCTAssertTrue(table.isColumnCollapsed(0))
    XCTAssertTrue(cells[0][0].isHidden)
    XCTAssertEqual(cells[1][0].visibility, .gone)
    assertFrame(cells[0][1], 0, 0, 200, 10)
    table.setColumnCollapsed(0, false)
    XCTAssertFalse(cells[0][0].isHidden)
  }

  func testPutsACellInItsColumn() {
    let table = HTableLayout()
    setSize(table, 200, 100)
    let row = HTableRow()
    let first = box(20, 10)
    let last = box(20, 10)
    let params = HTableRow.LayoutParams(column: 2)
    params.span = 1
    XCTAssertEqual(params.column, 2)
    row.addSubview(first)
    row.addView(last, params)
    let other = HTableRow()
    [box(5, 5), box(40, 5), box(5, 5)].forEach(other.addSubview)
    table.addSubview(row)
    table.addSubview(other)
    table.layoutIfNeeded()
    XCTAssertEqual(last.frame.minX * scale, 60, accuracy: 0.01)
  }

  // MARK: - HGridLayout

  func testLaysOutAGrid() {
    let grid = HGridLayout()
    grid.columnCount = 2
    let boxes = [box(20, 10), box(30, 40), box(40, 20)]
    grid.addSubview(boxes[0])
    grid.addSubview(boxes[1])
    grid.addView(
      boxes[2], HGridLayout.LayoutParams(.init(), .init(size: 2, alignment: .trailing)))
    grid.sizeToFit()
    grid.layoutIfNeeded()
    assertFrame(grid, 0, 0, 50, 60)
    assertFrame(boxes[0], 0, 0, 20, 10)
    assertFrame(boxes[1], 20, 0, 30, 40)
    assertFrame(boxes[2], 10, 40, 40, 20)
    XCTAssertEqual(grid.rowCount, 2)
    XCTAssertEqual(grid.orientation, .horizontal)
    XCTAssertEqual(grid.alignmentMode, .margins)
  }

  func testHasTheDefaultMarginsOfAndroid() {
    let grid = HGridLayout()
    setSize(grid, 300, 300)
    grid.useDefaultMargins = true
    let view = box(20, 10)
    grid.addSubview(view)
    grid.layoutIfNeeded()
    let margin = 4 * scale
    assertFrame(view, margin, margin, 20, 10)
  }

  func testKeepsTheSpecsOfAGrid() {
    let row = HGridLayout.Spec(3, size: 2, alignment: .fill, weight: 1.5)
    let params = HGridLayout.LayoutParams(row, .init())
    XCTAssertEqual(params.rowSpec, row)
    XCTAssertEqual(params.columnSpec, HGridLayout.Spec())
    XCTAssertNil(params.columnSpec.start)
    params.setGravity([.bottom, .centerHorizontal])
    XCTAssertEqual(params.rowSpec.alignment, .bottom)
    XCTAssertEqual(params.columnSpec.alignment, .center)
    XCTAssertEqual(params.rowSpec.start, 3)
  }

  // MARK: - HSpace and HViewStub

  func testLeavesASpace() {
    let row = HLinearLayout(.horizontal)
    setSize(row, 100, 50)
    let view = box(10, 10)
    row.addView(HSpace(), HLinearLayout.LayoutParams(width: 25, height: 0))
    row.addSubview(view)
    row.layoutIfNeeded()
    assertFrame(view, 25, 0, 10, 10)
  }

  func testPutsAViewInThePlaceOfAStub() {
    let row = HLinearLayout(.horizontal)
    setSize(row, 100, 50)
    let last = box(10, 10)
    let label = HNativeView(UILabel())
    let stub = HViewStub { label }
    stub.inflatedId = 9
    var inflated: HView?
    stub.onInflate = { inflated = $1 }
    row.addView(stub, HLinearLayout.LayoutParams(width: 30, height: 20))
    row.addSubview(last)
    row.layoutIfNeeded()
    XCTAssertTrue(stub.isHidden)
    XCTAssertEqual(stub.visibility, .gone)
    assertFrame(last, 0, 0, 10, 10)

    stub.visibility = .visible
    row.layoutIfNeeded()
    XCTAssertTrue(inflated === label)
    XCTAssertTrue(row.findViewById(9) === label)
    XCTAssertNil(stub.superview)
    XCTAssertEqual(row.subviews, [label, last])
    assertFrame(label, 0, 0, 30, 20)
    assertFrame(last, 30, 0, 10, 10)

    stub.visibility = .gone
    row.layoutIfNeeded()
    XCTAssertEqual(label.visibility, .gone)
    assertFrame(last, 0, 0, 10, 10)
  }

  func testInflatesInViewsOfUIKit() {
    let label = HNativeView(UILabel())
    let stack = UIStackView()
    let stub = HViewStub { label }
    stack.addArrangedSubview(UIView())
    stack.addArrangedSubview(stub)
    stack.addArrangedSubview(UIView())
    stub.inflate()
    XCTAssertEqual(stack.arrangedSubviews.firstIndex(of: label), 1)

    let host = UIView()
    let other = HNativeView(UILabel())
    let plain = HViewStub { other }
    host.addSubview(plain)
    host.addSubview(UIView())
    plain.inflate()
    XCTAssertEqual(host.subviews.firstIndex(of: other), 0)
  }

  // MARK: - HConstraintLayout

  private typealias Constraint = HConstraintLayout.LayoutParams

  private func constraint(
    _ width: Int32 = wrap, _ height: Int32 = wrap, _ setUp: (Constraint) -> Void = { _ in }
  ) -> Constraint {
    let params = Constraint(width: width, height: height)
    setUp(params)
    return params
  }

  private func constraintLayout(_ width: CGFloat, _ height: CGFloat) -> HConstraintLayout {
    let layout = HConstraintLayout()
    layout.layoutDirection = .ltr
    setSize(layout, width, height)
    return layout
  }

  func testLaysOutByConstraints() {
    let layout = constraintLayout(300, 200)
    let icon = box(40, 40)
    let title = box(10, 20)
    icon.viewId = HView.generateViewId()
    layout.addView(
      icon,
      constraint {
        $0.startToStart = Constraint.parentId
        $0.topToTop = Constraint.parentId
        $0.bottomToBottom = Constraint.parentId
      })
    layout.addView(
      title,
      constraint(Constraint.matchConstraint) {
        $0.startToEnd = icon.viewId
        $0.endToEnd = Constraint.parentId
        $0.topToTop = icon.viewId
        $0.marginStart = 10
      })
    layout.layoutIfNeeded()
    assertFrame(icon, 0, 80, 40, 40)
    assertFrame(title, 50, 80, 250, 20)

    let params = title.layoutParams as? Constraint
    XCTAssertEqual(params?.startToEnd, icon.viewId)
    params?.dimensionRatio = "5:1"
    params?.height = Constraint.matchConstraint
    title.layoutParams = params
    layout.layoutIfNeeded()
    assertFrame(title, 50, 80, 250, 50)
  }

  func testKeepsTheConstraints() {
    let params = constraint()
    XCTAssertEqual(params.leftToLeft, HView.noId)
    XCTAssertNil(params.goneStartMargin)
    XCTAssertNil(params.horizontalWeight)
    XCTAssertNil(params.guideBegin)
    XCTAssertNil(params.guidePercent)
    XCTAssertNil(params.orientation)
    XCTAssertNil(params.dimensionRatio)
    XCTAssertEqual(params.horizontalBias, 0.5)
    params.goneStartMargin = 0
    params.horizontalWeight = 2
    params.verticalChainStyle = .packed
    params.matchConstraintDefaultWidth = .percent
    params.constrainedHeight = true
    params.wrapBehaviorInParent = .skipped
    params.dimensionRatio = "1:2"
    let copy = Constraint(params)
    XCTAssertEqual(copy.goneStartMargin, 0)
    XCTAssertEqual(copy.horizontalWeight, 2)
    XCTAssertEqual(copy.verticalChainStyle, .packed)
    XCTAssertEqual(copy.matchConstraintDefaultWidth, .percent)
    XCTAssertTrue(copy.constrainedHeight)
    XCTAssertEqual(copy.wrapBehaviorInParent, .skipped)
    XCTAssertEqual(copy.dimensionRatio, "1:2")
    copy.goneStartMargin = nil
    XCTAssertNil(copy.goneStartMargin)
  }

  func testGivesViewsOtherIdsThanTheApp() {
    let layout = constraintLayout(200, 100)
    let views = (1...3).map { id -> HView in
      let view = box(10, 10)
      view.viewId = Int32(id)
      layout.addView(view)
      return view
    }
    let referenced = box(50, 10)
    layout.addView(referenced)
    let barrier = HBarrier()
    barrier.side = .right
    barrier.addView(referenced)
    XCTAssertFalse(views.contains { $0.viewId == referenced.viewId })
    XCTAssertGreaterThanOrEqual(referenced.viewId, 0x4000_0000)
  }

  func testConnectsToGuidelinesAndBarriers() {
    let layout = constraintLayout(200, 100)
    let guideline = HGuideline(.vertical)
    guideline.viewId = HView.generateViewId()
    guideline.guidePercent = 0.25
    layout.addView(guideline)
    let first = box(30, 10)
    layout.addView(first, constraint { $0.leftToLeft = guideline.viewId })
    let barrier = HBarrier()
    barrier.viewId = HView.generateViewId()
    barrier.side = .end
    barrier.margin = 5
    barrier.addView(first)
    layout.addView(barrier)
    let second = box(10, 10)
    layout.addView(second, constraint { $0.leftToRight = barrier.viewId })
    layout.layoutIfNeeded()
    assertFrame(first, 50, 0, 30, 10)
    assertFrame(second, 85, 0, 10, 10)

    guideline.guidePercent = nil
    guideline.guideBegin = 10
    guideline.visibility = .visible
    XCTAssertEqual(guideline.visibility, .gone)
    XCTAssertTrue(guideline.isHidden)
    XCTAssertTrue(barrier.isHidden)
    layout.layoutIfNeeded()
    assertFrame(first, 10, 0, 30, 10)
    assertFrame(second, 45, 0, 10, 10)
  }

  func testHidesAGroup() {
    let layout = constraintLayout(100, 100)
    let view = box(10, 10)
    let group = HGroup()
    group.addView(view)
    layout.addView(view)
    layout.addView(group)
    group.visibility = .gone
    layout.layoutIfNeeded()
    XCTAssertTrue(view.isHidden)
    group.visibility = .visible
    layout.layoutIfNeeded()
    XCTAssertFalse(view.isHidden)
  }

  func testMovesAViewToAPlaceholder() {
    let layout = constraintLayout(100, 100)
    let view = box(20, 10)
    view.viewId = HView.generateViewId()
    layout.addView(view, constraint { $0.leftToLeft = Constraint.parentId })
    let placeholder = HPlaceholder()
    XCTAssertTrue(placeholder.isHidden)
    layout.addView(
      placeholder,
      constraint {
        $0.rightToRight = Constraint.parentId
        $0.bottomToBottom = Constraint.parentId
      })
    placeholder.contentId = view.viewId
    layout.layoutIfNeeded()
    assertFrame(view, 80, 90, 20, 10)
    XCTAssertFalse(view.isHidden)
  }

  func testPutsViewsInAFlow() {
    let layout = constraintLayout(100, 100)
    let views = (0..<3).map { _ in box(40, 10) }
    let flow = HFlow()
    flow.wrapMode = .chain
    flow.horizontalStyle = .packed
    flow.horizontalBias = 0
    flow.horizontalGap = 4
    flow.verticalGap = 6
    for view in views {
      layout.addView(view)
      flow.addView(view)
    }
    layout.addView(
      flow,
      constraint(Constraint.matchConstraint) {
        $0.leftToLeft = Constraint.parentId
        $0.rightToRight = Constraint.parentId
        $0.topToTop = Constraint.parentId
      })
    layout.layoutIfNeeded()
    assertFrame(views[0], 0, 0, 40, 10)
    assertFrame(views[1], 44, 0, 40, 10)
    assertFrame(views[2], 0, 16, 40, 10)
  }

  func testHasStylesForTheFirstAndTheLastLineOfAFlow() {
    for isHorizontal in [true, false] {
      let layout = constraintLayout(100, 100)
      let views = (0..<6).map { _ in box(20, 20) }
      let flow = HFlow()
      flow.orientation = isHorizontal ? .horizontal : .vertical
      flow.wrapMode = .chain
      flow.maxElementsWrap = 2
      for view in views {
        layout.addView(view)
        flow.addView(view)
      }
      layout.addView(
        flow,
        constraint(Constraint.matchConstraint, Constraint.matchConstraint) {
          $0.leftToLeft = Constraint.parentId
          $0.rightToRight = Constraint.parentId
          $0.topToTop = Constraint.parentId
          $0.bottomToBottom = Constraint.parentId
        })
      /// Where the views are in their lines of two.
      func places() -> [CGFloat] {
        layout.layoutIfNeeded()
        return views.map { (isHorizontal ? $0.frame.minX : $0.frame.minY) * scale }
      }

      if isHorizontal {
        (flow.horizontalStyle, flow.horizontalBias) = (.packed, 0.5)
        (flow.firstHorizontalStyle, flow.firstHorizontalBias) = (.packed, 0.25)
        (flow.lastHorizontalStyle, flow.lastHorizontalBias) = (.packed, 0.75)
      } else {
        (flow.verticalStyle, flow.verticalBias) = (.packed, 0.5)
        (flow.firstVerticalStyle, flow.firstVerticalBias) = (.packed, 0.25)
        (flow.lastVerticalStyle, flow.lastVerticalBias) = (.packed, 0.75)
      }
      for (place, expected) in zip(places(), [15, 35, 30, 50, 45, 65] as [CGFloat]) {
        XCTAssertEqual(place, expected, accuracy: 0.01, "horizontal: \(isHorizontal)")
      }

      if isHorizontal {
        (flow.firstHorizontalStyle, flow.lastHorizontalStyle) = (.spreadInside, .spread)
      } else {
        (flow.firstVerticalStyle, flow.lastVerticalStyle) = (.spreadInside, .spread)
      }
      for (place, expected) in zip(places(), [0, 80, 30, 50, 20, 60] as [CGFloat]) {
        XCTAssertEqual(place, expected, accuracy: 0.01, "horizontal: \(isHorizontal)")
      }
    }
  }
}
