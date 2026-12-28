import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent

@MainActor
final class HLayoutsTests: XCTestCase {
  private let scale = UIView().pixelScale

  /// A view of UIKit that keeps the size it has, in pixels.
  private func box(_ width: CGFloat, _ height: CGFloat) -> UIView {
    UIView(frame: CGRect(x: 0, y: 0, width: width / scale, height: height / scale))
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
    let label = UILabel()
    label.viewId = 12
    card.addSubview(label)
    layout.addSubview(card)
    XCTAssertTrue(layout.findViewById(12) === label)
    XCTAssertNil(layout.findViewById(13))
    XCTAssertNil(layout.findViewById(HView.noId))
    XCTAssertEqual(card.viewId, HView.noId)
    XCTAssertNotEqual(HView.generateViewId(), HView.generateViewId())
  }

  // MARK: - HTableLayout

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
    let label = UILabel()
    let stub = HViewStub { label }
    stub.inflatedId = 9
    var inflated: UIView?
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
    let label = UILabel()
    let stack = UIStackView()
    let stub = HViewStub { label }
    stack.addArrangedSubview(UIView())
    stack.addArrangedSubview(stub)
    stack.addArrangedSubview(UIView())
    stub.inflate()
    XCTAssertEqual(stack.arrangedSubviews.firstIndex(of: label), 1)

    let host = UIView()
    let other = UILabel()
    let plain = HViewStub { other }
    host.addSubview(plain)
    host.addSubview(UIView())
    plain.inflate()
    XCTAssertEqual(host.subviews.firstIndex(of: other), 0)
  }
}
