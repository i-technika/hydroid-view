import SwiftUI
import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent

/// Wants a size in pixels.
private class Box: HView {
  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    setMeasuredDimension(HView.resolveSize(30, widthSpec), HView.resolveSize(20, heightSpec))
  }
}

/// A small button that takes touches up to 20 points around it.
private class WideButton: UIButton {
  override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
    bounds.insetBy(dx: -20, dy: -20).contains(point)
  }
}

/// Has its first child, or this one, elsewhere after each layout, as an app may: at each of these in
/// turn.
private class MovingLayout: HLinearLayout {
  var tops: [CGFloat] = []
  var moving: UIView?
  var layouts = 0
  override func layoutSubviews() {
    super.layoutSubviews()
    layouts += 1
    if layouts < 500 && !tops.isEmpty {
      (moving ?? subviews.first)?.frame.origin.y = tops[layouts % tops.count]
    }
  }
}

/// Is as high as all of its rows with the safe area around them.
private class WholeTable: UITableView, UITableViewDataSource {
  override var intrinsicContentSize: CGSize {
    layoutIfNeeded()
    let insets = adjustedContentInset
    return CGSize(
      width: UIView.noIntrinsicMetric, height: contentSize.height + insets.top + insets.bottom)
  }
  func tableView(_ table: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
  func tableView(_ table: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
    UITableViewCell()
  }
}

/// Does something after one of its layouts.
private class ActingLayout: HLinearLayout {
  var layouts = 0
  var actions: [Int: () -> Void] = [:]
  override func layoutSubviews() {
    super.layoutSubviews()
    layouts += 1
    actions.removeValue(forKey: layouts)?()
  }
}

@MainActor
final class HNativeViewTests: XCTestCase {
  private let scale = UIView().pixelScale

  private func pixels(_ points: CGFloat) -> Int32 { Int32((points * scale).rounded()) }

  private func runMainQueue() {
    let done = expectation(description: "The main queue")
    DispatchQueue.main.async { done.fulfill() }
    wait(for: [done], timeout: 60)
  }

  private func makeLabel(_ text: String) -> UILabel {
    let label = UILabel()
    label.text = text
    label.numberOfLines = 0
    return label
  }

