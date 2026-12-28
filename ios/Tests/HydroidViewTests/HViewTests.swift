import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent

/// Wants a size in pixels.
private class Box: HView {
  var wanted: (width: Int32, height: Int32)
  private(set) var sizeChanges = 0

  init(_ width: Int32, _ height: Int32) {
    wanted = (width, height)
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { nil }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    setMeasuredDimension(
      widthSpec.mode == .exactly ? widthSpec.size : wanted.width,
      heightSpec.mode == .exactly ? heightSpec.size : wanted.height)
  }

  override func onSizeChanged(
    _ width: Int32, _ height: Int32, _ oldWidth: Int32, _ oldHeight: Int32
  ) {
    sizeChanges += 1
  }
}

/// Lays its subviews out from corner to corner, with an offset of its own.
private class Stairs: HViewGroup {
  class Step: HViewGroup.MarginLayoutParams {
    var extra: Int32 = 0
  }

  override func checkLayoutParams(_ params: HViewGroup.LayoutParams) -> Bool { params is Step }

  override func generateDefaultLayoutParams() -> HViewGroup.LayoutParams {
    Step(width: HViewGroup.LayoutParams.wrapContent, height: HViewGroup.LayoutParams.wrapContent)
  }

  override func generateLayoutParams(
    from params: HViewGroup.LayoutParams
  ) -> HViewGroup.LayoutParams {
    Step(params)
  }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    var width: Int32 = 0
    var height: Int32 = 0
    for child in subviews {
      measureChildWithMargins(child, widthSpec, widthUsed: 0, heightSpec, heightUsed: 0)
      width += child.measuredWidth + ((child.layoutParams as? Step)?.extra ?? 0)
      height += child.measuredHeight
    }
    setMeasuredDimension(width, height)
  }

  override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    var x: Int32 = 0
    var y: Int32 = 0
    for child in subviews {
      x += (child.layoutParams as? Step)?.extra ?? 0
      child.layout(x, y, x + child.measuredWidth, y + child.measuredHeight)
      x += child.measuredWidth
      y += child.measuredHeight
    }
  }
}

/// Rows of a cell that sizes itself, with one view from edge to edge.
@MainActor
private class Rows: NSObject, UITableViewDataSource {
  let makeContent: () -> UIView

  init(_ makeContent: @escaping () -> UIView) { self.makeContent = makeContent }

  func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }

  func tableView(_ table: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
    let cell = UITableViewCell()
    fill(cell.contentView, with: makeContent())
    return cell
  }
}

/// The same in a collection view, each as wide as that.
@MainActor
private class Items: NSObject, UICollectionViewDataSource {
  let makeContent: () -> UIView

  init(_ makeContent: @escaping () -> UIView) { self.makeContent = makeContent }

  func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { 3 }

  func collectionView(
    _ view: UICollectionView, cellForItemAt path: IndexPath
  ) -> UICollectionViewCell {
    let cell = view.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
    fill(cell.contentView, with: makeContent())
    return cell
  }
}

@MainActor
private func fill(_ view: UIView, with content: UIView) {
  content.translatesAutoresizingMaskIntoConstraints = false
  view.addSubview(content)
  NSLayoutConstraint.activate([
    content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
    content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    content.topAnchor.constraint(equalTo: view.topAnchor),
    content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
  ])
}

@MainActor
final class HViewTests: XCTestCase {
  private let scale = UIView().pixelScale

  private func points(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> CGRect {
    CGRect(x: x / scale, y: y / scale, width: width / scale, height: height / scale)
  }

  private func assertFrame(
    _ view: UIView, _ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat,
    file: StaticString = #filePath, line: UInt = #line
  ) {
    let expected = points(x, y, width, height)
    for (actual, side) in [
      (view.frame.minX, expected.minX), (view.frame.minY, expected.minY),
      (view.frame.width, expected.width), (view.frame.height, expected.height),
    ] {
      XCTAssertEqual(
        actual, side, accuracy: 0.001, "\(view.frame) is not \(expected)", file: file, line: line)
    }
  }

  private func makeLabel(_ text: String, size: CGFloat = 17) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = .systemFont(ofSize: size)
    label.numberOfLines = 0
    return label
  }

  // MARK: - Views of UIKit in an HViewGroup

