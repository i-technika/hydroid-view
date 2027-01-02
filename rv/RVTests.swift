import SwiftUI
import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

private func out(_ text: String) {
  print("RV|" + text)
  fflush(stdout)
}

private var asks = 0
private var measures = 0
private var limit = 10_000

private class CLabel: UILabel {
  override var intrinsicContentSize: CGSize {
    asks += 1
    return asks > limit ? .zero : super.intrinsicContentSize
  }
}

private class CText: UITextView {
  override var intrinsicContentSize: CGSize {
    asks += 1
    return asks > limit ? .zero : super.intrinsicContentSize
  }
}

private class MLinear: HLinearLayout {
  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    measures += 1
    if measures > limit {
      setMeasuredDimension(0, 0)
      return
    }
    super.onMeasure(widthSpec, heightSpec)
  }
}

/// Keeps its proportions.
private class Ratio: HView {
  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    measures += 1
    if measures > limit {
      setMeasuredDimension(0, 0)
      return
    }
    let want = Int32(200 * pixelScale)
    var width = want
    if widthSpec.mode == .exactly { width = widthSpec.size }
    if widthSpec.mode == .atMost { width = min(want, widthSpec.size) }
    let height = Int32(Double(width) * 0.7)
    setMeasuredDimension(width, heightSpec.mode == .exactly ? heightSpec.size : height)
  }
}

private class Fixed: UIView {
  let size: CGSize
  init(_ width: CGFloat, _ height: CGFloat) {
    size = CGSize(width: width, height: height)
    super.init(frame: .zero)
  }
  required init?(coder: NSCoder) { nil }
  override var intrinsicContentSize: CGSize { size }
}

private class SpyCard: UIView {
  var log: [String] = []
  func note(_ what: String) {
    let entry =
      "\(what)@\(n(bounds.width))x\(n(bounds.height)) safe \(n(safeAreaInsets.top)),\(n(safeAreaInsets.left)) marg \(n(layoutMargins.top)),\(n(layoutMargins.left))"
    if log.last != entry { log.append(entry) }
  }
  override var bounds: CGRect { didSet { note("bounds") } }
  override func layoutSubviews() {
    super.layoutSubviews()
    note("layoutSubviews")
  }
  override func updateConstraints() {
    note("updateConstraints")
    super.updateConstraints()
  }
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    note("safeArea")
  }
  override func layoutMarginsDidChange() {
    super.layoutMarginsDidChange()
    note("margins")
  }
  override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    note("traits")
  }
  override func systemLayoutSizeFitting(
    _ size: CGSize, withHorizontalFittingPriority horizontal: UILayoutPriority,
    verticalFittingPriority vertical: UILayoutPriority
  ) -> CGSize {
    note("fit")
    let result = super.systemLayoutSizeFitting(
      size, withHorizontalFittingPriority: horizontal, verticalFittingPriority: vertical)
    log.append("=\(n(size.width))->\(n(result.width))x\(n(result.height))")
    return result
  }
}

private func n(_ value: CGFloat) -> String {
  let rounded = (value * 10).rounded() / 10
  return rounded == rounded.rounded() && abs(rounded) < 1e9 ? "\(Int(rounded))" : "\(rounded)"
}
private func f(_ rect: CGRect) -> String {
  "\(n(rect.minX)),\(n(rect.minY)),\(n(rect.width)),\(n(rect.height))"
}

private func words(_ count: Int) -> String {
  Array(repeating: "words", count: count).joined(separator: " ")
}

private func label(_ count: Int, size: CGFloat = 17, lines: Int = 0) -> CLabel {
  let label = CLabel()
  label.text = words(count)
  label.font = .systemFont(ofSize: size)
  label.numberOfLines = lines
  return label
}

private func button(_ title: String = "words") -> UIButton {
  let button = UIButton(type: .system)
  button.setTitle(title, for: .normal)
  return button
}

private func pin(_ view: UIView, in card: UIView, _ space: CGFloat = 10) {
  view.translatesAutoresizingMaskIntoConstraints = false
  card.addSubview(view)
  NSLayoutConstraint.activate([
    view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: space),
    view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -space),
    view.topAnchor.constraint(equalTo: card.topAnchor, constant: space),
    view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -space),
  ])
}

private func pin(_ view: UIView, to guide: UILayoutGuide) {
  view.translatesAutoresizingMaskIntoConstraints = false
  guide.owningView!.addSubview(view)
  NSLayoutConstraint.activate([
    view.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
    view.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
    view.topAnchor.constraint(equalTo: guide.topAnchor),
    view.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
  ])
}

private func labels(in view: UIView) -> [UILabel] {
  if view.isHidden { return [] }
  if let label = view as? CLabel { return [label] }
  return view.subviews.flatMap { labels(in: $0) }
}

/// Texts with less room than they need, with more, and with no width.
private func problems(in root: UIView) -> (cut: Int, gap: Int, zero: Int) {
  var result = (cut: 0, gap: 0, zero: 0)
  for label in labels(in: root) where label.numberOfLines == 0 {
    if label.bounds.width < 1 {
      result.zero += 1
      continue
    }
    let need = label.sizeThatFits(CGSize(width: label.bounds.width, height: 1e6)).height
    if label.bounds.height < need - 1 { result.cut += 1 }
    if label.bounds.height > need + 1 { result.gap += 1 }
  }
  return result
}

private func places(_ root: UIView) -> String {
  labels(in: root).map { f($0.convert($0.bounds, to: root)) }.joined(separator: " ")
}

private struct Rand {
  var state: UInt64
  mutating func next(_ most: Int) -> Int {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((state >> 33) % UInt64(most))
  }
}

final class RVTests: XCTestCase {
  private var animators: [UIViewPropertyAnimator] = []

  private func queue() {
    let done = expectation(description: "main")
    DispatchQueue.main.async { done.fulfill() }
    wait(for: [done], timeout: 60)
  }