  private func makeWindow() -> UIWindow {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 800))
    window.isHidden = false
    return window
  }

  // MARK: - What is no child of a group

  /// An app may still do that, and UIKit or a library too. Nothing that is laid out is to change.
  func testLeavesAViewOfUIKitInAGroupWhereItIs() {
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
    let boxes = [Box(), Box()]
    let banner = UIView(frame: CGRect(x: 7, y: 9, width: 50, height: 60))
    column.addSubview(boxes[0])
    column.addSubview(banner)
    column.addSubview(boxes[1])
    for _ in 0..<2 {
      column.layoutIfNeeded()
      XCTAssertEqual(banner.frame, CGRect(x: 7, y: 9, width: 50, height: 60))
      XCTAssertEqual(boxes[1].frame.minY, 20 / scale, accuracy: 0.01)
      XCTAssertEqual(column.intrinsicContentSize.height, 40 / scale, accuracy: 0.01)
      column.requestLayout()
    }
    XCTAssertEqual(column.childCount, 2)
    XCTAssertTrue(column.getChildAt(1) === boxes[1])
    XCTAssertEqual(column.indexOfChild(boxes[1]), 1)
    XCTAssertEqual(column.subviews, [boxes[0], banner, boxes[1]])

    // An index is that of a child.
    let new = Box()
    column.insertView(new, at: 1)
    XCTAssertEqual(column.subviews, [boxes[0], banner, new, boxes[1]])
    XCTAssertEqual(column.indexOfChild(new), 1)
    column.insertView(new, at: 7)
    XCTAssertEqual(column.indexOfChild(new), 2)
    column.bringSubviewToFront(banner)
    column.sendSubviewToBack(boxes[1])
    XCTAssertEqual(column.node.children.map(\.view), [boxes[1], boxes[0], new])
    banner.removeFromSuperview()
    XCTAssertEqual(column.childCount, 3)
    XCTAssertNil(column.getChildAt(3))
    XCTAssertNil(column.getChildAt(-1))
    XCTAssertEqual(column.indexOfChild(Box()), -1)
  }

  func testSaysThatAViewOfAnAppIsNoChild() throws {
    enum Names { class Inner: UIView {} }
    for other in [UIView.self, UILabel.self, WideButton.self, Names.Inner.self] {
      XCTAssertFalse(HViewGroup.isInternal(other), "\(other)")
    }
    let bar = try XCTUnwrap(NSClassFromString("_UIBarBackground"))
    XCTAssertTrue(HViewGroup.isInternal(bar))
    let hosted = try XCTUnwrap(UIHostingController(rootView: Text("text")).view)
    XCTAssertFalse(HViewGroup.isInternal(type(of: hosted)))
  }

  func testPutsAViewAtAnIndexAsUIKitDoes() {
    for moved in 0..<4 {
      for index in 0..<4 {
        let (group, plain) = (HFrameLayout(), UIView())
        for i in 0..<4 {
          for (view, parent) in [(HView(), group), (UIView(), plain)] as [(UIView, UIView)] {
            view.tag = i
            parent.addSubview(view)
          }
        }
        group.insertView(group.subviews[moved] as? HView ?? HView(), at: index)
        plain.insertSubview(plain.subviews[moved], at: index)
        let message = "\(moved) to \(index)"
        XCTAssertEqual(group.subviews.map(\.tag), plain.subviews.map(\.tag), message)
        XCTAssertEqual(group.node.children.map(\.view), group.subviews, message)
      }
    }
  }

  func testLeavesAViewOfUIKitInAGroupToItsConstraints() {
    let window = makeWindow()
    let column = HLinearLayout(.vertical)
    column.addView(Box(), HLinearLayout.LayoutParams(width: match, height: wrap))
    let badge = makeLabel("3")
    badge.translatesAutoresizingMaskIntoConstraints = false
    column.addSubview(badge)
    column.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      column.topAnchor.constraint(equalTo: window.topAnchor),
      column.widthAnchor.constraint(equalToConstant: 200),
      badge.trailingAnchor.constraint(equalTo: column.trailingAnchor, constant: -5),
      badge.topAnchor.constraint(equalTo: column.topAnchor, constant: 3),
    ])
    for text in ["3", "300"] {
      badge.text = text
      column.requestLayout()
      window.layoutIfNeeded()
      XCTAssertEqual(column.frame.height, 20 / scale, accuracy: 0.01)
      XCTAssertEqual(badge.frame.maxX, 195, accuracy: 0.5)
      XCTAssertEqual(badge.frame.minY, 3, accuracy: 0.5)
      XCTAssertEqual(badge.bounds.width, badge.intrinsicContentSize.width, accuracy: 0.5)
    }
    XCTAssertFalse(badge.translatesAutoresizingMaskIntoConstraints)
  }

  /// The layout places it all the same, as if it was so before.
  func testPlacesAViewThatIsLeftToConstraintsAfterItWasAdded() {
    func constrain(_ view: UIView, _ width: CGFloat, _ height: CGFloat) {
      view.translatesAutoresizingMaskIntoConstraints = false
      NSLayoutConstraint.activate([
        view.widthAnchor.constraint(equalToConstant: width),
        view.heightAnchor.constraint(equalToConstant: height),
      ])
    }
    func makeCard() -> UIView {
      let card = UIView()
      let label = makeLabel("words")
      label.translatesAutoresizingMaskIntoConstraints = false
      card.addSubview(label)
      NSLayoutConstraint.activate([
        label.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 5),
        label.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -5),
        label.topAnchor.constraint(equalTo: card.topAnchor, constant: 5),
        label.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -5),
      ])
      return card
    }
    let image = UIGraphicsImageRenderer(size: CGSize(width: 50, height: 50)).image { _ in }
    let kinds: [(String, () -> UIView, (UIView) -> Void)] = [
      ("view", { UIView() }, { constrain($0, 50, 50) }),
      ("image", { UIImageView(image: image) }, { constrain($0, 50, 50) }),
      ("card", makeCard, { $0.translatesAutoresizingMaskIntoConstraints = false }),
      ("layout", { Box() }, { [scale] in constrain($0, 30 / scale, 20 / scale) }),
    ]
    let window = makeWindow()
    for (name, make, change) in kinds {
      // Before it is added, after that, and after it was laid out, with a request and with none.
      let frames = ["before", "after", "later", "unasked"].map { time -> [CGRect] in
        let inner = HLinearLayout(.vertical)
        let outer = HLinearLayout(.vertical)
        outer.frame = window.bounds
        outer.addView(makeLabel("words"))
        outer.addView(inner)
        window.addSubview(outer)
        let view = make()
        let params = HLinearLayout.LayoutParams(width: wrap, height: wrap)
        params.leftMargin = pixels(10)
        params.topMargin = pixels(20)
        if time == "before" || time == "unasked" { change(view) }
        // It has the size from the start then, as no layout hears of another one.
        if time == "unasked" { view.translatesAutoresizingMaskIntoConstraints = true }
        inner.addView(view, params)
        (view.superview as? HNativeView)?.setPadding(pixels(3), pixels(4), 0, 0)
        let next = Box()
        inner.addView(next)
        if time == "after" { change(view) }
        window.layoutIfNeeded()
        if time == "later" {
          change(view)
          view.requestLayoutAround()
        } else if time == "unasked" {
          view.translatesAutoresizingMaskIntoConstraints = false
        }
        window.layoutIfNeeded()
        outer.removeFromSuperview()
        return [view.frameInLayout, next.frame]
      }
      let padding = name == "layout" ? CGPoint.zero : CGPoint(x: 3, y: 4)
      XCTAssertEqual(frames[0][0].minX, 10 + padding.x, accuracy: 0.01, name)
      XCTAssertEqual(frames[0][0].minY, 20 + padding.y, accuracy: 0.01, name)
      XCTAssertEqual(frames[0][1].minY, frames[0][0].maxY, accuracy: 0.01, name)
      for other in frames.dropFirst() { XCTAssertEqual(other, frames[0], name) }
    }
  }

  /// What is in one of those is in no layout, and is laid out by itself.
  func testLaysOutALayoutInAViewThatIsNoChild() {
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
    group.addView(Box())
    let banner = UIView(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
    let row = HLinearLayout(.horizontal)
    row.frame = banner.bounds
    let label = makeLabel("a")
    row.addView(label)
    banner.addSubview(row)
    group.addSubview(banner)
    group.layoutIfNeeded()
    let width = label.bounds.width
    XCTAssertGreaterThan(width, 0)
    label.text = "a longer text"
    label.wrapper.requestLayout()
    group.layoutIfNeeded()
    XCTAssertGreaterThan(label.bounds.width, width)
  }

  // MARK: - The view in it

  func testHasTheFirstSubviewAsItsView() {
    let label = makeLabel("text")
    let wrapper = HNativeView(label)
    XCTAssertTrue(wrapper.nativeView === label)
    let size = label.intrinsicContentSize
    XCTAssertEqual(wrapper.intrinsicContentSize.width, size.width, accuracy: 1)
    let badge = UIView(frame: CGRect(x: 1, y: 2, width: 3, height: 4))
    wrapper.addSubview(badge)
    let back = UIView(frame: CGRect(x: 5, y: 6, width: 7, height: 8))
    wrapper.insertSubview(back, at: 0)
    wrapper.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
    wrapper.layoutIfNeeded()
    XCTAssertTrue(wrapper.nativeView === label)
    XCTAssertEqual(label.frame, wrapper.bounds)
    XCTAssertEqual(badge.frame, CGRect(x: 1, y: 2, width: 3, height: 4))
    XCTAssertEqual(back.frame, CGRect(x: 5, y: 6, width: 7, height: 8))

    // Another one takes its place, also in the order.
    let other = makeLabel("another text")
    wrapper.nativeView = other
    wrapper.layoutIfNeeded()
    XCTAssertEqual(wrapper.subviews, [back, other, badge])
    XCTAssertNil(label.superview)
    XCTAssertTrue(wrapper.nativeView === other)
    XCTAssertEqual(other.frame, wrapper.bounds)
    XCTAssertEqual(badge.frame, CGRect(x: 1, y: 2, width: 3, height: 4))
    XCTAssertGreaterThan(wrapper.intrinsicContentSize.width, size.width)
  }

  func testHasNoRoomForAViewThatLeft() {
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    let label = makeLabel("text")
    let box = Box()
    row.addView(label)
    row.addView(box)
    row.layoutIfNeeded()
    let wrapper = label.wrapper
    let place = box.frame.minX
    XCTAssertGreaterThan(place, 0)
    // To another view, where its frame is its own.
    let host = UIView()
    host.addSubview(label)
    label.frame = CGRect(x: 1, y: 2, width: 3, height: 4)
    XCTAssertNil(wrapper.nativeView)
    row.layoutIfNeeded()
    XCTAssertEqual(box.frame.minX, 0)
    XCTAssertEqual(label.frame, CGRect(x: 1, y: 2, width: 3, height: 4))
    wrapper.nativeView = label
    row.layoutIfNeeded()
    XCTAssertEqual(box.frame.minX, place)
    // To another layout.
    let other = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
    other.addView(HNativeView(label))
    row.layoutIfNeeded()
    other.layoutIfNeeded()
    XCTAssertEqual(box.frame.minX, 0)
    XCTAssertEqual(label.bounds.size, other.bounds.size)
    wrapper.nativeView = nil
    XCTAssertNil(wrapper.nativeView)
  }

  /// UIKit adds the new one to the view the first is in, which only leaves once it is over.
  func testLaysOutTheViewThatATransitionGoesTo() {
    let window = makeWindow()
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 400)
    window.addSubview(column)
    let (first, last) = (makeLabel("text"), makeLabel("two\nlines"))
    column.addView(first, HLinearLayout.LayoutParams(width: match, height: wrap))
    let wrapper = first.wrapper
    window.layoutIfNeeded()
    let ended = expectation(description: "end")
    UIView.transition(
      from: first, to: last, duration: 0.05, options: .transitionCrossDissolve
    ) { _ in ended.fulfill() }
    wait(for: [ended], timeout: 10)
    window.layoutIfNeeded()
    XCTAssertTrue(wrapper.nativeView === last)
    XCTAssertEqual(last.frame, wrapper.bounds)
    XCTAssertEqual(last.bounds.width, 300)
    XCTAssertEqual(last.bounds.height, last.intrinsicContentSize.height, accuracy: 1)
  }

  func testLeavesOutABadgeOnceItsViewHasLeft() {
    let frame = CGRect(x: 1, y: 2, width: 3, height: 4)
    for clears in [true, false] {
      let wrapper = HNativeView(makeLabel("text"))
      wrapper.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
      let badge = UIView(frame: frame)
      wrapper.addSubview(badge)
      if clears {
        wrapper.nativeView = nil
        XCTAssertNil(wrapper.nativeView)
        wrapper.layoutIfNeeded()
        XCTAssertEqual(badge.frame, frame)
      }
      let other = makeLabel("other")
      wrapper.nativeView = other
      wrapper.layoutIfNeeded()
      XCTAssertTrue(wrapper.nativeView === other)
      XCTAssertEqual(other.frame, wrapper.bounds)
      XCTAssertTrue(badge.superview === wrapper)
      XCTAssertEqual(badge.frame, frame)
      // The next one that is added is its view.
      other.removeFromSuperview()
      XCTAssertNil(wrapper.nativeView)
      let last = makeLabel("last")
      wrapper.addSubview(last)
      XCTAssertTrue(wrapper.nativeView === last)
    }

    // One that is taken by the transition of the view next to it.
    let window = makeWindow()
    let wrapper = HNativeView(makeLabel("text"))
    wrapper.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
    window.addSubview(wrapper)
    let (badge, next) = (UIView(frame: frame), makeLabel("next"))
    wrapper.addSubview(badge)
    window.layoutIfNeeded()
    let ended = expectation(description: "end")
    UIView.transition(
      from: wrapper.nativeView ?? UIView(), to: next, duration: 0.05,
      options: .transitionCrossDissolve
    ) { _ in ended.fulfill() }
    wait(for: [ended], timeout: 10)
    window.layoutIfNeeded()
    XCTAssertTrue(wrapper.nativeView === next)
    XCTAssertEqual(next.frame, wrapper.bounds)
    XCTAssertEqual(badge.frame, frame)
  }

  func testLeavesItsFormerViewToTheNewOneThatTakesIt() {
    class Card: UIView {
      var content: UIView?
      override func didMoveToSuperview() {
        super.didMoveToSuperview()
        if let content = content, superview != nil { addSubview(content) }
      }
    }
    let label = makeLabel("text")
    let wrapper = HNativeView(label)
    let card = Card()
    card.content = label
    wrapper.nativeView = card
    XCTAssertTrue(wrapper.nativeView === card)
    XCTAssertTrue(label.superview === card)
  }

  /// What a group gives a view with none goes by the group.
  func testGivesNoParamsToTheViewThatLeaves() {
    let box = Box()
    let wrapper = HNativeView(box)
    XCTAssertNil(box.layoutParams)
    wrapper.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
    wrapper.layoutIfNeeded()
    XCTAssertEqual(box.frame, wrapper.bounds)
    let column = HLinearLayout(.vertical)
    column.frame = CGRect(x: 0, y: 0, width: 300, height: 300)
    column.addView(box)
    column.layoutIfNeeded()
    XCTAssertEqual(box.frame.width, 300)
    XCTAssertEqual(box.frame.height, 20 / scale, accuracy: 0.01)
    // Those it has are its own.
    let params = HLinearLayout.LayoutParams(width: 40, height: 50)
    box.layoutParams = params
    wrapper.nativeView = box
    column.addView(box)
    XCTAssertTrue(box.layoutParams === params)
  }

  func testHasTheViewOfAStubInItsPlace() {
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
    let (stub, banner) = (HViewStub { Box() }, UIView())
    group.addView(Box())
    group.addView(stub, HFrameLayout.LayoutParams(width: 50, height: 60))
    group.addSubview(banner)
    let view = stub.inflate()
    XCTAssertEqual(group.subviews.firstIndex(of: view), 1)
    XCTAssertTrue(group.subviews.last === banner)
    XCTAssertTrue(group.getChildAt(1) === view)
    XCTAssertEqual(view.layoutParams?.width, 50)

    let inner = HViewStub { Box() }
    let wrapper = HNativeView(inner)
    wrapper.frame = CGRect(x: 0, y: 0, width: 100, height: 50)
    let badge = UIView(frame: CGRect(x: 1, y: 2, width: 3, height: 4))
    wrapper.addSubview(badge)
    let made = inner.inflate()
    wrapper.layoutIfNeeded()
    XCTAssertTrue(wrapper.nativeView === made)
    XCTAssertEqual(wrapper.subviews, [made, badge])
    XCTAssertEqual(made.frame, wrapper.bounds)
    XCTAssertEqual(badge.frame, CGRect(x: 1, y: 2, width: 3, height: 4))
  }

  func testLetsGoOfItsView() {
    weak var label: UILabel?
    weak var wrapper: HNativeView?
    weak var node: HNode?
    autoreleasepool {
      let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
      let view = makeLabel("text")
      group.addView(view)
      group.layoutIfNeeded()
      (label, wrapper, node) = (view, view.wrapper, view.hydroidNode)
      XCTAssertNotNil(node)
    }
    XCTAssertNil(label)
    XCTAssertNil(wrapper)
    XCTAssertNil(node)
  }

  /// As those of a storyboard come.
  func testTakesTheViewItIsDecodedWith() throws {
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 200, height: 100))
    group.addView(makeLabel("text"))
    let data = try NSKeyedArchiver.archivedData(withRootObject: group, requiringSecureCoding: false)
    let coder = try NSKeyedUnarchiver(forReadingFrom: data)
    coder.requiresSecureCoding = false
    let decoded = try XCTUnwrap(
      coder.decodeObject(forKey: NSKeyedArchiveRootObjectKey) as? HFrameLayout)
    decoded.setNeedsLayout()
    decoded.layoutIfNeeded()
    let wrapper = try XCTUnwrap(decoded.getChildAt(0) as? HNativeView)
    let label = try XCTUnwrap(wrapper.nativeView as? UILabel)
    XCTAssertEqual(label.text, "text")
    XCTAssertEqual(wrapper.frame, decoded.bounds)
    XCTAssertEqual(label.frame, wrapper.bounds)
  }

  // MARK: - Its size

  func testHasItsPaddingAroundTheView() {
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    let label = makeLabel("text")
    let other = makeLabel("text")
    let wrapper = HNativeView(label)
    wrapper.setPadding(pixels(10), pixels(20), pixels(30), pixels(40))
    row.addView(wrapper, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.addView(other, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.layoutIfNeeded()
    let size = other.bounds.size
    XCTAssertEqual(wrapper.bounds.width, size.width + 40, accuracy: 0.5)
    XCTAssertEqual(wrapper.bounds.height, size.height + 60, accuracy: 0.5)
    XCTAssertEqual(label.frame.minX, 10, accuracy: 0.01)
    XCTAssertEqual(label.frame.minY, 20, accuracy: 0.01)
    XCTAssertEqual(label.bounds.size, size)
    // The texts are on one line.
    XCTAssertEqual(other.frameInLayout.minY, 20, accuracy: 0.5)

    // Less than the padding.
    wrapper.layoutParams = HLinearLayout.LayoutParams(width: pixels(5), height: pixels(5))
    row.layoutIfNeeded()
    XCTAssertEqual(wrapper.bounds.size, CGSize(width: 5, height: 5))
    XCTAssertEqual(label.bounds.size, .zero)

    wrapper.layoutParams = HLinearLayout.LayoutParams(width: wrap, height: wrap)
    wrapper.setPaddingRelative(pixels(10), 0, 0, 0)
    row.layoutDirection = .rtl
    row.layoutIfNeeded()
    XCTAssertEqual(wrapper.frame.maxX, 300, accuracy: 0.01)
    XCTAssertEqual(label.frame.minX, 0, accuracy: 0.01)
    XCTAssertEqual(label.frame.maxX, wrapper.bounds.width - 10, accuracy: 0.5)
  }

  func testHasAMinimumSize() {
    let wrapper = HNativeView(makeLabel("a"))
    wrapper.minimumWidth = pixels(100)
    wrapper.minimumHeight = pixels(90)
    XCTAssertEqual(wrapper.intrinsicContentSize, CGSize(width: 100, height: 90))
    wrapper.sizeToFit()
    wrapper.layoutIfNeeded()
    XCTAssertEqual(wrapper.nativeView?.frame, CGRect(x: 0, y: 0, width: 100, height: 90))
  }

  /// A label has its text in the middle of the room it gets.
  func testHasTheBaselineOfAViewInItsMinimumSize() {
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 200)
    let (label, other) = (makeLabel("text"), makeLabel("text"))
    let wrapper = HNativeView(label)
    wrapper.minimumHeight = pixels(100)
    wrapper.setPadding(0, pixels(10), 0, 0)
    let params = HLinearLayout.LayoutParams(width: wrap, height: wrap)
    row.addView(wrapper, params)
    row.addView(other, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    row.layoutIfNeeded()
    XCTAssertEqual(wrapper.bounds.height, 100, accuracy: 0.01)
    XCTAssertEqual(label.bounds.height, 90, accuracy: 0.01)
    XCTAssertEqual(
      other.wrapper.frame.midY, label.convert(label.bounds, to: row).midY, accuracy: 1)
  }

  func testPassesOnTheMarginsOfTheLayout() {
    let window = makeWindow()
    let (group, plain) = (HFrameLayout(), UIView())
    for padding in [CGFloat(0), 15] {
      var margins: [[UIEdgeInsets]] = []
      for parent in [group, plain] {
        parent.frame = CGRect(x: 0, y: 100, width: 300, height: 400)
        parent.layoutMargins = UIEdgeInsets(top: 40, left: 41, bottom: 42, right: 43)
        window.addSubview(parent)
        let views = [UIView(), UIScrollView(), UIView()]
        for (i, view) in views.enumerated() {
          view.preservesSuperviewLayoutMargins = i < 2
          if parent === group {
            let wrapper = HNativeView(view)
            wrapper.setPadding(pixels(padding), 0, 0, 0)
            group.addView(wrapper, HFrameLayout.LayoutParams(width: match, height: match))
          } else {
            view.frame = CGRect(x: padding, y: 0, width: 300 - padding, height: 400)
            plain.addSubview(view)
          }
        }
        window.layoutIfNeeded()
        margins.append(views.map(\.layoutMargins))
        for view in parent.subviews { view.removeFromSuperview() }
      }
      XCTAssertEqual(margins[0], margins[1], "\(padding)")
      XCTAssertEqual(margins[0][0].left, 41 - padding)
    }
  }

  /// It is at the top left corner when it is measured, where it would have those of the top as well.
  func testHasTheHeightForTheMarginsInItsPlace() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let edge = 900 - controller.view.safeAreaInsets.bottom
    for own in [CGFloat(8), 40] {
      for hasSafeArea in [true, false] {
        for top in [0, 200, 500, edge - 60, edge - 100] {
          func makeCard() -> UIView {
            let text = "many words in a text of a few lines, or so"
            let card = makeMarginCard(text, preserves: true)
            card.insetsLayoutMarginsFromSafeArea = hasSafeArea
            return card
          }
          let (group, plain) = (HLinearLayout(.vertical), UIView())
          let (card, same) = (makeCard(), makeCard())
          let params = HLinearLayout.LayoutParams(width: match, height: wrap)
          params.topMargin = pixels(top)
          group.addView(card, params)
          plain.addSubview(same)
          same.translatesAutoresizingMaskIntoConstraints = false
          NSLayoutConstraint.activate([
            same.topAnchor.constraint(equalTo: plain.topAnchor, constant: top),
            same.leadingAnchor.constraint(equalTo: plain.leadingAnchor),
            same.trailingAnchor.constraint(equalTo: plain.trailingAnchor),
          ])
          for parent in [group, plain] {
            parent.layoutMargins = UIEdgeInsets(top: own, left: own, bottom: own, right: own)
            parent.insetsLayoutMarginsFromSafeArea = hasSafeArea
            parent.frame = controller.view.bounds
            controller.view.addSubview(parent)
          }
          window.layoutIfNeeded()
          // It has no more than what is left of the layout.
          XCTAssertEqual(
            card.frameInLayout.height, min(same.frame.height, 900 - top), accuracy: 0.5,
            "\(own), \(hasSafeArea), at \(top)")
          group.removeFromSuperview()
          plain.removeFromSuperview()
        }
      }
    }
  }

  /// A text with the margins of a card around it, which may be those of the layout as well.
  private func makeMarginCard(_ text: String, preserves: Bool) -> UIView {
    let (card, label) = (UIView(), makeLabel(text))
    card.preservesSuperviewLayoutMargins = preserves
    label.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(label)
    let guide = card.layoutMarginsGuide
    NSLayoutConstraint.activate([
      label.topAnchor.constraint(equalTo: guide.topAnchor),
      label.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
      label.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
      label.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
    ])
    return card
  }

  /// Puts the view below what is in the other one, or as far from its top.
  private func add(
    _ view: UIView, to outer: UIView, below top: NSLayoutYAxisAnchor, by y: CGFloat = 0
  ) {
    view.translatesAutoresizingMaskIntoConstraints = false
    outer.addSubview(view)
    NSLayoutConstraint.activate([
      view.topAnchor.constraint(equalTo: top, constant: y),
      view.leadingAnchor.constraint(equalTo: outer.leadingAnchor),
      view.trailingAnchor.constraint(equalTo: outer.trailingAnchor),
    ])
  }

  /// UIKit asks for the height before the bar is in its place, and gives it the safe area after that.
  func testHasTheHeightForTheSafeAreaInABarAsHighAsItsContent() {
    for preserves in [false, true] {
      for text in ["words", "many words in a text of a few lines, or so, in a bar at the bottom"] {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
        window.layoutIfNeeded()
        let (bar, plain) = (HLinearLayout(.vertical), UIView())
        for outer in [bar, plain] {
          outer.translatesAutoresizingMaskIntoConstraints = false
          controller.view.addSubview(outer)
          NSLayoutConstraint.activate([
            outer.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor),
            outer.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor),
            outer.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor),
          ])
        }
        var (cards, same): ([UIView], [UIView]) = ([], [])
        var end: NSLayoutConstraint?
        for count in 1...2 {
          let (card, other) = (
            makeMarginCard(text, preserves: preserves), makeMarginCard(text, preserves: preserves)
          )
          bar.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
          end?.isActive = false
          add(other, to: plain, below: same.last?.bottomAnchor ?? plain.topAnchor)
          end = other.bottomAnchor.constraint(equalTo: plain.bottomAnchor)
          end?.isActive = true
          cards.append(card)
          same.append(other)
          window.layoutIfNeeded()
          let name = "\(preserves), \(text), \(count)"
          XCTAssertEqual(bar.frame.height, plain.frame.height, accuracy: 1, name)
          for (card, other) in zip(cards, same) {
            XCTAssertEqual(card.frameInLayout.height, other.frame.height, accuracy: 0.5, name)
          }
        }
      }
    }
  }

  /// A view that fills a window with a safe area at the top and at the bottom.
  private func makeScreen() -> (window: UIWindow, view: UIView, edge: CGFloat) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    return (window, controller.view, 900 - controller.view.safeAreaInsets.bottom)
  }

  func testComesToAnEndWhereAnAppMovesANewView() {
    let (window, root, _) = makeScreen()
    let moves: [(CGFloat, [CGFloat])] = [
      (0, [200]), (300, [0]), (0, [800]), (700, [790]), (0, [200, 37]), (300, [0, 337]),
      (0, [800, 37]), (700, [790, 737]),
    ]
    for (from, tops) in moves {
      for preserves in [false, true] {
        let group = MovingLayout(.vertical)
        group.tops = tops
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(from)
        group.addView(makeMarginCard("words", preserves: preserves), params)
        group.frame = root.bounds
        root.addSubview(group)
        window.layoutIfNeeded()
        XCTAssertLessThan(group.layouts, 100, "\(from) to \(tops), \(preserves)")
        group.removeFromSuperview()
      }
    }
  }

  /// The core has nothing to lay out in a layout that comes back to where it was.
  func testComesToAnEndWithViewsThatCameToAnotherPlace() {
    let (window, root, _) = makeScreen()
    for how in ["gone", "again", "elsewhere"] {
      for (from, tops) in [(0, [200, 37]), (300, [0, 337]), (0, [200])] as [(CGFloat, [CGFloat])] {
        let (group, page) = (MovingLayout(.vertical), HLinearLayout(.vertical))
        let (inner, other) = (HLinearLayout(.vertical), HLinearLayout(.vertical))
        let full = HLinearLayout.LayoutParams(width: match, height: wrap)
        inner.addView(makeMarginCard("words", preserves: false), full)
        page.addView(inner, HLinearLayout.LayoutParams(width: match, height: wrap))
        group.addView(other, HLinearLayout.LayoutParams(width: match, height: wrap))
        group.addView(page, HLinearLayout.LayoutParams(width: match, height: wrap))
        group.frame = root.bounds
        root.addSubview(group)
        window.layoutIfNeeded()
        if how == "gone" { page.visibility = .gone } else { page.removeFromSuperview() }
        window.layoutIfNeeded()
        switch how {
        case "gone": page.visibility = .visible
        case "again": group.addView(page, HLinearLayout.LayoutParams(width: match, height: wrap))
        default: other.addView(page, HLinearLayout.LayoutParams(width: match, height: wrap))
        }
        window.layoutIfNeeded()
        let card = makeMarginCard("words", preserves: false)
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(from)
        group.addView(card, params)
        (group.moving, group.tops, group.layouts) = (card.wrapper, tops, 0)
        window.layoutIfNeeded()
        XCTAssertLessThan(group.layouts, 100, "\(how), \(from) to \(tops)")
        group.removeFromSuperview()
      }
    }
  }

  /// And not that for where the layout has it.
  func testHasTheHeightForWhereAnAppMovesANewView() {
    let (window, root, _) = makeScreen()
    for (from, to) in [(0, 200), (300, 0)] as [(CGFloat, CGFloat)] {
      for preserves in [false, true] {
        let group = MovingLayout(.vertical)
        group.tops = [to]
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(from)
        let card = makeMarginCard("words", preserves: preserves)
        group.addView(card, params)
        group.frame = root.bounds
        root.addSubview(group)
        window.layoutIfNeeded()
        runMainQueue()
        window.layoutIfNeeded()
        let same = makeMarginCard("words", preserves: preserves)
        add(same, to: root, below: root.topAnchor, by: to)
        window.layoutIfNeeded()
        XCTAssertEqual(
          card.frame.height, same.frame.height, accuracy: 0.5, "\(from) to \(to), \(preserves)")
        group.removeFromSuperview()
        same.removeFromSuperview()
      }
    }
  }

  /// It has its margins and the safe area around its text, and no constraints that say so.
  func testHasTheHeightOfAListContentInItsPlace() {
    guard #available(iOS 14, *) else { return }
    let (window, root, edge) = makeScreen()
    var configuration = UIListContentConfiguration.cell()
    for text in ["words", "many words in a text of a few lines, or so, in a list or elsewhere"] {
      configuration.text = text
      for top in [0, 300, edge - 30] {
        let content = UIListContentView(configuration: configuration)
        let group = HLinearLayout(.vertical)
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(top)
        group.addView(content, params)
        group.frame = root.bounds
        root.addSubview(group)
        window.layoutIfNeeded()
        let height = content.bounds.height
        for _ in 1...2 {
          content.requestLayoutAround()
          window.layoutIfNeeded()
        }
        XCTAssertEqual(height, content.bounds.height, accuracy: 0.5, "\(text) at \(top)")
        group.removeFromSuperview()
      }
    }
  }

  /// It has more of the safe area as it gets higher for that, and has to have it at once each time.
  func testHasAllOfTheSafeAreaWhereItComesToTheEdgeAgain() {
    let (window, root, edge) = makeScreen()
    for over in [1, 6, 30] as [Int32] {
      for times in 0...3 {
        let (group, above) = (HLinearLayout(.vertical), HView())
        let card = makeMarginCard("words", preserves: false)
        let params = HLinearLayout.LayoutParams(width: match, height: pixels(300))
        group.addView(above, params)
        group.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
        group.frame = root.bounds
        root.addSubview(group)
        window.layoutIfNeeded()
        let height = card.bounds.height
        func put(at top: Int32) {
          params.height = top
          above.layoutParams = params
          // It is another new one that has them looked at again.
          let new = makeMarginCard("more", preserves: false)
          group.addView(new, HLinearLayout.LayoutParams(width: match, height: wrap))
          window.layoutIfNeeded()
          new.wrapper.removeFromSuperview()
          window.layoutIfNeeded()
        }
        let top = pixels(edge - height) + over
        for _ in 0..<times {
          put(at: top + 9)
          put(at: pixels(300))
        }
        put(at: top)
        let all = min(height + root.safeAreaInsets.bottom, 900 - CGFloat(top) / scale)
        XCTAssertEqual(card.bounds.height, all, accuracy: 0.5, "\(over) after \(times)")
        group.removeFromSuperview()
      }
    }
  }

  /// It is larger than it wants to be for a few layouts there, which is not to go with it.
  func testHasItsHeightWhereItGoesToWithTheLayoutAroundIt() {
    let (window, root, edge) = makeScreen()
    for isLate in [false, true] {
      for count in 1...6 {
        let (group, second) = (ActingLayout(.vertical), HLinearLayout(.vertical))
        second.frame = CGRect(x: 0, y: 0, width: 400, height: 600)
        root.addSubview(second)
        let other = makeMarginCard("words", preserves: false)
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(300)
        second.addView(other, params)
        window.layoutIfNeeded()
        let height = other.bounds.height
        let inner = HLinearLayout(.vertical)
        let card = makeMarginCard("words", preserves: false)
        inner.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
        let atTheEdge = HLinearLayout.LayoutParams(width: match, height: wrap)
        atTheEdge.topMargin = pixels(edge - height) + 1
        group.addView(inner, atTheEdge)
        group.frame = root.bounds
        root.addSubview(group)
        let last = HLinearLayout.LayoutParams(width: match, height: wrap)
        group.actions[count] = {
          if isLate { inner.removeFromSuperview() } else { second.addView(inner, last) }
        }
        window.layoutIfNeeded()
        // It may have come to an end before that one.
        group.actions = [:]
        if inner.superview !== second { second.addView(inner, last) }
        for _ in 1...3 {
          card.requestLayoutAround()
          window.layoutIfNeeded()
        }
        XCTAssertEqual(
          card.bounds.height, height, accuracy: 0.5, "after layout \(count), \(isLate)")
        group.removeFromSuperview()
        second.removeFromSuperview()
      }
    }
  }

  func testHasTheHeightForItsPlaceOnceItIsNoLongerGone() {
    let (window, root, edge) = makeScreen()
    let group = HLinearLayout(.vertical)
    group.frame = root.bounds
    root.addSubview(group)
    let card = makeMarginCard("words", preserves: false)
    func put(at top: CGFloat) -> CGFloat {
      let params = HLinearLayout.LayoutParams(width: match, height: wrap)
      params.topMargin = pixels(top)
      card.wrapper.layoutParams = params
      card.wrapper.visibility = .visible
      window.layoutIfNeeded()
      let height = card.bounds.height
      card.wrapper.visibility = .gone
      window.layoutIfNeeded()
      return height
    }
    group.addView(card)
    let height = put(at: 300)
    for _ in 1...2 {
      XCTAssertGreaterThan(put(at: edge - height + 1), height + 10)
      XCTAssertEqual(put(at: 300), height, accuracy: 0.5)
    }
  }

  /// An `HGroup` has others visible by way of the core, and not by their `visibility`.
  func testHasTheHeightForItsPlaceOnceAGroupShowsIt() {
    let (window, root, edge) = makeScreen()
    for isControl in [false, true] {
      let (group, layout) = (HLinearLayout(.vertical), HConstraintLayout())
      let (page, helper) = (HLinearLayout(.vertical), HGroup())
      var card = makeMarginCard("words", preserves: false)
      if isControl {
        let control = UIControl()
        add(card, to: control, below: control.topAnchor)
        card.bottomAnchor.constraint(equalTo: control.bottomAnchor).isActive = true
        card = control
      }
      page.viewId = HView.generateViewId()
      page.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      layout.addView(page, HConstraintLayout.LayoutParams(width: match, height: wrap))
      layout.addView(helper, HConstraintLayout.LayoutParams(width: wrap, height: wrap))
      helper.referencedIds = [page.viewId]
      let params = HLinearLayout.LayoutParams(width: match, height: wrap)
      group.addView(layout, params)
      group.frame = root.bounds
      root.addSubview(group)
      func put(at top: CGFloat) -> CGFloat {
        params.topMargin = pixels(top)
        layout.layoutParams = params
        helper.visibility = .visible
        window.layoutIfNeeded()
        let height = card.bounds.height
        helper.visibility = .gone
        // Its safe area is looked at after a layout as well, which is not to go on until the next.
        for _ in 1...3 {
          window.layoutIfNeeded()
          runMainQueue()
        }
        return height
      }
      let height = put(at: 300)
      for _ in 1...2 {
        XCTAssertGreaterThan(put(at: edge - height + 1), height + 10, "\(isControl)")
        XCTAssertEqual(put(at: 300), height, accuracy: 0.5, "\(isControl)")
      }
      group.removeFromSuperview()
    }
  }

  /// Only a new one has a size of its own, and not one that is there again.
  func testHasTheSizeItCameWithOnceItIsNoLongerGone() {
    let (window, root, _) = makeScreen()
    let (group, page) = (HLinearLayout(.vertical), HLinearLayout(.vertical))
    let view = UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    page.addView(view, HLinearLayout.LayoutParams(width: wrap, height: wrap))
    group.addView(page, HLinearLayout.LayoutParams(width: match, height: wrap))
    group.frame = root.bounds
    root.addSubview(group)
    window.layoutIfNeeded()
    for outer in [view.wrapper, page] {
      view.bounds.size = CGSize(width: 90, height: 90)
      outer.visibility = .gone
      window.layoutIfNeeded()
      outer.visibility = .visible
      view.requestLayoutAround()
      window.layoutIfNeeded()
      XCTAssertEqual(view.bounds.size, CGSize(width: 50, height: 50))
    }
  }

  func testHasTheHeightOfAWholeTableInItsPlace() {
    let (window, root, edge) = makeScreen()
    for top in [0, 300, edge - 30] {
      let (group, table) = (HLinearLayout(.vertical), WholeTable())
      table.dataSource = table
      table.contentInsetAdjustmentBehavior = .always
      let params = HLinearLayout.LayoutParams(width: match, height: wrap)
      params.topMargin = pixels(top)
      group.addView(table, params)
      group.frame = root.bounds
      root.addSubview(group)
      window.layoutIfNeeded()
      runMainQueue()
      window.layoutIfNeeded()
      let height = table.bounds.height
      for _ in 1...3 {
        table.requestLayoutAround()
        window.layoutIfNeeded()
      }
      XCTAssertEqual(height, table.bounds.height, accuracy: 0.5, "at \(top)")
      XCTAssertEqual(table.contentOffset.y, -table.adjustedContentInset.top, accuracy: 0.5)
      group.removeFromSuperview()
    }
  }

  /// iOS 18 does not give those that are there already the safe area of their new place by itself.
  func testHasNoneOfTheSafeAreaOnceOthersComeBelowIt() {
    let (window, root, _) = makeScreen()
    let (scroll, group) = (UIScrollView(frame: root.bounds), HLinearLayout(.vertical))
    scroll.contentInsetAdjustmentBehavior = .never
    root.addSubview(scroll)
    add(group, to: scroll, below: scroll.topAnchor)
    group.bottomAnchor.constraint(equalTo: scroll.bottomAnchor).isActive = true
    group.widthAnchor.constraint(equalToConstant: 400).isActive = true
    var cards: [UIView] = []
    for count in 1...40 {
      let card = makeMarginCard("words", preserves: false)
      cards.append(card)
      group.addView(card, HLinearLayout.LayoutParams(width: match, height: wrap))
      window.layoutIfNeeded()
      // UIKit goes by the end of the layout for them, and not by that of the screen.
      let end = group.bounds.height - group.safeAreaInsets.bottom
      let free = cards.map { $0.frameInLayout }.filter { $0.minY > 100 && $0.maxY <= end }
      let heights = Set(free.map { $0.height.rounded() })
      XCTAssertLessThanOrEqual(heights.count, 1, "\(count): \(heights)")
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.002))
    }
  }

  /// One in no group is a layout of its own.
  func testLaysOutAViewThatGoesByTheSafeAreaInNoGroup() {
    let (window, root, _) = makeScreen()
    for preserves in [false, true] {
      for hasFrame in [false, true] {
        let card = makeMarginCard("words", preserves: preserves)
        let wrapper = HNativeView(card)
        if hasFrame {
          wrapper.frame = CGRect(x: 0, y: 0, width: 400, height: 200)
          root.addSubview(wrapper)
        } else {
          add(wrapper, to: root, below: root.topAnchor)
        }
        window.layoutIfNeeded()
        runMainQueue()
        window.layoutIfNeeded()
        XCTAssertEqual(card.frame, wrapper.bounds)
        XCTAssertGreaterThan(card.bounds.height, root.safeAreaInsets.top)
        wrapper.removeFromSuperview()
      }
    }
  }

  func testHasTheHeightForTheSafeAreaInAnAnimation() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    let edge = 900 - controller.view.safeAreaInsets.bottom
    for preserves in [false, true] {
      for top in [0, 400, edge - 30] {
        let (group, plain) = (HLinearLayout(.vertical), UIView())
        for outer in [group, plain] {
          outer.frame = controller.view.bounds
          controller.view.addSubview(outer)
        }
        window.layoutIfNeeded()
        let card = makeMarginCard("words", preserves: preserves)
        let same = makeMarginCard("words", preserves: preserves)
        let params = HLinearLayout.LayoutParams(width: match, height: wrap)
        params.topMargin = pixels(top)
        group.addView(card, params)
        add(same, to: plain, below: plain.topAnchor, by: top)
        UIView.animate(withDuration: 0.05) { window.layoutIfNeeded() }
        XCTAssertEqual(
          card.frameInLayout.height, min(same.frame.height, 900 - top), accuracy: 0.5,
          "\(preserves), at \(top)")
        group.removeFromSuperview()
        plain.removeFromSuperview()
      }
    }
  }

  func testHasNoHeightForAnEmptyLabelInAStack() {
    for axis in [NSLayoutConstraint.Axis.vertical, .horizontal] {
      let (empty, label) = (makeLabel(""), makeLabel("text"))
      let stack = UIStackView(arrangedSubviews: [HNativeView(empty), label])
      stack.axis = axis
      stack.frame = CGRect(x: 0, y: 0, width: 200, height: 200)
      label.setContentHuggingPriority(.defaultLow - 1, for: axis)
      stack.layoutIfNeeded()
      XCTAssertEqual(label.frame, stack.bounds)
      XCTAssertEqual(HNativeView(empty).intrinsicContentSize, empty.intrinsicContentSize)
    }
    XCTAssertEqual(
      HNativeView(HView()).intrinsicContentSize.width, UIView.noIntrinsicMetric)
    XCTAssertEqual(HNativeView(HFrameLayout()).intrinsicContentSize, .zero)
    XCTAssertEqual(
      HNativeView(frame: .zero).intrinsicContentSize.height, UIView.noIntrinsicMetric)
  }

  func testMeasuresItsViewAgainWhenItIsAsked() {
    let row = HLinearLayout(.horizontal)
    row.frame = CGRect(x: 0, y: 0, width: 300, height: 100)
    let label = makeLabel("a")
    let box = Box()
    row.addView(label)
    row.addView(box)
    row.layoutIfNeeded()
    let asks: [(String, () -> Void)] = [
      ("requestLayout", { label.wrapper.requestLayout() }),
      ("the layout", { row.setNeedsLayout() }),
    ]
    for (name, ask) in asks {
      let before = box.frame.minX
      label.text = (label.text ?? "") + " more"
      ask()
      row.layoutIfNeeded()
      XCTAssertGreaterThan(box.frame.minX, before + 10, name)
    }
  }

  /// UIKit said the height of a single line for the new text, in a stack or a card of a known width.
  func testHasTheHeightOfANewTextInAStackOfAKnownWidth() {
    func makeEffect(_ label: UILabel) -> UIView {
      let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
      let card = UIView()
      for (view, outer) in [(label, effect.contentView), (effect, card)] as [(UIView, UIView)] {
        view.translatesAutoresizingMaskIntoConstraints = false
        outer.addSubview(view)
        NSLayoutConstraint.activate([
          view.leadingAnchor.constraint(equalTo: outer.leadingAnchor),
          view.trailingAnchor.constraint(equalTo: outer.trailingAnchor),
          view.topAnchor.constraint(equalTo: outer.topAnchor),
          view.bottomAnchor.constraint(equalTo: outer.bottomAnchor),
        ])
      }
      return card
    }
    func makeStack(_ axis: NSLayoutConstraint.Axis, _ views: [UIView]) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.axis = axis
      return stack
    }
    let button = UIButton(type: .system)
    button.setTitle("words", for: .normal)
    let shapes: [(String, (UILabel) -> UIView)] = [
      ("row", { makeStack(.horizontal, [$0, button]) }),
      ("column", { makeStack(.vertical, [$0, button]) }),
      ("row in a column", { makeStack(.vertical, [makeStack(.horizontal, [$0, button])]) }),
      ("effect in a card", { makeEffect($0) }),
    ]
    let window = makeWindow()
    for (name, make) in shapes {
      for (from, to) in [(9, 6), (1, 6), (6, 12)] {
        let label = makeLabel(Array(repeating: "words", count: from).joined(separator: " "))
        let column = HLinearLayout(.vertical)
        column.addView(make(label), HLinearLayout.LayoutParams(width: pixels(150), height: wrap))
        column.translatesAutoresizingMaskIntoConstraints = false
        window.addSubview(column)
        NSLayoutConstraint.activate([
          column.leadingAnchor.constraint(equalTo: window.leadingAnchor),
          column.topAnchor.constraint(equalTo: window.topAnchor),
          column.widthAnchor.constraint(equalToConstant: 300),
        ])
        window.layoutIfNeeded()
        label.text = Array(repeating: "words", count: to).joined(separator: " ")
        label.requestLayoutAround()
        window.layoutIfNeeded()
        let size = CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)
        XCTAssertGreaterThan(label.bounds.height, 30, "\(name) \(from) \(to)")
        XCTAssertGreaterThanOrEqual(
          label.bounds.height, label.sizeThatFits(size).height - 1, "\(name) \(from) \(to)")
        column.removeFromSuperview()
      }
    }
  }

  func testHasTheHeightOfANewTextInATextView() {
    let window = makeWindow()
    for (from, to) in [(1, 6), (9, 6), (6, 12)] {
      let (text, icon) = (UITextView(), UIView())
      text.isScrollEnabled = false
      text.font = .systemFont(ofSize: 17)
      text.text = Array(repeating: "words", count: from).joined(separator: " ")
      icon.widthAnchor.constraint(equalToConstant: 24).isActive = true
      let column = HLinearLayout(.vertical)
      column.addView(
        UIStackView(arrangedSubviews: [icon, text]),
        HLinearLayout.LayoutParams(width: pixels(150), height: wrap))
      add(column, to: window, below: window.topAnchor)
      window.layoutIfNeeded()
      text.text = Array(repeating: "words", count: to).joined(separator: " ")
      text.requestLayoutAround()
      window.layoutIfNeeded()
      let size = CGSize(width: text.bounds.width, height: .greatestFiniteMagnitude)
      XCTAssertGreaterThanOrEqual(
        text.bounds.height, text.sizeThatFits(size).height - 1, "\(from) \(to)")
      column.removeFromSuperview()
    }
  }

  func testWorksInViewsOfUIKit() {
    let window = makeWindow()
    let text = String(repeating: "many words ", count: 20)
    let wrapped = HNativeView(makeLabel(text))
    let plain = makeLabel(text)
    let stack = UIStackView(arrangedSubviews: [wrapped, plain])
    stack.axis = .vertical
    stack.translatesAutoresizingMaskIntoConstraints = false
    window.addSubview(stack)
    NSLayoutConstraint.activate([
      stack.leadingAnchor.constraint(equalTo: window.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: window.trailingAnchor),
      stack.topAnchor.constraint(equalTo: window.topAnchor),
    ])
    window.layoutIfNeeded()
    XCTAssertEqual(wrapped.bounds.width, 300)
    XCTAssertEqual(wrapped.bounds.height, plain.bounds.height, accuracy: 1)
    XCTAssertEqual(wrapped.nativeView?.frame, wrapped.bounds)

    // One with no size of its own leaves it to the constraints.
    let empty = HNativeView(UIView())
    XCTAssertEqual(empty.intrinsicContentSize.width, UIView.noIntrinsicMetric)
  }

  /// An HView is a view of UIKit as well, as are those a library has.
  func testHasALayoutAsItsView() {
    let column = HLinearLayout(.vertical)
    let label = makeLabel(String(repeating: "many words ", count: 20))
    column.addView(label, HLinearLayout.LayoutParams(width: match, height: wrap))
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 200, height: 900))
    group.addView(HNativeView(column), HFrameLayout.LayoutParams(width: match, height: wrap))
    group.layoutIfNeeded()
    let room = CGSize(width: 200, height: 0)
    XCTAssertEqual(column.bounds.height, label.sizeThatFits(room).height, accuracy: 1)
    label.text = "one"
    label.wrapper.requestLayout()
    group.layoutIfNeeded()
    XCTAssertEqual(column.bounds.height, label.sizeThatFits(room).height, accuracy: 1)
    XCTAssertEqual(column.frame, column.superview?.bounds)
  }

  // MARK: - Touches and VoiceOver

  func testLeavesTouchesToWhatItsViewLeavesThemTo() {
    let window = makeWindow()
    let group = HFrameLayout(frame: CGRect(x: 0, y: 0, width: 300, height: 400))
    window.addSubview(group)
    let back = UIButton()
    group.addView(back, HFrameLayout.LayoutParams(width: match, height: match))
    let label = makeLabel("text")
    group.addView(label, HFrameLayout.LayoutParams(width: pixels(100), height: pixels(100)))
    let button = WideButton()
    let wrapper = HNativeView(button)
    wrapper.setPadding(pixels(30), pixels(30), pixels(30), pixels(30))
    let params = HFrameLayout.LayoutParams(width: pixels(90), height: pixels(90))
    params.topMargin = pixels(200)
    group.addView(wrapper, params)
    window.layoutIfNeeded()
    func hit(_ x: CGFloat, _ y: CGFloat) -> UIView? {
      group.hitTest(CGPoint(x: x, y: y), with: nil)
    }
    // A label takes none, as where it is a subview of the group itself.
    XCTAssertTrue(hit(50, 50) === back)
    XCTAssertTrue(hit(45, 245) === button)
    // The button also takes those around it, in the padding, but not at its edge.
    XCTAssertTrue(hit(15, 245) === button)
    XCTAssertTrue(hit(5, 245) === back)
    wrapper.setPadding(0, 0, 0, 0)
    window.layoutIfNeeded()
    // And out of this view.
    XCTAssertTrue(hit(105, 245) === button)
    XCTAssertTrue(hit(115, 245) === back)
    // As in a view of UIKit, which has what is behind it take them.
    button.isEnabled = false
    let (plain, other, disabled) = (UIView(frame: group.frame), UIButton(), WideButton())
    (other.frame, disabled.frame) = (plain.bounds, button.convert(button.bounds, to: group))
    disabled.isEnabled = false
    for view in [other, disabled] { plain.addSubview(view) }
    let isHit = plain.hitTest(CGPoint(x: 45, y: 245), with: nil) === disabled
    XCTAssertTrue(hit(45, 245) === (isHit ? button : back))
    button.isEnabled = true
    XCTAssertTrue(hit(45, 245) === button)
    wrapper.isUserInteractionEnabled = false
    XCTAssertTrue(hit(45, 245) === back)

    // The app may have this view take them.
    label.wrapper.addGestureRecognizer(UITapGestureRecognizer())
    XCTAssertTrue(hit(50, 50) === label.wrapper)
    label.isUserInteractionEnabled = true
    XCTAssertTrue(hit(50, 50) === label)
    label.wrapper.visibility = .gone
    XCTAssertTrue(hit(50, 50) === back)
  }

  /// VoiceOver goes through it, as through any view that says nothing of itself.
  func testIsNoElementForVoiceOver() {
    let wrapper = HNativeView(makeLabel("text"))
    XCTAssertFalse(wrapper.isAccessibilityElement)
    XCTAssertNil(wrapper.accessibilityElements)
    XCTAssertFalse(wrapper.accessibilityElementsHidden)
    XCTAssertFalse(wrapper.shouldGroupAccessibilityChildren)
  }
}