  func testLaysOutViewsOfUIKitWithItsOwn() {
    let column = HLinearLayout(.vertical)
    column.frame = points(0, 0, 300, 600)
    column.setPadding(10, 20, 30, 40)
    let label = makeLabel("Hydroid")
    let box = Box(50, 60)
    let line = UIView()
    column.addSubview(label)
    column.addView(box, HLinearLayout.LayoutParams(width: wrap, height: 0, weight: 1))
    column.addView(line, HLinearLayout.LayoutParams(width: match, height: 2))
    column.layoutIfNeeded()

    let text = label.sizeThatFits(
      CGSize(width: 260 / scale, height: CGFloat.greatestFiniteMagnitude))
    let height = CGFloat(text.height.pixels(scale))
    assertFrame(label, 10, 20, 260, height)
    assertFrame(box, 10, 20 + height, 50, 600 - 60 - 2 - height)
    assertFrame(line, 10, 558, 260, 2)
    XCTAssertEqual(box.sizeChanges, 1)
  }

  func testMeasuresViewsOfUIKitAgain() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 300)
    let label = makeLabel("a")
    let box = Box(10, 10)
    row.addSubview(label)
    row.addSubview(box)
    row.layoutIfNeeded()
    let before = box.frame.minX
    XCTAssertGreaterThan(before, 0)

    label.text = "a longer text"
    label.requestLayout()
    row.layoutIfNeeded()
    let after = box.frame.minX
    XCTAssertGreaterThan(after, before)

    label.text = "a"
    row.setNeedsLayout()
    row.layoutIfNeeded()
    XCTAssertEqual(box.frame.minX, before)
  }

  func testMeasuresAViewWithConstraintsInside() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let card = UIView()
    let content = UIView()
    content.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
      content.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
      card.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: 10),
      card.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: 10),
      content.widthAnchor.constraint(equalToConstant: 30),
      content.heightAnchor.constraint(equalToConstant: 20),
    ])
    group.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap, gravity: .bottom))
    group.layoutIfNeeded()
    assertFrame(card, 0, 900 - 40 * scale, 50 * scale, 40 * scale)
    XCTAssertEqual(content.frame, CGRect(x: 10, y: 10, width: 30, height: 20))
  }

  func testKeepsTheSizeOfAPlainView() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let plain = UIView(frame: points(5, 5, 70, 80))
    group.addView(plain, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 70, 80)
  }

  func testPutsTheBaselinesOfLabelsOnOneLine() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 900)
    let small = makeLabel("small", size: 12)
    let large = makeLabel("large", size: 40)
    row.addSubview(small)
    row.addSubview(large)
    row.layoutIfNeeded()
    let smallBaseline = small.frame.minY + small.font.ascender
    let largeBaseline = large.frame.minY + large.font.ascender
    XCTAssertGreaterThan(small.frame.minY, 0)
    XCTAssertEqual(smallBaseline, largeBaseline, accuracy: 1)
  }

  // MARK: - HViews in views of UIKit

  func testHasASizeForConstraints() {
    let host = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
    // Outside of a window UIKit only gives a view its new size at the layout after the next.
    let window = UIWindow(frame: host.frame)
    window.addSubview(host)
    window.isHidden = false
    let column = HLinearLayout(.vertical)
    let box = Box(60, 30)
    column.addSubview(box)
    column.addSubview(Box(30, 30))
    column.translatesAutoresizingMaskIntoConstraints = false
    host.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: host.leadingAnchor),
      column.topAnchor.constraint(equalTo: host.topAnchor),
    ])
    host.layoutIfNeeded()
    assertFrame(column, 0, 0, 60, 60)

    box.wanted = (90, 60)
    box.requestLayout()
    host.layoutIfNeeded()
    assertFrame(column, 0, 0, 90, 90)
    assertFrame(box, 0, 0, 90, 60)
  }

  func testHasTheHeightForTheWidthOfTheConstraints() {
    let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 2000))
    let column = HLinearLayout(.vertical)
    let label = makeLabel(String(repeating: "many words ", count: 20))
    column.addSubview(label)
    column.translatesAutoresizingMaskIntoConstraints = false
    host.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: host.leadingAnchor),
      column.trailingAnchor.constraint(equalTo: host.trailingAnchor),
      column.topAnchor.constraint(equalTo: host.topAnchor),
    ])
    host.layoutIfNeeded()
    let fitting = label.sizeThatFits(
      CGSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
    XCTAssertEqual(column.frame.width, 200)
    XCTAssertEqual(column.frame.height, fitting.height, accuracy: 1)
    XCTAssertEqual(label.frame.height, fitting.height, accuracy: 1)
  }

  private func heightsOfRows(_ makeContent: @escaping () -> UIView) -> [CGFloat] {
    let rows = Rows(makeContent)
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
    let table = UITableView(frame: window.bounds)
    table.dataSource = rows
    window.addSubview(table)
    window.isHidden = false
    table.layoutIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
    table.layoutIfNeeded()
    return (0..<3).map { table.rectForRow(at: IndexPath(row: $0, section: 0)).height }
  }

  private func makeColumn(_ text: String) -> HLinearLayout {
    let column = HLinearLayout(.vertical)
    column.addView(makeLabel(text), HLinearLayout.LayoutParams(width: match, height: wrap))
    return column
  }

  func testSizesACellThatSizesItself() {
    let text = String(repeating: "many words ", count: 20)
    let expected = heightsOfRows { self.makeLabel(text) }
    XCTAssertGreaterThan(expected[0], 100)
    let columns = heightsOfRows { self.makeColumn(text) }
    let cards = heightsOfRows {
      let stack = UIStackView(arrangedSubviews: [self.makeColumn(text)])
      stack.axis = .vertical
      return stack
    }
    let preferred = heightsOfRows {
      let column = self.makeColumn(text)
      column.preferredMaxLayoutWidth = 300
      return column
    }
    for row in 0..<3 {
      XCTAssertEqual(columns[row], expected[row], accuracy: 1)
      XCTAssertEqual(cards[row], expected[row], accuracy: 1)
      XCTAssertEqual(preferred[row], expected[row], accuracy: 1)
    }
  }

  func testSizesACellOfACollectionViewWithNoAnimation() {
    let text = String(repeating: "many words ", count: 20)
    func heights(_ makeContent: @escaping () -> UIView) -> [CGFloat] {
      let items = Items(makeContent)
      let size = NSCollectionLayoutSize(
        widthDimension: .fractionalWidth(1), heightDimension: .estimated(44))
      let group = NSCollectionLayoutGroup.vertical(
        layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
      let view = UICollectionView(
        frame: window.bounds,
        collectionViewLayout: UICollectionViewCompositionalLayout(
          section: NSCollectionLayoutSection(group: group)))
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      view.dataSource = items
      window.addSubview(view)
      window.isHidden = false
      view.layoutIfNeeded()
      for cell in view.visibleCells { XCTAssertNil(cell.layer.animationKeys()) }
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
      view.layoutIfNeeded()
      return (0..<3).map {
        view.cellForItem(at: IndexPath(item: $0, section: 0))?.frame.height ?? 0
      }
    }
    let expected = heights { self.makeLabel(text) }
    XCTAssertGreaterThan(expected[0], 100)
    let columns = heights { self.makeColumn(text) }
    for item in 0..<3 { XCTAssertEqual(columns[item], expected[item], accuracy: 1) }
  }

  func testHasTheHeightForThePreferredWidth() {
    let text = String(repeating: "many words ", count: 20)
    let expected = makeLabel(text).sizeThatFits(
      CGSize(width: 200, height: CGFloat.greatestFiniteMagnitude))
    let column = makeColumn(text)
    XCTAssertLessThan(column.intrinsicContentSize.height, expected.height / 2)
    column.preferredMaxLayoutWidth = 200
    XCTAssertEqual(column.intrinsicContentSize.height, expected.height, accuracy: 1)
    XCTAssertLessThanOrEqual(column.intrinsicContentSize.width, 200)

    // It has a width now, which is the one that counts.
    column.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
    column.layoutIfNeeded()
    XCTAssertLessThan(column.intrinsicContentSize.height, expected.height)
    let height = column.intrinsicContentSize.height
    column.preferredMaxLayoutWidth = 100
    XCTAssertGreaterThan(column.intrinsicContentSize.height, expected.height)
    column.preferredMaxLayoutWidth = 0
    XCTAssertEqual(column.intrinsicContentSize.height, height)

    // Also where it does not need all of that width, but shares it out.
    let row = HLinearLayout(.horizontal)
    for text in ["Name", "sixteen letters"] {
      let params = HLinearLayout.LayoutParams(width: 0, height: wrap)
      params.weight = 1
      row.addView(makeLabel(text), params)
    }
    row.preferredMaxLayoutWidth = 300
    XCTAssertLessThan(row.intrinsicContentSize.width, 300)
    XCTAssertEqual(
      row.intrinsicContentSize.height, makeLabel("Name").intrinsicContentSize.height, accuracy: 1)
  }

  func testSizesTheContentOfAScrollView() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
    let scroll = UIScrollView(frame: window.bounds)
    let text = String(repeating: "many words ", count: 200)
    let column = makeColumn(text)
    column.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      column.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      column.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      column.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      column.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
    window.addSubview(scroll)
    window.isHidden = false
    window.layoutIfNeeded()
    RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
    let expected = makeLabel(text).sizeThatFits(
      CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude))
    XCTAssertEqual(scroll.contentSize.height, expected.height, accuracy: 1)
  }

  func testWorksInAStackView() {
    let stack = UIStackView(frame: points(0, 0, 300, 90))
    stack.alignment = .top
    let box = Box(60, 30)
    let rest = HView()
    stack.addArrangedSubview(box)
    stack.addArrangedSubview(rest)
    stack.layoutIfNeeded()
    assertFrame(box, 0, 0, 60, 30)
    XCTAssertEqual(rest.frame.width, 240 / scale, accuracy: 0.001)
  }

  func testHasASizeThatFits() {
    let column = HLinearLayout(.vertical)
    column.addSubview(Box(60, 30))
    column.setPadding(1, 1, 1, 1)
    column.sizeToFit()
    XCTAssertEqual(column.bounds.width, 62 / scale, accuracy: 0.001)
    XCTAssertEqual(column.bounds.height, 32 / scale, accuracy: 0.001)
  }

  func testTellsTheGroupAroundTheViewItIsIn() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let card = UIView()
    let inner = HFrameLayout()
    let box = Box(60, 30)
    inner.addView(box, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    inner.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(inner)
    NSLayoutConstraint.activate([
      inner.leadingAnchor.constraint(equalTo: card.leadingAnchor),
      inner.trailingAnchor.constraint(equalTo: card.trailingAnchor),
      inner.topAnchor.constraint(equalTo: card.topAnchor),
      inner.bottomAnchor.constraint(equalTo: card.bottomAnchor),
    ])
    group.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.layoutIfNeeded()
    assertFrame(card, 0, 0, 60, 30)

    box.wanted = (90, 45)
    box.requestLayout()
    group.layoutIfNeeded()
    assertFrame(card, 0, 0, 90, 45)
  }

  // MARK: - Subviews

  func testKeepsTheOrderOfTheSubviews() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 90)
    let boxes = [Box(10, 10), Box(10, 10), Box(10, 10)]
    boxes.forEach(row.addSubview)
    func assertOrder(_ order: [Int], line: UInt = #line) {
      row.layoutIfNeeded()
      for (place, index) in order.enumerated() {
        assertFrame(boxes[index], CGFloat(place) * 10, 0, 10, 10, line: line)
      }
    }
    assertOrder([0, 1, 2])
    row.bringSubviewToFront(boxes[0])
    assertOrder([1, 2, 0])
    row.sendSubviewToBack(boxes[0])
    assertOrder([0, 1, 2])
    row.exchangeSubview(at: 0, withSubviewAt: 2)
    assertOrder([2, 1, 0])
    row.insertSubview(boxes[0], at: 0)
    assertOrder([0, 2, 1])
    row.addSubview(boxes[0])
    assertOrder([2, 1, 0])
    row.insertSubview(boxes[0], belowSubview: boxes[1])
    assertOrder([2, 0, 1])
    boxes[2].removeFromSuperview()
    assertOrder([0, 1])
  }

  func testLeavesOutThoseThatAreGone() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 90)
    let label = makeLabel("text")
    let box = Box(10, 10)
    row.addSubview(label)
    row.addSubview(box)
    label.visibility = .gone
    row.layoutIfNeeded()
    XCTAssertTrue(label.isHidden)
    assertFrame(box, 0, 0, 10, 10)

    label.visibility = .invisible
    row.layoutIfNeeded()
    XCTAssertTrue(label.isHidden)
    XCTAssertGreaterThan(box.frame.minX, 0)
    label.visibility = .visible
    XCTAssertFalse(label.isHidden)
  }

  func testMovesBetweenAnHViewGroupAndOthers() {
    let host = UIView(frame: points(0, 0, 900, 900))
    let group = HFrameLayout(frame: points(0, 0, 90, 90))
    let box = Box(10, 10)
    box.frame = points(40, 40, 90, 90)
    host.addSubview(box)
    host.layoutIfNeeded()
    assertFrame(box, 40, 40, 90, 90)
    group.addSubview(box)
    group.layoutIfNeeded()
    assertFrame(box, 0, 0, 90, 90)
    host.addSubview(box)
    XCTAssertTrue(group.node.children.isEmpty)
    box.frame = points(1, 2, 30, 40)
    host.layoutIfNeeded()
    assertFrame(box, 1, 2, 30, 40)
  }

  func testKeepsATransform() {
    let group = HFrameLayout(frame: points(0, 0, 90, 90))
    let box = Box(10, 10)
    box.transform = CGAffineTransform(scaleX: 2, y: 2)
    group.addView(box, HFrameLayout.LayoutParams(width: 30, height: 30))
    group.layoutIfNeeded()
    assertFrame(box, -15, -15, 60, 60)
  }

  func testLetsGoOfItsViews() {
    weak var group: HViewGroup?
    weak var child: UIView?
    weak var node: HNode?
    let kept = Box(10, 10)
    autoreleasepool {
      let row = HLinearLayout(.horizontal)
      let label = makeLabel("text")
      row.addSubview(label)
      row.addSubview(kept)
      row.layoutIfNeeded()
      group = row
      child = label
      node = label.hydroidNode
      XCTAssertNotNil(node)
    }
    XCTAssertNil(group)
    XCTAssertNil(child)
    XCTAssertNil(node)
    kept.requestLayout()
  }

  // MARK: - The rules of Android

  func testGoesFromRightToLeft() {
    let row = HLinearLayout(.horizontal)
    row.semanticContentAttribute = .forceRightToLeft
    row.frame = points(0, 0, 90, 90)
    row.setPaddingRelative(5, 0, 0, 0)
    let box = Box(10, 10)
    row.addSubview(box)
    row.layoutIfNeeded()
    XCTAssertTrue(row.isLayoutRtl)
    XCTAssertTrue(box.isLayoutRtl)
    assertFrame(box, 75, 0, 10, 10)
    row.layoutDirection = .ltr
    row.layoutIfNeeded()
    assertFrame(box, 5, 0, 10, 10)
  }

  func testLetsAGroupLayOutInItsOwnWay() {
    let stairs = Stairs(frame: points(0, 0, 90, 90))
    let label = makeLabel("text")
    let first = Box(10, 10)
    let second = Box(20, 20)
    let step = Stairs.Step(width: wrap, height: wrap)
    step.extra = 5
    stairs.addSubview(first)
    stairs.addView(second, step)
    stairs.addView(label, HLinearLayout.LayoutParams(width: 7, height: 8))
    stairs.layoutIfNeeded()
    XCTAssertTrue(second.layoutParams === step)
    assertFrame(first, 0, 0, 10, 10)
    assertFrame(second, 15, 10, 20, 20)
    assertFrame(label, 35, 30, 7, 8)
    stairs.sizeToFit()
    XCTAssertEqual(stairs.bounds.width, 42 / scale, accuracy: 0.001)
  }

  func testConvertsTheParamsOfAnotherParent() throws {
    let label = makeLabel("text")
    let linear = HLinearLayout.LayoutParams(width: 5, height: 6, weight: 2)
    linear.setMargins(1, 2, 3, 4)
    label.layoutParams = linear
    XCTAssertTrue(label.layoutParams === linear)
    HFrameLayout().addSubview(label)
    let frame = try XCTUnwrap(label.layoutParams as? HFrameLayout.LayoutParams)
    XCTAssertEqual(frame.width, 5)
    XCTAssertEqual(frame.bottomMargin, 4)
    XCTAssertEqual(frame.marginEnd, 3)
    XCTAssertEqual(frame.gravity, .unspecified)
  }
}