  private func screen(
    _ insets: UIEdgeInsets = .zero, width: CGFloat = 390
  ) -> (UIWindow, UIView) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 844))
    let controller = UIViewController()
    controller.additionalSafeAreaInsets = insets
    window.rootViewController = controller
    window.isHidden = false
    window.layoutIfNeeded()
    return (window, controller.view)
  }

  // Margins, the safe area and the readable width.
  func testA1Margins() {
    let insets: [(String, UIEdgeInsets)] = [
      ("none", .zero), ("top", UIEdgeInsets(top: 50, left: 0, bottom: 30, right: 0)),
      ("left", UIEdgeInsets(top: 0, left: 44, bottom: 0, right: 44)),
    ]
    let kinds = ["plain", "margins", "stackmargins", "safe", "readable", "nested"]
    for width in [CGFloat(390), 900] {
      for (name, inset) in insets {
        for path in ["frame", "constraints"] {
          for lead in [CGFloat(0), 120] {
            for kind in kinds {
              let (window, root) = screen(inset, width: width)
              let group = HLinearLayout(.vertical)
              let top = UIView()
              group.addView(top, LP(width: match, height: Int32(lead * root.pixelScale)))
              let text = label(12)
              let card = SpyCard()
              var item: UIView = card
              switch kind {
              case "margins": pin(text, to: card.layoutMarginsGuide)
              case "safe": pin(text, to: card.safeAreaLayoutGuide)
              case "readable": pin(text, to: card.readableContentGuide)
              case "stackmargins":
                let stack = UIStackView(arrangedSubviews: [text])
                stack.isLayoutMarginsRelativeArrangement = true
                stack.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
                item = stack
              case "nested":
                let inner = UIView()
                pin(text, to: inner.layoutMarginsGuide)
                pin(inner, in: card)
              default: pin(text, in: card)
              }
              group.addView(item, LP(width: match, height: wrap))
              root.addSubview(group)
              if path == "frame" {
                group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
              } else {
                group.translatesAutoresizingMaskIntoConstraints = false
                NSLayoutConstraint.activate([
                  group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                  group.topAnchor.constraint(equalTo: root.topAnchor),
                  group.trailingAnchor.constraint(equalTo: root.trailingAnchor),
                ])
              }
              window.layoutIfNeeded()
              queue()
              window.layoutIfNeeded()
              let first = f(item.frame) + " text " + f(text.frame)
              let bad = problems(in: item)
              item.requestLayoutAround()
              window.layoutIfNeeded()
              queue()
              window.layoutIfNeeded()
              out(
                "A1|\(Int(width)) \(name) \(path) \(Int(lead)) \(kind)|\(first) \(bad)|again \(f(item.frame)) group \(f(group.frame))|\(card.log.filter { $0.hasPrefix("fit") || $0.hasPrefix("=") }.joined(separator: ";"))"
              )
              window.isHidden = true
            }
          }
        }
      }
    }
  }

  func testA2Spy() {
    let (window, root) = screen(UIEdgeInsets(top: 50, left: 0, bottom: 0, right: 0))
    let group = HLinearLayout(.vertical)
    group.frame = root.bounds
    let card = SpyCard()
    pin(label(12), in: card)
    group.addView(card, LP(width: match, height: wrap))
    root.addSubview(group)
    window.layoutIfNeeded()
    out("A2|\(card.log.joined(separator: ";"))")
  }

  // What is set on a view of no size, and what follows its size.
  func testA3Followers() {
    let masks: [(String, UIView.AutoresizingMask)] = [
      ("w", .flexibleWidth), ("wh", [.flexibleWidth, .flexibleHeight]),
      ("l", .flexibleLeftMargin), ("lr", [.flexibleLeftMargin, .flexibleRightMargin]),
      ("wr", [.flexibleWidth, .flexibleRightMargin]),
      ("lwr", [.flexibleLeftMargin, .flexibleWidth, .flexibleRightMargin]),
    ]
    let (window, root) = screen()
    for (name, mask) in masks {
      for frame in [CGRect.zero, CGRect(x: 5, y: 5, width: 50, height: 20)] {
        let group = HLinearLayout(.vertical)
        group.frame = root.bounds
        let card = UIView()
        pin(label(12), in: card)
        let sub = UIView(frame: frame)
        sub.autoresizingMask = mask
        card.addSubview(sub)
        group.addView(card, LP(width: match, height: wrap))
        root.addSubview(group)
        window.layoutIfNeeded()
        out("A3|mask \(name) \(f(frame))|\(f(sub.frame)) card \(f(card.frame))")
        group.removeFromSuperview()
      }
    }
    for kind in ["manual", "guide"] {
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      let scroll = UIScrollView()
      let content = UIView(frame: CGRect(x: 0, y: 0, width: 1000, height: 100))
      if kind == "manual" {
        scroll.addSubview(content)
        scroll.contentSize = content.bounds.size
      } else {
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(content)
        NSLayoutConstraint.activate([
          content.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
          content.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
          content.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
          content.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
          content.widthAnchor.constraint(equalToConstant: 1000),
          content.heightAnchor.constraint(equalToConstant: 100),
        ])
      }
      scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
      scroll.contentOffset = CGPoint(x: 300, y: 0)
      group.addView(scroll, LP(width: match, height: wrap))
      root.addSubview(group)
      window.layoutIfNeeded()
      out("A3|scroll \(kind)|\(f(scroll.frame)) offset \(n(scroll.contentOffset.x)),\(n(scroll.contentOffset.y))")
      group.removeFromSuperview()
    }
  }

  // New views in an animation: how large they are on the screen shortly after it begins.
  func testC1Animations() {
    var kinds: [(String, (@escaping () -> Void) -> Void)] = [
      ("plain", { $0() }),
      ("duration", { UIView.animate(withDuration: 0.5, animations: $0) }),
      (
        "spring",
        {
          UIView.animate(
            withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0,
            options: [], animations: $0)
        }
      ),
      (
        "keyframes",
        { body in
          UIView.animateKeyframes(
            withDuration: 0.5, delay: 0, options: [],
            animations: {
              UIView.addKeyframe(withRelativeStartTime: 0, relativeDuration: 1, animations: body)
            })
        }
      ),
      (
        "animator",
        { body in
          let animator = UIViewPropertyAnimator(duration: 0.5, curve: .linear, animations: body)
          self.animators.append(animator)
          animator.startAnimation()
        }
      ),
      (
        "transition",
        { body in
          UIView.transition(
            with: UIView(), duration: 0.5, options: [.transitionCrossDissolve], animations: body)
        }
      ),
    ]
    if #available(iOS 17, *) {
      kinds.append(("springDuration", { UIView.animate(springDuration: 0.5, animations: $0) }))
    }
    if #available(iOS 18, *) {
      kinds.append(("swiftui", { UIView.animate(.linear(duration: 0.5), changes: $0) }))
    }
    let (window, root) = screen()
    for (name, animate) in kinds {
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      let old = UIView()
      pin(label(5), in: old)
      group.addView(old, LP(width: match, height: wrap))
      root.addSubview(group)
      window.layoutIfNeeded()
      let card = UIView()
      card.backgroundColor = .red
      let text = label(5)
      pin(text, in: card)
      var duration = -1.0
      group.addView(card, LP(width: match, height: wrap))
      animate {
        duration = UIView.inheritedAnimationDuration
        group.layoutIfNeeded()
      }
      let keys = card.layer.animationKeys() ?? []
      let from = keys.map { key -> String in
        let animation = card.layer.animation(forKey: key) as? CABasicAnimation
        return "\(key) \(animation?.fromValue ?? "?") \(animation?.isAdditive ?? false)"
      }
      var sizes: [String] = []
      for _ in 0..<5 {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        if let shown = card.layer.presentation() { sizes.append(f(shown.frame)) }
      }
      out("C1|\(name)|duration \(duration) end \(f(card.frame))|shown \(sizes)|\(from)")
      group.removeFromSuperview()
    }
  }

  // The resistance after moves.
  func testD1Moves() {
    func resistance(_ views: [UIView]) -> String {
      views.map { "\($0.contentCompressionResistancePriority(for: .horizontal).rawValue)" }
        .joined(separator: ",")
    }
    let (window, root) = screen()
    for own in [Float(750), 1000] {
      let texts = (0..<4).map { _ in label(4) }
      for text in texts {
        text.setContentCompressionResistancePriority(UILayoutPriority(own), for: .horizontal)
      }
      let early = UIStackView(arrangedSubviews: [texts[0], texts[1]])
      let late = UIStackView(arrangedSubviews: [texts[2], texts[3]])
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      group.addView(early, LP(width: match, height: wrap))
      group.addView(late, LP(width: match, height: wrap))
      root.addSubview(group)
      window.layoutIfNeeded()
      out("D1|\(own) at first|\(resistance(texts))")
      early.addArrangedSubview(texts[3])
      early.requestLayoutAround()
      late.requestLayoutAround()
      window.layoutIfNeeded()
      queue()
      window.layoutIfNeeded()
      out("D1|\(own) last one to the earlier stack|\(resistance(texts))")
      early.requestLayoutAround()
      window.layoutIfNeeded()
      out("D1|\(own) once more|\(resistance(texts))")
      let plain = UIStackView(arrangedSubviews: [texts[1]])
      root.addSubview(plain)
      window.layoutIfNeeded()
      out("D1|\(own) second to UIKit, no request|\(resistance(texts))")
      group.removeFromSuperview()
      out("D1|\(own) group left|\(resistance(texts))")
      early.removeFromSuperview()
      late.removeFromSuperview()
      out("D1|\(own) stacks left|\(resistance(texts))")
      plain.removeFromSuperview()
    }
    for values in [[Float(750), 750, 749.99], [1, 1, 1], [0, 0], [1000], [1000, 999.8, 999.79]] {
      let texts = values.map { value -> UILabel in
        let text = label(6)
        text.setContentCompressionResistancePriority(UILayoutPriority(value), for: .horizontal)
        return text
      }
      let stack = UIStackView(arrangedSubviews: texts)
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      group.addView(stack, LP(width: match, height: wrap))
      root.addSubview(group)
      window.layoutIfNeeded()
      out("D1|app \(values)|\(resistance(texts))")
      group.removeFromSuperview()
    }
    // The group and its stacks are gone, and the text was in no request.
    let text = label(4)
    weak var gone: UIView?
    let plain = UIStackView()
    root.addSubview(plain)
    autoreleasepool {
      let stack = UIStackView(arrangedSubviews: [label(4), text])
      let group = HLinearLayout(.vertical)
      gone = group
      group.frame = root.bounds
      group.addView(stack, LP(width: match, height: wrap))
      root.addSubview(group)
      window.layoutIfNeeded()
      plain.addArrangedSubview(text)
      group.removeFromSuperview()
    }
    queue()
    out("D1|group deallocated \(gone == nil)|\(resistance([text]))")
  }

  // What is required in a card needs more than its width.
  func testE1TooNarrow() {
    let kinds = ["fixed", "button", "title", "least", "stack title", "stack fixed", "equal"]
    for inWindow in [true, false] {
      for params in ["match", "wrap"] {
        for kind in kinds {
          let (window, root) = screen()
          let text = label(12)
          let card = UIView()
          var item: UIView = card
          var head: UIView = Fixed(250, 30)
          if kind == "button" { head = button("A button with a long title in a card") }
          if kind == "title" || kind == "stack title" {
            head = label(6, size: 17, lines: 1)
          }
          if kind == "button" || kind == "title" || kind == "stack title" {
            head.setContentCompressionResistancePriority(.required, for: .horizontal)
          }
          if kind == "fixed" || kind == "stack fixed" {
            head.translatesAutoresizingMaskIntoConstraints = false
            head.widthAnchor.constraint(equalToConstant: 250).isActive = true
          }
          if kind == "equal" {
            let first = label(3, lines: 1)
            first.setContentCompressionResistancePriority(.required, for: .horizontal)
            let row = UIStackView(arrangedSubviews: [first, text])
            row.distribution = .fillEqually
            item = row
          } else if kind.hasPrefix("stack") {
            let stack = UIStackView(arrangedSubviews: [head, text])
            stack.axis = .vertical
            item = stack
          } else {
            for view in [head, text] {
              view.translatesAutoresizingMaskIntoConstraints = false
              card.addSubview(view)
              NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 10),
                view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -10),
              ])
            }
            NSLayoutConstraint.activate([
              head.topAnchor.constraint(equalTo: card.topAnchor, constant: 10),
              text.topAnchor.constraint(equalTo: head.bottomAnchor, constant: 10),
              text.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -10),
            ])
            if kind == "least" {
              text.widthAnchor.constraint(greaterThanOrEqualToConstant: 230).isActive = true
            }
          }
          let group = HLinearLayout(.vertical)
          group.frame = CGRect(x: 0, y: 0, width: 200, height: 800)
          group.addView(item, LP(width: params == "match" ? match : wrap, height: wrap))
          let below = Fixed(50, 20)
          group.addView(below, LP(width: 60, height: 60))
          if inWindow { root.addSubview(group) }
          for part in ["first", "again"] {
            if inWindow { window.layoutIfNeeded() } else { group.layoutIfNeeded() }
            out(
              "E1|\(inWindow) \(params) \(kind) \(part)|\(f(item.frame)) text \(f(text.convert(text.bounds, to: group))) \(problems(in: group)) ambiguous \(text.hasAmbiguousLayout)"
            )
            item.requestLayoutAround()
          }
          window.isHidden = true
        }
      }
    }
  }

  // Layouts that may not come to an end.
  func testF1Shapes() { shapes(skipping: ["nested"]) }
  func testK1Nested() { shapes(only: ["nested"]) }
  func testK2Nested() { shapes(only: ["nested"]) }
  func testK3Nested() { shapes(only: ["nested"]) }
  func testK4Nested() { shapes(only: ["nested"]) }
  func testK5NestedInUIKit() { shapes(only: ["nested", "areas button", "issue"], inUIKit: true) }

  private func shapes(skipping: [String] = [], only: [String] = [], inUIKit: Bool = false) {
    func texts(_ counts: [Int]) -> UIView {
      let column = MLinear(.vertical)
      for count in counts { column.addView(label(count), LP(width: wrap, height: wrap)) }
      return column
    }
    func column(_ views: [UIView]) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.axis = .vertical
      stack.alignment = .leading
      return stack
    }
    func row(_ views: [UIView]) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.spacing = 4
      return stack
    }
    func area(_ count: Int) -> UIView {
      let view = CText()
      view.text = words(count)
      view.font = .systemFont(ofSize: 17)
      view.isScrollEnabled = false
      return view
    }
    func framed(_ view: UIView) -> UIView {
      let group = HFrameLayout()
      group.addView(view, HFrameLayout.LayoutParams(width: wrap, height: wrap))
      return group
    }
    func card(_ view: UIView) -> UIView {
      let card = UIView()
      pin(view, in: card)
      return card
    }
    func low(_ view: UIView) -> UIView {
      view.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
      return view
    }
    let shapes: [(String, () -> UIStackView)] = [
      ("issue", { row([Fixed(40, 40), label(3), label(3), column([button()])]) }),
      ("icon label", { row([Fixed(40, 40), label(5)]) }),
      ("label icon", { row([label(5), Fixed(40, 40)]) }),
      ("card button", { row([card(label(5)), column([button()])]) }),
      ("layout icon", { row([texts([5]), Fixed(40, 40)]) }),
      ("three", { row([label(3), label(5), label(4)]) }),
      ("nested", { row([row([label(3), label(4)]), label(3), column([label(5), button()])]) }),
      ("mixed", { row([texts([4, 3]), label(5), texts([6])]) }),
      ("mixed icon", { row([Fixed(30, 30), texts([4]), texts([3, 5]), column([button()])]) }),
      ("cards", { row([card(label(4)), card(label(5)), column([button()])]) }),
      ("areas", { row([area(4), area(5)]) }),
      ("areas button", { row([Fixed(40, 40), area(3), area(3), column([button()])]) }),
      ("area label", { row([area(4), label(5), column([button()])]) }),
      ("ratios", { row([Ratio(), Ratio()]) }),
      ("ratios button", { row([Fixed(40, 40), Ratio(), Ratio(), column([button()])]) }),
      ("ratios framed", { row([framed(Ratio()), framed(Ratio()), column([button()])]) }),
      ("ratio label", { row([framed(Ratio()), label(5), texts([4])]) }),
      (
        "at 1",
        { row([Fixed(40, 40), low(label(3)), low(label(3)), column([button()])]) }
      ),
      (
        "ratio columns",
        { row([column([Ratio(), label(3)]), column([Ratio(), label(3)])]) }
      ),
    ]
    let (window, root) = screen()
    for (name, make) in shapes where !skipping.contains(name) && (only.isEmpty || only.contains(name)) {
      var over = 0
      var most = 0
      var slowest = 0.0
      var cut = 0
      var gap = 0
      var count = 0
      var where_: [String] = []
      let start = Date()
      for width in stride(from: CGFloat(120), through: 390, by: 1.5) {
        if Date().timeIntervalSince(start) > 45 { break }
        let line = make()
        let outer = UIStackView(arrangedSubviews: [line])
        outer.axis = .vertical
        let group: UIView
        if inUIKit {
          group = UIView()
          pin(outer, in: group, 0)
        } else {
          let layout = HLinearLayout(.vertical)
          layout.addView(outer, LP(width: wrap, height: wrap))
          group = layout
        }
        group.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(group)
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor),
          group.widthAnchor.constraint(equalToConstant: width),
        ])
        for part in 0..<2 {
          asks = 0
          measures = 0
          count += 1
          let begin = Date()
          window.layoutIfNeeded()
          queue()
          window.layoutIfNeeded()
          slowest = max(slowest, Date().timeIntervalSince(begin))
          let more = max(asks, measures)
          most = max(most, more)
          if more > limit {
            over += 1
            where_.append("\(n(width))/\(part)")
          } else {
            let now = problems(in: group)
            if now.cut > 0 { cut += 1 }
            if now.gap > 0 { gap += 1 }
          }
          line.arrangedSubviews.last?.isHidden = true
          line.requestLayoutAround()
        }
        group.removeFromSuperview()
      }
      out(
        "F1|\(inUIKit ? "UIKit " : "")\(name)|over \(over) of \(count) most \(most) slowest \(String(format: "%.2f", slowest)) cut \(cut) gap \(gap)|\(where_.prefix(20))"
      )
    }
  }

  // The shape of the issue, with a text that comes from a stack further down.
  func testF2MovedLabel() {
    let (window, root) = screen()
    for moved in [false, true] {
      var over = 0
      var most = 0
      var values: Set<String> = []
      for width in stride(from: CGFloat(120), through: 390, by: 1) {
        let texts = [label(3), label(3)]
        let inner = UIStackView(arrangedSubviews: [button()])
        inner.axis = .vertical
        inner.alignment = .leading
        let line = UIStackView(arrangedSubviews: [Fixed(40, 40), texts[0], inner])
        line.spacing = 4
        let other = UIStackView(arrangedSubviews: [label(2), texts[1]])
        let outer = UIStackView(arrangedSubviews: [line])
        outer.axis = .vertical
        let group = HLinearLayout(.vertical)
        group.addView(outer, LP(width: wrap, height: wrap))
        group.addView(other, LP(width: wrap, height: wrap))
        group.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(group)
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor),
          group.widthAnchor.constraint(equalToConstant: width),
        ])
        asks = 0
        if moved { window.layoutIfNeeded() }
        line.insertArrangedSubview(texts[1], at: 2)
        line.requestLayoutAround()
        other.requestLayoutAround()
        asks = 0
        window.layoutIfNeeded()
        queue()
        window.layoutIfNeeded()
        most = max(most, asks)
        if asks > limit { over += 1 }
        values.insert(
          "\(texts.map { $0.contentCompressionResistancePriority(for: .horizontal).rawValue })")
        group.removeFromSuperview()
      }
      out("F2|moved \(moved)|over \(over) most \(most)|\(values)")
    }
  }

  func testG1Cells() {
    final class Source: NSObject, UITableViewDataSource {
      let kinds = ["plain", "margins", "stackmargins", "row", "layouts"]
      func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 10 }
      func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell()
        let group = HLinearLayout(.vertical)
        var item = UIView()
        switch kinds[path.row % 5] {
        case "plain": pin(label(12), in: item)
        case "margins": pin(label(12), to: item.layoutMarginsGuide)
        case "stackmargins":
          let stack = UIStackView(arrangedSubviews: [label(12)])
          stack.isLayoutMarginsRelativeArrangement = true
          item = stack
        case "row": item = UIStackView(arrangedSubviews: [label(5), Fixed(30, 30), label(7)])
        default:
          let layouts = [label(5), label(7)].map { text -> UIView in
            let layout = HLinearLayout(.vertical)
            layout.addView(text, LP(width: wrap, height: wrap))
            return layout
          }
          item = UIStackView(arrangedSubviews: layouts)
        }
        group.addView(item, LP(width: match, height: wrap))
        pin(group, in: cell.contentView, 0)
        return cell
      }
    }
    for (name, insets) in [
      ("none", UIEdgeInsets.zero), ("top", UIEdgeInsets(top: 50, left: 0, bottom: 0, right: 0)),
      ("left", UIEdgeInsets(top: 0, left: 44, bottom: 0, right: 44)),
    ] {
      let (window, root) = screen(insets)
      let table = UITableView(frame: root.bounds)
      let source = Source()
      table.dataSource = source
      root.addSubview(table)
      window.layoutIfNeeded()
      queue()
      window.layoutIfNeeded()
      for cell in table.visibleCells {
        let path = table.indexPath(for: cell)!
        out(
          "G1|\(name) \(path.row) \(source.kinds[path.row % 5])|\(n(cell.bounds.height)) \(places(cell)) \(problems(in: cell))"
        )
      }
      window.isHidden = true
    }
  }

  // Random trees, the same ones for both versions.
  private func tree(_ v: UIView, _ depth: Int) -> String {
    let r = v.contentCompressionResistancePriority(for: .horizontal).rawValue
    let h = v.contentHuggingPriority(for: .horizontal).rawValue
    var line = "\(type(of: v))(\(Int(v.frame.minX)),\(Int(v.frame.minY)) \(n(v.bounds.width))x\(n(v.bounds.height))"
    if let l = v as? UILabel {
      let need = l.sizeThatFits(CGSize(width: l.bounds.width, height: 1e6)).height
      return line + " r\(r) h\(h) lines \(l.numberOfLines) needs \(n(need)) '\(l.text?.count ?? 0)')"
    }
    if let s = v as? UIStackView {
      line += " \(s.axis == .horizontal ? "H" : "V") al\(s.alignment.rawValue) di\(s.distribution.rawValue) sp\(Int(s.spacing))"
    }
    if v is UIButton || v is UISwitch { return line + ")" }
    return line + " [" + v.subviews.map { tree($0, depth + 1) }.joined(separator: "; ") + "])"
  }

  func testH1Trees() {
    let (window, root) = screen()
    let start = Date()
    var total = (cut: 0, gap: 0, zero: 0, over: 0)
    for seed in 0..<1200 {
      if Date().timeIntervalSince(start) > 300 {
        out("H1|stopped at \(seed)")
        break
      }
      var random = Rand(state: UInt64(seed + 1) &* 0x9E37_79B9_7F4A_7C15)
      func text() -> CLabel {
        let text = label(1 + random.next(9), size: random.next(3) == 0 ? 13 : 17)
        if random.next(5) == 0 { text.numberOfLines = 1 }
        switch random.next(10) {
        case 0: text.setContentCompressionResistancePriority(.required, for: .horizontal)
        case 1: text.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        case 2: text.setContentCompressionResistancePriority(UILayoutPriority(751), for: .horizontal)
        case 3: text.setContentHuggingPriority(UILayoutPriority(252), for: .horizontal)
        case 4: text.setContentHuggingPriority(.required, for: .horizontal)
        default: break
        }
        return text
      }
      func native(_ depth: Int) -> UIView {
        let kind = depth == 0 ? random.next(4) : random.next(13)
        func stack(_ views: [UIView]) -> UIStackView {
          let stack = UIStackView(arrangedSubviews: views)
          stack.spacing = CGFloat(random.next(3) * 4)
          return stack
        }
        switch kind {
        case 0, 1: return text()
        case 2:
          return random.next(2) == 0 ? Fixed(24, 24) : UISwitch()
        case 3: return button()
        case 4, 5:
          let card = UIView()
          pin(native(depth - 1), in: card, CGFloat(random.next(3) * 8))
          return card
        case 6, 7:
          let row = stack((0..<(2 + random.next(2))).map { _ in native(depth - 1) })
          row.alignment = [.top, .center, .fill][random.next(3)]
          return row
        case 8, 9:
          let column = stack((0..<(1 + random.next(3))).map { _ in native(depth - 1) })
          column.axis = .vertical
          column.alignment = [.leading, .fill, .center][random.next(3)]
          return column
        case 10:
          let row = stack([text(), text()])
          row.distribution = random.next(2) == 0 ? .fillEqually : .fillProportionally
          row.alignment = .top
          return row
        case 11:
          let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
          pin(text(), in: effect.contentView)
          return effect
        default:
          let layout = MLinear(random.next(2) == 0 ? .vertical : .horizontal)
          for _ in 0..<(1 + random.next(2)) {
            layout.addView(native(depth - 1), LP(width: wrap, height: wrap))
          }
          return layout
        }
      }
      let group = MLinear(.vertical)
      if random.next(4) == 0 {
        group.layoutDirection = .rtl
        group.semanticContentAttribute = .forceRightToLeft
      }
      var items: [UIView] = []
      for _ in 0..<(1 + random.next(3)) {
        let item = native(2)
        items.append(item)
        let widths = [match, wrap, wrap, Int32(150 * root.pixelScale)]
        group.addView(item, LP(width: widths[random.next(4)], height: wrap))
      }
      let width = CGFloat(120 + random.next(541)) / 1
      let most = min(width, 390)
      root.addSubview(group)
      var constraint: NSLayoutConstraint?
      if random.next(2) == 0 {
        group.frame = CGRect(x: 0, y: 0, width: most, height: 4000)
      } else {
        group.translatesAutoresizingMaskIntoConstraints = false
        constraint = group.widthAnchor.constraint(equalToConstant: most)
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor), constraint!,
        ])
      }
      let named = [16, 211, 256, 334, 361, 641, 656, 680, 686, 700, 711, 962, 1144, 1171]
      for part in ["first", "text", "width"] {
        asks = 0
        measures = 0
        window.layoutIfNeeded()
        queue()
        if named.contains(seed) { out("H1T|\(seed) \(part)|\(constraint == nil ? "frame" : "constraints")|\(tree(group, 0))") }
        window.layoutIfNeeded()
        let bad = problems(in: group)
        let over = max(asks, measures) > limit
        total.cut += bad.cut
        total.gap += bad.gap
        total.zero += bad.zero
        total.over += over ? 1 : 0
        out(
          "H1|\(seed) \(part)|\(over ? "OVER" : "") cut \(bad.cut) gap \(bad.gap) zero \(bad.zero)|w \(n(most))|\(places(group))"
        )
        if part == "first" {
          for item in items {
            for text in labels(in: item).prefix(2) { text.text = words(6) }
            item.requestLayoutAround()
            for text in labels(in: item).prefix(2) { text.requestLayoutAround() }
          }
        } else if part == "text" {
          if let constraint = constraint {
            constraint.constant = most * 0.8
          } else {
            group.frame.size.width = most * 0.8
          }
        }
      }
      group.removeFromSuperview()
    }
    out("H1|total \(total)")
    window.isHidden = true
  }

  // A layout that is as large as the screen, with a card further down, in the usual ways.
  func testJ1Screens() {
    for place in ["frame", "edges", "safe edges", "in UIKit view", "padding", "later"] {
      for kind in ["margins", "stackmargins", "safe", "plain"] {
        let (window, root) = screen()
        let group = HLinearLayout(.vertical)
        let title = label(2)
        let text = label(12)
        var card = UIView()
        switch kind {
        case "margins": pin(text, to: card.layoutMarginsGuide)
        case "safe": pin(text, to: card.safeAreaLayoutGuide)
        case "stackmargins":
          let stack = UIStackView(arrangedSubviews: [text])
          stack.isLayoutMarginsRelativeArrangement = true
          stack.layoutMargins = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
          card = stack
        default: pin(text, in: card)
        }
        let top = Int32(100 * root.pixelScale)
        let params = LP(width: match, height: wrap)
        if place == "padding" { group.setPadding(0, top, 0, 0) } else { params.topMargin = top }
        group.addView(title, params)
        if place != "later" { group.addView(card, LP(width: match, height: wrap)) }
        var holder = root
        if place == "in UIKit view" {
          holder = UIView()
          pin(holder, in: root, 0)
        }
        if place == "frame" || place == "padding" || place == "later" {
          holder.addSubview(group)
          group.frame = root.bounds
        } else if place == "safe edges" {
          pin(group, to: holder.safeAreaLayoutGuide)
        } else {
          pin(group, in: holder, 0)
        }
        window.layoutIfNeeded()
        if place == "later" {
          group.addView(card, LP(width: match, height: wrap))
          window.layoutIfNeeded()
        }
        queue()
        window.layoutIfNeeded()
        let first = f(card.frame)
        card.requestLayoutAround()
        window.layoutIfNeeded()
        out("J1|\(place) \(kind)|\(first) then \(f(card.frame)) group \(f(group.frame)) safe \(n(root.safeAreaInsets.top))")
        window.isHidden = true
      }
    }
  }

  // Texts among others, how many widths have one cut, and which.
  func testJ2Cuts() {
    func required(_ view: UIView) -> UIView {
      view.setContentCompressionResistancePriority(.required, for: .horizontal)
      return view
    }
    func stack(_ axis: NSLayoutConstraint.Axis, _ views: [UIView]) -> UIStackView {
      let stack = UIStackView(arrangedSubviews: views)
      stack.axis = axis
      stack.spacing = 8
      return stack
    }
    func equal(_ views: [UIView]) -> UIStackView {
      let row = stack(.horizontal, views)
      row.distribution = .fillEqually
      return row
    }
    func effect(_ view: UIView) -> UIView {
      let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
      pin(view, in: effect.contentView)
      return effect
    }
    func card(_ view: UIView) -> UIView {
      let card = UIView()
      pin(view, in: card)
      return card
    }
    let kinds: [(String, () -> UIView)] = [
      ("column of a required text and a switch", { stack(.vertical, [required(label(8)), UISwitch()]) }),
      ("column of a required text and an icon", { stack(.vertical, [required(label(8)), Fixed(24, 24)]) }),
      ("card with a required text", { card(required(label(8))) }),
      ("column of a required title and a text", { stack(.vertical, [required(label(5, lines: 1)), label(8)]) }),
      ("equal, a required title and a text", { equal([required(label(3, lines: 1)), label(5)]) }),
      ("equal, required buttons and a text", { equal([required(button("words words")), label(5)]) }),
      ("switch and a text", { stack(.horizontal, [UISwitch(), label(7)]) }),
      ("text and a switch", { stack(.horizontal, [label(7), UISwitch()]) }),
      ("two texts and a switch", { stack(.horizontal, [label(5), label(7), UISwitch()]) }),
      ("effect in a card", { card(effect(label(5))) }),
      ("effect in a row", { stack(.horizontal, [effect(label(5)), Fixed(24, 24)]) }),
      ("row of ratio, text and layout", {
        let layout = MLinear(.vertical)
        layout.addView(label(4), LP(width: wrap, height: wrap))
        let framed = HFrameLayout()
        framed.addView(Ratio(), HFrameLayout.LayoutParams(width: wrap, height: wrap))
        return stack(.horizontal, [framed, label(5), layout])
      }),
    ]
    let (window, root) = screen()
    for (name, make) in kinds {
      for params in [match, wrap] {
        var cuts: [String: [String]] = [:]
        for width in stride(from: CGFloat(120), through: 390, by: 5) {
          asks = 0
          measures = 0
          let item = make()
          let group = HLinearLayout(.vertical)
          group.frame = CGRect(x: 0, y: 0, width: width, height: 1500)
          group.addView(item, LP(width: params, height: wrap))
          root.addSubview(group)
          for part in ["first", "again", "longer"] {
            window.layoutIfNeeded()
            queue()
            window.layoutIfNeeded()
            if problems(in: group).cut > 0 {
              cuts[part, default: []].append("\(n(width)): \(places(group))")
            }
            if part == "again" { labels(in: item).last?.text = words(11) }
            item.requestLayoutAround()
          }
          group.removeFromSuperview()
        }
        out(
          "J2|\(name) \(params == match ? "match" : "wrap")|first \(cuts["first"]?.count ?? 0) again \(cuts["again"]?.count ?? 0) longer \(cuts["longer"]?.count ?? 0) of 55|\(cuts["first"]?.prefix(3) ?? [])"
        )
      }
    }
  }

  // Two that resist just as much, as one came from another stack or the app has that value.
  func testJ3Ties() {
    let (window, root) = screen()
    func screenOf(_ line: UIStackView, _ more: [UIView], _ width: CGFloat, _ framed: Bool)
      -> HLinearLayout
    {
      let outer = UIStackView(arrangedSubviews: [line])
      outer.axis = .vertical
      let group = HLinearLayout(.vertical)
      group.addView(outer, LP(width: wrap, height: wrap))
      for view in more { group.addView(view, LP(width: wrap, height: wrap)) }
      root.addSubview(group)
      if framed {
        group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
      } else {
        group.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor),
          group.widthAnchor.constraint(equalToConstant: width),
        ])
      }
      return group
    }
    func end() -> UIView {
      let inner = UIStackView(arrangedSubviews: [button()])
      inner.axis = .vertical
      inner.alignment = .leading
      return inner
    }
    for framed in [false, true] {
      for kind in ["fresh", "moved", "app"] {
        var over: [String] = []
        var most = 0
        var ties = 0
        for width in stride(from: CGFloat(120), through: 390, by: 1) {
          let texts = [label(3), label(3), label(3)]
          let line = UIStackView(arrangedSubviews: [Fixed(40, 40), texts[0], texts[1], end()])
          line.spacing = 4
          let other = UIStackView(arrangedSubviews: [label(2), texts[2]])
          if kind == "app" {
            texts[2].setContentCompressionResistancePriority(
              UILayoutPriority(749.99), for: .horizontal)
          }
          if kind != "moved" { line.insertArrangedSubview(texts[2], at: 3) }
          let group = screenOf(line, [other], width, framed)
          asks = 0
          window.layoutIfNeeded()
          if kind == "moved" {
            line.insertArrangedSubview(texts[2], at: 3)
            line.requestLayoutAround()
            other.requestLayoutAround()
            asks = 0
            window.layoutIfNeeded()
          }
          queue()
          window.layoutIfNeeded()
          most = max(most, asks)
          if asks > limit { over.append(n(width)) }
          let values = texts.map {
            $0.contentCompressionResistancePriority(for: .horizontal).rawValue
          }
          if Set(values).count < 3 { ties += 1 }
          group.removeFromSuperview()
        }
        out("J3|framed \(framed) \(kind)|ties \(ties) over \(over.count) most \(most)|\(over.prefix(20))")
      }
    }
  }

  // Whether two text views ever come to an end.
  func testJ4Areas() {
    let (window, root) = screen()
    func area() -> UIView {
      let view = CText()
      view.text = words(3)
      view.font = .systemFont(ofSize: 17)
      view.isScrollEnabled = false
      return view
    }
    for (most, step) in [(10_000, CGFloat(0.5)), (150_000, 100)] {
      limit = most
      var over: [String] = []
      for width in stride(from: step > 1 ? CGFloat(324) : 320, through: 332, by: step) {
        let line = UIStackView(arrangedSubviews: [Fixed(40, 40), area(), area(), button()])
        line.spacing = 4
        let group = HLinearLayout(.vertical)
        group.addView(line, LP(width: wrap, height: wrap))
        group.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(group)
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor),
          group.widthAnchor.constraint(equalToConstant: width),
        ])
        asks = 0
        let begin = Date()
        window.layoutIfNeeded()
        if asks > limit {
          over.append("\(n(width)) \(String(format: "%.1f", Date().timeIntervalSince(begin)))s")
        }
        group.removeFromSuperview()
      }
      out("J4|limit \(most)|\(over)")
    }
    limit = 10_000
  }

  func testL0Areas() { shapes(only: ["areas button"]) }

  // Texts next to something that keeps its width, for each width: what they have and need.
  func testL1Rows() {
    let kinds: [(String, () -> [UIView])] = [
      ("text switch", { [label(7), UISwitch()] }),
      ("text text switch", { [label(5), label(7), UISwitch()] }),
      ("switch text text", { [UISwitch(), label(5), label(7)] }),
      ("text text icon", { [label(5), label(7), Fixed(24, 24)] }),
      ("text text button", { [label(5), label(7), button()] }),
      ("short text, text, switch", { [label(2), label(7), UISwitch()] }),
    ]
    let (window, root) = screen()
    for (name, make) in kinds {
      for holder in ["frame", "constraints", "UIKit"] {
        var bad = 0
        var narrow = 0
        var count = 0
        var lines: [String] = []
        for width in stride(from: CGFloat(150), through: 390, by: 10) {
          asks = 0
          let views = make()
          let row = UIStackView(arrangedSubviews: views)
          row.spacing = 8
          let group: UIView
          if holder == "UIKit" {
            group = UIView()
            pin(row, in: group, 0)
          } else {
            let layout = HLinearLayout(.vertical)
            layout.addView(row, LP(width: match, height: wrap))
            group = layout
          }
          root.addSubview(group)
          if holder == "frame" {
            group.frame = CGRect(x: 0, y: 0, width: width, height: 1500)
          } else {
            group.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
              group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
              group.topAnchor.constraint(equalTo: root.topAnchor),
              group.widthAnchor.constraint(equalToConstant: width),
            ])
          }
          window.layoutIfNeeded()
          queue()
          window.layoutIfNeeded()
          count += 1
          if problems(in: group).cut > 0 { bad += 1 }
          let other = views.first { !($0 is UILabel) }!
          if other.bounds.width < other.intrinsicContentSize.width - 1 { narrow += 1 }
          let parts = views.map { view -> String in
            let need = (view as? UILabel)?.sizeThatFits(
              CGSize(width: view.bounds.width, height: 1e6)
            ).height
            return "\(n(view.bounds.width))x\(n(view.bounds.height))"
              + (need.map { "/" + n($0) } ?? "")
          }
          lines.append("\(n(width)): " + parts.joined(separator: " "))
          group.removeFromSuperview()
        }
        out("L1|\(name) \(holder)|cut \(bad) squeezed \(narrow) of \(count)|" + lines.joined(separator: "; "))
      }
    }
  }
}


