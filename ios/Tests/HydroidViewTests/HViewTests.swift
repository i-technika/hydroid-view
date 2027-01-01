import SwiftUI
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

/// Has a height for each width, in points, and is no wider than `most`.
private class Shaped: UIView {
  let most: CGFloat
  let heightFor: (CGFloat) -> CGFloat

  init(most: CGFloat, _ heightFor: @escaping (CGFloat) -> CGFloat) {
    self.most = most
    self.heightFor = heightFor
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { nil }

  override func sizeThatFits(_ size: CGSize) -> CGSize {
    let width = min(size.width, most)
    return CGSize(width: width, height: heightFor(width))
  }
}

/// The same as an `HView`.
private class ShapedHView: HView {
  let most: CGFloat
  let heightFor: (CGFloat) -> CGFloat

  init(most: CGFloat, _ heightFor: @escaping (CGFloat) -> CGFloat) {
    self.most = most
    self.heightFor = heightFor
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { nil }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let scale = pixelScale
    var width = most
    if widthSpec.mode == .exactly { width = CGFloat(widthSpec.size) / scale }
    if widthSpec.mode == .atMost { width = min(CGFloat(widthSpec.size) / scale, most) }
    setMeasuredDimension(
      Int32((width * scale).rounded()),
      heightSpec.mode == .exactly
        ? heightSpec.size : Int32((heightFor(width) * scale).rounded()))
  }
}

/// A picture of 60 by 200 points, among labels.
private class Icon: UILabel {
  var size = CGSize(width: 60, height: 200)

  override var intrinsicContentSize: CGSize { size }

  override func sizeThatFits(_ size: CGSize) -> CGSize { intrinsicContentSize }
}

/// Does something once, as it is measured.
private class Acting: Box {
  var action: (() -> Void)?

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    super.onMeasure(widthSpec, heightSpec)
    let action = self.action
    self.action = nil
    action?()
  }
}

/// Does something each time it is laid out.
private class Asking: Box {
  var action: (() -> Void)?

  override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    action?()
  }
}

/// Does something once it has laid out its subviews.
private class Telling: HFrameLayout {
  var tell: () -> Void = {}

  override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    super.onLayout(changed, left, top, right, bottom)
    tell()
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
    for child in (0..<childCount).compactMap(getChildAt) {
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
    for child in (0..<childCount).compactMap(getChildAt) {
      x += (child.layoutParams as? Step)?.extra ?? 0
      child.layout(x, y, x + child.measuredWidth, y + child.measuredHeight)
      x += child.measuredWidth
      y += child.measuredHeight
    }
  }
}

/// Tells of its way into another view, which may add others meanwhile.
private class Moving: HView {
  var onWillMove: (() -> Void)?
  var onDidMove: (() -> Void)?

  override func willMove(toSuperview superview: UIView?) {
    super.willMove(toSuperview: superview)
    if superview != nil { onWillMove?() }
  }

  override func didMoveToSuperview() {
    super.didMoveToSuperview()
    if superview != nil { onDidMove?() }
  }
}

/// Puts each view that is added before the others.
private class Sorting: HViewGroup {
  /// Whether it does before the group hears of the view.
  var isBefore = false
  private var isMoving = false

  override func didAddSubview(_ subview: UIView) {
    if isBefore { moveToFirst(subview) }
    super.didAddSubview(subview)
    if !isBefore { moveToFirst(subview) }
  }

  private func moveToFirst(_ subview: UIView) {
    if isMoving { return }
    isMoving = true
    insertSubview(subview, at: 0)
    isMoving = false
  }
}

/// What is to be done as views come and go, one at each step.
@MainActor
private class Moves {
  var left: [() -> Void] = []

  func next() {
    if !left.isEmpty { left.removeFirst()() }
  }
}

private class MovingNative: UIView {
  var moves: Moves?

  override func willMove(toSuperview superview: UIView?) {
    super.willMove(toSuperview: superview)
    moves?.next()
  }

  override func didMoveToSuperview() {
    super.didMoveToSuperview()
    moves?.next()
  }
}

private class MovingWrapper: HNativeView {
  var moves: Moves?

  override func didAddSubview(_ subview: UIView) {
    moves?.next()
    super.didAddSubview(subview)
    moves?.next()
  }

  override func willRemoveSubview(_ subview: UIView) {
    moves?.next()
    super.willRemoveSubview(subview)
    moves?.next()
  }
}

private class MovingGroup: HFrameLayout {
  var moves: Moves?

  override func didAddSubview(_ subview: UIView) {
    moves?.next()
    super.didAddSubview(subview)
    moves?.next()
  }

  override func willRemoveSubview(_ subview: UIView) {
    moves?.next()
    super.willRemoveSubview(subview)
    moves?.next()
  }
}

/// Does something as a view leaves it.
private class Losing: HLinearLayout {
  var onRemove: ((Losing) -> Void)?

  override func willRemoveSubview(_ subview: UIView) {
    super.willRemoveSubview(subview)
    onRemove?(self)
  }
}

/// Does something once after it was measured or laid out.
private class ActingLayout: HLinearLayout {
  var onMeasured: (() -> Void)?
  var onLaidOut: (() -> Void)?

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    super.onMeasure(widthSpec, heightSpec)
    let action = onMeasured
    onMeasured = nil
    action?()
  }

  override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    super.onLayout(changed, left, top, right, bottom)
    let action = onLaidOut
    onLaidOut = nil
    action?()
  }
}

/// The same ones each time.
private struct Numbers: RandomNumberGenerator {
  var state: UInt64

  mutating func next() -> UInt64 {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return state ^ (state >> 32)
  }
}

/// Has another view in it each time it is measured.
private class Refilling: HLinearLayout {
  var wanted: (width: Int32, height: Int32) = (60, 30)
  private(set) var count = 0

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    count += 1
    // It would not come to an end otherwise.
    if count < 300 {
      for view in subviews { view.removeFromSuperview() }
      addView(Box(wanted.width, wanted.height))
    }
    super.onMeasure(widthSpec, heightSpec)
  }
}

/// As high as a part of its width, and tells of each new size.
private class Picture: HView {
  let ratio: CGFloat
  var action: (() -> Void)?

  init(_ ratio: CGFloat) {
    self.ratio = ratio
    super.init(frame: .zero)
  }

  required init?(coder: NSCoder) { nil }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let width = widthSpec.mode == .unspecified ? 0 : widthSpec.size
    setMeasuredDimension(width, Int32(CGFloat(width) * ratio))
  }

  override func onSizeChanged(
    _ width: Int32, _ height: Int32, _ oldWidth: Int32, _ oldHeight: Int32
  ) {
    action?()
  }
}

/// Does something each time it lays out what is in it.
private class ActingHost: UIView {
  var action: (() -> Void)?
  var actionBefore: (() -> Void)?

  override func layoutSubviews() {
    actionBefore?()
    super.layoutSubviews()
    action?()
  }
}

/// Does something each time it is measured.
private class Measured: HFrameLayout {
  var action: (() -> Void)?

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    action?()
    super.onMeasure(widthSpec, heightSpec)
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

/// A section with a header and a footer that size themselves, each with one view from edge to edge,
/// in a table and in a collection view.
@MainActor
private class Headers: NSObject, UITableViewDataSource, UITableViewDelegate,
  UICollectionViewDataSource
{
  let makeContent: () -> UIView

  init(_ makeContent: @escaping () -> UIView) { self.makeContent = makeContent }

  func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }

  func tableView(_ table: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
    UITableViewCell()
  }

  func tableView(_ table: UITableView, viewForHeaderInSection section: Int) -> UIView? {
    makeView()
  }

  func tableView(_ table: UITableView, viewForFooterInSection section: Int) -> UIView? {
    makeView()
  }

  private func makeView() -> UIView {
    let view = UITableViewHeaderFooterView(reuseIdentifier: nil)
    fill(view.contentView, with: makeContent())
    return view
  }

  func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { 1 }

  func collectionView(
    _ view: UICollectionView, cellForItemAt path: IndexPath
  ) -> UICollectionViewCell {
    view.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
  }

  func collectionView(
    _ view: UICollectionView, viewForSupplementaryElementOfKind kind: String, at path: IndexPath
  ) -> UICollectionReusableView {
    let header = view.dequeueReusableSupplementaryView(
      ofKind: kind, withReuseIdentifier: "header", for: path)
    if header.subviews.isEmpty { fill(header, with: makeContent()) }
    return header
  }
}

/// What is in a cell that is used again: how it is made, what it shows of a row, and how high it is
/// to be for a width.
@MainActor
private struct CellKind {
  let name: String
  let make: () -> UIView
  let show: (UIView, Int) -> Void
  let height: (Int, CGFloat) -> CGFloat
  /// That of the view, or nil for the one of the cell.
  var width: CGFloat?
}

/// Many rows with cells of a kind that size themselves.
@MainActor
private class ReusedRows: NSObject, UITableViewDataSource, UICollectionViewDataSource {
  let kind: CellKind
  /// Whether a cell gets a new view for each row.
  let makesNewViews: Bool

  init(_ kind: CellKind, makesNewViews: Bool = false) {
    self.kind = kind
    self.makesNewViews = makesNewViews
  }

  func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { 60 }
  func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { 60 }

  func tableView(_ table: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
    let cell = table.dequeueReusableCell(withIdentifier: "cell", for: path)
    show(path.row, in: cell.contentView)
    return cell
  }
  func collectionView(
    _ view: UICollectionView, cellForItemAt path: IndexPath
  ) -> UICollectionViewCell {
    let cell = view.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
    show(path.item, in: cell.contentView)
    return cell
  }

  private func show(_ row: Int, in content: UIView) {
    if makesNewViews { for view in content.subviews { view.removeFromSuperview() } }
    if content.subviews.isEmpty {
      let view = kind.make()
      content.addSubview(view)
      view.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: content.leadingAnchor),
        kind.width.map { view.widthAnchor.constraint(equalToConstant: $0) }
          ?? view.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        view.topAnchor.constraint(equalTo: content.topAnchor),
        view.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      ])
    }
    kind.show(content.subviews[0], row)
  }
}

/// Some rows have a height that does not come from their cells.
@MainActor
private class FixedEvenRows: NSObject, UITableViewDelegate {
  func tableView(_ table: UITableView, heightForRowAt path: IndexPath) -> CGFloat {
    path.row % 2 == 0 ? 60 : UITableView.automaticDimension
  }
}

/// Says its height where only a collection view asks for it.
@MainActor
private class HighCell: UICollectionViewCell {
  override func preferredLayoutAttributesFitting(
    _ attributes: UICollectionViewLayoutAttributes
  ) -> UICollectionViewLayoutAttributes {
    let fitting = super.preferredLayoutAttributesFitting(attributes)
    fitting.size.height = max(fitting.size.height, 60)
    return fitting
  }
}

/// Has the places of its items from `prepare()` until it is invalid, as many do.
@MainActor
private class RowsLayout: UICollectionViewLayout {
  private var rows: [UICollectionViewLayoutAttributes] = []
  private(set) var wasAskedUnprepared = false

  override func prepare() {
    super.prepare()
    guard let view = collectionView, rows.isEmpty else { return }
    rows = (0..<view.numberOfItems(inSection: 0)).map { item in
      let row = UICollectionViewLayoutAttributes(forCellWith: IndexPath(item: item, section: 0))
      row.frame = CGRect(x: 0, y: 100 * CGFloat(item), width: view.bounds.width, height: 100)
      return row
    }
  }

  override var collectionViewContentSize: CGSize {
    CGSize(width: collectionView?.bounds.width ?? 0, height: 100 * CGFloat(rows.count))
  }

  override func layoutAttributesForElements(
    in rect: CGRect
  ) -> [UICollectionViewLayoutAttributes]? {
    rows.filter { $0.frame.intersects(rect) }
  }

  override func layoutAttributesForItem(
    at path: IndexPath
  ) -> UICollectionViewLayoutAttributes? {
    if path.item < rows.count { return rows[path.item] }
    wasAskedUnprepared = true
    return nil
  }

  override func invalidateLayout(with context: UICollectionViewLayoutInvalidationContext) {
    super.invalidateLayout(with: context)
    rows = []
  }
}

/// The rows of `Rows` in a collection view, each as wide as that.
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

/// Knows whether something in its `onMeasure` had it measured again.
private class WatchedColumn: HLinearLayout {
  private(set) var wasMeasuredInItsMeasure = false
  private var isInMeasure = false

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    if isInMeasure { wasMeasuredInItsMeasure = true }
    isInMeasure = true
    super.onMeasure(widthSpec, heightSpec)
    isInMeasure = false
  }
}

private class CountingLayout: HLinearLayout {
  private(set) var layouts = 0

  override func layoutSubviews() {
    layouts += 1
    super.layoutSubviews()
  }
}

/// As high as a label in it.
private class Holder: HView {
  let label: UILabel

  init(_ label: UILabel) {
    self.label = label
    super.init(frame: .zero)
    addSubview(label)
  }

  required init?(coder: NSCoder) { nil }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let scale = traitCollection.displayScale
    let width = widthSpec.mode == .unspecified ? Int32(200 * scale) : widthSpec.size
    let height = label.sizeThatFits(CGSize(width: CGFloat(width) / scale, height: 0)).height
    setMeasuredDimension(
      width, HView.resolveSize(Int32((height * scale).rounded(.up)), heightSpec))
  }
}

/// As high as what is in it, and no group.
private class Wrapper: HView {
  let content: UIView

  init(_ content: UIView) {
    self.content = content
    super.init(frame: .zero)
    addSubview(content)
  }

  required init?(coder: NSCoder) { nil }

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let scale = traitCollection.displayScale
    let width = widthSpec.mode == .unspecified ? Int32(200 * scale) : widthSpec.size
    let most = CGSize(width: CGFloat(width) / scale, height: 0)
    let size =
      content is HView
      ? content.sizeThatFits(CGSize(width: most.width, height: .greatestFiniteMagnitude))
      : content.systemLayoutSizeFitting(
        most, withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel)
    setMeasuredDimension(
      width, HView.resolveSize(Int32((size.height * scale).rounded(.up)), heightSpec))
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    content.frame = bounds
  }
}

/// Asks for something each time it is measured, but not without an end.
private class AskingColumn: HLinearLayout {
  var ask: (() -> Void)?
  private(set) var count = 0
  private(set) var mostInEachOther = 0
  private var inEachOther = 0

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    inEachOther += 1
    if let ask = ask {
      count += 1
      mostInEachOther = max(mostInEachOther, inEachOther)
      if inEachOther < 20 && count < 500 { ask() }
    }
    super.onMeasure(widthSpec, heightSpec)
    inEachOther -= 1
  }
}

private class StillCard: UIView {
  override func action(for layer: CALayer, forKey event: String) -> CAAction? { NSNull() }
}

/// Tries a view at one width, and gives it another one if it is too high for that.
private class FramingView: UIView {
  let view: UIView
  private(set) var count = 0

  init(_ view: UIView) {
    self.view = view
    super.init(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    addSubview(view)
  }

  required init?(coder: NSCoder) { fatalError() }

  override func layoutSubviews() {
    super.layoutSubviews()
    count += 1
    // Not without an end.
    if count > 100 { return }
    func place(_ width: CGFloat) {
      view.frame = CGRect(x: 0, y: 0, width: width, height: 300)
      view.layoutIfNeeded()
    }
    place(100)
    if view.intrinsicContentSize.height > 30 { place(300) }
  }
}

/// Has a height of its own, which it gets from the one it would have.
private class ColumnWithHeight: HLinearLayout {
  var ownHeight: (CGFloat) -> CGFloat = { $0 }

  override var intrinsicContentSize: CGSize {
    let size = super.intrinsicContentSize
    return CGSize(width: size.width, height: ownHeight(size.height))
  }
}

/// Leaves its size to its constraints, unlike those of UIKit.
private class PlainControl: UIControl {}

/// Has room around its text, and only tells constraints of it.
private class PaddedLabel: UILabel {
  override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines lines: Int) -> CGRect {
    super.textRect(forBounds: bounds.insetBy(dx: 10, dy: 10), limitedToNumberOfLines: lines)
      .insetBy(dx: -10, dy: -10)
  }

  override var intrinsicContentSize: CGSize {
    let size = super.intrinsicContentSize
    return CGSize(width: size.width + 40, height: size.height + 30)
  }
}

private class PaddedButton: UIButton {
  override var intrinsicContentSize: CGSize { CGSize(width: 123, height: 45) }
}

/// Has room around what UIKit has for it.
private class RoomyButton: UIButton {
  override var intrinsicContentSize: CGSize {
    let size = super.intrinsicContentSize
    return CGSize(width: size.width + 20, height: size.height + 20)
  }
}

private class CountedLabel: UILabel {
  static var asks = 0
  /// Ends a layout that would go on forever.
  static let most = 10_000

  override var intrinsicContentSize: CGSize {
    CountedLabel.asks += 1
    return CountedLabel.asks > CountedLabel.most ? .zero : super.intrinsicContentSize
  }
}

// These only have a height of their own.

private class TallLabel: UILabel {
  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: super.intrinsicContentSize.height + 30)
  }
}

private class TallField: UITextField {
  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: 44)
  }
}

private class TallSlider: UISlider {
  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: 44)
  }
}

private class ContentTextView: UITextView {
  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: contentSize.height)
  }
}

private class ClosingTextView: UITextView {
  var isClosed = false

  override var intrinsicContentSize: CGSize {
    isClosed ? CGSize(width: UIView.noIntrinsicMetric, height: 0) : super.intrinsicContentSize
  }
}

private class Line: UIView {
  override var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: 3)
  }
}

/// Makes its constraints as late as it can.
private class Late: UIView {
  private let content = UIView()