// Round 2.
extension RVTests {
  private func settle(_ window: UIWindow) {
    for _ in 0..<3 {
      window.layoutIfNeeded()
      queue()
    }
    window.layoutIfNeeded()
  }

  private func make(_ kind: String, _ count: Int = 12) -> UIView {
    let text = label(count)
    let card = SpyCard()
    switch kind {
    case "margins": pin(text, to: card.layoutMarginsGuide)
    case "safe": pin(text, to: card.safeAreaLayoutGuide)
    case "stack":
      let stack = UIStackView(arrangedSubviews: [text])
      stack.isLayoutMarginsRelativeArrangement = true
      return stack
    case "inner":
      let inner = UIView()
      pin(text, to: inner.layoutMarginsGuide)
      pin(inner, in: card)
    default: pin(text, in: card)
    }
    return card
  }

  private func place(_ group: UIView, in root: UIView, _ way: String, full: Bool) {
    root.addSubview(group)
    if way == "frame" {
      group.frame = root.bounds
      return
    }
    group.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
      group.topAnchor.constraint(equalTo: root.topAnchor),
      group.trailingAnchor.constraint(equalTo: root.trailingAnchor),
    ])
    if full { group.bottomAnchor.constraint(equalTo: root.bottomAnchor).isActive = true }
  }

  // Many cards, the last ones of which begin further down than they end up.
  func testS3ManyCards() {
    for way in ["frame", "edges", "top"] {
      for kind in ["plain", "margins", "safe", "stack", "inner"] {
        for lead in [CGFloat(0), 62, 120] {
          var wrong: [String] = []
          for count in 1...13 {
            let (window, root) = screen()
            let group = HLinearLayout(.vertical)
            if lead > 0 {
              group.addView(UIView(), LP(width: match, height: Int32(lead * root.pixelScale)))
            }
            let cards = (0..<count).map { _ in make(kind, 4) }
            for card in cards { group.addView(card, LP(width: match, height: wrap)) }
            place(group, in: root, way, full: way == "edges")
            settle(window)
            let first = cards.map { n($0.frame.height) }
            for card in cards { card.requestLayoutAround() }
            settle(window)
            let again = cards.map { n($0.frame.height) }
            if first != again {
              wrong.append("\(count): \(first.joined(separator: ",")) then \(again.joined(separator: ","))")
            }
            window.isHidden = true
          }
          out("S3|\(way) \(kind) \(Int(lead))|wrong \(wrong.count) of 13|\(wrong.prefix(4))")
        }
      }
    }
  }

  // Scroll views that UIKit keeps out from under the bars.
  func testS1Scrolls() {
    for way in ["frame", "edges", "asked"] {
      for lead in [CGFloat(0), 30, 200] {
        for kind in ["guide", "manual", "text inside"] {
          for height in [CGFloat(100), 300] {
            let (window, root) = screen()
            let group = HLinearLayout(.vertical)
            if lead > 0 {
              group.addView(UIView(), LP(width: match, height: Int32(lead * root.pixelScale)))
            }
            let scroll = UIScrollView()
            let content = Fixed(390, 900)
            if kind == "manual" {
              content.frame = CGRect(x: 0, y: 0, width: 390, height: 900)
              scroll.addSubview(content)
              scroll.contentSize = content.bounds.size
            } else {
              pin(kind == "guide" ? content : label(300), to: scroll.contentLayoutGuide)
              scroll.contentLayoutGuide.widthAnchor.constraint(
                equalTo: scroll.frameLayoutGuide.widthAnchor
              ).isActive = true
            }
            scroll.heightAnchor.constraint(equalToConstant: height).isActive = true
            group.addView(scroll, LP(width: match, height: wrap))
            place(group, in: root, way == "asked" ? "frame" : way, full: true)
            if way == "asked" { _ = group.sizeThatFits(root.bounds.size) }
            window.layoutIfNeeded()
            let first = "offset \(n(scroll.contentOffset.y)) inset \(n(scroll.adjustedContentInset.top))"
            settle(window)
            out(
              "S1|\(way) \(Int(lead)) \(kind) \(Int(height))|\(f(scroll.frame)) \(first) then \(n(scroll.contentOffset.y)) \(n(scroll.adjustedContentInset.top)) content \(n(scroll.contentSize.height))"
            )
            window.isHidden = true
          }
        }
      }
    }
  }

  // Sizes that are asked before the layout.
  func testS2Asked() {
    for kind in ["plain", "margins", "safe", "stack", "inner"] {
      for lead in [CGFloat(0), 120] {
        for how in ["sizeThatFits", "intrinsic", "fitting", "sizeToFit"] {
          let (window, root) = screen()
          let group = HLinearLayout(.vertical)
          group.addView(UIView(), LP(width: match, height: Int32(10 * root.pixelScale)))
          let card = make(kind)
          group.addView(card, LP(width: match, height: wrap))
          root.addSubview(group)
          group.frame = CGRect(x: 0, y: lead, width: 390, height: 0)
          func ask() -> CGFloat {
            switch how {
            case "sizeThatFits": return group.sizeThatFits(CGSize(width: 390, height: 1000)).height
            case "intrinsic":
              group.preferredMaxLayoutWidth = 390
              return group.intrinsicContentSize.height
            case "sizeToFit":
              group.sizeToFit()
              return group.frame.height
            default:
              return group.systemLayoutSizeFitting(
                CGSize(width: 390, height: 0), withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
              ).height
            }
          }
          let asked = ask()
          let between = f(card.frame)
          group.frame.size = CGSize(width: 390, height: asked)
          settle(window)
          let first = f(card.frame)
          let after = ask()
          out(
            "S2|\(kind) \(Int(lead)) \(how)|asked \(n(asked)) after \(n(after)) \(abs(asked - after) > 1 ? "WRONG" : "ok")|between \(between) card \(first)"
          )
          window.isHidden = true
        }
      }
    }
  }

  // What the app does between that and the layout.
  func testS4Between() {
    let (window, root) = screen()
    func fresh() -> (HLinearLayout, UIView) {
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      group.addView(UIView(), LP(width: match, height: Int32(120 * root.pixelScale)))
      let card = make("plain")
      group.addView(card, LP(width: match, height: wrap))
      root.addSubview(group)
      return (group, card)
    }
    let all = CGSize(width: 390, height: 800)
    do {
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      let scroll = UIScrollView()
      scroll.contentInsetAdjustmentBehavior = .never
      scroll.addSubview(UIView(frame: CGRect(x: 0, y: 0, width: 1000, height: 100)))
      scroll.contentSize = CGSize(width: 1000, height: 100)
      scroll.heightAnchor.constraint(equalToConstant: 100).isActive = true
      group.addView(scroll, LP(width: match, height: wrap))
      root.addSubview(group)
      _ = group.sizeThatFits(all)
      scroll.contentOffset = CGPoint(x: 300, y: 0)
      settle(window)
      out("S4|offset set after it was asked|\(n(scroll.contentOffset.x))")
      group.removeFromSuperview()
    }
    do {
      let (group, card) = fresh()
      _ = group.sizeThatFits(all)
      UIView.animate(withDuration: 0.5) { window.layoutIfNeeded() }
      out(
        "S4|animated after it was asked|\(card.layer.animationKeys() ?? []) \(f(card.layer.presentation()?.frame ?? .zero)) \(f(card.frame))"
      )
      group.removeFromSuperview()
    }
    do {
      let (group, card) = fresh()
      UIView.animate(withDuration: 0.5) { window.layoutIfNeeded() }
      out("S4|animated, not asked|\(card.layer.animationKeys() ?? []) \(f(card.frame))")
      group.removeFromSuperview()
    }
    for kind in ["plain", "margins"] {
      // It goes into another group after it was asked.
      let inner = HLinearLayout(.vertical)
      inner.frame = CGRect(x: 0, y: 200, width: 390, height: 100)
      let card = make(kind)
      inner.addView(card, LP(width: match, height: wrap))
      root.addSubview(inner)
      _ = inner.sizeThatFits(all)
      let outer = HLinearLayout(.vertical)
      outer.frame = root.bounds
      outer.addView(UIView(), LP(width: match, height: Int32(120 * root.pixelScale)))
      outer.addView(inner, LP(width: match, height: wrap))
      root.addSubview(outer)
      settle(window)
      let first = f(card.frame)
      card.requestLayoutAround()
      settle(window)
      out("S4|to another group after it was asked \(kind)|\(first) then \(f(card.frame))")
      outer.removeFromSuperview()
    }
    do {
      // It leaves the group, and the group leaves the window.
      let (group, card) = fresh()
      _ = group.sizeThatFits(all)
      group.removeFromSuperview()
      out("S4|group left|\(f(card.frame))")
      root.addSubview(card)
      out("S4|card taken from it|\(f(card.frame))")
      card.removeFromSuperview()
    }
    do {
      // One in a group in the group.
      let group = HLinearLayout(.vertical)
      group.frame = root.bounds
      let inner = HLinearLayout(.vertical)
      let card = make("plain")
      inner.addView(card, LP(width: match, height: wrap))
      group.addView(inner, LP(width: match, height: wrap))
      root.addSubview(group)
      _ = group.sizeThatFits(all)
      inner.removeFromSuperview()
      let holder = UIView(frame: root.bounds)
      holder.addSubview(inner)
      root.addSubview(holder)
      out("S4|inner group left|\(f(card.frame))")
      settle(window)
      out("S4|inner group left, laid out|\(f(card.frame)) inner \(f(inner.frame))")
      group.removeFromSuperview()
      holder.removeFromSuperview()
    }
    do {
      // The size of the app, for a view that has none of its own.
      let (group, card) = fresh()
      _ = group.sizeThatFits(all)
      card.frame = CGRect(x: 0, y: 0, width: 50, height: 50)
      settle(window)
      out("S4|frame set after it was asked|\(f(card.frame))")
      group.removeFromSuperview()
    }
  }

  // A group that does not lay out all it measures, and is asked for its size later.
  func testS5Skipped() {
    final class Skips: HViewGroup {
      override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
        for case let view as HView in subviews { measureChild(view, widthSpec, heightSpec) }
        setMeasuredDimension(
          widthSpec.mode == .unspecified ? 300 : widthSpec.size,
          heightSpec.mode == .exactly ? heightSpec.size : 300)
      }
      override func onLayout(
        _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
      ) {
        if let first = subviews.first as? HView {
          first.layout(0, 0, first.measuredWidth, first.measuredHeight)
        }
      }
    }
    for direct in [true, false] {
      let (window, root) = screen()
      let group = Skips(frame: root.bounds)
      group.addView(make("plain"), HViewGroup.LayoutParams(width: wrap, height: wrap))
      let card = make("plain")
      if direct {
        group.addView(card, HViewGroup.LayoutParams(width: wrap, height: wrap))
      } else {
        let inner = HFrameLayout()
        inner.addView(card, HFrameLayout.LayoutParams(width: wrap, height: wrap))
        group.addView(inner, HViewGroup.LayoutParams(width: wrap, height: wrap))
      }
      root.addSubview(group)
      settle(window)
      let first = f(card.frame)
      _ = group.sizeThatFits(root.bounds.size)
      settle(window)
      let second = f(card.frame)
      _ = group.intrinsicContentSize
      settle(window)
      out("S5|direct \(direct)|\(first) asked \(second) intrinsic \(f(card.frame)) hidden \(card.isHidden)")
      window.isHidden = true
    }
  }

  // Cells of a table and a collection view that size themselves.
  func testS8Cells() {
    final class Source: NSObject, UITableViewDataSource, UICollectionViewDataSource {
      var make: () -> UIView = { UIView() }
      var items: [UIView] = []
      var lead = false
      func fill(_ content: UIView) {
        if let group = content.subviews.first as? HLinearLayout {
          // Reused, with new views in it.
          for view in group.subviews { view.removeFromSuperview() }
          add(to: group)
          return
        }
        let group = HLinearLayout(.vertical)
        add(to: group)
        pin(group, in: content, 0)
      }
      func add(to group: HLinearLayout) {
        for _ in 0..<2 {
          let item = make()
          items.append(item)
          group.addView(item, LP(width: match, height: wrap))
        }
      }
      func tableView(_ view: UITableView, numberOfRowsInSection section: Int) -> Int { 40 }
      func tableView(_ view: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = view.dequeueReusableCell(withIdentifier: "c", for: path)
        fill(cell.contentView)
        return cell
      }
      func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { 40 }
      func collectionView(
        _ view: UICollectionView, cellForItemAt path: IndexPath
      ) -> UICollectionViewCell {
        let cell = view.dequeueReusableCell(withReuseIdentifier: "c", for: path)
        fill(cell.contentView)
        return cell
      }
    }
    for holder in ["table", "flow", "compositional"] {
      for kind in ["plain", "margins", "safe", "stack"] {
        let (window, root) = screen()
        let source = Source()
        source.make = { self.make(kind, 9) }
        let list: UIScrollView
        switch holder {
        case "table":
          let table = UITableView(frame: root.bounds)
          table.register(UITableViewCell.self, forCellReuseIdentifier: "c")
          table.rowHeight = UITableView.automaticDimension
          table.estimatedRowHeight = 60
          table.dataSource = source
          list = table
        default:
          let layout: UICollectionViewLayout
          if holder == "flow" {
            let flow = UICollectionViewFlowLayout()
            flow.estimatedItemSize = CGSize(width: 390, height: 60)
            layout = flow
          } else {
            let size = NSCollectionLayoutSize(
              widthDimension: .fractionalWidth(1), heightDimension: .estimated(60))
            layout = UICollectionViewCompositionalLayout(
              section: NSCollectionLayoutSection(
                group: .vertical(layoutSize: size, subitems: [NSCollectionLayoutItem(layoutSize: size)])))
          }
          let view = UICollectionView(frame: root.bounds, collectionViewLayout: layout)
          view.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
          view.dataSource = source
          list = view
        }
        root.addSubview(list)
        func cells() -> [UIView] {
          ((list as? UITableView)?.visibleCells ?? (list as? UICollectionView)?.visibleCells ?? [])
            .sorted { $0.frame.minY < $1.frame.minY }
        }
        func state() -> String {
          let heights = cells().map { n($0.frame.height) }
          let bad = cells().reduce(into: (cut: 0, gap: 0)) {
            let found = problems(in: $1)
            $0.cut += found.cut
            $0.gap += found.gap
          }
          var runs: [String] = []
          for height in heights where runs.last != height { runs.append(height) }
          return "\(heights.count) cells \(runs.joined(separator: ",")) cut \(bad.cut) gap \(bad.gap)"
        }
        let begin = Date()
        asks = 0
        window.layoutIfNeeded()
        let now = state()
        settle(window)
        let first = state()
        list.contentOffset.y += 400
        settle(window)
        list.contentOffset.y += 600
        window.layoutIfNeeded()
        let scrolledNow = state()
        settle(window)
        let scrolled = state()
        let fits = source.items.reduce(0) {
          $0 + (($1 as? SpyCard)?.log.filter { $0.hasPrefix("fit") }.count ?? 0)
        }
        let time = Date().timeIntervalSince(begin)
        let big = source.items.filter { $0.bounds.width > 1000 }.count
        for item in source.items { item.requestLayoutAround() }
        settle(window)
        out(
          "S8|\(holder) \(kind)|now \(now)|settled \(first)|scrolled \(scrolledNow)|then \(scrolled)|requested \(state())|asks \(asks) fits \(fits) big \(big) time \(String(format: "%.2f", time))"
        )
        window.isHidden = true
      }
    }
  }

  // What is shown again in a stack.
  func testS10Shown() {
    for way in ["frame", "edges", "weight", "nested"] {
      for axis in ["row", "column", "card row", "cards"] {
        var wrong: [String] = []
        for width in stride(from: CGFloat(120), through: 390, by: 9) {
          let (window, root) = screen()
          func build(_ shown: Bool) -> (HLinearLayout, [UIView], UIView) {
            let views: [UIView] =
              axis == "cards"
              ? [make("plain", 5), make("plain", 7), button()] : [label(5), label(7), button()]
            let stack = UIStackView(arrangedSubviews: views)
            stack.spacing = 4
            stack.axis = axis == "column" ? .vertical : .horizontal
            var item: UIView = stack
            if axis == "card row" {
              item = UIView()
              pin(stack, in: item)
            }
            let group = HLinearLayout(way == "weight" ? .horizontal : .vertical)
            if way == "weight" {
              let params = LP(width: 0, height: wrap)
              params.weight = 1
              group.addView(item, params)
            } else if way == "nested" {
              let inner = HFrameLayout()
              inner.addView(item, HFrameLayout.LayoutParams(width: wrap, height: wrap))
              group.addView(inner, LP(width: wrap, height: wrap))
            } else {
              group.addView(item, LP(width: match, height: wrap))
            }
            root.addSubview(group)
            if way == "edges" {
              group.translatesAutoresizingMaskIntoConstraints = false
              NSLayoutConstraint.activate([
                group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                group.topAnchor.constraint(equalTo: root.topAnchor),
                group.widthAnchor.constraint(equalToConstant: width),
              ])
            } else {
              group.frame = CGRect(x: 0, y: 0, width: width, height: 800)
            }
            return (group, views, item)
          }
          let (fresh, _, want) = build(true)
          settle(window)
          let wanted = want.frame.height
          fresh.removeFromSuperview()
          let (_, views, item) = build(true)
          settle(window)
          for pick in [0, 1] {
            views[pick].isHidden = true
            item.requestLayoutAround()
            settle(window)
            views[pick].isHidden = false
            item.requestLayoutAround()
            settle(window)
            let bad = problems(in: item)
            if bad.cut > 0 || abs(item.frame.height - wanted) > 1 {
              wrong.append("\(n(width))/\(pick) \(n(item.frame.height)) for \(n(wanted)) cut \(bad.cut)")
            }
          }
          window.isHidden = true
        }
        out("S10|\(way) \(axis)|wrong \(wrong.count) of 62|\(wrong.prefix(5))")
      }
    }
  }

  // How much a full screen costs.
  func testS11Cost() {
    for kind in ["plain", "margins"] {
      for way in ["frame", "edges", "top"] {
        let (window, root) = screen()
        let group = HLinearLayout(.vertical)
        group.addView(UIView(), LP(width: match, height: Int32(120 * root.pixelScale)))
        let cards = (0..<30).map { _ in make(kind, 4) as! SpyCard }
        for card in cards { group.addView(card, LP(width: match, height: wrap)) }
        place(group, in: root, way, full: way == "edges")
        asks = 0
        let begin = Date()
        settle(window)
        let time = Date().timeIntervalSince(begin)
        let fits = cards.reduce(0) { $0 + $1.log.filter { $0.hasPrefix("=") }.count }
        out("S11|\(way) \(kind)|fits \(fits) asks \(asks) time \(String(format: "%.3f", time))")
        window.isHidden = true
      }
    }
  }

  // More labels than the steps between two priorities of an app.
  func testS12ManyLabels() {
    for rows in [20, 90, 130] {
      let (window, root) = screen()
      let group = HLinearLayout(.vertical)
      var pairs: [(UILabel, UILabel)] = []
      let column = UIStackView()
      column.axis = .vertical
      for _ in 0..<rows {
        let title = label(4)
        let value = label(5, lines: 1)
        value.setContentCompressionResistancePriority(UILayoutPriority(749), for: .horizontal)
        let row = UIStackView(arrangedSubviews: [title, value])
        row.spacing = 4
        column.addArrangedSubview(row)
        pairs.append((title, value))
      }
      group.addView(column, LP(width: match, height: wrap))
      group.frame = CGRect(x: 0, y: 0, width: 300, height: 6000)
      root.addSubview(group)
      settle(window)
      let all = pairs.map { "\(n($0.0.frame.width))/\(n($0.1.frame.width))" }
      out(
        "S12|\(rows) rows|first \(all.first!) last \(all.last!) kinds \(Set(all).count) resist \(pairs.last!.0.contentCompressionResistancePriority(for: .horizontal).rawValue)"
      )
      window.isHidden = true
    }
  }

  // Cells of a collection view that is itself in a layout.
  func testS13CollectionInside() {
    final class Source: NSObject, UICollectionViewDataSource {
      var labels: [UILabel] = []
      func collectionView(_ view: UICollectionView, numberOfItemsInSection section: Int) -> Int { 60 }
      func collectionView(
        _ view: UICollectionView, cellForItemAt path: IndexPath
      ) -> UICollectionViewCell {
        let cell = view.dequeueReusableCell(withReuseIdentifier: "c", for: path)
        if cell.contentView.subviews.isEmpty {
          let title = label(3, lines: 1)
          title.setContentCompressionResistancePriority(.required, for: .horizontal)
          let row = UIStackView(arrangedSubviews: [title, label(4)])
          labels.append(title)
          pin(row, in: cell.contentView, 0)
        }
        return cell
      }
    }
    let (window, root) = screen()
    let source = Source()
    let layout = UICollectionViewFlowLayout()
    layout.itemSize = CGSize(width: 180, height: 60)
    let list = UICollectionView(frame: .zero, collectionViewLayout: layout)
    list.register(UICollectionViewCell.self, forCellWithReuseIdentifier: "c")
    list.dataSource = source
    list.heightAnchor.constraint(equalToConstant: 500).isActive = true
    let group = HLinearLayout(.vertical)
    group.frame = root.bounds
    group.addView(list, LP(width: match, height: wrap))
    root.addSubview(group)
    _ = group.sizeThatFits(root.bounds.size)
    list.layoutIfNeeded()
    out("S13|cells before the layout \(source.labels.count) in \(f(list.frame))")
    settle(window)
    list.requestLayoutAround()
    settle(window)
    let values = Set(
      source.labels.map { "\($0.contentCompressionResistancePriority(for: .horizontal).rawValue)" })
    out("S13|cells \(source.labels.count) titles \(values.sorted())")
    window.isHidden = true
  }

  // In SwiftUI, which asks for the size and gives a frame.
  func testS14SwiftUI() {
    struct Holder: UIViewRepresentable {
      let make: () -> UIView
      func makeUIView(context: Context) -> UIView { make() }
      func updateUIView(_ view: UIView, context: Context) {}
    }
    for kind in ["plain", "margins", "safe", "stack"] {
      for fixed in [true, false] {
        let card = make(kind)
        let group = HLinearLayout(.vertical)
        group.addView(card, LP(width: match, height: wrap))
        let holder = Holder { group }
        let content = VStack(spacing: 0) {
          Color.red.frame(height: 100)
          if fixed { holder.fixedSize(horizontal: false, vertical: true) } else { holder }
          Spacer(minLength: 0)
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = UIHostingController(rootView: content)
        window.isHidden = false
        settle(window)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        let first = "\(f(group.frame)) card \(f(card.frame))"
        card.requestLayoutAround()
        settle(window)
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
        out("S14|\(kind) fixed \(fixed)|\(first) then \(f(group.frame)) card \(f(card.frame))")
        window.isHidden = true
      }
    }
  }

  // Random screens: as they come first, and after all was requested again.
  func testS16Screens() {
    for way in ["frame", "edges", "top", "asked", "later"] {
      var wrong: [String] = []
      var cutFirst = 0
      var cutAgain = 0
      for seed in 0..<250 {
        var rand = Rand(state: UInt64(seed) &* 7919 &+ 17)
        let (window, root) = screen(
          rand.next(2) == 0
            ? .zero : UIEdgeInsets(top: 44, left: 0, bottom: 50, right: CGFloat(rand.next(2) * 30)))
        let kinds = ["plain", "margins", "safe", "stack", "inner", "plain", "row", "label"]
        var all: [UIView] = []
        func item() -> UIView {
          let kind = kinds[rand.next(kinds.count)]
          let count = 1 + rand.next(14)
          switch kind {
          case "label": return label(count)
          case "row":
            let row = UIStackView(arrangedSubviews: [
              label(count), make("margins", 1 + rand.next(6)), button(),
            ])
            row.spacing = 4
            return row
          default: return make(kind, count)
          }
        }
        func fill(_ group: HLinearLayout, _ depth: Int) {
          for _ in 0..<(1 + rand.next(5)) {
            if depth < 2 && rand.next(4) == 0 {
              let inner = HLinearLayout(rand.next(2) == 0 ? .vertical : .horizontal)
              fill(inner, depth + 1)
              group.addView(inner, LP(width: match, height: wrap))
            } else {
              let view = item()
              all.append(view)
              let params = LP(width: rand.next(2) == 0 ? match : wrap, height: wrap)
              if group.orientation == .horizontal {
                params.width = 0
                params.weight = 1
              }
              group.addView(view, params)
            }
          }
        }
        let group = HLinearLayout(.vertical)
        if way == "later" {
          place(group, in: root, "frame", full: true)
          settle(window)
          fill(group, 0)
        } else {
          fill(group, 0)
          place(group, in: root, way == "asked" ? "frame" : way, full: way == "edges")
          if way == "asked" { _ = group.sizeThatFits(root.bounds.size) }
        }
        settle(window)
        let first = all.map { f($0.convert($0.bounds, to: root)) }
        cutFirst += problems(in: group).cut
        for view in all { view.requestLayoutAround() }
        settle(window)
        for view in all { view.requestLayoutAround() }
        settle(window)
        let again = all.map { f($0.convert($0.bounds, to: root)) }
        cutAgain += problems(in: group).cut
        if first != again {
          let at = zip(first, again).enumerated().first { $0.element.0 != $0.element.1 }!
          wrong.append("\(seed): \(type(of: all[at.offset])) \(at.element.0) then \(at.element.1)")
        }
        window.isHidden = true
      }
      out("S16|\(way)|changed \(wrong.count) of 250 cut \(cutFirst) then \(cutAgain)|\(wrong.prefix(8))")
    }
  }
}