  override func updateConstraints() {
    if content.superview == nil {
      content.translatesAutoresizingMaskIntoConstraints = false
      addSubview(content)
      NSLayoutConstraint.activate([
        content.leadingAnchor.constraint(equalTo: leadingAnchor),
        content.trailingAnchor.constraint(equalTo: trailingAnchor),
        content.topAnchor.constraint(equalTo: topAnchor),
        content.bottomAnchor.constraint(equalTo: bottomAnchor),
        content.widthAnchor.constraint(equalToConstant: 30),
        content.heightAnchor.constraint(equalToConstant: 20),
      ])
    }
    super.updateConstraints()
  }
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
    let frame = view.frameInLayout
    for (actual, side) in [
      (frame.minX, expected.minX), (frame.minY, expected.minY),
      (frame.width, expected.width), (frame.height, expected.height),
    ] {
      XCTAssertEqual(
        actual, side, accuracy: 0.001, "\(frame) is not \(expected)", file: file, line: line)
    }
  }

  private func makeLabel(_ text: String, size: CGFloat = 17) -> UILabel {
    let label = UILabel()
    label.text = text
    label.font = .systemFont(ofSize: size)
    label.numberOfLines = 0
    return label
  }

  /// Runs what is waiting on the main queue, however slow the machine is.
  private func runMainQueue() {
    let done = expectation(description: "The main queue")
    DispatchQueue.main.async { done.fulfill() }
    wait(for: [done], timeout: 60)
  }

  // MARK: - Views of UIKit in an HViewGroup

  func testLaysOutViewsOfUIKitWithItsOwn() {
    let column = HLinearLayout(.vertical)
    column.frame = points(0, 0, 300, 600)
    column.setPadding(10, 20, 30, 40)
    let label = makeLabel("Hydroid")
    let box = Box(50, 60)
    let line = UIView()
    column.addView(label)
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
    row.addView(label)
    row.addSubview(box)
    row.layoutIfNeeded()
    let before = box.frame.minX
    XCTAssertGreaterThan(before, 0)

    label.text = "a longer text"
    label.requestLayoutAround()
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

  /// A view of UIKit with a label in it that wraps its lines, with a margin of 10 points. The label
  /// may only be `most` wide, and wraps its lines for `preferred`. The card is to be `wanted` wide.
  private struct Card {
    var name: String
    var inStack = false
    /// What the label is in is a control that the app has made.
    var inControl = false
    /// The label is at the end of the card, or before it.
    var fills = true
    var most: CGFloat?
    var mostPriority = UILayoutPriority.required
    var wanted: CGFloat?
    var preferred: CGFloat = 0
    var resistance: UILayoutPriority?
    var hugging: UILayoutPriority?

    @MainActor
    func make(_ text: String) -> (view: UIView, label: UILabel) {
      let card = UIView()
      let label = UILabel()
      label.numberOfLines = 0
      label.text = text
      label.preferredMaxLayoutWidth = preferred
      if let resistance = resistance {
        label.setContentCompressionResistancePriority(resistance, for: .horizontal)
      }
      if let hugging = hugging { label.setContentHuggingPriority(hugging, for: .horizontal) }
      var content: UIView = inStack ? UIStackView(arrangedSubviews: [label]) : label
      if inControl {
        let control = PlainControl()
        fill(control, with: content)
        content = control
      }
      content.translatesAutoresizingMaskIntoConstraints = false
      card.addSubview(content)
      let end = card.trailingAnchor
      NSLayoutConstraint.activate([
        content.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
        content.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
        fills
          ? end.constraint(equalTo: content.trailingAnchor, constant: 10)
          : end.constraint(greaterThanOrEqualTo: content.trailingAnchor, constant: 10),
        card.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: 10),
      ])
      if let most = most {
        let limit = label.widthAnchor.constraint(lessThanOrEqualToConstant: most)
        limit.priority = mostPriority
        limit.isActive = true
      }
      if let wanted = wanted {
        let width = card.widthAnchor.constraint(equalToConstant: wanted)
        width.priority = UILayoutPriority(500)
        width.isActive = true
      }
      return (card, label)
    }
  }

  private let cards = [
    Card(name: "label"),
    Card(name: "stack", inStack: true),
    Card(name: "most", most: 100),
    Card(name: "stack, most", inStack: true, most: 100),
    Card(name: "preferred", preferred: 100),
    Card(name: "stack, preferred", inStack: true, preferred: 100),
    Card(name: "required, most", most: 200, resistance: .required),
    Card(
      name: "required, almost most", most: 200, mostPriority: UILayoutPriority(999),
      resistance: .required),
    Card(name: "hugs, wanted", wanted: 340, hugging: .defaultHigh),
    Card(name: "resists as it hugs", resistance: .defaultLow),
    Card(name: "hugs", hugging: .required),
    Card(name: "ends before", fills: false),
    Card(name: "control", inControl: true),
  ]

  /// UIKit went from one label to the other, as both could give way and wrap their lines.
  func testEndsTheLayoutOfAStackWithTwoLabelsThatWrap() {
    func makeLabels() -> [UILabel] {
      (0..<2).map { _ in
        let label = CountedLabel()
        label.text = "words words words"
        label.font = .systemFont(ofSize: 17)
        label.numberOfLines = 0
        return label
      }
    }
    func makeButton() -> UIButton {
      let button = UIButton(type: .system)
      button.setTitle("words", for: .normal)
      return button
    }
    func makeStack() -> UIView {
      let stack = UIStackView(arrangedSubviews: [makeButton()])
      stack.axis = .vertical
      stack.alignment = .leading
      return stack
    }
    func makeColumn() -> UIView {
      let column = HLinearLayout(.vertical)
      column.addView(makeButton(), HLinearLayout.LayoutParams(width: wrap, height: wrap))
      return column
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    // Where it did so on an iPhone or an iPad.
    let kinds: [(String, () -> UIView, [ClosedRange<CGFloat>])] = [
      ("stack", makeStack, [206...211]), ("column", makeColumn, [141...155, 233...250]),
    ]
    for (kind, make, ranges) in kinds {
      let widths = ranges.flatMap { stride(from: $0.lowerBound, through: $0.upperBound, by: 0.5) }
      for width in widths {
        let small = Box(40, 40)
        let labels = makeLabels()
        let row = UIStackView(arrangedSubviews: [small] + labels + [make()])
        row.spacing = 4
        let native = UIStackView(arrangedSubviews: [row])
        native.axis = .vertical
        let group = HLinearLayout(.vertical)
        group.addView(native, HLinearLayout.LayoutParams(width: wrap, height: wrap))
        group.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(group)
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: window.leadingAnchor),
          group.topAnchor.constraint(equalTo: window.topAnchor),
          group.widthAnchor.constraint(equalToConstant: width),
        ])
        CountedLabel.asks = 0
        window.layoutIfNeeded()
        runMainQueue()
        window.layoutIfNeeded()
        XCTAssertLessThan(CountedLabel.asks, CountedLabel.most, "\(kind), \(width)")
        group.removeFromSuperview()
      }
    }
  }

  /// One that is given its size is not measured, but UIKit has its labels give way as well.
  func testEndsTheLayoutOfLabelsInAViewOfAGivenSize() {
    func makeColumn(_ row: UIView) -> UIView {
      let column = UIStackView(arrangedSubviews: [row])
      column.axis = .vertical
      return column
    }
    func makeFilled(_ row: UIView) -> UIView {
      let card = UIView()
      row.translatesAutoresizingMaskIntoConstraints = false
      card.addSubview(row)
      NSLayoutConstraint.activate([
        row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
        row.trailingAnchor.constraint(equalTo: card.trailingAnchor),
        row.topAnchor.constraint(equalTo: card.topAnchor),
        row.bottomAnchor.constraint(equalTo: card.bottomAnchor),
      ])
      return card
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let kinds: [(String, (UIView) -> UIView)] = [("column", makeColumn), ("card", makeFilled)]
    for (kind, make) in kinds {
      for height in [Int32(300 * UIScreen.main.scale), match] {
        for width in stride(from: CGFloat(200), through: 230, by: 1) {
          let labels = (0..<2).map { _ -> UILabel in
            let label = CountedLabel()
            label.text = "words words words"
            label.font = .systemFont(ofSize: 17)
            label.numberOfLines = 0
            return label
          }
          let button = UIButton(type: .system)
          button.setTitle("words", for: .normal)
          let buttons = UIStackView(arrangedSubviews: [button])
          buttons.axis = .vertical
          buttons.alignment = .leading
          let row = UIStackView(arrangedSubviews: [Box(40, 40)] + labels + [buttons])
          row.spacing = 4
          let native = make(row)
          let group = HLinearLayout(.vertical)
          group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
          group.addView(native, HLinearLayout.LayoutParams(width: match, height: height))
          window.addSubview(group)
          for text in ["words words words", "words words", "words words words words"] {
            CountedLabel.asks = 0
            labels[0].text = text
            native.requestLayoutAround()
            window.layoutIfNeeded()
            runMainQueue()
            window.layoutIfNeeded()
            XCTAssertLessThan(
              CountedLabel.asks, CountedLabel.most, "\(kind), \(height), \(width), \(text)")
          }
          let resistance = labels.map {
            $0.contentCompressionResistancePriority(for: .horizontal).rawValue
          }
          XCTAssertEqual(resistance, [750, 749.99], "\(kind), \(height), \(width)")
          native.removeFromSuperview()
          XCTAssertEqual(
            labels[0].contentCompressionResistancePriority(for: .horizontal), .defaultHigh)
          group.removeFromSuperview()
        }
      }
    }
  }

  /// With two labels that resisted just as much, the stack kept the height of a line less for some.
  func testHasTheLinesOfALabelNextToAnotherInAStackAfterItsWidth() {
    let words = "many words in a text of a few lines that wrap here and there as they come along"
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for count in stride(from: 12, through: 78, by: 6) {
      let icon = makeLabel("icon")
      icon.numberOfLines = 1
      let label = makeLabel(String(words.prefix(count)))
      let stack = UIStackView(arrangedSubviews: [icon, label])
      stack.alignment = .top
      let group = HFrameLayout()
      group.addView(stack, HFrameLayout.LayoutParams(width: match, height: wrap))
      window.addSubview(group)
      for width in [CGFloat(300), 120, 200, 90, 320, 150] {
        group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
        window.layoutIfNeeded()
        let lines = label.sizeThatFits(CGSize(width: label.bounds.width, height: 0)).height
        XCTAssertEqual(stack.bounds.height, lines, accuracy: 1, "\(count) in \(width)")
      }
      group.removeFromSuperview()
    }
  }

  /// It was measured for a width that the buttons did not give way to, and had a line too few.
  func testHasTheLinesOfACardBetweenButtonsAfterARequest() {
    let words = "many words in a text of a few lines that wrap here and there as they come along"
    func makeButton() -> UIButton {
      let button = UIButton(type: .system)
      button.setTitle("words", for: .normal)
      return button
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for count in [19, 44, 79] {
      for width in stride(from: 150, through: 390, by: 5) {
        let label = makeLabel(String(words.prefix(count)))
        let stack = UIStackView(arrangedSubviews: [makeButton(), makeCard(label), makeButton()])
        let group = HLinearLayout(.vertical)
        group.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
        window.addSubview(group)
        window.layoutIfNeeded()
        for time in 0..<3 {
          stack.requestLayoutAround()
          window.layoutIfNeeded()
          // A word may not fit in less.
          if label.bounds.width < 40 { continue }
          let lines = label.sizeThatFits(CGSize(width: label.bounds.width, height: 0)).height
          XCTAssertGreaterThan(label.bounds.height, lines - 1, "\(count) in \(width), \(time)")
        }
        group.removeFromSuperview()
      }
    }
  }

  /// Two layouts next to each other resist just as much as well. On iOS 18 UIKit went from one to the
  /// other thousands of times.
  func testEndsTheLayoutOfAStackWithTwoLayoutsThatWrap() {
    final class Counted: HLinearLayout {
      static var measures = 0

      override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
        Counted.measures += 1
        super.onMeasure(widthSpec, heightSpec)
      }
    }
    func makeText(_ count: Int) -> UILabel {
      let label = UILabel()
      label.text = Array(repeating: "words", count: count).joined(separator: " ")
      label.font = .systemFont(ofSize: 17)
      label.numberOfLines = 0
      return label
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.isHidden = false
    for width in [CGFloat(120), 162, 168, 174, 210, 219, 225, 261, 267, 273] {
      let first = Counted(.vertical)
      first.addView(makeText(9), HLinearLayout.LayoutParams(width: match, height: wrap))
      first.addView(makeText(6), HLinearLayout.LayoutParams(width: 150, height: wrap))
      let second = Counted(.vertical)
      second.addView(makeText(6), HLinearLayout.LayoutParams(width: wrap, height: wrap))
      let row = UIStackView(arrangedSubviews: [makeText(7), first, second])
      row.spacing = 4
      let group = Counted(.vertical)
      group.addView(row, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      group.translatesAutoresizingMaskIntoConstraints = false
      let screen = UIView(frame: window.bounds)
      screen.addSubview(group)
      NSLayoutConstraint.activate([
        group.leadingAnchor.constraint(equalTo: screen.leadingAnchor),
        group.topAnchor.constraint(equalTo: screen.topAnchor),
        group.widthAnchor.constraint(equalToConstant: width),
      ])
      window.addSubview(screen)
      for part in ["at first", "without the second"] {
        Counted.measures = 0
        window.layoutIfNeeded()
        runMainQueue()
        window.layoutIfNeeded()
        XCTAssertLessThan(Counted.measures, 200, "\(width), \(part)")
        second.isHidden = true
        row.requestLayoutAround()
      }
      screen.removeFromSuperview()
    }
  }

  /// A text that does not scroll wraps its lines as a label does.
  func testEndsTheLayoutOfAStackWithTwoTextsThatWrap() {
    final class Counted: UITextView {
      static var asks = 0

      override var intrinsicContentSize: CGSize {
        Counted.asks += 1
        return Counted.asks > CountedLabel.most ? .zero : super.intrinsicContentSize
      }
    }
    func makeText() -> UITextView {
      let text = Counted()
      text.text = "words words words"
      text.font = .systemFont(ofSize: 17)
      text.isScrollEnabled = false
      return text
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    window.isHidden = false
    for width in stride(from: CGFloat(320), through: 330, by: 0.5) {
      let button = UIButton(type: .system)
      button.setTitle("words", for: .normal)
      let row = UIStackView(arrangedSubviews: [Box(120, 120), makeText(), makeText(), button])
      row.spacing = 4
      let group = HLinearLayout(.vertical)
      group.addView(row, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      group.translatesAutoresizingMaskIntoConstraints = false
      window.addSubview(group)
      NSLayoutConstraint.activate([
        group.leadingAnchor.constraint(equalTo: window.leadingAnchor),
        group.topAnchor.constraint(equalTo: window.topAnchor),
        group.widthAnchor.constraint(equalToConstant: width),
      ])
      Counted.asks = 0
      window.layoutIfNeeded()
      runMainQueue()
      window.layoutIfNeeded()
      XCTAssertLessThan(Counted.asks, CountedLabel.most, "\(width)")
      XCTAssertEqual(
        row.arrangedSubviews.map {
          $0.contentCompressionResistancePriority(for: .horizontal).rawValue
        }, [750, 750, 749.99, 750])
      group.removeFromSuperview()
    }
  }

  /// A card with the label in it, 10 points from its edges or from those of the guide.
  private func makeCard(
    _ label: UIView, in card: UIView = UIView(), guide: UILayoutGuide? = nil
  ) -> UIView {
    label.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(
        equalTo: guide?.leadingAnchor ?? card.leadingAnchor, constant: 10),
      label.trailingAnchor.constraint(
        equalTo: guide?.trailingAnchor ?? card.trailingAnchor, constant: -10),
      label.topAnchor.constraint(equalTo: guide?.topAnchor ?? card.topAnchor, constant: 10),
      label.bottomAnchor.constraint(
        equalTo: guide?.bottomAnchor ?? card.bottomAnchor, constant: -10),
    ])
    return card
  }

  /// What is required in a view does not fit in no size, which UIKit may not come to an end with.
  func testHasRoomInNewViewsAsTheyAreMeasured() {
    final class Watched: UIView {
      var sizes: [CGSize] = []

      override func systemLayoutSizeFitting(
        _ size: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
        verticalFittingPriority vertical: UILayoutPriority
      ) -> CGSize {
        sizes.append(bounds.size)
        return super.systemLayoutSizeFitting(
          size, withHorizontalFittingPriority: horizontal, verticalFittingPriority: vertical)
      }
    }
    final class WatchedStack: UIStackView {
      var sizes: [CGSize] = []

      override func systemLayoutSizeFitting(
        _ size: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
        verticalFittingPriority vertical: UILayoutPriority
      ) -> CGSize {
        sizes.append(bounds.size)
        return super.systemLayoutSizeFitting(
          size, withHorizontalFittingPriority: horizontal, verticalFittingPriority: vertical)
      }
    }
    for way in ["frame", "constraints", "sizeThatFits"] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
      window.isHidden = false
      let group = HLinearLayout(.vertical)
      group.frame = CGRect(x: 0, y: 100, width: 200, height: 700)
      let label = makeLabel("words")
      let card = Watched()
      group.addView(
        makeCard(label, in: card), HLinearLayout.LayoutParams(width: wrap, height: wrap))
      let stacked = makeLabel("words")
      let stack = WatchedStack(arrangedSubviews: [stacked])
      group.addView(stack, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      // This has nothing that says how large it is.
      let plain = UIView()
      plain.addSubview(UIView())
      group.addView(plain, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      let hidden = makeCard(makeLabel("words"))
      group.addView(hidden, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      hidden.wrapper.visibility = .gone
      window.addSubview(group)
      // These ask for the size of the group before it is laid out.
      if way == "sizeThatFits" {
        _ = group.sizeThatFits(CGSize(width: 200, height: 700))
      } else if way == "constraints" {
        group.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: window.leadingAnchor),
          group.topAnchor.constraint(equalTo: window.topAnchor, constant: 100),
          group.widthAnchor.constraint(equalToConstant: 200),
        ])
      }
      window.layoutIfNeeded()
      for sizes in [card.sizes, stack.sizes] {
        XCTAssertFalse(sizes.isEmpty, way)
        XCTAssertFalse(sizes.contains(.zero), way)
      }
      XCTAssertEqual(card.bounds.width, label.intrinsicContentSize.width + 20, accuracy: 1)
      XCTAssertEqual(card.bounds.height, label.intrinsicContentSize.height + 20, accuracy: 1)
      XCTAssertEqual(stack.bounds.width, stacked.intrinsicContentSize.width, accuracy: 1)
      XCTAssertEqual(stack.bounds.height, stacked.intrinsicContentSize.height, accuracy: 1)
      XCTAssertEqual(plain.bounds.size, .zero)
      XCTAssertEqual(hidden.bounds.size, .zero)
      // It has its place now.
      let size = card.bounds.size
      card.sizes = []
      card.requestLayoutAround()
      window.layoutIfNeeded()
      XCTAssertEqual(Set(card.sizes.map { $0.width }), [size.width])
    }
  }

  /// The room that it is measured in is not what an animation begins with.
  func testDoesNotAnimateANewViewFromAllItsRoom() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    var kinds: [(String, (@escaping () -> Void) -> Void)] = [
      ("duration", { UIView.animate(withDuration: 0.5, animations: $0) })
    ]
    if #available(iOS 18, *) {
      kinds.append(("SwiftUI", { UIView.animate(.linear(duration: 0.5), changes: $0) }))
    }
    for (kind, animate) in kinds {
      let group = HLinearLayout(.vertical)
      group.frame = CGRect(x: 0, y: 100, width: 200, height: 700)
      window.addSubview(group)
      window.layoutIfNeeded()
      let card = makeCard(makeLabel("words"))
      group.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      animate { group.layoutIfNeeded() }
      XCTAssertEqual(card.bounds.width, 200, kind)
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
      XCTAssertLessThanOrEqual(card.layer.presentation()?.bounds.width ?? 0, 201, kind)
      group.removeFromSuperview()
    }
  }

  /// An app may ask for the height that an animation is to come to first.
  func testAnimatesANewViewFromTheSizeItHadAfterItWasMeasured() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for isAsked in [false, true] {
      let group = HLinearLayout(.vertical)
      group.frame = CGRect(x: 0, y: 100, width: 200, height: 700)
      window.addSubview(group)
      window.layoutIfNeeded()
      let card = makeCard(makeLabel("words"))
      group.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      if isAsked { _ = group.sizeThatFits(CGSize(width: 200, height: 700)) }
      UIView.animate(withDuration: 0.5) { group.layoutIfNeeded() }
      XCTAssertEqual(card.bounds.width, 200)
      XCTAssertTrue(
        card.layer.animationKeys()?.contains("bounds.size") == true, "asked: \(isAsked)")
      group.removeFromSuperview()
    }
  }

  /// A group may not lay out all that it measures, and one may be hidden or leave as it does.
  func testHasNewViewsAsTheyWereAfterTheyWereMeasured() {
    final class Measures: HFrameLayout {
      var onMeasured: (() -> Void)?

      override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
        super.onMeasure(widthSpec, heightSpec)
        onMeasured?()
        onMeasured = nil
      }
      override func onLayout(
        _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
      ) {}
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let cards = (0..<3).map { _ in makeCard(makeLabel("words")) }
    let group = Measures()
    for card in cards { group.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap)) }
    group.onMeasured = {
      cards[1].wrapper.visibility = .gone
      cards[2].removeFromSuperview()
      window.addSubview(cards[2])
    }
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
    window.addSubview(group)
    window.layoutIfNeeded()
    XCTAssertNil(group.onMeasured)
    for card in cards { XCTAssertEqual(card.bounds.size, .zero) }
    // Asking for a size requests no layout.
    let inner = HFrameLayout()
    let card = makeCard(makeLabel("words"))
    inner.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.addView(inner, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    window.layoutIfNeeded()
    XCTAssertEqual(card.bounds.size, .zero)
    _ = group.sizeThatFits(CGSize(width: 200, height: 800))
    window.layoutIfNeeded()
    XCTAssertEqual(card.bounds.size, .zero)
    // Neither does one come after the group has left.
    let other = HFrameLayout(frame: group.frame)
    let last = makeCard(makeLabel("words"))
    other.addView(last, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    window.addSubview(other)
    _ = other.sizeThatFits(CGSize(width: 200, height: 800))
    other.removeFromSuperview()
    XCTAssertEqual(last.bounds.size, .zero)
  }

  /// UIKit has it as far from the safe area as it was.
  func testKeepsTheOffsetOfANewScrollViewInTheSafeArea() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let inset = controller.view.safeAreaInsets.top
    for offset in [CGPoint.zero, CGPoint(x: 300, y: 250)] {
      for time in ["without", "before", "after"] {
        for top in [CGFloat(0), 30, 200] {
          let scroll = UIScrollView()
          scroll.contentSize = CGSize(width: 1000, height: 2000)
          scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
          let group = HLinearLayout(.vertical)
          let params = HLinearLayout.LayoutParams(width: match, height: wrap)
          params.topMargin = Int32(top * window.screen.scale)
          group.addView(scroll, params)
          group.frame = controller.view.bounds
          if time != "after" { scroll.contentOffset = offset }
          controller.view.addSubview(group)
          if time != "without" { _ = group.sizeThatFits(group.bounds.size) }
          if time == "after" { scroll.contentOffset = offset }
          window.layoutIfNeeded()
          let name = "\(offset), \(time) it is asked, at \(top)"
          XCTAssertEqual(scroll.bounds.size, CGSize(width: 400, height: 100), name)
          XCTAssertEqual(scroll.contentOffset.x, offset.x, name)
          XCTAssertEqual(
            scroll.contentOffset.y, offset.y - max(inset - top, 0), accuracy: 0.5, name)
          group.removeFromSuperview()
        }
      }
    }
  }

  func testStartsANewScrollViewAtTheInsetItGotAfterItWasMeasured() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let scroll = UIScrollView()
    scroll.contentSize = CGSize(width: 1000, height: 2000)
    scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
    let group = HLinearLayout(.vertical)
    group.addView(scroll, HLinearLayout.LayoutParams(width: match, height: wrap))
    group.frame = controller.view.bounds
    controller.view.addSubview(group)
    _ = group.sizeThatFits(group.bounds.size)
    scroll.contentInset.top = 24
    window.layoutIfNeeded()
    XCTAssertEqual(
      scroll.adjustedContentInset.top, controller.view.safeAreaInsets.top + 24, accuracy: 0.5)
    XCTAssertEqual(scroll.contentOffset.y, -scroll.adjustedContentInset.top, accuracy: 0.5)
  }

  /// A list has no height of its own in UIKit, so what is next to it has the height it wants.
  func testLeavesItsHeightToWhatIsNextToALayoutWithAList() {
    final class Rows: NSObject, UITableViewDataSource, UICollectionViewDataSource {
      func tableView(_ view: UITableView, numberOfRowsInSection section: Int) -> Int { 40 }

      func tableView(_ view: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        UITableViewCell()
      }

      func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        40
      }

      func collectionView(_ view: UICollectionView, cellForItemAt path: IndexPath)
        -> UICollectionViewCell
      {
        view.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
      }
    }
    let rows = Rows()
    func makeTable() -> UIView {
      let table = UITableView()
      table.dataSource = rows
      return table
    }
    func makeCollection() -> UIView {
      let view = UICollectionView(frame: .zero, collectionViewLayout: UICollectionViewFlowLayout())
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      view.dataSource = rows
      return view
    }
    func makeText() -> UIView {
      let text = UITextView()
      text.text = String(repeating: "many words ", count: 1000)
      return text
    }
    func makeButton() -> UIView {
      let button = UIButton(type: .system)
      button.setTitle("words", for: .normal)
      return button
    }
    func makeField() -> UIView {
      let field = UITextField()
      field.borderStyle = .roundedRect
      return field
    }
    let lists: [(String, () -> UIView)] = [
      ("table", makeTable), ("collection", makeCollection), ("text", makeText),
    ]
    let others: [(String, () -> UIView)] = [
      ("lines", { self.makeLabel(String(repeating: "many words ", count: 12)) }),
      ("line", { self.makeLabel("words") }), ("button", makeButton), ("field", makeField),
    ]
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for (list, makeList) in lists {
      for (kind, makeOther) in others {
        for isAbove in [true, false] {
          for isInStack in [true, false] {
            let other = makeOther()
            let content = makeList()
            let group = HLinearLayout(.vertical)
            group.addView(makeLabel("title"))
            let params = HLinearLayout.LayoutParams(width: match, height: 0)
            params.weight = 1
            group.addView(content, params)
            let views = isAbove ? [other, group] : [group, other]
            let outer: UIView
            if isInStack {
              let stack = UIStackView(arrangedSubviews: views)
              stack.axis = .vertical
              outer = stack
            } else {
              outer = UIView()
              for view in views {
                view.translatesAutoresizingMaskIntoConstraints = false
                outer.addSubview(view)
                NSLayoutConstraint.activate([
                  view.leadingAnchor.constraint(equalTo: outer.leadingAnchor),
                  view.trailingAnchor.constraint(equalTo: outer.trailingAnchor),
                ])
              }
              NSLayoutConstraint.activate([
                views[0].topAnchor.constraint(equalTo: outer.topAnchor),
                views[1].topAnchor.constraint(equalTo: views[0].bottomAnchor),
                views[1].bottomAnchor.constraint(equalTo: outer.bottomAnchor),
              ])
            }
            outer.frame = window.bounds
            window.addSubview(outer)
            for time in 0..<2 {
              window.layoutIfNeeded()
              let name = "\(list), \(kind), \(isAbove), \(isInStack), \(time)"
              let height = other.sizeThatFits(CGSize(width: 400, height: 0)).height
              XCTAssertEqual(other.bounds.height, height, accuracy: 1, name)
              XCTAssertGreaterThan(content.bounds.height, 600, name)
              group.requestLayout()
            }
            outer.removeFromSuperview()
          }
        }
      }
    }
  }

  func testOnlyYieldsItsHeightForAListOfAnyHeight() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let group = HLinearLayout(.vertical)
    let stack = UIStackView(arrangedSubviews: [group])
    stack.axis = .vertical
    stack.frame = window.bounds
    window.addSubview(stack)
    func priorities() -> [Float] {
      window.layoutIfNeeded()
      return [
        group.contentHuggingPriority(for: .vertical).rawValue,
        group.contentCompressionResistancePriority(for: .vertical).rawValue,
      ]
    }
    group.addView(makeLabel("words"))
    XCTAssertEqual(priorities(), [250, 750])
    // Also one further down.
    let inner = HFrameLayout()
    let scroll = UIScrollView()
    inner.addView(scroll, HFrameLayout.LayoutParams(width: match, height: match))
    group.addView(inner, HLinearLayout.LayoutParams(width: match, height: match))
    XCTAssertEqual(priorities(), [1, 250])
    inner.visibility = .gone
    XCTAssertEqual(priorities(), [250, 750])
    inner.visibility = .visible
    XCTAssertEqual(priorities(), [1, 250])
    scroll.wrapper.layoutParams = HFrameLayout.LayoutParams(width: match, height: 100)
    XCTAssertEqual(priorities(), [250, 750])
    scroll.wrapper.layoutParams = HFrameLayout.LayoutParams(width: match, height: wrap)
    XCTAssertEqual(priorities(), [1, 250])
    let height = scroll.heightAnchor.constraint(equalToConstant: 100)
    height.isActive = true
    scroll.requestLayoutAround()
    XCTAssertEqual(priorities(), [250, 750])
    height.isActive = false
    scroll.requestLayoutAround()
    XCTAssertEqual(priorities(), [1, 250])
    // Those of the app stay, even if they are as they were.
    group.setContentCompressionResistancePriority(.defaultHigh, for: .vertical)
    XCTAssertEqual(priorities(), [1, 750])
    inner.removeFromSuperview()
    XCTAssertEqual(priorities(), [250, 750])
    group.setContentHuggingPriority(.defaultLow, for: .vertical)
    group.addView(inner, HLinearLayout.LayoutParams(width: match, height: match))
    XCTAssertEqual(priorities(), [250, 750])
    // One in another layout is measured by that.
    XCTAssertEqual(inner.contentHuggingPriority(for: .vertical), .defaultLow)
  }

  /// UIKit has one whose content fits in it, or has no size yet, begin at the inset.
  func testStartsANewScrollViewWhereUIKitDoes() {
    final class Items: NSObject, UICollectionViewDataSource {
      let count: Int
      init(_ count: Int) { self.count = count }

      func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        count
      }

      func collectionView(_ view: UICollectionView, cellForItemAt path: IndexPath)
        -> UICollectionViewCell
      {
        view.dequeueReusableCell(withReuseIdentifier: "cell", for: path)
      }
    }
    let items = [Items(2), Items(30)]
    func makeCollection(_ items: Items) -> UIScrollView {
      let flow = UICollectionViewFlowLayout()
      flow.scrollDirection = .horizontal
      flow.itemSize = CGSize(width: 60, height: 40)
      let view = UICollectionView(frame: .zero, collectionViewLayout: flow)
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      view.dataSource = items
      view.contentInset.left = 16
      return view
    }
    func makeConstrained(_ axis: NSLayoutConstraint.Axis) -> UIScrollView {
      let scroll = UIScrollView()
      let stack = UIStackView(arrangedSubviews: (0..<30).map { makeLabel("chip \($0)") })
      stack.axis = axis
      stack.translatesAutoresizingMaskIntoConstraints = false
      scroll.addSubview(stack)
      let content = scroll.contentLayoutGuide
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: content.leadingAnchor),
        stack.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        stack.topAnchor.constraint(equalTo: content.topAnchor),
        stack.bottomAnchor.constraint(equalTo: content.bottomAnchor),
      ])
      if axis == .horizontal { scroll.contentInset.left = 16 } else { scroll.contentInset.top = 20 }
      return scroll
    }
    func makeSmall() -> UIScrollView {
      let scroll = UIScrollView()
      scroll.contentSize = CGSize(width: 100, height: 50)
      scroll.contentInset = UIEdgeInsets(top: 20, left: 16, bottom: 0, right: 0)
      return scroll
    }
    let kinds: [(String, () -> UIScrollView)] = [
      ("2 items", { makeCollection(items[0]) }), ("30 items", { makeCollection(items[1]) }),
      ("chips", { makeConstrained(.horizontal) }), ("page", { makeConstrained(.vertical) }),
      ("small", makeSmall),
    ]
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let view: UIView = controller.view
    for (name, make) in kinds {
      for top in [CGFloat(0), 200] {
        for isAsked in [false, true] {
          let twin = make()
          twin.translatesAutoresizingMaskIntoConstraints = false
          view.addSubview(twin)
          NSLayoutConstraint.activate([
            twin.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            twin.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            twin.topAnchor.constraint(equalTo: view.topAnchor, constant: top),
            twin.heightAnchor.constraint(equalToConstant: 100),
          ])
          window.layoutIfNeeded()

          let scroll = make()
          scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
          let group = HLinearLayout(.vertical)
          let params = HLinearLayout.LayoutParams(width: match, height: wrap)
          params.topMargin = Int32(top * window.screen.scale)
          group.addView(scroll, params)
          group.frame = view.bounds
          view.addSubview(group)
          if isAsked { _ = group.sizeThatFits(group.bounds.size) }
          window.layoutIfNeeded()
          let what = "\(name) at \(top), \(isAsked)"
          XCTAssertEqual(scroll.bounds.size, twin.bounds.size, what)
          XCTAssertEqual(scroll.contentOffset.x, twin.contentOffset.x, accuracy: 0.5, what)
          XCTAssertEqual(scroll.contentOffset.y, twin.contentOffset.y, accuracy: 0.5, what)
          group.removeFromSuperview()
          twin.removeFromSuperview()
        }
      }
    }
  }

  /// The first lines were below the bars.
  func testStartsANewTextBelowTheSafeArea() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    for hasBar in [false, true] {
      for hasLabel in [false, true] {
        for count in [5, 60, 300] {
          let text = UITextView()
          text.font = .systemFont(ofSize: 17)
          text.text = (0..<count).map { "line \($0)" }.joined(separator: "\n")
          let group = HLinearLayout(.vertical)
          if hasLabel { group.addView(makeLabel("title")) }
          let params = HLinearLayout.LayoutParams(width: match, height: 0)
          params.weight = 1
          group.addView(text, params)
          let controller = UIViewController()
          let view: UIView = controller.view
          group.translatesAutoresizingMaskIntoConstraints = false
          view.addSubview(group)
          NSLayoutConstraint.activate([
            group.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            group.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            group.topAnchor.constraint(equalTo: view.topAnchor),
            group.bottomAnchor.constraint(equalTo: view.bottomAnchor),
          ])
          controller.additionalSafeAreaInsets.top = 70
          window.rootViewController =
            hasBar ? UINavigationController(rootViewController: controller) : controller
          window.isHidden = false
          window.layoutIfNeeded()
          runMainQueue()
          window.layoutIfNeeded()
          let name = "\(hasBar), \(hasLabel), \(count)"
          XCTAssertEqual(
            text.contentOffset.y, -text.adjustedContentInset.top, accuracy: 0.5, name)
          if count > 5 { XCTAssertGreaterThan(text.adjustedContentInset.top, 30, name) }
        }
      }
    }
  }

  /// UIKit moves a new scroll view to its inset as that changes, if all of the content fits in it.
  func testKeepsTheOffsetOfANewScrollViewThatGetsAnInsetAfterItWasMeasured() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    /// The offset, what is added to the insets at the top and the left, and the offset after that.
    let changes: [(offset: CGPoint, top: CGFloat, left: CGFloat, expected: CGPoint)] = [
      (CGPoint(x: 0, y: 500), 24, 0, CGPoint(x: 0, y: 476)),
      (CGPoint(x: 0, y: 500), 0, 16, CGPoint(x: -16, y: 500)),
      (CGPoint(x: 300, y: 0), 24, 0, CGPoint(x: 300, y: -24)),
    ]
    for (offset, top, left, expected) in changes {
      let name = "\(offset), \(top), \(left)"
      let scroll = UIScrollView()
      scroll.contentInsetAdjustmentBehavior = .never
      scroll.contentSize = CGSize(width: 1000, height: 2000)
      scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
      scroll.contentOffset = offset
      let group = HLinearLayout(.vertical)
      group.addView(scroll, HLinearLayout.LayoutParams(width: match, height: wrap))
      group.frame = CGRect(x: 0, y: 0, width: 400, height: 900)
      window.addSubview(group)
      _ = group.sizeThatFits(group.bounds.size)
      scroll.contentInset = UIEdgeInsets(top: top, left: left, bottom: 0, right: 0)
      window.layoutIfNeeded()
      XCTAssertEqual(scroll.contentOffset.x, expected.x, accuracy: 0.5, name)
      XCTAssertEqual(scroll.contentOffset.y, expected.y, accuracy: 0.5, name)
      group.removeFromSuperview()
    }
  }

  func testKeepsTheOffsetOfANewScrollView() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let scroll = UIScrollView()
    scroll.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 1000, height: 100)))
    scroll.contentSize = CGSize(width: 1000, height: 100)
    scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
    scroll.contentOffset = CGPoint(x: 300, y: 0)
    let group = HLinearLayout(.vertical)
    group.addView(scroll, HLinearLayout.LayoutParams(width: match, height: wrap))
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
    window.addSubview(group)
    window.layoutIfNeeded()
    XCTAssertEqual(scroll.bounds.size, CGSize(width: 200, height: 100))
    XCTAssertEqual(scroll.contentOffset.x, 300)
  }

  /// It has none before it has its place, and all of it for a size that covers the screen.
  func testHasRoomForTheSafeAreaOnlyWhereANewViewIsInIt() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let kinds: [(String, () -> UIView)] = [
      (
        "margins",
        {
          let card = UIView()
          return self.makeCard(self.makeLabel("words"), in: card, guide: card.layoutMarginsGuide)
        }
      ),
      (
        "safe area",
        {
          let card = UIView()
          return self.makeCard(self.makeLabel("words"), in: card, guide: card.safeAreaLayoutGuide)
        }
      ),
      (
        "stack",
        {
          let stack = UIStackView(arrangedSubviews: [self.makeLabel("words")])
          stack.isLayoutMarginsRelativeArrangement = true
          return stack
        }
      ),
    ]
    for (name, make) in kinds {
      for top in [Int32(0), 20, 200] {
        let card = make()
        let group = HLinearLayout(.vertical)
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = Int32(CGFloat(top) * window.screen.scale)
        group.addView(card, params)
        group.frame = controller.view.bounds
        controller.view.addSubview(group)
        window.layoutIfNeeded()
        let first = card.frameInLayout
        card.requestLayoutAround()
        window.layoutIfNeeded()
        XCTAssertEqual(first, card.frameInLayout, "\(name) at \(top)")
        XCTAssertEqual(first.minY, CGFloat(top), accuracy: 0.5)
        // Neither does one that comes later.
        let later = make()
        group.addView(later, HLinearLayout.LayoutParams(width: match, height: wrap))
        window.layoutIfNeeded()
        let place = later.frameInLayout
        later.requestLayoutAround()
        window.layoutIfNeeded()
        XCTAssertEqual(place, later.frameInLayout, "\(name) after one at \(top)")
        group.removeFromSuperview()
      }
      // Those at the end are in the safe area as long as the others are too high.
      for count in [3, 8, 10, 16] {
        let cards = (0..<count).map { _ in make() }
        let group = HLinearLayout(.vertical)
        for card in cards {
          group.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
        }
        group.frame = controller.view.bounds
        controller.view.addSubview(group)
        window.layoutIfNeeded()
        let first = cards.map { $0.frameInLayout }
        for _ in 0..<4 {
          for card in cards { card.requestLayoutAround() }
          window.layoutIfNeeded()
        }
        XCTAssertEqual(first, cards.map { $0.frameInLayout }, "\(count) with \(name)")
        group.removeFromSuperview()
      }
    }
  }

  /// The margins are as much higher as it is below the edge, and it is as much further below it then.
  func testHasAllOfTheSafeAreaForANewViewThatIsJustBelowItsEdge() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 0, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let scale = window.screen.scale
    let edge = 900 - controller.view.safeAreaInsets.bottom
    var mostLayouts = 0
    func place(at top: CGFloat, inScrollView: Bool = false) -> CGRect {
      let card = UIView()
      _ = makeCard(makeLabel("words"), in: card, guide: card.layoutMarginsGuide)
      let group = CountingLayout(.vertical)
      let params = HLinearLayout.LayoutParams(width: match, height: wrap)
      params.topMargin = Int32((top * scale).rounded())
      group.addView(card, params)
      let scroll = UIScrollView(frame: controller.view.bounds)
      if inScrollView {
        scroll.contentInsetAdjustmentBehavior = .never
        controller.view.addSubview(scroll)
        fill(scroll, with: group)
        group.widthAnchor.constraint(equalTo: scroll.widthAnchor).isActive = true
      } else {
        group.frame = controller.view.bounds
        controller.view.addSubview(group)
      }
      window.layoutIfNeeded()
      mostLayouts = max(mostLayouts, group.layouts)
      let first = card.frameInLayout
      for _ in 0..<4 {
        card.requestLayoutAround()
        window.layoutIfNeeded()
      }
      XCTAssertEqual(first, card.frameInLayout, "at \(top), \(inScrollView)")
      group.removeFromSuperview()
      scroll.removeFromSuperview()
      return first
    }
    let height = place(at: 200).height
    for pixels in [-3, -1, 0] as [CGFloat] {
      let card = place(at: edge - height + pixels / scale)
      XCTAssertEqual(card.height, height, accuracy: 0.01, "\(pixels) pixels below the edge")
      let free = place(at: edge - height + pixels / scale, inScrollView: true)
      XCTAssertEqual(
        free.height, height, accuracy: 0.01, "\(pixels) pixels below in a scroll view")
    }
    for pixels in [1, 2, 3, 10, 50] as [CGFloat] {
      let top = edge - height + pixels / scale
      let card = place(at: top)
      XCTAssertEqual(card.maxY, 900, accuracy: 0.01, "\(pixels) pixels below the edge")
      // Nothing limits its height there.
      let free = place(at: top, inScrollView: true)
      XCTAssertEqual(
        free.height, height + 900 - edge, accuracy: 0.5, "\(pixels) pixels below in a scroll view")
    }
    XCTAssertLessThan(mostLayouts, 16)
  }

  /// What resists as a required one may not fit in the width. The lines wrap for that anyway.
  func testHasTheLinesOfATextNextToWhatDoesNotFit() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for axis in [NSLayoutConstraint.Axis.vertical, .horizontal] {
      for width in stride(from: CGFloat(120), through: 390, by: 15) {
        let title = makeLabel("A title that is long and has to be in a single line")
        title.numberOfLines = 1
        title.setContentCompressionResistancePriority(.required, for: .horizontal)
        let text = makeLabel("many words in a text of a few lines that wrap here and there")
        let stack = UIStackView(arrangedSubviews: [title, text])
        stack.axis = axis
        if axis == .horizontal { stack.distribution = .fillEqually }
        let group = HLinearLayout(.vertical)
        group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
        group.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        window.addSubview(group)
        window.layoutIfNeeded()
        let room = CGSize(width: text.bounds.width, height: 0)
        XCTAssertGreaterThan(
          text.bounds.height, text.sizeThatFits(room).height - 1, "\(axis.rawValue), \(width)")
        XCTAssertEqual(stack.bounds.width, width, accuracy: 0.5)
        group.removeFromSuperview()
      }
    }
  }

  func testHasTheLinesOfATextBelowARequiredWidthThatDoesNotFit() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for params in [match, wrap] {
      for width in stride(from: CGFloat(150), through: 330, by: 30) {
        let wide = UIView()
        wide.widthAnchor.constraint(equalToConstant: 250).isActive = true
        wide.heightAnchor.constraint(equalToConstant: 30).isActive = true
        let text = makeLabel("many words in a text of a few lines that wrap here and there")
        let card = UIView()
        for view in [wide, text] {
          view.translatesAutoresizingMaskIntoConstraints = false
          card.addSubview(view)
          NSLayoutConstraint.activate([
            view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
            view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
          ])
        }
        NSLayoutConstraint.activate([
          wide.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
          text.topAnchor.constraint(equalTo: wide.bottomAnchor, constant: 10),
          text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
        ])
        let group = HLinearLayout(.vertical)
        group.addView(card, HLinearLayout.LayoutParams(width: params, height: wrap))
        group.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        window.addSubview(group)
        for time in 0..<2 {
          window.layoutIfNeeded()
          let room = CGSize(width: text.bounds.width, height: 0)
          XCTAssertGreaterThan(
            text.bounds.height, text.sizeThatFits(room).height - 1, "\(params), \(width), \(time)")
          XCTAssertLessThanOrEqual(card.bounds.width, width + 0.5)
          card.requestLayoutAround()
        }
        group.removeFromSuperview()
      }
    }
  }

  func testHasTheLabelsInAViewResistInTheirOrder() {
    let labels = (0..<3).map { _ in makeLabel("many words") }
    func resistance() -> [Float] {
      labels.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue }
    }
    let stack = UIStackView(arrangedSubviews: labels)
    let group = HLinearLayout(.vertical)
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
    group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    func layOut() {
      stack.requestLayoutAround()
      group.layoutIfNeeded()
    }
    for _ in 0..<3 {
      layOut()
      XCTAssertEqual(resistance(), [750, 749.99, 749.98])
    }
    // The app may give one another at any time.
    labels[1].setContentCompressionResistancePriority(.required, for: .horizontal)
    layOut()
    XCTAssertEqual(resistance(), [750, 999.8, 749.99])
    labels[0].removeFromSuperview()
    layOut()
    XCTAssertEqual(resistance(), [750, 999.8, 750])
    labels[1].setContentCompressionResistancePriority(.defaultHigh, for: .horizontal)
    layOut()
    XCTAssertEqual(resistance(), [750, 750, 749.99])
    // One that the app has given it is not to be that of another.
    let last = makeLabel("many words")
    last.setContentCompressionResistancePriority(UILayoutPriority(749.99), for: .horizontal)
    stack.addArrangedSubview(last)
    layOut()
    XCTAssertEqual(resistance(), [750, 750, 749.99])
    XCTAssertEqual(last.contentCompressionResistancePriority(for: .horizontal).rawValue, 749.98)
    // One of a single line keeps it next to those, but gives way to the width as well.
    let title = makeLabel("words")
    title.numberOfLines = 1
    title.setContentCompressionResistancePriority(.required, for: .horizontal)
    stack.addArrangedSubview(title)
    layOut()
    XCTAssertEqual(title.contentCompressionResistancePriority(for: .horizontal).rawValue, 999.85)
    stack.removeFromSuperview()
    XCTAssertEqual(resistance(), [750, 750, 750])
    XCTAssertEqual(last.contentCompressionResistancePriority(for: .horizontal).rawValue, 749.99)
    XCTAssertEqual(title.contentCompressionResistancePriority(for: .horizontal), .required)
  }

  /// It is to give way to what is next to it in the layout as well. Those of the others tell them
  /// apart already, and more of their lines would be cut.
  func testHasTheOnlyLabelInAViewResistLessThanWhatIsNextToIt() {
    let labels = [makeLabel("many words"), makeLabel("many words")]
    func resistance() -> [Float] {
      labels.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue }
    }
    let stack = UIStackView(arrangedSubviews: [labels[0], UISwitch()])
    let group = HLinearLayout(.vertical)
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
    group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    for _ in 0..<2 {
      stack.requestLayoutAround()
      group.layoutIfNeeded()
      XCTAssertEqual(resistance(), [749.995, 750])
    }
    stack.addArrangedSubview(labels[1])
    stack.requestLayoutAround()
    group.layoutIfNeeded()
    XCTAssertEqual(resistance(), [750, 749.99])
    labels[0].removeFromSuperview()
    stack.requestLayoutAround()
    group.layoutIfNeeded()
    XCTAssertEqual(resistance(), [750, 749.995])
    labels[1].setContentCompressionResistancePriority(.required, for: .horizontal)
    stack.requestLayoutAround()
    group.layoutIfNeeded()
    XCTAssertEqual(resistance(), [750, 999.795])
    stack.removeFromSuperview()
    XCTAssertEqual(resistance(), [750, 1000])
  }

  /// UIKit takes 0 for a label, but not for a constraint.
  func testMeasuresALabelThatDoesNotResistAtAll() {
    for value in [Float(0), 0.5, 1] {
      let label = makeLabel(String(repeating: "many words ", count: 12))
      label.setContentCompressionResistancePriority(UILayoutPriority(value), for: .horizontal)
      let stack = UIStackView(arrangedSubviews: [label])
      let group = HLinearLayout(.vertical)
      group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
      for width in [300, 200, 400] as [CGFloat] {
        group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
        stack.requestLayoutAround()
        group.layoutIfNeeded()
        let height = label.sizeThatFits(CGSize(width: width, height: 0)).height
        XCTAssertEqual(stack.bounds.height, height, accuracy: 1, "\(value), \(width)")
      }
      stack.removeFromSuperview()
      XCTAssertEqual(
        label.contentCompressionResistancePriority(for: .horizontal).rawValue, value)
    }
  }

  /// The app may have given another view one less, which is to give way before all of them.
  func testHasManyLabelsResistWithinOne() {
    let labels = (0..<150).map { _ in makeLabel("many words") }
    let stack = UIStackView(arrangedSubviews: labels)
    stack.axis = .vertical
    let group = HLinearLayout(.vertical)
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 8000)
    group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    for _ in 0..<2 {
      stack.requestLayoutAround()
      group.layoutIfNeeded()
      let all = labels.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue }
      XCTAssertEqual(all.first, 750)
      XCTAssertGreaterThan(all.last ?? 0, 749)
      XCTAssertEqual(all, all.sorted(by: >))
      XCTAssertEqual(Set(all).count, 150)
    }
    stack.removeFromSuperview()
    for label in labels {
      XCTAssertEqual(label.contentCompressionResistancePriority(for: .horizontal), .defaultHigh)
    }
  }

  func testHasALabelResistInTheOrderOfTheViewItGoesTo() {
    let labels = (0..<4).map { _ in makeLabel("many words") }
    func resistance() -> [Float] {
      labels.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue }
    }
    let first = UIStackView(arrangedSubviews: [labels[0], labels[1]])
    let second = UIStackView(arrangedSubviews: [labels[2], labels[3]])
    let group = HLinearLayout(.vertical)
    group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
    for stack in [first, second] {
      group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    }
    group.layoutIfNeeded()
    XCTAssertEqual(resistance(), [750, 749.99, 750, 749.99])
    func layOut() {
      for stack in [first, second] { stack.requestLayoutAround() }
      group.layoutIfNeeded()
    }
    first.addArrangedSubview(labels[3])
    layOut()
    // The third one is the only one in its stack now.
    XCTAssertEqual(resistance(), [750, 749.99, 749.995, 749.98])
    second.addArrangedSubview(labels[0])
    layOut()
    XCTAssertEqual(resistance(), [749.99, 750, 750, 749.99])
    first.removeFromSuperview()
    second.removeFromSuperview()
    XCTAssertEqual(resistance(), [750, 750, 750, 750])
  }

  /// A layout may wrap the lines in it as well, but one without a text that can keeps its room.
  func testHasTheLayoutsInAViewResistInTheirOrder() {
    func makeLayout(_ view: UIView) -> HLinearLayout {
      let layout = HLinearLayout(.vertical)
      layout.addView(view, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      return layout
    }
    let title = makeLabel("one")
    title.numberOfLines = 1
    let text = makeLabel("many words")
    let views = [
      makeLabel("many words"), makeLayout(text), Box(20, 20), makeLayout(title),
      makeLayout(makeLabel("many words")),
    ]
    func resistance() -> [Float] {
      views.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue }
    }
    let stack = UIStackView(arrangedSubviews: views)
    let group = HLinearLayout(.vertical)
    group.frame = CGRect(x: 0, y: 0, width: 300, height: 800)
    group.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    for _ in 0..<3 {
      stack.requestLayoutAround()
      group.layoutIfNeeded()
      XCTAssertEqual(resistance(), [750, 749.99, 750, 750, 749.98])
    }
    // It has none then.
    text.wrapper.visibility = .gone
    group.layoutIfNeeded()
    XCTAssertEqual(resistance(), [750, 750, 750, 750, 749.99])
    stack.removeFromSuperview()
    XCTAssertEqual(resistance(), [750, 750, 750, 750, 750])
  }

  /// It resists just as much as the label, which could take its room when it is measured again.
  func testLeavesItsWidthToWhatIsNextToALabelThatWraps() {
    func makeIcon() -> UIView {
      UIImageView(
        image: UIGraphicsImageRenderer(size: CGSize(width: 40, height: 40)).image { _ in })
    }
    func makeCard(_ views: [UIView]) -> UIView {
      let card = UIView()
      var before = card.leadingAnchor
      for view in views {
        view.translatesAutoresizingMaskIntoConstraints = false
        card.addSubview(view)
        NSLayoutConstraint.activate([
          view.leadingAnchor.constraint(equalTo: before, constant: 10),
          view.topAnchor.constraint(equalTo: card.topAnchor),
          card.bottomAnchor.constraint(greaterThanOrEqualTo: view.bottomAnchor),
        ])
        before = view.trailingAnchor
      }
      card.trailingAnchor.constraint(equalTo: before, constant: 10).isActive = true
      return card
    }
    func makeStack(_ views: [UIView]) -> UIView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.alignment = .top
      return stack
    }
    let makers: [(String, ([UIView]) -> UIView)] = [("card", makeCard), ("stack", makeStack)]
    let others: [(String, () -> UIView)] = [("switch", { UISwitch() }), ("icon", makeIcon)]
    for (container, make) in makers {
      for (kind, makeOther) in others {
        for isFirst in [true, false] {
          for width in [match, wrap] {
            let label = makeLabel(String(repeating: "many words ", count: 12))
            let other = makeOther()
            let native = make(isFirst ? [other, label] : [label, other])
            let group = HLinearLayout(.vertical)
            group.addView(native, HLinearLayout.LayoutParams(width: width, height: wrap))
            let name = "\(kind) in a \(container), \(isFirst ? "first" : "last"), \(width)"
            for (index, room) in ([300, 300, 500, 500, 300, 200, 500] as [CGFloat]).enumerated() {
              group.frame = CGRect(x: 0, y: 0, width: room, height: 800)
              native.requestLayoutAround()
              group.layoutIfNeeded()
              // UIKit alone chooses one of them the first time, when the label has no width yet.
              if index == 0 { continue }
              // It may get what the lines of the label leave, if it does not hug its content more.
              XCTAssertGreaterThan(
                other.bounds.width, other.intrinsicContentSize.width - 2, "\(name), \(index)")
              let height = label.sizeThatFits(CGSize(width: label.bounds.width, height: 0)).height
              XCTAssertEqual(native.bounds.height, height, accuracy: 1, "\(name), \(index)")
            }
            // The label gives way in the layout as well as when it is measured.
            native.removeFromSuperview()
            let resistance = label.contentCompressionResistancePriority(for: .horizontal)
            XCTAssertEqual(resistance, .defaultHigh, name)
          }
        }
      }
    }
  }

  /// The label had the width of its text before, or of the group.
  func testMeasuresACardWithALabelForItsTextAndRoomOfNow() {
    func words(_ count: Int) -> String {
      Array(repeating: "word", count: count).joined(separator: " ")
    }
    func put(_ card: UIView, in group: HViewGroup, _ width: CGFloat) {
      group.frame = CGRect(x: 0, y: 0, width: width, height: 2000)
      group.addView(card, HViewGroup.LayoutParams(width: wrap, height: wrap))
      group.layoutIfNeeded()
    }
    func column() -> HViewGroup {
      let layout = HLinearLayout()
      layout.orientation = .vertical
      return layout
    }
    let layouts: [(String, () -> HViewGroup)] = [
      ("frame", { HFrameLayout() }),
      ("row", { HLinearLayout() }),
      ("column", column),
    ]
    /// The words and the width of the group before and after.
    let changes: [((Int, CGFloat), (Int, CGFloat))] = [
      ((1, 350), (30, 350)),
      ((5, 350), (30, 350)),
      ((30, 350), (1, 350)),
      ((12, 150), (12, 300)),
      ((12, 300), (12, 150)),
      ((3, 150), (4, 350)),
    ]
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 2000))
    window.isHidden = false
    func check(_ name: String, _ layout: () -> HViewGroup, inWindow: Bool, _ kind: Card) {
      for (before, after) in changes {
        let card = kind.make(words(before.0))
        let group = layout()
        if inWindow { window.addSubview(group) }
        defer { group.removeFromSuperview() }
        put(card.view, in: group, before.1)
        group.frame.size.width = after.1
        card.label.text = words(after.0)
        card.view.requestLayoutAround()
        group.layoutIfNeeded()

        let fresh = kind.make(words(after.0))
        let freshGroup = layout()
        put(fresh.view, in: freshGroup, after.1)
        let message = "\(name), \(inWindow), \(kind.name), \(before), \(after)"
        XCTAssertEqual(card.view.frameInLayout, fresh.view.frameInLayout, message)
        XCTAssertEqual(card.label.frame, fresh.label.frame, message)
        if kind.preferred > 0 {
          XCTAssertEqual(card.label.preferredMaxLayoutWidth, kind.preferred, message)
        }
        XCTAssertEqual(
          card.label.contentHuggingPriority(for: .horizontal),
          kind.make("").label.contentHuggingPriority(for: .horizontal), message)
        // All of its lines are there.
        let lines = card.label.sizeThatFits(CGSize(width: card.label.bounds.width, height: 0))
        XCTAssertGreaterThanOrEqual(card.label.bounds.height, lines.height - 1, message)
      }
    }
    for (name, layout) in layouts {
      for inWindow in [false, true] {
        for card in cards { check(name, layout, inWindow: inWindow, card) }
      }
    }
  }

  private enum StackKind: CaseIterable {
    case stack, stackInStack, stackInCard, stacksInCard
  }

  /// A label of two lines and a button in stacks and a card, in a column that is placed by its frame
  /// or by constraints.
  private func makeStack(
    _ kind: StackKind, width: Int32, isByFrame: Bool = true, card: UIView = UIView()
  ) -> (host: UIView, column: WatchedColumn, native: UIView, views: [UIView]) {
    let button = UIButton(type: .custom)
    button.heightAnchor.constraint(equalToConstant: 30).isActive = true
    let views = [makeLabel("word word word word word"), button]
    var native: UIView = UIStackView(arrangedSubviews: views)
    (native as? UIStackView)?.axis = .vertical
    if kind == .stackInStack || kind == .stacksInCard {
      native = UIStackView(arrangedSubviews: [native])
    }
    if kind == .stackInCard || kind == .stacksInCard {
      fill(card, with: native)
      native = card
    }
    let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
    let column = WatchedColumn(.vertical)
    column.addView(native, HLinearLayout.LayoutParams(width: width, height: wrap))
    if isByFrame {
      column.frame = host.bounds
      host.addSubview(column)
    } else {
      column.translatesAutoresizingMaskIntoConstraints = false
      host.addSubview(column)
      NSLayoutConstraint.activate([
        column.leadingAnchor.constraint(equalTo: host.leadingAnchor),
        column.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        column.topAnchor.constraint(equalTo: host.topAnchor),
      ])
    }
    return (host, column, native, views)
  }

  func testMeasuresAStackWithViewsThatAreHiddenAndShown() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    /// Which of the label and the button are hidden, one after the other.
    let changes = [
      [[true, false], [true, true], [false, true]],
      [[false, true], [true, true], [false, true]],
      [[true, true], [true, false], [false, false]],
      [[false, true], [false, false]],
    ]
    /// Not animated, and for so long.
    let durations: [TimeInterval?] = [nil, 0, 0.05]
    func check(_ kind: StackKind, _ width: Int32, isByFrame: Bool, _ duration: TimeInterval?) {
      for steps in changes {
        let (host, column, native, views) = makeStack(kind, width: width, isByFrame: isByFrame)
        window.addSubview(host)
        host.layoutIfNeeded()
        for (index, step) in steps.enumerated() {
          func change() {
            // UIKit counts how often one was hidden in an animation, and shows it after as many.
            for (view, isHidden) in zip(views, step) where view.isHidden != isHidden {
              view.isHidden = isHidden
            }
            native.requestLayoutAround()
            host.layoutIfNeeded()
          }
          if let duration = duration {
            UIView.animate(withDuration: duration, animations: change)
          } else {
            change()
          }
          let fresh = makeStack(kind, width: width, isByFrame: isByFrame)
          for (view, isHidden) in zip(fresh.views, step) { view.isHidden = isHidden }
          window.addSubview(fresh.host)
          fresh.host.layoutIfNeeded()
          let message =
            "\(kind), \(width), \(isByFrame), \(String(describing: duration)), \(steps), \(index)"
          XCTAssertEqual(native.frameInLayout, fresh.native.frameInLayout, message)
          XCTAssertFalse(column.wasMeasuredInItsMeasure, message)
          fresh.host.removeFromSuperview()
        }
        host.removeFromSuperview()
      }
    }
    for kind in StackKind.allCases {
      for width in [match, wrap] {
        for isByFrame in [true, false] {
          for duration in durations { check(kind, width, isByFrame: isByFrame, duration) }
        }
      }
    }
  }

  func testHearsOfAViewInACardOrAStack() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let long = String(repeating: "word ", count: 40)
    typealias Made = (host: UIView, native: UIView, label: UILabel)
    func put(_ card: UIView, _ label: UILabel) -> Made {
      let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
      let column = HLinearLayout(.vertical)
      column.frame = host.bounds
      column.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      host.addSubview(column)
      return (host, card, label)
    }
    var kinds: [(String, () -> Made)] = [
      (
        "card",
        {
          let (card, label) = self.cards[0].make("word")
          return put(card, label)
        }
      ),
      (
        "HView in a card",
        {
          let label = self.makeLabel("word")
          let card = UIView()
          fill(card, with: Holder(label))
          return put(card, label)
        }
      ),
    ]
    for kind in StackKind.allCases {
      kinds.append(
        (
          "\(kind)",
          {
            let (host, _, native, views) = self.makeStack(kind, width: match)
            return (host, native, views[0] as? UILabel ?? UILabel())
          }
        ))
    }
    let changes: [(String, (UILabel) -> Void)] = [
      ("text", { $0.text = long }), ("hidden", { $0.isHidden = true }),
    ]
    for (kind, make) in kinds {
      for (name, change) in changes where name == "text" || !kind.contains("card") {
        for duration: TimeInterval? in [nil, 0.05] {
          let message = "\(kind), \(name), \(String(describing: duration))"
          let (made, fresh) = (make(), make())
          window.addSubview(made.host)
          made.host.layoutIfNeeded()
          let before = made.native.bounds.height
          func update() {
            change(made.label)
            made.label.requestLayoutAround()
            made.host.layoutIfNeeded()
          }
          if let duration = duration {
            UIView.animate(withDuration: duration, animations: update)
          } else {
            update()
          }
          change(fresh.label)
          window.addSubview(fresh.host)
          fresh.host.layoutIfNeeded()
          XCTAssertNotEqual(made.native.bounds.height, before, message)
          XCTAssertEqual(made.native.frameInLayout, fresh.native.frameInLayout, message)
          for each in [made, fresh] { each.host.removeFromSuperview() }
        }
      }
    }
  }

  func testHearsOfWhatIsInAnHViewThatIsNoGroup() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    typealias Made = (host: UIView, wrapper: Wrapper, label: UILabel)
    func put(_ view: UIView, _ wrapper: Wrapper, _ label: UILabel) -> Made {
      let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
      let column = HLinearLayout(.vertical)
      column.frame = host.bounds
      column.addView(view, HLinearLayout.LayoutParams(width: match, height: wrap))
      host.addSubview(column)
      return (host, wrapper, label)
    }
    func makeStack(_ label: UILabel) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: [label, Box(30, 30)])
      stack.axis = .vertical
      return stack
    }
    let kinds: [(String, (UILabel) -> Made)] = [
      (
        "stack in a card",
        { label in
          let card = UIView()
          fill(card, with: makeStack(label))
          let wrapper = Wrapper(card)
          return put(wrapper, wrapper, label)
        }
      ),
      (
        "stack in a stack",
        { label in
          let wrapper = Wrapper(UIStackView(arrangedSubviews: [makeStack(label)]))
          return put(wrapper, wrapper, label)
        }
      ),
      (
        "layout, in a card",
        { label in
          let column = HLinearLayout(.vertical)
          column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
          let wrapper = Wrapper(column)
          let card = UIView()
          fill(card, with: wrapper)
          return put(card, wrapper, label)
        }
      ),
    ]
    let changes: [(String, (UILabel) -> Void)] = [
      (
        "text",
        {
          $0.text = String(repeating: "word ", count: 40)
          $0.requestLayoutAround()
        }
      ),
      (
        "gone",
        {
          if let wrapper = $0.superview as? HNativeView {
            wrapper.visibility = .gone
          } else {
            $0.isHidden = true
            $0.requestLayoutAround()
          }
        }
      ),
    ]
    for (kind, make) in kinds {
      for (name, change) in changes {
        for duration: TimeInterval? in [nil, 0.05] {
          let message = "\(kind), \(name), \(String(describing: duration))"
          let (made, fresh) = (make(makeLabel("word")), make(makeLabel("word")))
          window.addSubview(made.host)
          made.host.layoutIfNeeded()
          let before = made.wrapper.bounds.height
          func update() {
            change(made.label)
            made.host.layoutIfNeeded()
          }
          if let duration = duration {
            UIView.animate(withDuration: duration, animations: update)
          } else {
            update()
          }
          change(fresh.label)
          window.addSubview(fresh.host)
          fresh.host.layoutIfNeeded()
          XCTAssertNotEqual(made.wrapper.bounds.height, before, message)
          XCTAssertEqual(made.wrapper.bounds.size, fresh.wrapper.bounds.size, message)
          for each in [made, fresh] { each.host.removeFromSuperview() }
        }
      }
    }
  }

  func testHearsOfTheVisibilityOfAViewInAStack() {
    let label = makeLabel("word")
    let box = Box(30, 30)
    let wrapped = HNativeView(makeLabel("word"))
    let stack = UIStackView(arrangedSubviews: [label, box, wrapped])
    stack.axis = .vertical
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 200, height: 900)
    column.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    window.addSubview(column)
    column.layoutIfNeeded()
    let height = stack.bounds.height
    wrapped.visibility = .gone
    column.layoutIfNeeded()
    XCTAssertLessThan(stack.bounds.height, height - 10)
    label.isHidden = true
    label.requestLayoutAround()
    column.layoutIfNeeded()
    XCTAssertEqual(stack.bounds.height, box.intrinsicContentSize.height, accuracy: 0.1)
    label.isHidden = false
    label.requestLayoutAround()
    wrapped.visibility = .visible
    column.layoutIfNeeded()
    XCTAssertEqual(stack.bounds.height, height)
    // It has this one already, but the stack has left out the view since.
    for view in [box, wrapped] {
      view.isHidden = true
      stack.requestLayoutAround()
      column.layoutIfNeeded()
      XCTAssertLessThan(stack.bounds.height, height)
      view.visibility = .visible
      column.layoutIfNeeded()
      XCTAssertEqual(stack.bounds.height, height)
    }
    // A stack has no room for one that is invisible, of which the core does not tell.
    let inner = HLinearLayout(.vertical)
    inner.addView(makeLabel("word"), HLinearLayout.LayoutParams(width: wrap, height: wrap))
    stack.addArrangedSubview(inner)
    stack.requestLayoutAround()
    column.layoutIfNeeded()
    let most = stack.bounds.height
    XCTAssertGreaterThan(most, height)
    for view in [wrapped, inner] {
      view.visibility = .invisible
      column.layoutIfNeeded()
      XCTAssertLessThan(stack.bounds.height, most)
      view.visibility = .visible
      column.layoutIfNeeded()
      XCTAssertEqual(stack.bounds.height, most)
    }
  }

  func testHasRoomForWhatAStubInAStackMakes() {
    let stub = HViewStub()
    let label = makeLabel("word")
    stub.makeView = { HNativeView(label) }
    let box = Box(30, 30)
    let stack = UIStackView(arrangedSubviews: [stub, box])
    stack.axis = .vertical
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 200, height: 900)
    column.addView(stack, HLinearLayout.LayoutParams(width: match, height: wrap))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    window.addSubview(column)
    column.layoutIfNeeded()
    let height = box.intrinsicContentSize.height
    XCTAssertEqual(stack.bounds.height, height, accuracy: 0.1)
    stub.inflate()
    column.layoutIfNeeded()
    let most = label.intrinsicContentSize.height + height
    XCTAssertEqual(stack.bounds.height, most, accuracy: 0.5)
  }

  /// The button would be seen to grow by the height of the label, and to shrink again.
  func testDoesNotStretchWhatIsLeftInAStackInAnAnimation() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    func check(_ kind: StackKind, isByFrame: Bool, isButtonInAnother: Bool) {
      let (host, _, native, views) = makeStack(kind, width: match, isByFrame: isByFrame)
      if isButtonInAnother, let stack = views[1].superview as? UIStackView {
        stack.addArrangedSubview(UIStackView(arrangedSubviews: [views[1]]))
      }
      window.addSubview(host)
      host.layoutIfNeeded()
      CATransaction.flush()
      UIView.animate(withDuration: 4) {
        views[0].isHidden = true
        native.requestLayoutAround()
        host.layoutIfNeeded()
      }
      CATransaction.flush()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
      let message = "\(kind), \(isByFrame), \(isButtonInAnother)"
      XCTAssertEqual(native.bounds.height, 30, message)
      let shown = views[1].layer.presentation()
      XCTAssertNotNil(shown, message)
      XCTAssertEqual(shown?.bounds.height ?? 0, 30, accuracy: 0.5, message)
      XCTAssertNotNil(native.layer.animationKeys(), message)
      host.removeFromSuperview()
    }
    for kind in StackKind.allCases {
      for isByFrame in [true, false] {
        for isButtonInAnother in [false, true] {
          check(kind, isByFrame: isByFrame, isButtonInAnother: isButtonInAnother)
        }
      }
    }
  }

  func testMeasuresAStackHoweverItChangesInAnAnimation() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    typealias Made = (host: UIView, column: WatchedColumn, native: UIView, views: [UIView])
    // Whether the button is hidden in the end, and they give the view that the stack is in then.
    let ways: [(String, Bool, (Made, Made) -> UIView)] = [
      (
        "laid out without", true,
        { made, _ in
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = true
            made.native.requestLayoutAround()
            UIView.performWithoutAnimation { made.host.layoutIfNeeded() }
          }
          return made.host
        }
      ),
      (
        "shown and laid out after one that takes no time", false,
        { made, _ in
          made.views[1].isHidden = true
          made.native.requestLayoutAround()
          made.host.layoutIfNeeded()
          UIView.animate(withDuration: 0) {
            made.views[1].isHidden = false
            made.native.requestLayoutAround()
          }
          return made.host
        }
      ),
      (
        "asked again after it", true,
        { made, _ in
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = true
            UIView.performWithoutAnimation {
              made.native.requestLayoutAround()
              made.host.layoutIfNeeded()
            }
          }
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
          made.native.requestLayoutAround()
          return made.host
        }
      ),
      (
        "to another layout", true,
        { made, other in
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = true
            other.column.addView(made.native)
            made.native.requestLayoutAround()
            other.host.layoutIfNeeded()
          }
          return other.host
        }
      ),
      (
        "only the group asked", true,
        { made, _ in
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = true
            made.column.setNeedsLayout()
            made.host.layoutIfNeeded()
          }
          return made.host
        }
      ),
      (
        "asked before", true,
        { made, _ in
          UIView.animate(withDuration: 0.05) {
            made.native.requestLayoutAround()
            made.views[1].isHidden = true
            made.host.layoutIfNeeded()
          }
          return made.host
        }
      ),
      (
        "shown after it was hidden without asking", false,
        { made, _ in
          made.views[1].isHidden = true
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = false
            made.native.requestLayoutAround()
            made.host.layoutIfNeeded()
          }
          return made.host
        }
      ),
      (
        "hidden after it was shown without asking", true,
        { made, _ in
          made.views[1].isHidden = true
          made.native.requestLayoutAround()
          made.host.layoutIfNeeded()
          made.views[1].isHidden = false
          UIView.animate(withDuration: 0.05) {
            made.views[1].isHidden = true
            made.native.requestLayoutAround()
            made.host.layoutIfNeeded()
          }
          return made.host
        }
      ),
    ]
    for kind in StackKind.allCases {
      for isByFrame in [true, false] {
        for (name, isHidden, change) in ways {
          let made = [0, 1, 2].map { _ in makeStack(kind, width: match, isByFrame: isByFrame) }
          let (first, other, fresh) = (made[0], made[1], made[2])
          other.native.removeFromSuperview()
          fresh.views[1].isHidden = isHidden
          for each in made {
            window.addSubview(each.host)
            each.host.layoutIfNeeded()
          }
          change(first, other).layoutIfNeeded()
          XCTAssertEqual(
            first.native.frameInLayout, fresh.native.frameInLayout,
            "\(kind), \(isByFrame), \(name)")
          for each in made { each.host.removeFromSuperview() }
        }
      }
    }
  }

  /// UIKit waits for each action it was asked for, if that is not run.
  func testLetsTheAnimationsItIsCalledInEnd() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    typealias Block = () -> Void
    /// With the host, what to change and what to call in the end.
    typealias Animate = (UIView, @escaping Block, @escaping Block) -> UIViewPropertyAnimator?
    func plain(_ duration: TimeInterval) -> Animate {
      return { _, change, end in
        UIView.animate(withDuration: duration, animations: change, completion: { _ in end() })
        return nil
      }
    }
    let ways: [(String, Animate)] = [
      ("animate", plain(0.05)),
      ("no time", plain(0)),
      (
        "transition",
        { host, change, end in
          UIView.transition(
            with: host, duration: 0.05, options: .transitionCrossDissolve, animations: change,
            completion: { _ in end() })
          return nil
        }
      ),
      (
        "animator",
        { _, change, end in
          let animator = UIViewPropertyAnimator(duration: 0.05, curve: .linear, animations: change)
          animator.addCompletion { _ in end() }
          animator.startAnimation()
          return animator
        }
      ),
    ]
    for kind in StackKind.allCases {
      for (name, animate) in ways {
        for isHiding in [true, false] {
          let message = "\(kind), \(name), \(isHiding)"
          let (host, _, native, views) = makeStack(kind, width: match)
          window.addSubview(host)
          host.layoutIfNeeded()
          let ended = expectation(description: message)
          let animator = animate(
            host,
            {
              views[1].isHidden = isHiding
              native.requestLayoutAround()
              host.layoutIfNeeded()
            }, { ended.fulfill() })
          wait(for: [ended], timeout: 3)
          if let animator = animator { XCTAssertEqual(animator.state, .inactive, message) }
          host.removeFromSuperview()
        }
      }
    }
  }

  func testDoesNotAskAStackAgainForAViewThatAsksInItsMeasure() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    typealias Made = (host: UIView, card: UIView, inner: AskingColumn, other: UIView)
    func make(isNested: Bool) -> Made {
      func label() -> UIView { makeLabel("word word word word word") }
      let inner = AskingColumn(.vertical)
      inner.addView(label(), HLinearLayout.LayoutParams(width: match, height: wrap))
      let other = UIView()
      other.heightAnchor.constraint(equalToConstant: 30).isActive = true
      var card = UIView()
      for _ in 0..<(isNested ? 3 : 1) {
        let content: UIView
        if card.subviews.isEmpty {
          content = inner
        } else {
          let column = HLinearLayout(.vertical)
          column.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
          content = column
          card = UIView()
        }
        let stack = UIStackView(arrangedSubviews: content === inner ? [inner, other] : [content])
        stack.axis = .vertical
        fill(card, with: stack)
      }
      let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
      let column = HLinearLayout(.vertical)
      column.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      column.translatesAutoresizingMaskIntoConstraints = false
      host.addSubview(column)
      NSLayoutConstraint.activate([
        column.leadingAnchor.constraint(equalTo: host.leadingAnchor),
        column.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        column.topAnchor.constraint(equalTo: host.topAnchor),
      ])
      return (host, card, inner, other)
    }
    let asks: [(String, (Made) -> Void)] = [
      ("itself", { $0.inner.requestLayout() }),
      ("the card", { $0.card.requestLayoutAround() }),
      (
        "with another view",
        { made in
          for view in made.inner.subviews { view.removeFromSuperview() }
          made.inner.addView(
            self.makeLabel("word word word word word"),
            HLinearLayout.LayoutParams(width: match, height: wrap))
        }
      ),
    ]
    for isNested in [false, true] {
      for (name, ask) in asks {
        for duration in [0, 0.05] {
          let message = "\(name), \(isNested), \(duration)"
          let made = make(isNested: isNested)
          let fresh = make(isNested: isNested)
          fresh.other.isHidden = true
          for each in [made, fresh] {
            window.addSubview(each.host)
            each.host.layoutIfNeeded()
          }
          made.inner.ask = { ask(made) }
          UIView.animate(withDuration: duration) {
            made.other.isHidden = true
            made.inner.requestLayout()
            made.card.requestLayoutAround()
            made.host.layoutIfNeeded()
          }
          made.inner.ask = nil
          XCTAssertEqual(made.inner.mostInEachOther, 1, message)
          XCTAssertLessThan(made.inner.count, 60, message)
          XCTAssertEqual(made.card.bounds.height, fresh.card.bounds.height, message)
          for each in [made, fresh] { each.host.removeFromSuperview() }
        }
      }
    }
  }

  /// In a layout it is not in, which has no part in that measure.
  func testMeasuresAStackThatAViewElsewhereChangesInItsMeasure() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let otherWindow = UIWindow(frame: window.bounds)
    for each in [window, otherWindow] { each.isHidden = false }
    for isInSameWindow in [true, false] {
      for isByFrame in [true, false] {
        for isHiding in [true, false] {
          for isTurnedBack in [false, true] {
            for isLaidOutAfter in [false, true] {
              let made = [0, 1].map { _ in
                makeStack(.stackInCard, width: match, isByFrame: isByFrame)
              }
              let (first, fresh) = (made[0], made[1])
              let button = first.views[1]
              button.isHidden = isTurnedBack ? isHiding : !isHiding
              fresh.views[1].isHidden = isHiding
              let asking = AskingColumn(.vertical)
              asking.frame = CGRect(x: 0, y: 0, width: 200, height: 100)
              window.addSubview(asking)
              for each in made {
                (isInSameWindow ? window : otherWindow).addSubview(each.host)
                each.host.layoutIfNeeded()
              }
              asking.layoutIfNeeded()
              if isTurnedBack {
                // With no request, so nothing tells that the stack has another size since.
                button.isHidden = !isHiding
                first.host.layoutIfNeeded()
              }
              asking.ask = {
                if button.isHidden != isHiding { button.isHidden = isHiding }
                first.native.requestLayoutAround()
              }
              UIView.animate(withDuration: 0.05) {
                asking.requestLayout()
                asking.layoutIfNeeded()
                if !isLaidOutAfter { first.host.layoutIfNeeded() }
              }
              asking.ask = nil
              RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
              XCTAssertEqual(
                first.native.frameInLayout, fresh.native.frameInLayout,
                "\(isInSameWindow), \(isByFrame), \(isHiding), \(isTurnedBack), \(isLaidOutAfter)")
              for each in made { each.host.removeFromSuperview() }
              asking.removeFromSuperview()
            }
          }
        }
      }
    }
  }

  /// The stacks around it are asked for their size then, but not while it has only half of a change.
  func testMeasuresALayoutInAStackThatGetsAndLosesViews() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    func box() -> UIView {
      let view = UIView()
      view.heightAnchor.constraint(equalToConstant: 10).isActive = true
      return view
    }
    func make() -> (host: HLinearLayout, card: UIView, inner: HLinearLayout, other: UIView) {
      let inner = HLinearLayout(.vertical)
      inner.addView(box())
      let other = UIView()
      other.heightAnchor.constraint(equalToConstant: 30).isActive = true
      let stack = UIStackView(arrangedSubviews: [inner, other])
      stack.axis = .vertical
      let card = UIView()
      fill(card, with: stack)
      let host = HLinearLayout(.vertical)
      host.frame = CGRect(x: 0, y: 0, width: 200, height: 900)
      host.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      window.addSubview(host)
      host.layoutIfNeeded()
      return (host, card, inner, other)
    }
    for duration in [0, 0.05] {
      for isRequested in [true, false] {
        let made = make()
        for times in 1...3 {
          UIView.animate(withDuration: duration) {
            made.inner.subviews.last?.removeFromSuperview()
            made.inner.addView(box())
            if isRequested { made.card.requestLayoutAround() }
            made.host.layoutIfNeeded()
          }
          let message = "\(duration), \(isRequested), \(times)"
          XCTAssertEqual(made.inner.node.children.count, 1, message)
          XCTAssertEqual(made.inner.frame.height, 10, message)
          XCTAssertEqual(made.card.frame.height, 40, message)
          runMainQueue()
        }
        made.host.removeFromSuperview()
      }
    }
    for isLeaving in [true, false] {
      let made = make()
      made.other.isHidden = true
      if isLeaving {
        made.inner.subviews.last?.removeFromSuperview()
      } else {
        made.inner.addView(box())
      }
      made.host.layoutIfNeeded()
      let height: CGFloat = isLeaving ? 0 : 20
      XCTAssertEqual(made.inner.node.children.count, isLeaving ? 0 : 2)
      XCTAssertEqual(made.inner.frame.height, height)
      XCTAssertEqual(made.card.frame.height, height)
      made.host.removeFromSuperview()
    }
  }

  /// One that has no animations of its own, which UIKit takes for one that is not in any.
  func testMeasuresAStackInACardThatIsNotAnimated() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for isByFrame in [true, false] {
      for isHiding in [true, false] {
        for isAgain in [false, true] {
          let made = [0, 1].map { _ in
            makeStack(.stackInCard, width: match, isByFrame: isByFrame, card: StillCard())
          }
          let (first, fresh) = (made[0], made[1])
          let button = first.views[1]
          button.isHidden = !isHiding
          fresh.views[1].isHidden = isHiding
          for each in made {
            window.addSubview(each.host)
            each.host.layoutIfNeeded()
          }
          if isAgain {
            button.isHidden = isHiding
            first.native.requestLayoutAround()
            first.host.layoutIfNeeded()
            button.isHidden = !isHiding
          }
          UIView.animate(withDuration: 0.05) {
            button.isHidden = isHiding
            first.native.requestLayoutAround()
          }
          RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.15))
          XCTAssertEqual(
            first.native.frameInLayout, fresh.native.frameInLayout,
            "\(isByFrame), \(isHiding), \(isAgain)")
          for each in made { each.host.removeFromSuperview() }
        }
      }
    }
  }

  func testKeepsTheSizeOfAPlainView() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let plain = UIView(frame: points(5, 5, 70, 80))
    group.addView(plain, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 70, 80)
  }

  /// Whatever the `HNativeView` was asked or told before.
  func testKeepsTheSizeAPlainViewHasAsItIsAdded() {
    let sized: [(String, (UIView, CGRect) -> HNativeView)] = [
      (
        "frame first",
        {
          $0.frame = $1
          return HNativeView($0)
        }
      ),
      (
        "in the other first",
        {
          let wrapper = HNativeView($0)
          $0.frame = $1
          return wrapper
        }
      ),
      (
        "params first",
        {
          let wrapper = HNativeView(frame: .zero)
          wrapper.viewId = 5
          wrapper.visibility = .visible
          wrapper.layoutParams = HFrameLayout.LayoutParams(width: wrap, height: wrap)
          $0.frame = $1
          wrapper.nativeView = $0
          return wrapper
        }
      ),
      (
        "other room first",
        {
          $0.frame = $1
          let wrapper = HNativeView($0)
          wrapper.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
          wrapper.layoutIfNeeded()
          return wrapper
        }
      ),
    ]
    for (name, prepare) in sized {
      let group = HFrameLayout(frame: points(0, 0, 900, 900))
      let plain = UIView()
      group.addView(
        prepare(plain, points(5, 5, 70, 80)),
        HFrameLayout.LayoutParams(width: wrap, height: wrap))
      group.layoutIfNeeded()
      XCTAssertEqual(plain.frameInLayout, points(0, 0, 70, 80), name)
    }
  }

  func testTakesTheSizeAPlainViewIsGivenBetweenGroups() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let plain = UIView(frame: points(0, 0, 70, 80))
    let wrapper = HNativeView(plain)
    group.addView(wrapper, HFrameLayout.LayoutParams(width: match, height: match))
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 900, 900)
    // It has the size it came with first, and not that of the group.
    plain.removeFromSuperview()
    wrapper.layoutParams = HFrameLayout.LayoutParams(width: wrap, height: wrap)
    wrapper.nativeView = plain
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 70, 80)
    plain.removeFromSuperview()
    plain.frame = points(0, 0, 100, 110)
    wrapper.nativeView = plain
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 100, 110)
  }

  func testTakesTheSizeOfItsLastLayoutThatAPlainViewIsGivenAgain() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let plain = UIView(frame: points(0, 0, 70, 80))
    let wrapper = HNativeView(plain)
    group.addView(wrapper, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.layoutIfNeeded()
    for size in [CGRect.zero, points(0, 0, 100, 110)] {
      plain.removeFromSuperview()
      plain.frame = size
      wrapper.nativeView = plain
      plain.frame = points(0, 0, 70, 80)
      group.layoutIfNeeded()
      XCTAssertEqual(plain.frameInLayout, points(0, 0, 70, 80), "\(size)")
    }
  }

  func testTakesTheSizeAPlainViewIsGivenBeforeItsFirstLayout() {
    for reorders in [false, true] {
      let group = HFrameLayout(frame: points(0, 0, 900, 900))
      let plain = UIView()
      group.addView(plain, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      group.addView(UIView())
      plain.frame = points(0, 0, 70, 80)
      if reorders { group.bringSubviewToFront(plain.wrapper) }
      group.layoutIfNeeded()
      XCTAssertEqual(plain.frameInLayout, points(0, 0, 70, 80), "reorders: \(reorders)")
    }
  }

  func testKeepsTheSizeOfAPlainViewThatOnlyChangesItsPlaceInTheOrder() {
    let reorders: [(HFrameLayout, HView, HView) -> Void] = [
      { group, plain, _ in group.sendSubviewToBack(plain) },
      { group, _, other in group.bringSubviewToFront(other) },
      { group, _, _ in group.exchangeSubview(at: 0, withSubviewAt: 1) },
      { group, plain, _ in group.addSubview(plain) },
      { group, plain, _ in group.insertSubview(plain, at: 0) },
      { group, plain, other in group.insertSubview(plain, belowSubview: other) },
      { group, plain, _ in group.addView(plain) },
    ]
    for (index, reorder) in reorders.enumerated() {
      let group = HFrameLayout(frame: points(0, 0, 900, 900))
      let plain = UIView(frame: points(0, 0, 70, 80))
      let other = HNativeView(UIView())
      // The core takes out the later one to change the order.
      group.addView(other)
      group.addView(plain, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      group.layoutIfNeeded()
      // As in an animation.
      plain.bounds.size = points(0, 0, 100, 110).size
      reorder(group, plain.wrapper, other)
      group.setNeedsLayout()
      group.layoutIfNeeded()
      XCTAssertEqual(plain.frameInLayout, points(0, 0, 70, 80), "\(index)")
    }
  }

  func testKeepsTheSizeOfAViewThatDoesNotTakeAllItGets() {
    let column = HLinearLayout(.vertical)
    let progress = UIProgressView(frame: CGRect(x: 0, y: 0, width: 100, height: 4))
    let params = HLinearLayout.LayoutParams(width: wrap, height: Int32(20 * scale))
    column.addView(progress, params)
    let width = column.intrinsicContentSize.width
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    progress.wrapper.layoutParams = HLinearLayout.LayoutParams(
      width: match, height: Int32(20 * scale))
    column.layoutIfNeeded()
    XCTAssertEqual(progress.bounds.width, 300)
    progress.wrapper.removeFromSuperview()
    column.addView(progress, params)
    XCTAssertEqual(column.intrinsicContentSize.width, width)
  }

  func testGivesWidgetsThatTakeAllThereIsASizeWithNoLimit() {
    let widgets: [UIView] = [
      UISlider(frame: CGRect(x: 0, y: 0, width: 70, height: 30)), UIProgressView(), UISearchBar(),
      UIDatePicker(), UISwitch(), UISegmentedControl(items: ["a", "b"]), UITextField(),
      UITextView(), UIButton(type: .system), UIStepper(), UIPageControl(), UIPickerView(),
      UIActivityIndicatorView(), UIImageView(), UIToolbar(), UINavigationBar(), UITabBar(),
    ]
    for widget in widgets {
      let group = HFrameLayout()
      group.addView(widget, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      let size = group.sizeThatFits(.zero)
      XCTAssertLessThan(size.width, 2000, "\(type(of: widget))")
      XCTAssertLessThan(size.height, 2000, "\(type(of: widget))")
    }
    XCTAssertEqual(widgets[0].wrapper.measuredWidth, Int32(70 * scale))

    let column = HLinearLayout(.vertical)
    column.frame = points(0, 0, 900, 900)
    column.addView(widgets[0], HLinearLayout.LayoutParams(width: wrap, height: wrap))
    column.layoutIfNeeded()
    XCTAssertEqual(widgets[0].bounds.width, 900 / scale, accuracy: 0.001)
  }

  func testTakesTheIntrinsicSizeOfASubclass() {
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
    let label = PaddedLabel()
    label.text = "text"
    label.numberOfLines = 0
    let button = PaddedButton(type: .custom)
    for view in [label, button] {
      group.addView(view, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    }
    group.layoutIfNeeded()
    let one = label.intrinsicContentSize
    XCTAssertEqual(label.bounds.width, one.width, accuracy: 1)
    XCTAssertEqual(label.bounds.height, one.height, accuracy: 1)
    XCTAssertEqual(button.bounds.size, CGSize(width: 123, height: 45))

    label.text = String(repeating: "many words ", count: 10)
    label.requestLayoutAround()
    group.layoutIfNeeded()
    let reference = PaddedLabel()
    reference.text = label.text
    reference.numberOfLines = 0
    let stack = UIStackView(arrangedSubviews: [reference])
    let expected = stack.systemLayoutSizeFitting(
      CGSize(width: 200, height: 0), withHorizontalFittingPriority: .required,
      verticalFittingPriority: .fittingSizeLevel)
    XCTAssertGreaterThan(expected.height, one.height * 2)
    XCTAssertEqual(label.bounds.height, expected.height, accuracy: 1)

    label.text = "text"
    label.requestLayoutAround()
    group.layoutIfNeeded()
    XCTAssertEqual(label.bounds.width, one.width, accuracy: 1)
    XCTAssertEqual(label.bounds.height, one.height, accuracy: 1)
  }

  func testTakesTheIntrinsicHeightOfASubclassAlone() {
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 300, height: 900))
    let label = TallLabel()
    label.text = "text"
    label.numberOfLines = 0
    let field = TallField()
    field.text = "text"
    let slider = TallSlider()
    let text = ContentTextView()
    text.text = "text"
    for view in [label, field, slider, text] {
      group.addView(view, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    }
    group.layoutIfNeeded()

    func assertSize(_ view: UIView, like plain: UIView, height: CGFloat?, line: UInt = #line) {
      let fitting = plain.sizeThatFits(CGSize(width: 300, height: 900))
      XCTAssertGreaterThan(view.bounds.width, 0, line: line)
      XCTAssertEqual(view.bounds.width, fitting.width, accuracy: 1, line: line)
      XCTAssertEqual(view.bounds.height, height ?? fitting.height, accuracy: 1, line: line)
    }
    let plainLabel = UILabel()
    plainLabel.text = "text"
    let plainField = UITextField()
    plainField.text = "text"
    let plainText = UITextView()
    plainText.text = "text"
    assertSize(label, like: plainLabel, height: plainLabel.intrinsicContentSize.height + 30)
    assertSize(field, like: plainField, height: 44)
    assertSize(slider, like: UISlider(), height: 44)
    assertSize(text, like: plainText, height: nil)

    let long = String(repeating: "many words ", count: 10)
    label.text = long
    label.requestLayoutAround()
    group.layoutIfNeeded()
    plainLabel.text = long
    plainLabel.numberOfLines = 0
    let wrapped = plainLabel.sizeThatFits(CGSize(width: 300, height: 900)).height
    XCTAssertGreaterThan(wrapped, plainLabel.intrinsicContentSize.height)
    XCTAssertEqual(label.bounds.height, wrapped + 30, accuracy: 1)
  }

  func testHasTheHeightOfATextForItsWidth() {
    let long = String(repeating: "many words ", count: 20)
    let plain = UITextView()
    let text = ContentTextView()
    let closing = ClosingTextView()
    for view in [plain, text, closing] { view.text = long }
    let group = HLinearLayout(.vertical)
    group.addView(text)
    group.addView(closing)
    // The text has the height of the content for the width before by then.
    for width: CGFloat in [300, 100] {
      group.frame = CGRect(x: 0, y: 0, width: width, height: 2000)
      group.layoutIfNeeded()
      let wanted = plain.sizeThatFits(CGSize(width: width, height: 2000)).height
      XCTAssertEqual(text.bounds.height, wanted, accuracy: 1)
      XCTAssertEqual(closing.bounds.height, wanted, accuracy: 1)
    }
    closing.isClosed = true
    closing.requestLayoutAround()
    group.layoutIfNeeded()
    XCTAssertEqual(closing.bounds.height, 0)
  }

  func testHasRoomForTheLinesOfAButtonWithAnIntrinsicSize() {
    func makeButton() -> RoomyButton {
      let button = RoomyButton(type: .system)
      if #available(iOS 15, *) {
        button.configuration = .plain()
        button.configuration?.title = String(repeating: "many words ", count: 10)
      }
      return button
    }
    guard #available(iOS 15, *) else { return }
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 150, height: 900))
    let button = makeButton()
    group.addView(button, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    group.layoutIfNeeded()

    let stack = UIStackView(arrangedSubviews: [makeButton()])
    stack.axis = .vertical
    stack.frame.size.width = 150
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 900))
    window.addSubview(stack)
    stack.translatesAutoresizingMaskIntoConstraints = false
    stack.widthAnchor.constraint(equalToConstant: 150).isActive = true
    window.layoutIfNeeded()
    XCTAssertGreaterThan(stack.bounds.height, 100)
    XCTAssertEqual(button.bounds.width, 150, accuracy: 1)
    XCTAssertEqual(button.bounds.height, stack.bounds.height, accuracy: 1)
  }

  func testGoesBackToTheSizeOfAPlainView() {
    let group = HFrameLayout(frame: points(0, 0, 900, 900))
    let plain = UIView(frame: points(0, 0, 60, 40))
    let line = Line(frame: points(0, 0, 60, 40))
    let late = Late()
    for view in [plain, line, late] {
      group.addView(view, HFrameLayout.LayoutParams(width: match, height: match))
    }
    group.layoutIfNeeded()
    for view in [plain, line, late] {
      assertFrame(view, 0, 0, 900, 900)
      view.wrapper.layoutParams = HFrameLayout.LayoutParams(width: wrap, height: wrap)
    }
    group.layoutIfNeeded()
    assertFrame(plain, 0, 0, 60, 40)
    assertFrame(line, 0, 0, 60, 3 * scale)
    assertFrame(late, 0, 0, 30 * scale, 20 * scale)
  }

  /// The user may change the size of the text while the app runs, or it may go to another screen.
  func testMeasuresViewsOfUIKitAgainForOtherTraits() {
    let changes: [(name: String, before: UITraitCollection, after: UITraitCollection)] = [
      (
        "text size", UITraitCollection(preferredContentSizeCategory: .small),
        UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge)
      ),
      (
        "bold text", UITraitCollection(legibilityWeight: .regular),
        UITraitCollection(legibilityWeight: .bold)
      ),
      ("scale", UITraitCollection(displayScale: 1), UITraitCollection(displayScale: 3)),
    ]
    for (name, before, after) in changes {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
      let parent = UIViewController()
      let child = UIViewController()
      window.rootViewController = parent
      window.isHidden = false
      parent.addChild(child)
      parent.view.addSubview(child.view)
      child.view.frame = parent.view.bounds
      child.didMove(toParent: parent)
      parent.setOverrideTraitCollection(before, forChild: child)

      func makeText() -> UILabel {
        let label = makeLabel("Some text of a label")
        label.numberOfLines = 1
        label.font = .preferredFont(forTextStyle: .body)
        label.adjustsFontForContentSizeCategory = true
        return label
      }
      /// One in the layout, one in a layout in that, and one in a view of UIKit in it.
      func makeColumn() -> (column: HLinearLayout, texts: [UILabel]) {
        let texts = [makeText(), makeText(), makeText()]
        let column = HLinearLayout(.vertical)
        let row = HLinearLayout(.horizontal)
        row.addView(texts[1])
        column.addView(texts[0], HLinearLayout.LayoutParams(width: wrap, height: wrap))
        column.addView(row, HLinearLayout.LayoutParams(width: wrap, height: wrap))
        column.addView(
          UIStackView(arrangedSubviews: [texts[2]]),
          HLinearLayout.LayoutParams(width: wrap, height: wrap))
        return (column, texts)
      }
      let framed = makeColumn()
      framed.column.frame = CGRect(x: 0, y: 400, width: 400, height: 300)
      child.view.addSubview(framed.column)
      let constrained = makeColumn()
      // Here nothing but the row can tell of the change.
      let onlyRow = HLinearLayout(.vertical)
      let row = HLinearLayout(.horizontal)
      let textOfRow = makeText()
      row.addView(textOfRow, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      onlyRow.addView(row, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      let expected = makeText()
      for (index, view) in [constrained.column, onlyRow, expected].enumerated() {
        view.translatesAutoresizingMaskIntoConstraints = false
        child.view.addSubview(view)
        NSLayoutConstraint.activate([
          view.leadingAnchor.constraint(equalTo: child.view.leadingAnchor),
          view.topAnchor.constraint(
            equalTo: child.view.topAnchor, constant: CGFloat(index) * 200),
        ])
      }
      window.layoutIfNeeded()
      parent.setOverrideTraitCollection(after, forChild: child)
      for _ in 0..<2 {
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      }
      for (index, text) in (framed.texts + constrained.texts + [textOfRow]).enumerated() {
        let message = "\(name), \(index)"
        XCTAssertEqual(text.bounds.width, expected.bounds.width, accuracy: 1.5, message)
        XCTAssertEqual(text.bounds.height, expected.bounds.height, accuracy: 1.5, message)
      }
    }
  }

  /// The change comes to views that have their places in a layout, and to those that have not.
  func testMeasuresViewsOfUIKitAgainForATextSizeThatChangesInALayout() throws {
    guard #available(iOS 17, *) else { throw XCTSkip("The traits only change after the layout") }
    let moments = [
      "first measure", "measure of the root", "layout of the first", "layout of the last", "return",
    ]
    for moment in moments {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
      window.rootViewController = UIViewController()
      window.isHidden = false
      window.traitOverrides.preferredContentSizeCategory = .small
      let root = ActingLayout(.vertical)
      let first = ActingLayout(.vertical)
      let last = ActingLayout(.vertical)
      let expected = UILabel()
      let texts = [UILabel(), UILabel(), UILabel()]
      for text in texts + [expected] {
        text.text = "Some text of a label"
        text.font = .preferredFont(forTextStyle: .body)
        text.adjustsFontForContentSizeCategory = true
      }
      for (group, view) in [(first, texts[0]), (last, texts[1]), (root, first), (root, last)] {
        group.addView(view, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      }
      root.insertView(
        texts[2], at: moment == "first measure" ? 0 : 2,
        HLinearLayout.LayoutParams(width: wrap, height: wrap))
      root.frame = CGRect(x: 0, y: 300, width: 400, height: 400)
      let view = try XCTUnwrap(window.rootViewController?.view)
      view.addSubview(root)
      view.addSubview(expected)
      window.updateTraitsIfNeeded()
      let oldWidth = expected.intrinsicContentSize.width

      let change = {
        window.traitOverrides.preferredContentSizeCategory = .accessibilityExtraLarge
        window.updateTraitsIfNeeded()
      }
      // The text in the root has its size then, and the root has none.
      if moment == "first measure" { last.onMeasured = change } else { window.layoutIfNeeded() }
      switch moment {
      case "first measure": break
      case "measure of the root": root.onMeasured = change
      case "layout of the first": first.onLaidOut = change
      case "layout of the last": last.onLaidOut = change
      default:
        // It comes back with the size it had before the change.
        first.removeFromSuperview()
        change()
        root.onMeasured = {
          root.insertSubview(first, at: 0)
          window.updateTraitsIfNeeded()
        }
      }
      for group in [first, last, root] { group.requestLayout() }
      for _ in 0..<3 {
        window.layoutIfNeeded()
        runMainQueue()
      }
      window.layoutIfNeeded()
      let size = expected.intrinsicContentSize
      XCTAssertGreaterThan(size.width, oldWidth + 10)
      for (index, text) in texts.enumerated() {
        let message = "\(moment), \(index)"
        XCTAssertEqual(text.bounds.width, size.width, accuracy: 1.5, message)
        XCTAssertEqual(text.bounds.height, size.height, accuracy: 1.5, message)
      }
    }
  }

  /// Its views have the text size of where they are from the start, and so hear of no other.
  func testEndsTheLayoutsOfOneThatMakesItsViewsEachTime() throws {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    let parent = UIViewController()
    let child = UIViewController()
    window.rootViewController = parent
    window.isHidden = false
    parent.addChild(child)
    parent.view.addSubview(child.view)
    child.didMove(toParent: parent)
    parent.setOverrideTraitCollection(
      UITraitCollection(preferredContentSizeCategory: .accessibilityExtraLarge), forChild: child)
    let root = ActingLayout(.vertical)
    root.frame = CGRect(x: 0, y: 0, width: 400, height: 400)
    var count = 0
    func makeViews() {
      count += 1
      for view in root.subviews { view.removeFromSuperview() }
      let row = HLinearLayout(.horizontal)
      row.addView(makeLabel("text"))
      root.addView(row)
      // Before the layout ends, as it is without this on older versions.
      if #available(iOS 17, *) { window.updateTraitsIfNeeded() }
      root.onMeasured = { makeViews() }
    }
    root.onMeasured = { makeViews() }
    child.view.addSubview(root)
    for _ in 0..<5 {
      window.layoutIfNeeded()
      runMainQueue()
    }
    window.layoutIfNeeded()
    let settled = count
    XCTAssertGreaterThan(settled, 0)
    for _ in 0..<5 {
      runMainQueue()
      window.layoutIfNeeded()
    }
    XCTAssertEqual(count, settled)
  }

  func testPutsTheBaselinesOfLabelsOnOneLine() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 900)
    let small = makeLabel("small", size: 12)
    let large = makeLabel("large", size: 40)
    row.addView(small)
    row.addView(large)
    row.layoutIfNeeded()
    let smallBaseline = small.frameInLayout.minY + small.font.ascender
    let largeBaseline = large.frameInLayout.minY + large.font.ascender
    XCTAssertGreaterThan(small.frameInLayout.minY, 0)
    XCTAssertEqual(smallBaseline, largeBaseline, accuracy: 1)
  }

  func testPutsALabelOnTheLineOfTheTitleOfAButton() {
    var buttons: [(String, UIButton)] = []
    func add(_ name: String, _ change: (UIButton) -> Void) {
      let button = UIButton(type: .system)
      button.setTitle("text", for: .normal)
      change(button)
      buttons.append((name, button))
    }
    add("center") { _ in }
    add("top") { $0.contentVerticalAlignment = .top }
    add("bottom") { $0.contentVerticalAlignment = .bottom }
    add("fill") { $0.contentVerticalAlignment = .fill }
    add("content insets") { $0.contentEdgeInsets.top = 30 }
    add("title insets") { $0.titleEdgeInsets.top = 30 }
    if #available(iOS 15, *) {
      add("configuration") { $0.configuration = .filled() }
      add("configuration, top") {
        $0.configuration = .plain()
        $0.contentVerticalAlignment = .top
      }
      add("configuration, bottom") {
        $0.configuration = .plain()
        $0.contentVerticalAlignment = .bottom
      }
      add("configuration, insets") {
        $0.configuration = .plain()
        $0.configuration?.contentInsets.top = 30
      }
      let image = UIGraphicsImageRenderer(size: CGSize(width: 24, height: 24)).image { _ in }
      for (name, edge) in [("top", NSDirectionalRectEdge.top), ("bottom", .bottom)] {
        add("configuration, image at the \(name)") {
          $0.configuration = .plain()
          $0.configuration?.image = image
          $0.configuration?.imagePlacement = edge
          $0.configuration?.imagePadding = 8
        }
      }
      add("configuration, subtitle") {
        $0.configuration = .plain()
        $0.configuration?.subtitle = "more"
      }
      add("configuration, title") {
        $0.setTitle(nil, for: .normal)
        $0.configuration = .plain()
        $0.configuration?.title = "text"
      }
    }
    for (name, button) in buttons {
      let row = HLinearLayout(.horizontal)
      row.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
      row.addView(button, HLinearLayout.LayoutParams(width: 300, height: Int32(80 * scale)))
      let label = makeLabel("text")
      row.addView(label, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      row.layoutIfNeeded()
      button.layoutIfNeeded()
      guard let title = button.titleLabel else { return XCTFail(name) }
      XCTAssertEqual(button.bounds.height, 80, name)
      // The title may be higher than its text, which is in the middle of it.
      let textTop = row.convert(title.bounds, from: title).midY - title.font.lineHeight / 2
      XCTAssertEqual(
        textTop + title.font.ascender, label.frameInLayout.minY + label.font.ascender, accuracy: 1,
        name)
    }
  }

  @available(iOS 15, *)
  private func makeButtonOfLines() -> UIButton {
    let button = UIButton(type: .system)
    button.configuration = .plain()
    button.configuration?.title = "one two three four five six"
    return button
  }

  func testPutsALabelOnTheFirstLineOfAButtonWithMore() throws {
    guard #available(iOS 15, *) else { throw XCTSkip("There is no configuration") }
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
    let button = makeButtonOfLines()
    row.addView(button, HLinearLayout.LayoutParams(width: Int32(80 * scale), height: match))
    let label = makeLabel("text")
    row.addView(label, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.layoutIfNeeded()
    button.layoutIfNeeded()
    let title = try XCTUnwrap(button.titleLabel)
    XCTAssertGreaterThan(title.bounds.height, 2 * title.font.lineHeight)
    let frame = row.convert(title.bounds, from: title)
    XCTAssertEqual(frame.minY, label.frameInLayout.minY, accuracy: 1)
  }

  func testMovesTheTitleOfAButtonInAnAnimation() throws {
    guard #available(iOS 15, *) else { throw XCTSkip("There is no configuration") }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
    window.isHidden = false
    defer { window.isHidden = true }
    let row = HLinearLayout(.horizontal)
    row.frame = window.bounds
    window.addSubview(row)
    let button = makeButtonOfLines()
    let height = Int32(60 * scale)
    row.addView(button, HLinearLayout.LayoutParams(width: Int32(100 * scale), height: height))
    window.layoutIfNeeded()
    let title = try XCTUnwrap(button.titleLabel)
    title.layer.removeAllAnimations()
    button.wrapper.layoutParams = HLinearLayout.LayoutParams(
      width: Int32(300 * scale), height: height)
    UIView.animate(withDuration: 1) { window.layoutIfNeeded() }
    XCTAssertEqual(button.bounds.width, 300)
    XCTAssertEqual(title.layer.animationKeys()?.contains("position"), true)
  }

  func testPutsALabelOnTheLineOfAButtonThatChangesWithItsState() throws {
    guard #available(iOS 15, *) else { throw XCTSkip("There is no configuration") }
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
    let button = UIButton(type: .system)
    button.configuration = .plain()
    button.configuration?.title = "text"
    button.configurationUpdateHandler = { button in
      button.configuration?.subtitle = button.isEnabled ? nil : "more"
    }
    let side = Int32(120 * scale)
    row.addView(button, HLinearLayout.LayoutParams(width: side, height: side))
    let label = makeLabel("text")
    row.addView(label, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.layoutIfNeeded()
    button.isEnabled = false
    row.setNeedsLayout()
    row.layoutIfNeeded()
    button.layoutIfNeeded()
    let title = try XCTUnwrap(button.titleLabel)
    let textTop = row.convert(title.bounds, from: title).midY - title.font.lineHeight / 2
    XCTAssertEqual(
      textTop + title.font.ascender, label.frameInLayout.minY + label.font.ascender, accuracy: 1)
  }

  /// The button is given a size to find its baseline, in the middle of a measure.
  func testMeasuresARowWithAButtonOnlyOnceForItsBaseline() throws {
    guard #available(iOS 15, *) else { throw XCTSkip("There is no configuration") }
    let outer = UIView(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
    let row = HLinearLayout(.horizontal)
    outer.addSubview(row)
    row.frame = outer.bounds
    let button = makeButtonOfLines()
    row.addView(button, HLinearLayout.LayoutParams(width: Int32(80 * scale), height: wrap))
    let box = Box(10, 10)
    row.addView(box)
    // Both still need a layout.
    let size = row.sizeThatFits(CGSize(width: 300, height: 400))
    XCTAssertEqual(box.bounds.size, .zero)
    XCTAssertEqual(button.bounds.size, .zero)
    outer.layoutIfNeeded()
    XCTAssertEqual(button.frame.width, 80)
    XCTAssertEqual(row.sizeThatFits(CGSize(width: 300, height: 400)), size)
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

  func testTellsOfChangesAfterItsSizeWasRead() {
    let column = HLinearLayout(.vertical)
    let label = makeLabel("one line")
    let box = HView()
    column.addView(label)
    column.addSubview(box)
    let stack = UIStackView(arrangedSubviews: [column])
    func fitting() -> CGSize { stack.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize) }

    let before = fitting()
    XCTAssertGreaterThan(before.height, 0)
    label.text = "three\nlines\nof text"
    label.requestLayoutAround()
    let withLines = fitting()
    XCTAssertGreaterThan(withLines.height, before.height * 2)

    // The group knows of a request already, and has only been measured since.
    box.minimumHeight = 100
    XCTAssertEqual(fitting().height, withLines.height + 100 / scale, accuracy: 0.01)
    box.minimumHeight = 200
    XCTAssertEqual(fitting().height, withLines.height + 200 / scale, accuracy: 0.01)
  }

  func testForgetsTheSizeFromBeforeAChange() {
    let column = HLinearLayout(.vertical)
    let box = HView()
    box.minimumHeight = 10
    column.addSubview(box)
    XCTAssertEqual(column.sizeThatFits(.zero).height, 10 / scale, accuracy: 0.01)
    box.minimumHeight = 100
    column.frame = points(0, 0, 50, 50)
    column.layoutIfNeeded()
    XCTAssertEqual(column.sizeThatFits(.zero).height, 100 / scale, accuracy: 0.01)
  }

  func testTellsOfChangesAfterItsSizeWasReadInAWindow() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
    window.isHidden = false
    let row = HLinearLayout(.horizontal)
    let box = HView()
    row.addSubview(box)
    let stack = UIStackView(arrangedSubviews: [row])
    stack.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      stack.topAnchor.constraint(equalTo: window.topAnchor),
    ])
    box.minimumWidth = 10
    box.minimumHeight = 10
    window.layoutIfNeeded()
    assertFrame(row, 0, 0, 10, 10)

    for side: Int32 in [100, 50] {
      box.minimumWidth = side - 1
      XCTAssertEqual(row.intrinsicContentSize.width, CGFloat(side - 1) / scale, accuracy: 0.01)
      box.minimumWidth = side
      box.minimumHeight = side
      window.layoutIfNeeded()
      assertFrame(row, 0, 0, CGFloat(side), CGFloat(side))
    }
  }

  func testHasTheHeightForTheWidthOfTheConstraints() {
    let host = UIView(frame: CGRect(x: 0, y: 0, width: 200, height: 2000))
    let column = HLinearLayout(.vertical)
    let label = makeLabel(String(repeating: "many words ", count: 20))
    column.addView(label)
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

  /// Puts the view where its width goes by its height, with the difference in lines of a label.
  private func placeByItsHeight(
    _ view: UIView, lines: CGFloat, in host: UIView
  ) -> NSLayoutConstraint {
    let line = makeLabel("word word word word word").sizeThatFits(CGSize(width: 1000, height: 0))
    host.frame = CGRect(x: 0, y: 0, width: 400, height: 900)
    host.addSubview(view)
    view.translatesAutoresizingMaskIntoConstraints = false
    view.setContentHuggingPriority(.init(1), for: .horizontal)
    view.setContentHuggingPriority(.init(999), for: .vertical)
    view.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    let width = view.widthAnchor.constraint(
      equalTo: view.heightAnchor, constant: line.width - lines * line.height)
    NSLayoutConstraint.activate([
      width,
      view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
      view.topAnchor.constraint(equalTo: host.topAnchor),
    ])
    return width
  }

  /// Each height leads to a width that leads to the other one. A label of UIKit takes the greater.
  func testEndsTheLayoutOfOneWhoseWidthGoesByItsHeight() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for isByWindow in [false, true] {
      for isAsked in [false, true] {
        let made = [true, false].map { isLabel -> (UIView, UIView, NSLayoutConstraint) in
          let label = makeLabel("word word word word word")
          let column = HLinearLayout(.vertical)
          if !isLabel {
            column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
          }
          let view: UIView = isLabel ? label : column
          let host = UIView()
          return (host, view, placeByItsHeight(view, lines: 1.5, in: host))
        }
        func check(_ name: String) {
          let message = "\(isByWindow), \(isAsked), \(name)"
          for (host, _, _) in made where !isByWindow { host.layoutIfNeeded() }
          window.layoutIfNeeded()
          for _ in 0..<2 {
            runMainQueue()
            window.layoutIfNeeded()
          }
          let (label, column) = (made[0].1.frame, made[1].1.frame)
          XCTAssertEqual(column.width, label.width, accuracy: 0.6, message)
          XCTAssertEqual(column.height, label.height, accuracy: 0.6, message)
        }
        for (host, _, _) in made { window.addSubview(host) }
        check("by its height")
        for (_, view, width) in made {
          if isAsked { _ = view.intrinsicContentSize }
          width.isActive = false
          view.widthAnchor.constraint(equalToConstant: 350).isActive = true
        }
        check("with a width")
        for (host, _, _) in made { host.removeFromSuperview() }
      }
    }
  }

  /// It keeps the greater height only for as long as its width goes by that.
  func testHasTheHeightForAWidthItGetsAsItsLayoutEnds() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let label = makeLabel("word word word word word")
    let height = label.sizeThatFits(CGSize(width: 350, height: 0)).height
    for events in 0..<4 {
      let column = makeColumn("word word word word word")
      let host = UIView()
      let width = placeByItsHeight(column, lines: 1.5, in: host)
      window.addSubview(host)
      window.layoutIfNeeded()
      for _ in 0..<events {
        runMainQueue()
        window.layoutIfNeeded()
      }
      XCTAssertGreaterThan(column.frame.height, height + 1, "\(events)")
      width.isActive = false
      column.widthAnchor.constraint(equalToConstant: 350).isActive = true
      window.layoutIfNeeded()
      for _ in 0..<2 {
        runMainQueue()
        window.layoutIfNeeded()
      }
      XCTAssertEqual(column.frame.height, height, accuracy: 0.6, "\(events)")
      host.removeFromSuperview()
    }
  }

  /// Two that each have a part in the height go through more than two widths. They end with three
  /// lines as labels do, or with four where both keep two at once. Both are right for the width.
  func testEndsTheLayoutOfAStackWhoseWidthGoesByItsHeight() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let label = makeLabel("word word word word word")
    let line = label.sizeThatFits(CGSize(width: 1000, height: 0))
    let columns = [0, 1].map { _ in makeColumn("word word word word word") }
    for column in columns {
      column.setContentHuggingPriority(.init(1), for: .horizontal)
      column.setContentCompressionResistancePriority(.init(1), for: .horizontal)
    }
    let stack = UIStackView(arrangedSubviews: columns)
    stack.axis = .vertical
    let host = UIView()
    _ = placeByItsHeight(stack, lines: 2.5, in: host)
    window.addSubview(host)
    host.layoutIfNeeded()
    for _ in 0..<2 {
      runMainQueue()
      window.layoutIfNeeded()
    }
    let size = stack.frame.size
    XCTAssertEqual(size.width, size.height + line.width - 2.5 * line.height, accuracy: 0.6)
    XCTAssertGreaterThan(size.height, 3 * line.height - 0.6)
    XCTAssertLessThan(size.height, 4 * line.height + 0.6)
    let least = label.sizeThatFits(CGSize(width: size.width, height: 0)).height
    for column in columns { XCTAssertGreaterThan(column.frame.height, least - 0.6) }
  }

  /// The height of the picture grows with the width, and that of the text gets less.
  /// The ratios are less than 1, as no width is right for one that is as high as it is wide.
  func testEndsTheLayoutOfAPictureWhoseWidthGoesByItsHeight() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for ratio in [0.5, 0.5625, 0.75] as [CGFloat] {
      for lines in stride(from: CGFloat(-9), through: 7, by: 1) {
        let column = HLinearLayout(.vertical)
        column.addView(Picture(ratio), HLinearLayout.LayoutParams(width: match, height: wrap))
        column.addView(
          makeLabel("word word word word word"),
          HLinearLayout.LayoutParams(width: match, height: wrap))
        let host = UIView()
        _ = placeByItsHeight(column, lines: lines, in: host)
        window.addSubview(host)
        host.layoutIfNeeded()
        runMainQueue()
        window.layoutIfNeeded()
        let least = column.sizeThatFits(CGSize(width: column.frame.width, height: 0)).height
        XCTAssertGreaterThan(column.frame.height, least - 0.6, "\(ratio), \(lines)")
        host.removeFromSuperview()
      }
    }
  }

  /// One that is as high as it is wide, with a text below that, is always higher than it is wide.
  func testEndsTheLayoutOfAPictureThatHasNoRightWidthSoon() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let line = makeLabel("word word word word word").sizeThatFits(CGSize(width: 1000, height: 0))
    for lines in [line.width / line.height, line.width / line.height + 0.5] {
      let column = makeColumn("word word word word word")
      let picture = Picture(1)
      var sizes = 0
      picture.action = { sizes += 1 }
      column.insertView(picture, at: 0, HLinearLayout.LayoutParams(width: match, height: wrap))
      let host = UIView()
      _ = placeByItsHeight(column, lines: lines, in: host)
      window.addSubview(host)
      host.layoutIfNeeded()
      for _ in 0..<2 {
        runMainQueue()
        window.layoutIfNeeded()
      }
      XCTAssertGreaterThan(sizes, 50, "\(lines)")
      XCTAssertLessThan(sizes, 5000, "\(lines)")
      host.removeFromSuperview()
    }
  }

  /// What asks for a layout as it gets one does so each time.
  func testEndsTheLayoutByTheHeightOfOneThatIsAskedForAnother() {
    enum Way: CaseIterable { case onSizeChanged, onMeasure, newView, host, preferredWidth }
    var preferred = 0
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let label = makeLabel("word word word word word")
    let labelHost = UIView()
    _ = placeByItsHeight(label, lines: 1.5, in: labelHost)
    window.addSubview(labelHost)
    labelHost.layoutIfNeeded()
    for way in Way.allCases {
      let group = Measured()
      func add(_ view: UIView, at index: Int) {
        group.insertView(
          view, at: index, HFrameLayout.LayoutParams(width: match, height: wrap))
      }
      add(makeLabel("word word word word word"), at: 0)
      let picture = Picture(0)
      add(picture, at: 1)
      let host = ActingHost()
      _ = placeByItsHeight(group, lines: 1.5, in: host)
      let ask = { [unowned group] in group.subviews[0].requestLayoutAround() }
      switch way {
      case .onSizeChanged: picture.action = ask
      case .onMeasure: group.action = ask
      case .newView:
        group.action = { [unowned group] in
          group.subviews[0].removeFromSuperview()
          add(self.makeLabel("word word word word word"), at: 0)
        }
      case .host: host.action = ask
      case .preferredWidth:
        // As apps do for labels. Not without an end here.
        host.action = { [unowned group] in
          preferred += 1
          if preferred < 5000 { group.preferredMaxLayoutWidth = group.bounds.width }
        }
      }
      window.addSubview(host)
      host.layoutIfNeeded()
      for _ in 0..<3 {
        runMainQueue()
        window.layoutIfNeeded()
      }
      XCTAssertEqual(group.frame.width, label.frame.width, accuracy: 0.6, "\(way)")
      XCTAssertEqual(group.frame.height, label.frame.height, accuracy: 0.6, "\(way)")
      host.removeFromSuperview()
    }
    XCTAssertLessThan(preferred, 5000)
  }

  /// It may take that for a layout that has no end, but not for longer than the event.
  func testHasTheHeightAfterManyWidthsInOneEvent() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let column = HLinearLayout(.vertical)
    let label = makeLabel("word word word word word word word word word word")
    column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
    column.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(column)
    let width = column.widthAnchor.constraint(equalToConstant: 100)
    NSLayoutConstraint.activate([
      width,
      column.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      column.topAnchor.constraint(equalTo: window.topAnchor),
    ])
    func height() -> CGFloat {
      label.sizeThatFits(CGSize(width: width.constant, height: 0)).height
    }
    for number in 0..<200 {
      width.constant = number % 2 == 0 ? 100 : 300
      window.layoutIfNeeded()
      if number < 40 {
        XCTAssertEqual(column.frame.height, height(), accuracy: 0.6, "\(number)")
      }
    }
    runMainQueue()
    window.layoutIfNeeded()
    XCTAssertEqual(column.frame.height, height(), accuracy: 0.6)
  }

  /// What the constraints go by is not what the app got last.
  func testHasTheHeightForItsWidthWhereItsSizeIsReadInALayout() {
    enum Way: CaseIterable { case after, before, both, twice }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let text = String(repeating: "many words ", count: 5)
    for way in Way.allCases {
      for isStacked in [false, true] {
        let column = makeColumn(text)
        let view = isStacked ? UIStackView(arrangedSubviews: [column]) : column
        let host = ActingHost(frame: CGRect(x: 0, y: 0, width: 390, height: 900))
        host.addSubview(view)
        view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
          view.trailingAnchor.constraint(equalTo: host.trailingAnchor),
          view.topAnchor.constraint(equalTo: host.topAnchor),
        ])
        let read = { [unowned column] in _ = column.intrinsicContentSize }
        if way != .before { host.action = read }
        if way == .before || way == .both { host.actionBefore = read }
        if way == .twice {
          host.action = {
            read()
            read()
          }
        }
        window.addSubview(host)
        for (index, width) in [390, 130, 390, 200, 100, 390].enumerated() {
          host.frame.size.width = CGFloat(width)
          window.layoutIfNeeded()
          let height = makeLabel(text).sizeThatFits(CGSize(width: width, height: 0)).height
          let message = "\(way), \(isStacked), \(index)"
          XCTAssertEqual(column.frame.width, CGFloat(width), accuracy: 0.6, message)
          XCTAssertEqual(column.frame.height, height, accuracy: 0.6, message)
        }
        host.removeFromSuperview()
      }
    }
  }

  /// UIKit asks for the size as the view goes from a frame to constraints, with the width it had.
  func testHasTheHeightForItsWidthOnceItGetsConstraints() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let text = String(repeating: "many words ", count: 5)
    for isRead in [false, true] {
      for between in [100, 130, 300] as [CGFloat] {
        let column = makeColumn(text)
        let host = ActingHost(frame: CGRect(x: 0, y: 0, width: 390, height: 900))
        host.addSubview(column)
        window.addSubview(host)
        let constraints = [
          column.leadingAnchor.constraint(equalTo: host.leadingAnchor),
          column.trailingAnchor.constraint(equalTo: host.trailingAnchor),
          column.topAnchor.constraint(equalTo: host.topAnchor),
        ]
        func check(_ name: String) {
          window.layoutIfNeeded()
          let height = makeLabel(text).sizeThatFits(CGSize(width: 390, height: 0)).height
          let message = "\(isRead), \(between), \(name)"
          XCTAssertEqual(column.frame.width, 390, accuracy: 0.6, message)
          XCTAssertEqual(column.frame.height, height, accuracy: 0.6, message)
        }
        column.frame = CGRect(x: 0, y: 0, width: 390, height: 50)
        window.layoutIfNeeded()
        if isRead {
          _ = column.intrinsicContentSize
          host.action = { [unowned column] in _ = column.intrinsicContentSize }
        }
        column.frame.size.width = between
        column.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate(constraints)
        check("from a frame")
        for isLaidOut in [true, false] {
          NSLayoutConstraint.deactivate(constraints)
          column.translatesAutoresizingMaskIntoConstraints = true
          column.frame = CGRect(x: 0, y: 0, width: between, height: 50)
          if isLaidOut { window.layoutIfNeeded() }
          column.translatesAutoresizingMaskIntoConstraints = false
          NSLayoutConstraint.activate(constraints)
          check("back from a frame, \(isLaidOut)")
        }
        host.removeFromSuperview()
      }
    }
  }

  /// A stack that fills by the sizes of its views reads those for itself.
  func testHasTheHeightForItsWidthInAStackThatFillsInProportion() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let texts = [5, 3].map { String(repeating: "many words ", count: $0) }
    for spacing in [0, 8] as [CGFloat] {
      let columns = texts.map { makeColumn($0) }
      let stack = UIStackView(arrangedSubviews: columns)
      stack.distribution = .fillProportionally
      stack.alignment = .top
      stack.spacing = spacing
      let host = UIView(frame: CGRect(x: 0, y: 0, width: 390, height: 900))
      host.addSubview(stack)
      stack.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        stack.leadingAnchor.constraint(equalTo: host.leadingAnchor),
        stack.trailingAnchor.constraint(equalTo: host.trailingAnchor),
        stack.topAnchor.constraint(equalTo: host.topAnchor),
      ])
      window.addSubview(host)
      for (index, width) in [390, 130, 390, 200, 100, 390].enumerated() {
        host.frame.size.width = CGFloat(width)
        window.layoutIfNeeded()
        for (column, text) in zip(columns, texts) {
          let size = CGSize(width: column.frame.width, height: 0)
          XCTAssertEqual(
            column.frame.height, makeLabel(text).sizeThatFits(size).height, accuracy: 0.6,
            "\(spacing), \(index), \(width), \(column.frame.width)")
        }
      }
      host.removeFromSuperview()
    }
  }

  /// As the card an app has only to find out how high others are to be.
  func testHasTheHeightOfACardThatIsOnlyMeasuredForManyTexts() {
    let card = UIView()
    let label = makeLabel("")
    let column = HLinearLayout(.vertical)
    column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
    fill(card, with: column)
    var wrong: [Int] = []
    for number in 0..<1300 {
      label.text = String(repeating: "many words ", count: 1 + number % 7)
      label.requestLayoutAround()
      let height = card.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
      let expected = label.sizeThatFits(CGSize(width: 10_000, height: 0)).height
      if abs(height - expected) > 0.6 { wrong.append(number) }
      // Two lines, so that the heights are not all the same.
      label.text = "many\nwords" + String(repeating: " many", count: number % 5)
      label.requestLayoutAround()
      let two = card.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
      if abs(two - label.sizeThatFits(CGSize(width: 10_000, height: 0)).height) > 0.6 {
        wrong.append(number)
      }
    }
    XCTAssertEqual(wrong.count, 0, "\(wrong.prefix(5))")
  }

  func testIsLaidOutOnceByAViewThatGivesItAFrameForItsHeight() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    let column = HLinearLayout(.vertical)
    column.addView(
      makeLabel("word word word word word"), HLinearLayout.LayoutParams(width: match, height: wrap))
    let host = FramingView(column)
    window.addSubview(host)
    for count in 1...2 {
      host.setNeedsLayout()
      window.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      XCTAssertEqual(column.frame.width, 300)
      XCTAssertEqual(host.count, count)
    }
  }

  /// As a label of UIKit in its place has.
  func testHasTheHeightForANewWidthInTheSameLayout() {
    enum Place: CaseIterable { case alone, inView, inViews, inStack, inViewInGroup }
    func put(_ view: UIView, _ place: Place) -> UIView {
      switch place {
      case .alone: return view
      case .inView, .inViews:
        let outer = UIView()
        fill(outer, with: place == .inView ? view : put(view, .inView))
        return outer
      case .inStack:
        let stack = UIStackView(arrangedSubviews: [view])
        stack.axis = .vertical
        return stack
      case .inViewInGroup:
        let group = HLinearLayout(.vertical)
        group.addView(put(view, .inView), HLinearLayout.LayoutParams(width: match, height: wrap))
        return group
      }
    }
    /// With another view right below.
    func make(
      _ place: Place, isLabel: Bool
    ) -> (host: UIView, width: NSLayoutConstraint, below: UIView) {
      let label = makeLabel("word word word word word")
      let column = HLinearLayout(.vertical)
      if !isLabel {
        column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
      }
      let view = put(isLabel ? label : column, place)
      let below = UIView()
      let host = UIView(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
      for each in [view, below] {
        each.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(each)
      }
      let width = view.widthAnchor.constraint(equalToConstant: 300)
      NSLayoutConstraint.activate([
        width,
        view.leadingAnchor.constraint(equalTo: host.leadingAnchor),
        view.topAnchor.constraint(equalTo: host.topAnchor),
        below.leadingAnchor.constraint(equalTo: host.leadingAnchor),
        below.topAnchor.constraint(equalTo: view.bottomAnchor),
        below.widthAnchor.constraint(equalToConstant: 10),
        below.heightAnchor.constraint(equalToConstant: 10),
      ])
      return (host, width, below)
    }
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for place in Place.allCases {
      for isAnimated in [false, true] {
        let views = [make(place, isLabel: true), make(place, isLabel: false)]
        for view in views { window.addSubview(view.host) }
        for (index, width) in [100, 300, 190, 300].enumerated() {
          let message = "\(place), \(isAnimated), \(index)"
          for view in views {
            view.width.constant = CGFloat(width)
            view.below.layer.removeAllAnimations()
            if isAnimated && index > 0 {
              UIView.animate(withDuration: 1) { view.host.layoutIfNeeded() }
              XCTAssertNotNil(view.below.layer.animation(forKey: "position"), message)
            } else {
              view.host.layoutIfNeeded()
            }
          }
          XCTAssertEqual(
            views[1].below.frame.minY, views[0].below.frame.minY, accuracy: 0.6, message)
        }
        for view in views { view.host.removeFromSuperview() }
      }
    }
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

  /// The cells had the height for the width before from the second change on.
  func testSizesACellForEachNewWidth() {
    let text = String(repeating: "many words ", count: 20)
    let widths: [CGFloat] = [300, 500, 300, 500, 200, 300]
    func heights(
      in view: UIView, _ heightOf: @escaping (IndexPath) -> CGFloat
    ) -> [[CGFloat]] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 2000))
      window.addSubview(view)
      window.isHidden = false
      return widths.map { width in
        view.frame = CGRect(x: 0, y: 0, width: width, height: 2000)
        view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        view.layoutIfNeeded()
        return (0..<3).map { heightOf(IndexPath(row: $0, section: 0)) }
      }
    }
    func ofTable(_ makeContent: @escaping () -> UIView) -> [[CGFloat]] {
      let rows = Rows(makeContent)
      let table = UITableView()
      table.dataSource = rows
      return heights(in: table) { table.rectForRow(at: $0).height }
    }
    func ofCollection(_ makeContent: @escaping () -> UIView) -> [[CGFloat]] {
      let items = Items(makeContent)
      let view = UICollectionView(frame: .zero, collectionViewLayout: makeListLayout())
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      view.dataSource = items
      return heights(in: view) { view.cellForItem(at: $0)?.frame.height ?? 0 }
    }
    let makeCard = { () -> UIView in
      let stack = UIStackView(arrangedSubviews: [self.makeColumn(text)])
      stack.axis = .vertical
      return stack
    }
    let expected = widths.map { width in
      makeLabel(text).sizeThatFits(CGSize(width: width, height: 0)).height
    }
    let all = [
      ("table", ofTable { self.makeColumn(text) }),
      ("table, in a stack", ofTable(makeCard)),
      ("collection", ofCollection { self.makeColumn(text) }),
      ("collection, in a stack", ofCollection(makeCard)),
    ]
    for (name, heights) in all {
      for (index, width) in widths.enumerated() {
        for height in heights[index] {
          XCTAssertEqual(height, expected[index], accuracy: 1.01, "\(name), \(index): \(width)")
        }
      }
    }
  }

  /// They had the height for the width before each time.
  func testSizesAHeaderAndAFooterForEachNewWidth() {
    let text = String(repeating: "many words ", count: 20)
    let widths: [CGFloat] = [300, 500, 300, 500, 200, 300]
    func heights(in view: UIView, _ current: @escaping () -> [CGFloat]) -> [[CGFloat]] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 2000))
      window.addSubview(view)
      window.isHidden = false
      return widths.map { width in
        view.frame = CGRect(x: 0, y: 0, width: width, height: 2000)
        view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
        runMainQueue()
        view.layoutIfNeeded()
        return current()
      }
    }
    func ofTable(_ makeContent: @escaping () -> UIView) -> [[CGFloat]] {
      let headers = Headers(makeContent)
      let table = UITableView(frame: .zero, style: .grouped)
      table.sectionHeaderHeight = UITableView.automaticDimension
      table.sectionFooterHeight = UITableView.automaticDimension
      table.estimatedSectionHeaderHeight = 44
      table.estimatedSectionFooterHeight = 44
      table.dataSource = headers
      table.delegate = headers
      return heights(in: table) {
        [table.rectForHeader(inSection: 0).height, table.rectForFooter(inSection: 0).height]
      }
    }
    func ofCollection(_ makeContent: @escaping () -> UIView) -> [[CGFloat]] {
      let headers = Headers(makeContent)
      let kinds = [
        UICollectionView.elementKindSectionHeader, UICollectionView.elementKindSectionFooter,
      ]
      let size = NSCollectionLayoutSize(
        widthDimension: .fractionalWidth(1), heightDimension: .estimated(44))
      let section = NSCollectionLayoutSection(
        group: NSCollectionLayoutGroup.vertical(
          layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)]))
      section.boundarySupplementaryItems = zip(kinds, [NSRectAlignment.top, .bottom]).map {
        NSCollectionLayoutBoundarySupplementaryItem(
          layoutSize: size, elementKind: $0, alignment: $1)
      }
      let view = UICollectionView(
        frame: .zero, collectionViewLayout: UICollectionViewCompositionalLayout(section: section))
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      for kind in kinds {
        view.register(
          UICollectionReusableView.self, forSupplementaryViewOfKind: kind,
          withReuseIdentifier: "header")
      }
      view.dataSource = headers
      return heights(in: view) {
        kinds.map {
          view.supplementaryView(forElementKind: $0, at: IndexPath(item: 0, section: 0))?
            .frame.height ?? 0
        }
      }
    }
    func check(_ name: String, _ heightsOf: (@escaping () -> UIView) -> [[CGFloat]]) {
      let expected = heightsOf { self.makeLabel(text) }
      let columns = heightsOf { self.makeColumn(text) }
      let cards = heightsOf {
        let stack = UIStackView(arrangedSubviews: [self.makeColumn(text)])
        stack.axis = .vertical
        return stack
      }
      XCTAssertGreaterThan(expected[0][0], expected[1][0], name)
      for (index, width) in widths.enumerated() {
        for side in 0..<2 {
          let message = "\(name), \(index): \(width), \(side)"
          XCTAssertEqual(columns[index][side], expected[index][side], accuracy: 1, message)
          XCTAssertEqual(cards[index][side], expected[index][side], accuracy: 1, message)
        }
      }
    }
    check("table", ofTable)
    check("collection", ofCollection)
  }

  /// A layout with a text for each row, or with the same one in all of them, alone and with others.
  private func makeCellKinds() -> [CellKind] {
    func ownText(_ row: Int) -> String {
      String(repeating: "many words ", count: 5 + row * 7 % 30)
    }
    func sameText(_ row: Int) -> String { String(repeating: "many words ", count: 20) }
    func height(_ text: String, _ width: CGFloat) -> CGFloat {
      makeLabel(text).sizeThatFits(CGSize(width: width, height: 0)).height
    }
    func setText(_ text: String, of column: UIView) {
      let label = column.content(at: 0) as! UILabel
      if label.text == text { return }
      label.text = text
      label.requestLayoutAround()
    }
    func makeStack(
      _ axis: NSLayoutConstraint.Axis, _ views: [UIView]
    ) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.axis = axis
      if axis == .horizontal { stack.distribution = .fillEqually }
      return stack
    }
    var kinds: [CellKind] = []
    for (name, text) in [("own", ownText), ("same", sameText)] {
      for width in [nil, 150] as [CGFloat?] {
        kinds.append(
          CellKind(
            name: "one, \(name), \(String(describing: width))", make: { self.makeColumn("") },
            show: { setText(text($1), of: $0) }, height: { height(text($0), $1) }, width: width))
      }
      kinds.append(
        CellKind(
          name: "two beside each other, \(name)",
          make: { makeStack(.horizontal, [self.makeColumn(""), self.makeColumn("")]) },
          show: { stack, row in
            for column in (stack as! UIStackView).arrangedSubviews {
              setText(text(row), of: column)
            }
          }, height: { height(text($0), $1 / 2) }))
      kinds.append(
        CellKind(
          name: "one that is hidden in each second row, \(name)",
          make: { makeStack(.vertical, [self.makeColumn(""), self.makeColumn("")]) },
          show: { stack, row in
            let columns = (stack as! UIStackView).arrangedSubviews
            for column in columns { setText(text(row), of: column) }
            columns[1].isHidden = row % 2 == 0
          }, height: { height(text($0), $1) * ($0 % 2 == 0 ? 1 : 2) }))
      for (kind, width) in [("match", match), ("wrap", wrap)] {
        kinds.append(
          CellKind(
            name: "one in a stack in another, \(kind), \(name)",
            make: {
              let column = self.makeColumn("")
              column.addView(
                makeStack(.vertical, [self.makeColumn("")]),
                HLinearLayout.LayoutParams(width: width, height: wrap))
              return column
            },
            show: { column, row in
              setText(text(row), of: column)
              setText(text(row), of: (column.content(at: 1) as! UIStackView).arrangedSubviews[0])
            }, height: { height(text($0), $1) * 2 }))
      }
    }
    for (kind, width) in [("match", match), ("wrap", wrap)] {
      kinds.append(
        CellKind(
          name: "a label in a card that may be wider, \(kind)",
          make: {
            let card = UIView()
            let label = self.makeLabel("")
            label.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(label)
            NSLayoutConstraint.activate([
              label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
              card.trailingAnchor.constraint(
                greaterThanOrEqualTo: label.trailingAnchor, constant: 10),
              label.topAnchor.constraint(equalTo: card.topAnchor),
              label.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            ])
            let column = HLinearLayout(.vertical)
            column.addView(card, HLinearLayout.LayoutParams(width: width, height: wrap))
            return column
          },
          show: { column, row in
            let card = column.content(at: 0)
            (card.subviews[0] as! UILabel).text = ownText(row)
            card.requestLayoutAround()
          }, height: { height(ownText($0), $1 - 20) }))
    }
    return kinds
  }

  func testSizesACellThatIsUsedAgain() {
    // The first ones only scroll.
    let steps: [(width: CGFloat, row: Int)] = [
      (500, 0), (500, 25), (500, 8), (500, 40), (300, 40), (300, 0), (300, 30), (500, 30), (500, 5),
      (300, 5), (300, 50), (200, 50), (500, 20),
    ]
    func check(
      _ name: String, _ kind: CellKind, _ view: UIScrollView,
      scroll: (IndexPath) -> Void, cells: () -> [(row: Int, height: CGFloat)]
    ) {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 600))
      window.addSubview(view)
      window.isHidden = false
      for step in steps {
        view.frame = CGRect(x: 0, y: 0, width: step.width, height: 600)
        view.layoutIfNeeded()
        scroll(IndexPath(row: step.row, section: 0))
        view.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.05))
        view.layoutIfNeeded()
        XCTAssertGreaterThan(cells().count, 0)
        for (row, height) in cells() {
          let expected = kind.height(row, kind.width ?? step.width)
          XCTAssertEqual(height, expected, accuracy: 1.01, "\(name), \(kind.name), \(step), \(row)")
        }
      }
    }
    for kind in makeCellKinds() {
      let rows = ReusedRows(kind)
      let table = UITableView()
      table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
      table.dataSource = rows
      check(
        "table", kind, table,
        scroll: { table.scrollToRow(at: $0, at: .top, animated: false) },
        cells: {
          table.visibleCells.compactMap { cell in
            table.indexPath(for: cell).map { ($0.row, cell.frame.height) }
          }
        })
      let view = UICollectionView(frame: .zero, collectionViewLayout: makeListLayout())
      view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
      view.dataSource = rows
      check(
        "collection", kind, view,
        scroll: { view.scrollToItem(at: $0, at: .top, animated: false) },
        cells: {
          view.visibleCells.compactMap { cell in
            view.indexPath(for: cell).map { ($0.item, cell.frame.height) }
          }
        })
    }
  }

  /// It has something next to it there, which says its height.
  func testHasASizeOfItsOwnInACell() {
    let text = String(repeating: "many words ", count: 20)
    let column = makeColumn(text)
    let cell = UITableViewCell(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
    fill(cell.contentView, with: column)
    let height = makeLabel(text).sizeThatFits(CGSize(width: 300, height: 0)).height
    func fitting(_ view: UIView) -> CGFloat {
      view.systemLayoutSizeFitting(
        CGSize(width: 300, height: 0), withHorizontalFittingPriority: .required,
        verticalFittingPriority: .fittingSizeLevel
      ).height
    }
    XCTAssertEqual(fitting(cell.contentView), height, accuracy: 1)
    cell.layoutIfNeeded()
    XCTAssertEqual(fitting(column), height, accuracy: 1)
    XCTAssertGreaterThan(column.systemLayoutSizeFitting(.zero).height, 0)
    XCTAssertEqual(fitting(cell.contentView), height, accuracy: 1)

    XCTAssertEqual(column.subviews.count, 1)
    XCTAssertEqual(cell.contentView.subviews.count, 2)
    column.removeFromSuperview()
    XCTAssertEqual(cell.contentView.subviews.count, 0)
    XCTAssertGreaterThan(column.intrinsicContentSize.height, 0)

    // One with nothing in it has the height the constraints give it.
    let plain = HView()
    fill(cell.contentView, with: plain)
    let constraint = plain.heightAnchor.constraint(equalToConstant: 70)
    constraint.priority = UILayoutPriority(100)
    constraint.isActive = true
    XCTAssertEqual(fitting(cell.contentView), 70)
  }

  func testSizesACellForTheHeightASubclassHas() {
    let text = String(repeating: "many words ", count: 20)
    let height = makeLabel(text).sizeThatFits(CGSize(width: 300, height: 0)).height
    let heights: [(name: String, of: (CGFloat) -> CGFloat, expected: CGFloat)] = [
      ("the same", { $0 }, height),
      ("less", { _ in 44 }, 44),
      ("more", { _ in 200 }, 200),
      ("with room", { $0 + 20 }, height + 20),
    ]
    for (name, ownHeight, expected) in heights {
      let rows = heightsOfRows {
        let column = ColumnWithHeight(.vertical)
        column.ownHeight = ownHeight
        column.addView(
          self.makeLabel(text), HLinearLayout.LayoutParams(width: match, height: wrap))
        return column
      }
      for row in rows { XCTAssertEqual(row, expected, accuracy: 1, name) }
    }
  }

  func testLeavesTheHeightOfACellToConstraintsForASubclassWithNone() {
    let cell = UITableViewCell(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
    let column = ColumnWithHeight(.vertical)
    column.addView(
      makeLabel(String(repeating: "many words ", count: 20)),
      HLinearLayout.LayoutParams(width: match, height: wrap))
    fill(cell.contentView, with: column)
    let constraint = column.heightAnchor.constraint(equalToConstant: 70)
    constraint.priority = UILayoutPriority(100)
    constraint.isActive = true
    func height() -> CGFloat {
      cell.contentView.systemLayoutSizeFitting(
        CGSize(width: 300, height: 0), withHorizontalFittingPriority: .required,
        verticalFittingPriority: .fittingSizeLevel
      ).height
    }
    let own = height()
    XCTAssertGreaterThan(own, 100)
    column.ownHeight = { _ in UIView.noIntrinsicMetric }
    column.requestLayout()
    XCTAssertEqual(height(), 70)
    column.ownHeight = { $0 }
    column.requestLayout()
    XCTAssertEqual(height(), own)
  }

  /// Nothing tells the layout that the card it is in has another cell, which has its size already.
  func testSizesACellThatGetsACardFromElsewhere() {
    let text = String(repeating: "many words ", count: 20)
    let expected = makeLabel(text).sizeThatFits(CGSize(width: 300, height: 0)).height
    let path = IndexPath(row: 0, section: 0)
    func check(
      _ name: String, _ view: UIView, from width: CGFloat, cell: () -> UIView?, update: () -> Void
    ) {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 600, height: 800))
      window.isHidden = false
      view.frame = CGRect(x: 0, y: 0, width: 300, height: 800)
      window.addSubview(view)
      let card = UIView()
      fill(card, with: makeColumn(text))
      let place = UIView(frame: CGRect(x: 0, y: 0, width: width, height: 400))
      window.addSubview(place)
      fill(place, with: card)
      window.layoutIfNeeded()
      let name = "\(name), from \(width)"
      guard let before = cell() else { return XCTFail(name) }
      XCTAssertLessThan(before.frame.height, 50, name)
      let content =
        (before as? UITableViewCell)?.contentView
        ?? (before as? UICollectionViewCell)?.contentView
      fill(content ?? before, with: card)
      update()
      view.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.3))
      view.layoutIfNeeded()
      XCTAssertEqual(cell()?.frame.height ?? 0, expected, accuracy: 1, name)
    }
    let rows = Rows { self.makeLabel("row") }
    let items = Items { self.makeLabel("row") }
    for updates in [false, true] {
      for width in [500, 200] as [CGFloat] {
        // UIKit has a list hear of a new size in a layout two times only, so this is a new one.
        let table = UITableView()
        table.dataSource = rows
        check(
          "table, \(updates)", table, from: width, cell: { table.cellForRow(at: path) },
          update: {
            if !updates { return }
            table.beginUpdates()
            table.endUpdates()
          })
        let view = UICollectionView(frame: .zero, collectionViewLayout: makeListLayout())
        view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
        view.dataSource = items
        check(
          "collection, \(updates)", view, from: width, cell: { view.cellForItem(at: path) },
          update: { if updates { view.performBatchUpdates(nil) } })
      }
    }
  }

  /// UIKit only listens to a cell the first two times in a list, so a layout is not to tell it of a
  /// height it has already.
  func testLeavesTheTimesACellIsHeardToTheApp() {
    let text = String(repeating: "many words ", count: 20)
    /// The one that is shown, and not a sizer.
    func findLabel(in view: UIView) -> UILabel? {
      if let label = view as? UILabel, !label.isHidden { return label }
      return view.subviews.lazy.compactMap { findLabel(in: $0) }.first
    }
    /// With a longer text in two rows, which have the height for it then, or the width.
    func check(
      _ name: String, _ below: CGFloat, _ view: UIScrollView, isWide: Bool = false,
      rows: [Int] = [1, 2], cell: (Int) -> UIView?, show: (Int) -> Void
    ) {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
      window.isHidden = false
      view.frame = window.bounds
      window.addSubview(view)
      window.layoutIfNeeded()
      for row in [45, 0] {
        show(row)
        window.layoutIfNeeded()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
      }
      for row in rows {
        let content =
          (cell(row) as? UITableViewCell)?.contentView
          ?? (cell(row) as? UICollectionViewCell)?.contentView
        guard let content = content, let label = findLabel(in: content) else {
          return XCTFail("\(name), \(row)")
        }
        label.text = isWide ? "many words of text" : text
        label.requestLayoutAround()
        cell(row)?.invalidateIntrinsicContentSize()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.4))
        if isWide {
          let width = label.sizeThatFits(CGSize(width: 1000, height: 0)).width
          XCTAssertGreaterThan(width, 100, "\(name), \(row)")
          XCTAssertEqual(cell(row)?.frame.width ?? 0, width, accuracy: 1, "\(name), \(row)")
          continue
        }
        let height = label.sizeThatFits(CGSize(width: label.bounds.width, height: 0)).height
        XCTAssertGreaterThan(height, 100, "\(name), \(row)")
        XCTAssertEqual(
          cell(row)?.frame.height ?? 0, height + below, accuracy: 1, "\(name), \(row)")
      }
    }
    /// It has had a width before it is in a cell.
    func framed(_ view: HView) -> HView {
      view.frame = CGRect(x: 0, y: 0, width: 320, height: 320)
      return view
    }
    func box(_ views: [UIView], _ constraints: [NSLayoutConstraint]) -> UIView {
      let box = UIView()
      for view in views {
        view.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(view)
      }
      let first = views[0]
      let last = views[1]
      NSLayoutConstraint.activate(
        constraints + [
          first.leadingAnchor.constraint(equalTo: box.leadingAnchor),
          first.topAnchor.constraint(equalTo: box.topAnchor),
          last.trailingAnchor.constraint(equalTo: box.trailingAnchor),
          last.bottomAnchor.constraint(equalTo: box.bottomAnchor),
          box.bottomAnchor.constraint(greaterThanOrEqualTo: first.bottomAnchor),
        ])
      return box
    }
    /// Below a label, with a height that has nothing to do with what is in it.
    func below(_ view: HView) -> UIView {
      let label = makeLabel("row")
      return box(
        [label, framed(view)],
        [
          view.heightAnchor.constraint(equalToConstant: 70),
          view.leadingAnchor.constraint(equalTo: label.leadingAnchor),
          view.topAnchor.constraint(equalTo: label.bottomAnchor),
          view.trailingAnchor.constraint(equalTo: label.trailingAnchor),
        ])
    }
    // With the height of what is below the label. Something else than the layout says that of the cell
    // in all but the first.
    let kinds: [(String, CGFloat, () -> UIView)] = [
      ("a column", 0, { framed(self.makeColumn("row")) }),
      (
        "a column of 60 or more", 0,
        {
          let column = framed(self.makeColumn("row"))
          column.heightAnchor.constraint(greaterThanOrEqualToConstant: 60).isActive = true
          return column
        }
      ),
      (
        "a column next to an icon of 80", 0,
        {
          let icon = UIView()
          let column = framed(self.makeColumn("row"))
          return box(
            [icon, column],
            [
              icon.widthAnchor.constraint(equalToConstant: 40),
              icon.heightAnchor.constraint(equalToConstant: 80),
              column.leadingAnchor.constraint(equalTo: icon.trailingAnchor),
              column.topAnchor.constraint(equalTo: icon.topAnchor),
            ])
        }
      ),
      ("a layout of 70 below a label", 70, { below(HFrameLayout()) }),
      ("a view of 70 below a label", 70, { below(HView()) }),
    ]
    func checkTable(
      _ name: String, _ below: CGFloat, _ source: ReusedRows, delegate: UITableViewDelegate? = nil
    ) {
      let table = UITableView()
      table.register(UITableViewCell.self, forCellReuseIdentifier: "cell")
      table.dataSource = source
      table.delegate = delegate
      check(
        "\(name), table, \(source.makesNewViews)", below, table,
        rows: delegate == nil ? [1, 2] : [1, 3],
        cell: { table.cellForRow(at: IndexPath(row: $0, section: 0)) },
        show: {
          table.scrollToRow(at: IndexPath(row: $0, section: 0), at: .top, animated: false)
        })
    }
    func checkCollection(
      _ name: String, _ below: CGFloat, _ source: ReusedRows,
      cellClass: UICollectionViewCell.Type = UICollectionViewCell.self,
      layout: UICollectionViewLayout? = nil
    ) {
      let view = UICollectionView(frame: .zero, collectionViewLayout: layout ?? makeListLayout())
      view.register(cellClass, forCellWithReuseIdentifier: "cell")
      view.dataSource = source
      check(
        "\(name), collection, \(source.makesNewViews)", below, view, isWide: layout != nil,
        cell: { view.cellForItem(at: IndexPath(item: $0, section: 0)) },
        show: {
          view.scrollToItem(
            at: IndexPath(item: $0, section: 0), at: layout == nil ? .top : .left, animated: false)
        })
    }
    for makesNewViews in [false, true] {
      for (name, below, make) in kinds {
        let kind = CellKind(name: name, make: make, show: { _, _ in }, height: { _, _ in 0 })
        let source = ReusedRows(kind, makesNewViews: makesNewViews)
        checkTable(name, below, source)
        checkCollection(name, below, source)
      }
      // The list has another height than the cell wants.
      let kind = CellKind(
        name: "", make: { framed(self.makeColumn("row")) }, show: { _, _ in },
        height: { _, _ in 0 })
      let source = ReusedRows(kind, makesNewViews: makesNewViews)
      checkTable("fixed rows between", 0, source, delegate: FixedEvenRows())
      checkCollection("a cell of 60 or more", 0, source, cellClass: HighCell.self)
      checkCollection("as wide as they want", 0, source, layout: makeWideLayout())
    }
  }

  func testDoesNotAskTheLayoutOfACollectionViewBeforeThatIsPrepared() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 600))
    window.isHidden = false
    let layout = RowsLayout()
    let view = UICollectionView(frame: window.bounds, collectionViewLayout: layout)
    view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "cell")
    let items = Items { UIView() }
    view.dataSource = items
    window.addSubview(view)
    window.layoutIfNeeded()
    guard let cell = view.cellForItem(at: IndexPath(item: 1, section: 0)) else {
      return XCTFail("no cell")
    }
    // It had a place before, so it knows its width as it comes to the cell.
    let column = makeColumn("row")
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    column.layoutIfNeeded()
    fill(cell.contentView, with: column)
    layout.invalidateLayout()
    cell.layoutIfNeeded()
    XCTAssertEqual(column.bounds.height, 100)
    XCTAssertFalse(layout.wasAskedUnprepared)
  }

  /// With the view it is in, which stays the same one.
  func testHasItsHeightAgainOnceItLeavesACell() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
    window.isHidden = false
    let column = makeColumn(String(repeating: "many words ", count: 20))
    let box = UIView()
    fill(box, with: column)
    let cell = UITableViewCell(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
    window.addSubview(cell)
    fill(cell.contentView, with: box)
    cell.layoutIfNeeded()
    XCTAssertEqual(box.subviews.count, 2)
    box.removeFromSuperview()
    XCTAssertEqual(box.subviews.count, 1)
    XCTAssertGreaterThan(column.intrinsicContentSize.height, 0)
    fill(window, with: box)
    window.layoutIfNeeded()
    XCTAssertEqual(box.subviews.count, 1)
    XCTAssertGreaterThan(column.intrinsicContentSize.height, 0)
    // In the same window, and at once.
    fill(cell.contentView, with: box)
    column.requestLayout()
    cell.layoutIfNeeded()
    XCTAssertEqual(box.subviews.count, 2)
    fill(window, with: box)
    column.requestLayout()
    window.layoutIfNeeded()
    XCTAssertEqual(box.subviews.count, 1)
    XCTAssertGreaterThan(column.intrinsicContentSize.height, 0)
  }

  private func makeListLayout() -> UICollectionViewLayout {
    let size = NSCollectionLayoutSize(
      widthDimension: .fractionalWidth(1), heightDimension: .estimated(44))
    let group = NSCollectionLayoutGroup.vertical(
      layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
    return UICollectionViewCompositionalLayout(section: NSCollectionLayoutSection(group: group))
  }

  /// From left to right, all as high.
  private func makeWideLayout() -> UICollectionViewLayout {
    let size = NSCollectionLayoutSize(
      widthDimension: .estimated(60), heightDimension: .absolute(100))
    let group = NSCollectionLayoutGroup.horizontal(
      layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])
    let configuration = UICollectionViewCompositionalLayoutConfiguration()
    configuration.scrollDirection = .horizontal
    return UICollectionViewCompositionalLayout(
      section: NSCollectionLayoutSection(group: group), configuration: configuration)
  }

  func testSizesACellOfACollectionViewWithNoAnimation() {
    let text = String(repeating: "many words ", count: 20)
    func heights(_ makeContent: @escaping () -> UIView) -> [CGFloat] {
      let items = Items(makeContent)
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
      let view = UICollectionView(frame: window.bounds, collectionViewLayout: makeListLayout())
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
    let line = makeLabel("Name").intrinsicContentSize.height
    XCTAssertEqual(row.intrinsicContentSize.height, line, accuracy: 1)

    // And where something else in it does need all of that width.
    let table = HLinearLayout(.vertical)
    table.addView(row, HLinearLayout.LayoutParams(width: match, height: wrap))
    table.addView(HView(), HLinearLayout.LayoutParams(width: match, height: 3))
    table.preferredMaxLayoutWidth = 300
    XCTAssertEqual(table.intrinsicContentSize.width, 300)
    XCTAssertEqual(table.intrinsicContentSize.height, line + 3 / scale, accuracy: 1)
    table.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    table.layoutIfNeeded()
    XCTAssertEqual(table.intrinsicContentSize.height, line + 3 / scale, accuracy: 1)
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

  func testHasTheHeightThatFitsALongerText() throws {
    let column = makeColumn("one")
    let label = try XCTUnwrap(column.content(at: 0) as? UILabel)
    column.frame.size = column.sizeThatFits(CGSize(width: 150, height: 0))
    column.frame.size.width = 150
    column.layoutIfNeeded()
    label.text = String(repeating: "many words ", count: 20)
    label.requestLayoutAround()
    let expected = label.sizeThatFits(CGSize(width: 150, height: 1))
    column.sizeToFit()
    XCTAssertEqual(column.bounds.height, expected.height, accuracy: 1)
    XCTAssertLessThanOrEqual(column.bounds.width, 150)
    let wide = CGSize(width: 300, height: 40)
    XCTAssertEqual(
      column.sizeThatFits(wide).height, label.sizeThatFits(wide).height, accuracy: 1)
  }

  func testHasTheWidthThatFitsWhatCannotWrap() {
    let row = HLinearLayout(.horizontal)
    for _ in 0..<2 {
      row.addView(Box(60, 30), HLinearLayout.LayoutParams(width: wrap, height: wrap))
    }
    let size = row.sizeThatFits(CGSize(width: 80 / scale, height: 10 / scale))
    XCTAssertEqual(size.width, 120 / scale, accuracy: 0.001)
    XCTAssertEqual(size.height, 30 / scale, accuracy: 0.001)

    for (name, layout, labels) in makeRows([makeTitle("icon"), makeTitle("A title of one line")]) {
      let needed = labels.map { $0.intrinsicContentSize.width }.reduce(0, +)
      for width in [10, 50, needed - 1] {
        let size = layout.sizeThatFits(CGSize(width: width, height: 0))
        XCTAssertEqual(size.width, needed, accuracy: 1, "\(name) \(width)")
        XCTAssertEqual(size.height, labels[0].intrinsicContentSize.height, accuracy: 1, name)
      }
    }
  }

  /// They were as wide as all of the text in a line or two.
  func testIsNoWiderThanItMayBeWhereATextWraps() {
    let text = String(repeating: "many words ", count: 30)
    for (name, layout, labels) in makeRows([makeTitle("icon"), makeLabel(text)]) {
      let icon = labels[0].intrinsicContentSize.width
      for width in [CGFloat(200), 300] {
        let size = layout.sizeThatFits(CGSize(width: width, height: 0))
        XCTAssertLessThanOrEqual(size.width, width + 0.001, "\(name) \(width)")
        let least = labels[1].sizeThatFits(CGSize(width: width, height: 0)).height
        XCTAssertGreaterThanOrEqual(size.height, least - 1, "\(name) \(width)")
        // Those that give it what the first one leaves.
        guard name == "weight" || name == "constraint" else { continue }
        let most = labels[1].sizeThatFits(CGSize(width: width - icon - 1, height: 0)).height
        XCTAssertLessThanOrEqual(size.height, most + 1, "\(name) \(width)")
      }
    }

    // Next to one that is higher than its lines, and to a line that is cut whatever the width is.
    let row = HLinearLayout(.horizontal)
    let badge = HFrameLayout()
    badge.addView(makeTitle("much too long"), HFrameLayout.LayoutParams(width: wrap, height: wrap))
    row.addView(badge, HLinearLayout.LayoutParams(width: 60, height: 6000))
    row.addView(makeLabel(text), HLinearLayout.LayoutParams(width: 0, height: wrap, weight: 1))
    let size = row.sizeThatFits(CGSize(width: 300, height: 0))
    XCTAssertEqual(size.width, 300, accuracy: 0.001)
    XCTAssertEqual(size.height, 6000 / scale, accuracy: 0.001)
  }

  /// It was as wide as the text in a single line from the second time on, if the icon next to it is
  /// higher than its lines.
  func testHasTheSameSizeThatFitsAfterItWasLaidOut() {
    func check(_ name: String, _ layout: HViewGroup) {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
      window.addSubview(layout)
      window.isHidden = false
      for (index, width) in [CGFloat(300), 300, 340, 300, 300].enumerated() {
        let size = layout.sizeThatFits(CGSize(width: width, height: 0))
        XCTAssertLessThanOrEqual(size.width, width + 0.001, "\(name) \(index)")
        XCTAssertEqual(size.height, 200, accuracy: 1, "\(name) \(index)")
        layout.frame = CGRect(origin: .zero, size: size)
        layout.layoutIfNeeded()
      }
    }
    let text = String(repeating: "many words ", count: 6)
    for (name, layout, _) in makeRows([Icon(), makeLabel(text)]) { check(name, layout) }
    let views: [UIView] = [
      Shaped(most: 1000) { 15_000 / max($0, 1) }, ShapedHView(most: 1000) { 15_000 / max($0, 1) },
    ]
    for (index, view) in views.enumerated() {
      let row = HLinearLayout(.horizontal)
      row.addView(Icon(), HLinearLayout.LayoutParams(width: wrap, height: wrap))
      row.addView(view, HLinearLayout.LayoutParams(width: 0, height: wrap, weight: 1))
      check("own \(index)", row)
    }
  }

  /// One that is less high for less width had all of its own size.
  func testKeepsAPictureInTheWidthItMayHave() {
    let pictures: [UIView] = [
      Shaped(most: 1200) { $0 * 2 / 3 }, ShapedHView(most: 1200) { $0 * 2 / 3 },
    ]
    for (index, picture) in pictures.enumerated() {
      let column = HLinearLayout(.vertical)
      column.addView(picture, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      var expected = CGSize(width: 300, height: 200)
      for hasCaption in [false, true] {
        if hasCaption {
          let caption = makeTitle("one")
          column.addView(caption, HLinearLayout.LayoutParams(width: wrap, height: wrap))
          expected.height += caption.intrinsicContentSize.height
        }
        for _ in 0..<2 {
          let size = column.sizeThatFits(CGSize(width: 300, height: 0))
          XCTAssertEqual(size.width, expected.width, accuracy: 1, "\(index) \(hasCaption)")
          XCTAssertEqual(size.height, expected.height, accuracy: 1, "\(index) \(hasCaption)")
          column.frame = CGRect(origin: .zero, size: size)
          column.layoutIfNeeded()
        }
      }
    }
  }

  /// What it had for other widths with the content of before still counted.
  func testHasTheWidthOfItsContentOfNow() {
    func check(_ name: String, _ change: (HLinearLayout, UILabel, UILabel) -> Void) {
      func make() -> (HLinearLayout, UILabel, UILabel) {
        let column = HLinearLayout(.vertical)
        let title = makeTitle("a title that needs some room")
        let more = makeTitle("one more line below it that needs more room than the title does")
        column.addView(title, HLinearLayout.LayoutParams(width: wrap, height: wrap))
        column.addView(more, HLinearLayout.LayoutParams(width: wrap, height: wrap))
        return (column, title, more)
      }
      let least = CGSize(width: 100, height: 0)
      for isGone in [false, true] {
        let (column, title, more) = make()
        if isGone { more.wrapper.visibility = .gone }
        _ = column.sizeThatFits(least)
        change(column, title, more)
        let (fresh, freshTitle, freshMore) = make()
        if isGone { freshMore.wrapper.visibility = .gone }
        change(fresh, freshTitle, freshMore)
        let expected = fresh.sizeThatFits(least)
        XCTAssertGreaterThan(expected.width, 150, name)
        XCTAssertEqual(column.sizeThatFits(least), expected, "\(name), \(isGone)")
      }
    }
    check("visible") { _, _, more in more.wrapper.visibility = .visible }
    check("gone") { _, _, more in more.wrapper.visibility = .gone }
    check("removed") { _, _, more in more.removeFromSuperview() }
    check("padding") { column, _, _ in column.setPadding(30, 30, 30, 30) }
    check("horizontal") { column, _, _ in column.orientation = .horizontal }
    check("font") { column, title, _ in
      title.font = .systemFont(ofSize: 30)
      column.setNeedsLayout()
    }
    // One that is gone in a layout in a view of UIKit has no room.
    let inner = HLinearLayout(.vertical)
    let title = makeTitle("a title that needs some room")
    let text = makeLabel(String(repeating: "many words ", count: 6))
    inner.addView(title, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    inner.addView(text, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    text.wrapper.visibility = .gone
    let card = UIView()
    fill(card, with: inner)
    let outer = HLinearLayout(.vertical)
    outer.addView(card, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    let width = outer.sizeThatFits(CGSize(width: 100, height: 0)).width
    XCTAssertEqual(width, title.intrinsicContentSize.width, accuracy: 1)
  }

  /// The core does nothing for a request in a layout, so it does not measure the view again.
  func testKeepsAPictureThatAsksInItsMeasureInTheWidthItMayHave() {
    final class Restless: ShapedHView {
      override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
        super.onMeasure(widthSpec, heightSpec)
        requestLayout()
      }
    }
    let column = HLinearLayout(.vertical)
    let picture = Restless(most: 1200) { $0 * 2 / 3 }
    column.addView(picture, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    for width in [CGFloat(300), 300, 340, 300] {
      let size = column.sizeThatFits(CGSize(width: width, height: 0))
      XCTAssertEqual(size.width, width, accuracy: 1)
      XCTAssertEqual(size.height, width * 2 / 3, accuracy: 1)
      column.frame = CGRect(origin: .zero, size: size)
      column.layoutIfNeeded()
    }
  }

  /// The layout is not measured again for what is gone in it, so nothing tells of its height. The
  /// picture itself has the same one for each width, and only the layout keeps its proportions.
  func testKeepsAPictureInItsWidthAsWhatIsGoneAsks() {
    let changes: [(String, (HView, UILabel) -> Void)] = [
      ("gone", { label, _ in label.visibility = .gone }), ("id", { label, _ in label.viewId += 1 }),
      ("in a group", { _, inner in inner.requestLayoutAround() }),
    ]
    for (name, change) in changes {
      let layout = HConstraintLayout()
      let params = HConstraintLayout.LayoutParams(width: wrap, height: 0)
      params.startToStart = HConstraintLayout.LayoutParams.parentId
      params.topToTop = HConstraintLayout.LayoutParams.parentId
      params.dimensionRatio = "3:2"
      let picture = Icon()
      picture.size = CGSize(width: 1200, height: 800)
      layout.addView(picture, params)
      let label = HNativeView(makeLabel("one"))
      label.viewId = 100
      let group = HLinearLayout(.vertical)
      let inner = makeLabel("one")
      group.addView(inner, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      for view in [label, group] as [HView] {
        layout.addView(view, HConstraintLayout.LayoutParams(width: wrap, height: wrap))
        view.visibility = .gone
      }
      for time in 0..<4 {
        let size = layout.sizeThatFits(CGSize(width: 300, height: 0))
        XCTAssertEqual(size.width, 300, accuracy: 1, "\(name), \(time)")
        XCTAssertEqual(size.height, 200, accuracy: 1, "\(name), \(time)")
        layout.frame = CGRect(origin: .zero, size: size)
        layout.layoutIfNeeded()
        change(label, inner)
      }
    }
  }

  private func makeTitle(_ text: String) -> UILabel {
    let label = makeLabel(text)
    label.numberOfLines = 1
    return label
  }

  /// Two views next to each other, in each kind of layout.
  private func makeRows(
    _ make: @autoclosure () -> [UILabel]
  ) -> [(name: String, layout: HViewGroup, labels: [UILabel])] {
    var rows: [(name: String, layout: HViewGroup, labels: [UILabel])] = []
    func add(_ name: String, _ layout: HViewGroup, _ fill: ([UILabel]) -> Void) {
      let labels = make()
      fill(labels)
      rows.append((name, layout, labels))
    }
    let linear = HLinearLayout(.horizontal)
    add("linear", linear) { labels in
      for label in labels {
        linear.addView(label, HLinearLayout.LayoutParams(width: wrap, height: wrap))
      }
    }
    let weighted = HLinearLayout(.horizontal)
    add("weight", weighted) { labels in
      weighted.addView(labels[0], HLinearLayout.LayoutParams(width: wrap, height: wrap))
      weighted.addView(labels[1], HLinearLayout.LayoutParams(width: 0, height: wrap, weight: 1))
    }
    let relative = HRelativeLayout()
    add("relative", relative) { labels in
      let first = HNativeView(labels[0])
      first.viewId = HView.generateViewId()
      relative.addView(first, HRelativeLayout.LayoutParams(width: wrap, height: wrap))
      let next = HRelativeLayout.LayoutParams(width: wrap, height: wrap)
      next.addRule(.endOf, first.viewId)
      relative.addView(labels[1], next)
    }
    let grid = HGridLayout()
    add("grid", grid) { labels in
      grid.columnCount = 2
      for label in labels { grid.addView(label) }
    }
    let table = HTableLayout()
    add("table", table) { labels in
      let row = HTableRow()
      for label in labels { row.addView(label) }
      table.addSubview(row)
      // As in Android it would have no width at all where there is no limit.
      table.setColumnShrinkable(1, labels[1].numberOfLines != 1)
    }
    let constraint = HConstraintLayout()
    add("constraint", constraint) { labels in
      typealias Params = HConstraintLayout.LayoutParams
      let views = labels.map { HNativeView($0) }
      for view in views { view.viewId = HView.generateViewId() }
      let first = Params(width: wrap, height: wrap)
      first.startToStart = Params.parentId
      first.topToTop = Params.parentId
      constraint.addView(views[0], first)
      let next = Params(width: wrap, height: wrap)
      next.constrainedWidth = true
      next.startToEnd = views[0].viewId
      next.endToEnd = Params.parentId
      next.topToTop = Params.parentId
      constraint.addView(views[1], next)
    }
    let frame = HFrameLayout()
    add("stack", frame) { labels in
      frame.addView(
        UIStackView(arrangedSubviews: labels), HFrameLayout.LayoutParams(width: wrap, height: wrap))
    }
    return rows
  }

  func testHasTheHeightOfItsTextAsTheHeaderOfATable() throws {
    let table = UITableView(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
    window.addSubview(table)
    window.isHidden = false
    let row = HLinearLayout(.horizontal)
    let label = makeLabel("one")
    row.addView(Box(120, 60), HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.addView(label, HLinearLayout.LayoutParams(width: 0, height: wrap, weight: 1))
    row.frame.size.width = 300
    for (count, width) in [(1, 300), (20, 300), (40, 300), (40, 200), (20, 300)] {
      label.text = String(repeating: "many words ", count: count)
      label.requestLayoutAround()
      table.frame.size.width = CGFloat(width)
      row.frame.size.width = CGFloat(width)
      row.sizeToFit()
      table.tableHeaderView = row
      table.layoutIfNeeded()
      let room = CGSize(width: CGFloat(width) - 120 / scale, height: 0)
      let expected = max(label.sizeThatFits(room).height, 60 / scale)
      XCTAssertEqual(row.bounds.height, expected, accuracy: 1, "\(count) \(width)")
      XCTAssertLessThanOrEqual(row.bounds.width, CGFloat(width) + 0.001, "\(count) \(width)")
    }
  }

  func testHasRoomInANavigationBar() {
    let rows = makeRows([makeTitle("ti"), makeTitle("A title of one line")])
    for (name, row, labels) in rows {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 800))
      let screen = UIViewController()
      let item = HLinearLayout(.horizontal)
      item.addView(makeLabel("it"))
      screen.navigationItem.titleView = row
      screen.navigationItem.rightBarButtonItem = UIBarButtonItem(customView: item)
      window.rootViewController = UINavigationController(rootViewController: screen)
      window.isHidden = false
      window.layoutIfNeeded()
      RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.2))
      window.layoutIfNeeded()
      for label in labels {
        XCTAssertEqual(label.bounds.width, label.intrinsicContentSize.width, accuracy: 1, name)
      }
      window.rootViewController = nil
    }
  }

  func testTakesASizeThatIsLargerThanThereIsRoomFor() {
    let limit = CGFloat(0xFF_FFFF) / scale
    let column = HLinearLayout(.vertical)
    let box = HView()
    column.addView(box, HLinearLayout.LayoutParams(width: match, height: match))
    column.frame = CGRect(x: 0, y: 0, width: 50, height: CGFloat.greatestFiniteMagnitude)
    column.layoutIfNeeded()
    XCTAssertEqual(box.frame.height, limit, accuracy: 1)

    column.frame = CGRect(x: 0, y: 0, width: CGFloat.greatestFiniteMagnitude, height: 50)
    XCTAssertEqual(column.intrinsicContentSize.height, 0)
    column.layoutIfNeeded()
    XCTAssertEqual(box.frame.width, limit, accuracy: 1)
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

  func testKeepsARequestFromTheLayoutOfAnotherTree() {
    for isNested in [false, true] {
      let group = Telling(frame: points(0, 0, 900, 900))
      let other = HFrameLayout(frame: points(0, 0, 900, 900))
      let label = makeLabel("a")
      other.addView(label, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      if isNested {
        let card = UIView()
        card.addSubview(other)
        group.addView(card, HFrameLayout.LayoutParams(width: match, height: match))
        group.layoutIfNeeded()
      }
      other.layoutIfNeeded()
      let width = label.frame.width

      group.tell = {
        group.tell = {}
        label.text = "a longer text"
        other.setNeedsLayout()
      }
      group.requestLayout()
      group.layoutIfNeeded()
      other.layoutIfNeeded()
      XCTAssertGreaterThan(label.frame.width, width, "nested: \(isNested)")
    }
  }

  func testLaysOutAgainForAViewThatHasItsPlace() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 90)
    let box = Box(10, 10)
    let asking = Asking(10, 10)
    row.addView(box)
    row.addView(asking)
    asking.action = {
      asking.action = nil
      box.wanted.width = 30
      box.requestLayout()
    }
    row.layoutIfNeeded()
    assertFrame(box, 0, 0, 30, 10)
    assertFrame(asking, 30, 0, 10, 10)
    XCTAssertEqual(row.intrinsicContentSize.width * scale, 40, accuracy: 0.01)
  }

  func testWaitsWithTheLayoutForAViewThatAsksEveryTime() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 90)
    let box = Box(10, 10)
    let asking = Asking(10, 10)
    row.addView(box)
    row.addView(asking)
    // A row asks for another layout by itself in the first one, as it gets its direction.
    row.layoutIfNeeded()
    var count = 0
    asking.action = {
      count += 1
      box.wanted.width += 1
      box.requestLayout()
    }
    asking.requestLayout()
    for times in 1...3 {
      row.layoutIfNeeded()
      XCTAssertEqual(count, 2 * times)
      assertFrame(box, 0, 0, CGFloat(9 + count), 10)
      runMainQueue()
    }
  }

  /// UIKit lays out a view again within the same layout as its size changes.
  func testWaitsWithTheSizeForAViewThatAsksEveryTime() {
    for isInGroup in [false, true] {
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
      window.isHidden = false
      let row = HLinearLayout(.horizontal)
      let box = Box(10, 10)
      let asking = Asking(10, 10)
      row.addView(box)
      row.addView(asking)
      row.translatesAutoresizingMaskIntoConstraints = false
      let card = UIView()
      card.addSubview(row)
      var constraints = [
        row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
        row.topAnchor.constraint(equalTo: card.topAnchor),
      ]
      if isInGroup {
        constraints.append(row.trailingAnchor.constraint(equalTo: card.trailingAnchor))
        constraints.append(row.bottomAnchor.constraint(equalTo: card.bottomAnchor))
        let group = HFrameLayout(frame: window.bounds)
        group.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
        window.addSubview(group)
      } else {
        card.frame = window.bounds
        window.addSubview(card)
      }
      NSLayoutConstraint.activate(constraints)
      window.layoutIfNeeded()

      var count = 0
      asking.action = {
        count += 1
        // It would not come to an end otherwise.
        guard count < 100 else { return }
        box.wanted.width += 1
        box.requestLayout()
      }
      asking.requestLayout()
      window.layoutIfNeeded()
      XCTAssertGreaterThan(count, 0, "in a group: \(isInGroup)")
      XCTAssertLessThan(count, 10, "in a group: \(isInGroup)")

      // Once it no longer asks the sizes are right.
      asking.action = nil
      runMainQueue()
      window.layoutIfNeeded()
      assertFrame(row, 0, 0, CGFloat(box.wanted.width + 10), 10)
      if isInGroup { assertFrame(card, 0, 0, CGFloat(box.wanted.width + 10), 10) }
    }
  }

  func testEndsTheLayoutOfOneThatHasAnotherViewInItEachTime() throws {
    for isInGroup in [false, true] {
      let message = "in a group: \(isInGroup)"
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 400))
      window.isHidden = false
      let column = Refilling(.vertical)
      column.translatesAutoresizingMaskIntoConstraints = false
      let card = UIView()
      card.addSubview(column)
      var constraints = [
        column.leadingAnchor.constraint(equalTo: card.leadingAnchor),
        column.topAnchor.constraint(equalTo: card.topAnchor),
      ]
      if isInGroup {
        constraints.append(column.trailingAnchor.constraint(equalTo: card.trailingAnchor))
        constraints.append(column.bottomAnchor.constraint(equalTo: card.bottomAnchor))
        let group = HFrameLayout(frame: window.bounds)
        group.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
        window.addSubview(group)
      } else {
        card.frame = window.bounds
        window.addSubview(card)
      }
      NSLayoutConstraint.activate(constraints)
      window.layoutIfNeeded()
      XCTAssertLessThan(column.count, 30, message)
      assertFrame(column, 0, 0, 60, 30)
      assertFrame(try XCTUnwrap(column.subviews.first), 0, 0, 60, 30)

      // Nothing is left that asks for another one.
      let settled = column.count
      runMainQueue()
      window.layoutIfNeeded()
      XCTAssertEqual(column.count, settled, message)

      // The view of a size that no layout came after gets its place, and is heard.
      _ = column.sizeThatFits(.zero)
      window.layoutIfNeeded()
      let box = try XCTUnwrap(column.subviews.first)
      assertFrame(box, 0, 0, 60, 30)
      column.wanted = (90, 45)
      box.requestLayoutAround()
      window.layoutIfNeeded()
      assertFrame(column, 0, 0, 90, 45)
      _ = column.sizeThatFits(.zero)
      column.wanted = (40, 20)
      try XCTUnwrap(column.subviews.first).requestLayoutAround()
      window.layoutIfNeeded()
      assertFrame(column, 0, 0, 40, 20)
      XCTAssertLessThan(column.count, 200, message)
    }
  }

  /// It had the height of a single line until something asked for a layout.
  func testHasTheHeightOfATextInAnEffectViewAtOnce() {
    let short = String(repeating: "many words ", count: 10)
    let long = short + short
    for isInCard in [false, true] {
      let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
      let label = makeLabel(short)
      let card = UIView()
      if isInCard {
        fill(card, with: label)
        fill(effect.contentView, with: card)
      } else {
        fill(effect.contentView, with: label)
      }
      let column = HLinearLayout(.vertical)
      column.addView(
        effect,
        HLinearLayout.LayoutParams(width: HViewGroup.LayoutParams.matchParent, height: wrap))
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
      window.addSubview(column)
      window.isHidden = false
      for (text, width) in [(short, CGFloat(200)), (long, 200), (long, 300), (short, 200)] {
        label.text = text
        effect.requestLayoutAround()
        column.frame = CGRect(x: 0, y: 0, width: width, height: 900)
        column.layoutIfNeeded()
        let expected = makeLabel(text).sizeThatFits(CGSize(width: width, height: 0)).height
        let message = "\(isInCard) \(text.count) \(width)"
        XCTAssertGreaterThan(expected, 50, message)
        XCTAssertEqual(effect.bounds.height, expected, accuracy: 1, message)
        XCTAssertEqual(label.bounds.height, expected, accuracy: 1, message)
      }
    }
  }

  /// One that has its size from the app still has that.
  func testHasTheSizeAnEffectViewIsGiven() {
    let given = UIVisualEffectView(effect: nil)
    given.widthAnchor.constraint(equalToConstant: 120).isActive = true
    given.heightAnchor.constraint(equalToConstant: 80).isActive = true
    fill(given.contentView, with: UIView())
    let framed = UIVisualEffectView(effect: nil)
    framed.frame.size = CGSize(width: 70, height: 50)
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 900)
    for view in [given, framed] {
      column.addView(view, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    }
    column.layoutIfNeeded()
    XCTAssertEqual(given.bounds.size, CGSize(width: 120, height: 80))
    XCTAssertEqual(framed.bounds.size, CGSize(width: 70, height: 50))
  }

  /// As the constraints of a library may be.
  func testHasTheSizeAnEffectViewIsGivenByConstraintsOfAnotherClass() {
    class OtherConstraint: NSLayoutConstraint {}
    let given = UIVisualEffectView(effect: nil)
    for (attribute, size) in [(NSLayoutConstraint.Attribute.width, 120), (.height, 80)] {
      OtherConstraint(
        item: given, attribute: attribute, relatedBy: .equal, toItem: nil,
        attribute: .notAnAttribute, multiplier: 1, constant: CGFloat(size)
      ).isActive = true
    }
    fill(given.contentView, with: UIView())
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 900)
    column.addView(given, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    column.layoutIfNeeded()
    XCTAssertEqual(given.bounds.size, CGSize(width: 120, height: 80))
  }

  func testHasTheSizeAnEffectViewComesTo() {
    class IntrinsicEffectView: UIVisualEffectView {
      override var intrinsicContentSize: CGSize { CGSize(width: 150, height: 44) }
    }
    class TallEffectView: UIVisualEffectView {
      override func systemLayoutSizeFitting(
        _ size: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
        verticalFittingPriority vertical: UILayoutPriority
      ) -> CGSize {
        CGSize(width: size.width, height: 90)
      }
    }
    let intrinsic = IntrinsicEffectView(effect: nil)
    let tall = TallEffectView(effect: nil)
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 900)
    let views: [(UIVisualEffectView, Int32)] = [(intrinsic, wrap), (tall, match)]
    for (view, width) in views {
      let icon = UIView()
      icon.translatesAutoresizingMaskIntoConstraints = false
      view.contentView.addSubview(icon)
      icon.centerXAnchor.constraint(equalTo: view.contentView.centerXAnchor).isActive = true
      icon.centerYAnchor.constraint(equalTo: view.contentView.centerYAnchor).isActive = true
      column.addView(view, HLinearLayout.LayoutParams(width: width, height: wrap))
    }
    column.layoutIfNeeded()
    XCTAssertEqual(intrinsic.bounds.size, CGSize(width: 150, height: 44))
    XCTAssertEqual(tall.bounds.size, CGSize(width: 300, height: 90))
  }

  /// However often that is before the main queue runs again.
  func testLaysOutACardAtOnceEachTimeItChanges() {
    let window = UIWindow(frame: points(0, 0, 900, 3000))
    window.isHidden = false
    let group = HFrameLayout(frame: window.bounds)
    window.addSubview(group)
    func words(_ count: Int) -> String {
      Array(repeating: "words", count: count).joined(separator: " ")
    }
    func height(_ text: String, _ width: CGFloat) -> CGFloat {
      makeLabel(text).sizeThatFits(CGSize(width: width, height: 9000)).height
    }
    func makeRow(_ text: String) -> HFrameLayout {
      let row = HFrameLayout()
      row.addView(makeLabel(text), HFrameLayout.LayoutParams(width: match, height: wrap))
      return row
    }

    // Another card.
    for number in 0..<30 {
      let text = words(1 + number % 7 * 9)
      let card = UIView()
      fill(card, with: makeRow(text))
      for view in group.subviews { view.removeFromSuperview() }
      group.addView(card, HFrameLayout.LayoutParams(width: match, height: wrap))
      window.layoutIfNeeded()
      XCTAssertEqual(card.frame.height, height(text, 900 / scale), accuracy: 1, "card \(number)")
    }

    // The same one, in which only a constraint changes, so just the view in it asks for a layout.
    let text = words(20)
    let row = makeRow(text)
    row.translatesAutoresizingMaskIntoConstraints = false
    let card = UIView()
    card.addSubview(row)
    let width = row.widthAnchor.constraint(equalToConstant: 100)
    NSLayoutConstraint.activate([
      width,
      row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
      row.topAnchor.constraint(equalTo: card.topAnchor),
      row.bottomAnchor.constraint(equalTo: card.bottomAnchor),
    ])
    group.addView(card, HFrameLayout.LayoutParams(width: match, height: wrap))
    for number in 0..<30 {
      width.constant = CGFloat(100 + number % 4 * 40)
      window.layoutIfNeeded()
      XCTAssertEqual(
        card.frame.height, height(text, width.constant), accuracy: 1, "width \(number)")
      if number > 15 { runMainQueue() }
    }
  }

  /// No layout comes after that by itself, as one does after the measuring for it.
  func testHearsOfARequestWhileOnlyItsSizeIsAskedFor() {
    let sizes: [(String, (UIView) -> Void)] = [
      ("sizeThatFits", { _ = $0.sizeThatFits(.zero) }),
      ("intrinsicContentSize", { _ = $0.intrinsicContentSize }),
    ]
    for (name, askForSize) in sizes {
      let group = Measured(frame: points(0, 0, 300, 300))
      let box = Box(60, 30)
      group.addView(box, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      group.layoutIfNeeded()
      assertFrame(box, 0, 0, 60, 30)

      var wasLayingOut = false
      group.action = {
        wasLayingOut = HNode.isLayingOut(group)
        group.setPadding(10, 20, 0, 0)
      }
      askForSize(group)
      group.action = nil
      XCTAssertTrue(wasLayingOut, name)
      group.layoutIfNeeded()
      assertFrame(box, 10, 20, 60, 30)
    }
  }

  func testHearsOfARequestAfterOneFromTheLayoutAround() {
    let outer = Telling(frame: points(0, 0, 900, 900))
    let middle = HFrameLayout()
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
    middle.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
    outer.addView(middle, HFrameLayout.LayoutParams(width: match, height: match))
    outer.layoutIfNeeded()
    assertFrame(card, 0, 0, 60, 30)

    outer.tell = {
      outer.tell = {}
      box.wanted.height = 60
      box.requestLayout()
    }
    outer.requestLayout()
    outer.layoutIfNeeded()
    assertFrame(card, 0, 0, 60, 60)
    box.wanted.height = 90
    box.requestLayout()
    outer.layoutIfNeeded()
    assertFrame(card, 0, 0, 60, 90)

    // Also one that comes every time, which then has to wait.
    var count = 0
    outer.tell = {
      count += 1
      box.wanted.height += 1
      box.requestLayout()
    }
    outer.requestLayout()
    outer.layoutIfNeeded()
    let first = count
    XCTAssertGreaterThan(first, 1)
    runMainQueue()
    outer.layoutIfNeeded()
    XCTAssertGreaterThan(count, first)
    outer.tell = {}
    outer.requestLayout()
    outer.layoutIfNeeded()
    assertFrame(card, 0, 0, 60, CGFloat(90 + count))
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

  func testLetsAViewMoveItselfOnItsWay() {
    for isBefore in [true, false] {
      for place in 0..<3 {
        let row = HLinearLayout(.horizontal)
        row.addSubview(HNativeView(UIView()))
        row.addSubview(HView())
        let moving = Moving()
        var isMoved = false
        func move() {
          if isMoved { return }
          isMoved = true
          switch place {
          case 0: row.insertSubview(moving, at: 0)
          case 1: row.insertSubview(moving, belowSubview: row.subviews[1])
          default: row.addSubview(moving)
          }
        }
        if isBefore { moving.onWillMove = move } else { moving.onDidMove = move }
        row.addSubview(moving)
        (moving.onWillMove, moving.onDidMove) = (nil, nil)
        XCTAssertTrue(isMoved)
        XCTAssertEqual(row.node.children.map(\.view), row.subviews, "\(isBefore), \(place)")
        row.addSubview(HView())
        XCTAssertEqual(row.node.children.map(\.view), row.subviews, "\(isBefore), \(place)")
      }
    }
  }

  func testLetsAGroupMoveAViewThatIsAdded() {
    for isBefore in [true, false] {
      let group = Sorting()
      group.isBefore = isBefore
      for _ in 0..<4 {
        group.addSubview(HView())
        XCTAssertEqual(group.node.children.map(\.view), group.subviews, "\(isBefore)")
      }
      XCTAssertEqual(group.subviews.count, 4)
    }
  }

  func testAddsAViewWithParamsAfterTheOthers() {
    let row = HLinearLayout(.horizontal)
    let views = [HView(), HNativeView(UIView()), HView()]
    for view in views { row.addView(view, HLinearLayout.LayoutParams(width: 1, height: 2)) }
    XCTAssertEqual(row.subviews, views)
    // One that is there already comes to the front.
    let params = HLinearLayout.LayoutParams(width: 3, height: 4)
    row.addView(views[0], params)
    row.addView(views[1])
    XCTAssertEqual(row.subviews, [views[2], views[0], views[1]])
    XCTAssertEqual(row.node.children.map(\.view), row.subviews)
    XCTAssertTrue(views[0].layoutParams === params)
  }

  func testKeepsTheOrderAsAViewAddsOthersOnItsWay() {
    for place in [nil, 0, 1] {
      for adds in 0..<4 {
        let row = HLinearLayout(.horizontal)
        row.addSubview(HNativeView(UIView()))
        row.addSubview(HView())
        func change(_ moving: UIView) {
          switch adds {
          case 0: row.addSubview(HView())
          case 1: row.insertSubview(HView(), at: 0)
          case 2: row.sendSubviewToBack(row.subviews[1])
          default: (moving.superview == nil ? row.subviews[0] : moving).removeFromSuperview()
          }
        }
        for isBefore in [true, false] {
          let moving = Moving()
          if isBefore {
            moving.onWillMove = { [unowned moving] in change(moving) }
          } else {
            moving.onDidMove = { [unowned moving] in change(moving) }
          }
          if let place = place {
            row.insertSubview(moving, at: min(place, row.subviews.count))
          } else {
            row.addSubview(moving)
          }
          XCTAssertEqual(
            row.node.children.map(\.view), row.subviews, "\(place as Any), \(adds), \(isBefore)")
        }
        row.addSubview(HView())
        XCTAssertEqual(row.node.children.map(\.view), row.subviews)
      }
    }
  }

  func testLetsAViewGoOnToAnotherGroupOnItsWay() {
    for isNative in [true, false] {
      // It goes on before it is in the first one, in that, or after.
      for step in 0..<4 {
        let moves = Moves()
        let groups = [MovingGroup(), MovingGroup()]
        for group in groups { group.frame = points(0, 0, 90, 60) }
        let wrappers = [MovingWrapper(frame: .zero), MovingWrapper(frame: .zero)]
        let view: UIView = isNative ? MovingNative() : Moving()
        if let view = view as? MovingNative {
          for (group, wrapper) in zip(groups, wrappers) { group.addView(wrapper) }
          view.moves = moves
        }
        if let view = view as? Moving {
          view.onWillMove = { moves.next() }
          view.onDidMove = { moves.next() }
        }
        groups[0].moves = moves
        wrappers[0].moves = moves
        let places: [UIView] = isNative ? wrappers : groups
        moves.left = Array(repeating: {}, count: step)
        moves.left.append { places[1].addSubview(view) }
        places[0].addSubview(view)
        XCTAssertTrue(moves.left.isEmpty)
        for group in groups {
          group.layoutIfNeeded()
          XCTAssertEqual(group.node.children.map(\.view), group.subviews, "\(isNative), \(step)")
        }
        for wrapper in wrappers where isNative {
          // UIKit itself may have it in both.
          let views = wrapper.subviews.filter { $0.superview === wrapper }
          XCTAssertEqual(wrapper.node.children.map(\.view), views, "\(step)")
          XCTAssertEqual(wrapper.nativeView, views.first, "\(step)")
        }
        XCTAssertTrue(places.contains { $0 === view.superview })
        assertFrame(view, 0, 0, 90, 60)
      }
    }
  }

  func testKeepsTheSizeOfAPlainViewThatTheOrderChangesForOnItsWay() {
    for step in 0..<4 {
      for change in 0..<3 {
        let moves = Moves()
        let row = HFrameLayout(frame: points(0, 0, 900, 90))
        row.addSubview(HView())
        let view = MovingNative(frame: points(0, 0, 30, 20))
        let wrapper = MovingWrapper(frame: .zero)
        row.addView(wrapper, HFrameLayout.LayoutParams(width: wrap, height: wrap))
        (view.moves, wrapper.moves) = (moves, moves)
        moves.left = Array(repeating: {}, count: step)
        moves.left.append {
          switch change {
          case 0: row.sendSubviewToBack(wrapper)
          case 1: row.insertSubview(HView(), at: 0)
          default: row.bringSubviewToFront(row.subviews[0])
          }
        }
        wrapper.addSubview(view)
        XCTAssertTrue(moves.left.isEmpty)
        for _ in 0..<2 {
          row.layoutIfNeeded()
          XCTAssertEqual(row.node.children.map(\.view), row.subviews, "\(step), \(change)")
          assertFrame(view, 0, 0, 30, 20)
          row.requestLayout()
        }
      }
    }
  }

  func testLeavesAGroupThatItWasOnlyInOnItsWay() {
    let group = HFrameLayout()
    let view = Moving()
    view.onWillMove = {
      view.onWillMove = nil
      group.addSubview(view)
    }
    let other = UIView()
    other.addSubview(view)
    XCTAssertTrue(view.superview === other)
    XCTAssertTrue(group.node.children.isEmpty)
  }

  func testTakesAViewThatItHadOnlyOnItsWayBefore() {
    for isNative in [true, false] {
      for removes in [false, true] {
        let row = HFrameLayout(frame: points(0, 0, 90, 60))
        row.addSubview(HView())
        let wrapper = HNativeView(frame: .zero)
        if isNative { row.addSubview(wrapper) }
        let place: HView = isNative ? wrapper : row
        let moves = Moves()
        let view: UIView = isNative ? MovingNative() : Moving()
        (view as? MovingNative)?.moves = moves
        (view as? Moving)?.onWillMove = { moves.next() }
        moves.left = [{ place.addSubview(view) }]
        let other = UIView()
        other.addSubview(view)
        XCTAssertTrue(view.superview === other)
        XCTAssertNil(wrapper.nativeView)
        if removes { view.removeFromSuperview() }
        place.addSubview(view)
        row.layoutIfNeeded()
        XCTAssertEqual(place.node.children.map(\.view), place.subviews)
        assertFrame(view, 0, 0, 90, 60)
      }
    }
  }

  /// As to animate that. The one that leaves is still among the subviews then.
  func testLaysOutTheOthersAsOneLeaves() {
    for isNative in [true, false] {
      for replaces in [false, true] {
        let message = "native: \(isNative), replaces: \(replaces)"
        let row = Losing(.horizontal)
        row.frame = points(0, 0, 900, 90)
        let views = (0..<3).map { _ -> HView in isNative ? HNativeView(UIView()) : HView() }
        for view in views {
          row.addView(view, HLinearLayout.LayoutParams(width: 50, height: 30))
        }
        row.layoutIfNeeded()
        assertFrame(views[2], 100, 0, 50, 30)

        let new = HNativeView(UIView())
        new.layoutParams = HLinearLayout.LayoutParams(width: 20, height: 30)
        let left: CGFloat = replaces ? 20 : 0
        row.onRemove = {
          if replaces { $0.insertSubview(new, at: 0) }
          $0.layoutIfNeeded()
          self.assertFrame(views[1], left, 0, 50, 30)
          self.assertFrame(views[2], left + 50, 0, 50, 30)
        }
        views[0].removeFromSuperview()
        row.onRemove = nil
        XCTAssertEqual(row.node.children.map(\.view), row.subviews, message)
        for _ in 0..<2 {
          row.layoutIfNeeded()
          assertFrame(views[1], left, 0, 50, 30)
          runMainQueue()
        }

        // It may come back at once.
        row.addSubview(views[0])
        views[0].removeFromSuperview()
        row.addSubview(views[0])
        row.layoutIfNeeded()
        assertFrame(views[0], left + 100, 0, 50, 30)
      }
    }
  }

  func testKeepsTheSubviewsOfGroupsAsOthersMoveOnTheWay() {
    var numbers = Numbers(state: 1)
    func below(_ end: Int) -> Int { Int.random(in: 0..<end, using: &numbers) }
    for round in 0..<1000 {
      let moves = Moves()
      let groups = [MovingGroup(), MovingGroup()]
      let wrappers = [MovingWrapper(frame: .zero), MovingWrapper(frame: .zero)]
      for (group, wrapper) in zip(groups, wrappers) { group.addView(wrapper) }
      let places: [UIView] = [groups[0], groups[1], wrappers[0], wrappers[1], UIView()]
      let natives = [MovingNative(), MovingNative()]
      let others = [Moving(), Moving()]
      let views: [UIView] = natives + others
      func move() {
        let view = views[below(views.count)]
        let place = places[below(places.count)]
        switch below(5) {
        case 0: view.removeFromSuperview()
        case 1: place.insertSubview(view, at: below(place.subviews.count + 1))
        case 2 where round % 2 == 1: place.layoutIfNeeded()
        default: place.addSubview(view)
        }
      }
      for _ in 0..<4 { move() }
      for group in groups { group.moves = moves }
      for wrapper in wrappers { wrapper.moves = moves }
      for view in natives { view.moves = moves }
      for view in others {
        view.onWillMove = { moves.next() }
        view.onDidMove = { moves.next() }
      }
      for _ in 0..<6 {
        moves.left = (0..<below(8)).map { _ in below(2) == 0 ? move : {} }
        move()
        moves.left = []
        // One that came back to a group as it left it is only heard of then.
        runMainQueue()
        for group in groups {
          if round % 2 == 1 { group.requestLayout() }
          group.layoutIfNeeded()
          // UIKit itself may have one in two of them after that.
          let subviews = group.subviews.filter { $0.superview === group && $0 is HView }
          XCTAssertEqual(group.node.children.map(\.view), subviews, "round \(round)")
        }
        for wrapper in wrappers {
          let views = [wrapper.nativeView].compactMap { $0 }
          XCTAssertEqual(wrapper.node.children.map(\.view), views, "round \(round)")
          XCTAssertTrue(views.allSatisfy { $0.superview === wrapper }, "round \(round)")
        }
      }
    }
  }

  func testLeavesOutThoseThatAreGone() {
    let row = HLinearLayout(.horizontal)
    row.frame = points(0, 0, 900, 90)
    let label = makeLabel("text")
    let box = Box(10, 10)
    row.addView(label)
    row.addSubview(box)
    label.wrapper.visibility = .gone
    row.layoutIfNeeded()
    XCTAssertTrue(label.wrapper.isHidden)
    assertFrame(box, 0, 0, 10, 10)

    label.wrapper.visibility = .invisible
    row.layoutIfNeeded()
    XCTAssertTrue(label.wrapper.isHidden)
    XCTAssertGreaterThan(box.frame.minX, 0)
    label.wrapper.visibility = .visible
    XCTAssertFalse(label.wrapper.isHidden)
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
      row.addView(label)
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

  func testLetsASubviewRemoveOthersAsItIsMeasured() {
    let groups: [HViewGroup] = [
      HFrameLayout(), HLinearLayout(.vertical), HRelativeLayout(), HGridLayout(), HTableLayout(),
      HTableRow(), HConstraintLayout(),
    ]
    for group in groups {
      let acting = Acting(20, 10)
      weak var first: Box?
      weak var last: UILabel?
      autoreleasepool {
        let box = Box(20, 10)
        let label = makeLabel("text")
        for view in [box, acting, label] { group.addView(view) }
        first = box
        last = label
      }
      acting.action = { [unowned acting] in
        autoreleasepool {
          first?.removeFromSuperview()
          last?.wrapper.removeFromSuperview()
          acting.layoutParams = group.generateDefaultLayoutParams()
        }
      }
      group.frame = points(0, 0, 100, 100)
      group.layoutIfNeeded()
      XCTAssertNil(acting.action, "\(type(of: group))")
      XCTAssertNil(first, "\(type(of: group))")
      XCTAssertNil(last, "\(type(of: group))")
      XCTAssertEqual(group.subviews, [acting])

      acting.action = { [unowned acting] in acting.removeFromSuperview() }
      acting.requestLayout()
      group.layoutIfNeeded()
      XCTAssertEqual(group.subviews, [])
    }
  }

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

  func testHasTheDirectionOfTheGroupAroundTheViewItIsIn() {
    let group = HFrameLayout(frame: points(0, 0, 200, 200))
    let middle = HFrameLayout()
    let card = UIView()
    let row = HLinearLayout(.horizontal)
    let box = Box(10, 10)
    row.addView(box, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.frame = points(0, 0, 90, 90)
    card.addSubview(row)
    middle.addView(card, HFrameLayout.LayoutParams(width: 100, height: 100))
    group.addView(middle, HFrameLayout.LayoutParams(width: match, height: match))
    group.layoutDirection = .rtl
    group.layoutIfNeeded()
    assertFrame(card, 100, 0, 100, 100)
    XCTAssertTrue(row.isLayoutRtl)
    assertFrame(box, 80, 0, 10, 10)

    group.layoutDirection = .ltr
    group.layoutIfNeeded()
    XCTAssertFalse(row.isLayoutRtl)
    assertFrame(box, 0, 0, 10, 10)

    row.semanticContentAttribute = .forceRightToLeft
    row.requestLayout()
    group.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)

    row.semanticContentAttribute = .unspecified
    row.layoutDirection = .rtl
    group.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)

    row.layoutDirection = .inherit
    group.layoutIfNeeded()
    assertFrame(box, 0, 0, 10, 10)
    let other = HFrameLayout(frame: points(0, 0, 200, 200))
    other.layoutDirection = .rtl
    other.addView(card, HFrameLayout.LayoutParams(width: 100, height: 100))
    other.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)
  }

  /// A group with a view of UIKit in it, which has a row in it with a box.
  private func makeCard() -> (group: HFrameLayout, card: UIView, row: HLinearLayout, box: Box) {
    let group = HFrameLayout(frame: points(0, 0, 200, 200))
    let card = UIView()
    let row = HLinearLayout(.horizontal)
    let box = Box(10, 10)
    row.addView(box, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.frame = points(0, 0, 90, 90)
    card.addSubview(row)
    group.addView(card, HFrameLayout.LayoutParams(width: 100, height: 100))
    return (group, card, row, box)
  }

  func testFollowsTheGroupAroundWhenUIKitChangesItsDirection() {
    let (group, _, _, box) = makeCard()
    group.layoutIfNeeded()
    assertFrame(box, 0, 0, 10, 10)
    group.semanticContentAttribute = .forceRightToLeft
    group.requestLayout()
    group.layoutIfNeeded()
    group.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)
  }

  func testFollowsTheGroupAroundWhenThatOneMoves() {
    let (group, card, _, box) = makeCard()
    group.layoutIfNeeded()
    let outer = HFrameLayout(frame: points(0, 0, 300, 300))
    outer.layoutDirection = .rtl
    let holder = UIView()
    outer.addView(holder, HFrameLayout.LayoutParams(width: match, height: match))
    outer.layoutIfNeeded()
    holder.addSubview(group)
    outer.layoutIfNeeded()
    outer.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)

    // And once there is no group around it.
    group.layoutDirection = .rtl
    group.layoutIfNeeded()
    let plain = UIView(frame: points(0, 0, 200, 200))
    plain.addSubview(card)
    plain.layoutIfNeeded()
    assertFrame(box, 0, 0, 10, 10)
  }

  func testFollowsTheGroupAroundInAWindow() {
    let window = UIWindow(frame: points(0, 0, 300, 300))
    // In views of UIKit, as an HViewGroup tells what is in those that come and go.
    let holders = [HView.LayoutDirection.ltr, .rtl].map { direction -> UIView in
      let group = HFrameLayout(frame: points(0, 0, 300, 300))
      group.layoutDirection = direction
      let holder = UIView()
      group.addView(holder, HFrameLayout.LayoutParams(width: match, height: match))
      window.addSubview(group)
      return holder
    }
    let (_, card, _, box) = makeCard()
    card.removeFromSuperview()
    holders[0].addSubview(card)
    window.layoutIfNeeded()
    assertFrame(box, 0, 0, 10, 10)
    card.removeFromSuperview()
    holders[1].addSubview(card)
    window.layoutIfNeeded()
    assertFrame(box, 80, 0, 10, 10)
  }

  func testHearsOfItsSubviewsOnceItIsInNoGroup() {
    let outer = HFrameLayout(frame: points(0, 0, 300, 300))
    let row = HLinearLayout(.horizontal)
    let box = Box(10, 10)
    let card = UIView()
    card.addSubview(HFrameLayout())
    row.addView(box)
    row.addView(card, HLinearLayout.LayoutParams(width: 20, height: 20))
    outer.addView(row, HFrameLayout.LayoutParams(width: match, height: match))
    outer.layoutIfNeeded()
    row.removeFromSuperview()
    box.wanted.width = 30
    box.requestLayout()
    row.layoutIfNeeded()
    assertFrame(box, 0, 0, 30, 10)
  }

  func testHasItsDirectionBeforeTheGroupAroundIsMeasured() {
    let (group, _, row, _) = makeCard()
    group.semanticContentAttribute = .forceRightToLeft
    _ = row.sizeThatFits(.zero)
    XCTAssertTrue(row.isLayoutRtl)
    group.layoutDirection = .ltr
    _ = row.sizeThatFits(.zero)
    XCTAssertFalse(row.isLayoutRtl)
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
    let label = HNativeView(makeLabel("text"))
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
