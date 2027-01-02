import UIKit
import XCTest

@testable import HydroidView

private typealias LP = HLinearLayout.LayoutParams
private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private func out(_ text: String) {
  print("RV|\(codeName)|" + text)
  fflush(stdout)
}
private func words(_ count: Int) -> String {
  Array(repeating: "words", count: count).joined(separator: " ")
}

private class XRoot: HLinearLayout {
  var count = 0
  var hung = false
  override func layoutSubviews() {
    count += 1
    if count > 2000 {
      hung = true
      return
    }
    super.layoutSubviews()
  }
}

private class Small: UIView {
  override var intrinsicContentSize: CGSize { CGSize(width: 24, height: 24) }
}

private class Inset: UILabel {
  override func drawText(in rect: CGRect) { super.drawText(in: rect.insetBy(dx: 6, dy: 4)) }
  override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines n: Int) -> CGRect {
    super.textRect(forBounds: bounds.insetBy(dx: 6, dy: 4), limitedToNumberOfLines: n)
      .insetBy(dx: -6, dy: -4)
  }
}

private var broken = 0
extension UIView {
  @objc fileprivate func rv_engine(_ e: AnyObject, _ c: AnyObject, _ all: AnyObject) {
    broken += 1
    rv_engine(e, c, all)
  }
}
private let watch: Void = {
  let name = NSSelectorFromString("engine:willBreakConstraint:dueToMutuallyExclusiveConstraints:")
  guard let old = class_getInstanceMethod(UIView.self, name),
    let new = class_getInstanceMethod(UIView.self, #selector(UIView.rv_engine(_:_:_:)))
  else {
    print("RV|no watch")
    return
  }
  method_exchangeImplementations(old, new)
}()

@available(iOS 16, *)
@MainActor
final class TX: XCTestCase {
  private func label(_ count: Int) -> UILabel {
    let label = UILabel()
    label.numberOfLines = 0
    label.text = words(count)
    return label
  }
  private func button() -> UIButton {
    let button = UIButton(type: .system)
    button.setTitle("words", for: .normal)
    return button
  }
  private func stack(_ axis: NSLayoutConstraint.Axis, _ views: [UIView]) -> UIStackView {
    let stack = UIStackView(arrangedSubviews: views)
    stack.axis = axis
    stack.spacing = 8
    return stack
  }
  private func pin(_ view: UIView, in card: UIView) {
    view.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
      view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
      view.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
      view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8),
    ])
  }
  private func card(_ view: UIView) -> UIView {
    let card = UIView()
    pin(view, in: card)
    return card
  }
  private func effect(_ view: UIView) -> UIView {
    let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
    pin(view, in: effect.contentView)
    return effect
  }
  private func inner(_ view: UIView) -> UIView {
    let inner = HLinearLayout(.vertical)
    inner.addView(W(view), LP(width: match, height: wrap))
    return inner
  }
  private func screen() -> (UIWindow, UIView) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    window.layoutIfNeeded()
    return (window, controller.view)
  }
  /// What shows the text, and by how much it is cut.
  private func texts(in view: UIView) -> [UIView] {
    if view is UILabel || view is UITextView { return [view] }
    return view.subviews.flatMap { texts(in: $0) }
  }
  private func lacking(_ view: UIView) -> CGFloat {
    let need = view.sizeThatFits(CGSize(width: view.bounds.width, height: 1e6)).height
    return need - view.bounds.height
  }

  // What can have a text of more lines, in each shape, as the text changes.
  func testX1Kinds() {
    _ = watch
    let (window, root) = screen()
    typealias Kind = (String, (Int) -> (UIView, (Int) -> Void))
    let kinds: [Kind] = [
      ("label", { let l = self.label($0); return (l, { l.text = words($0) }) }),
      (
        "label 1",
        {
          let l = self.label($0)
          l.setContentCompressionResistancePriority(UILayoutPriority(1), for: .horizontal)
          return (l, { l.text = words($0) })
        }
      ),
      (
        "label 1000",
        {
          let l = self.label($0)
          l.setContentCompressionResistancePriority(.required, for: .horizontal)
          return (l, { l.text = words($0) })
        }
      ),
      (
        "label preferred",
        {
          let l = self.label($0)
          l.preferredMaxLayoutWidth = 90
          return (l, { l.text = words($0) })
        }
      ),
      (
        "label attributed",
        {
          let l = self.label($0)
          return (l, { l.attributedText = NSAttributedString(string: words($0)) })
        }
      ),
      (
        "label font",
        {
          let l = self.label(9)
          l.font = .systemFont(ofSize: CGFloat(6 + $0))
          return (l, { l.font = .systemFont(ofSize: CGFloat(6 + $0)) })
        }
      ),
      (
        "label lines",
        {
          let l = self.label(9)
          l.numberOfLines = $0 == 1 ? 1 : 0
          return (l, { _ in l.numberOfLines = 0 })
        }
      ),
      (
        "label inset",
        {
          let l = Inset()
          l.numberOfLines = 0
          l.text = words($0)
          return (l, { l.text = words($0) })
        }
      ),
      (
        "text",
        {
          let t = UITextView()
          t.isScrollEnabled = false
          t.font = .systemFont(ofSize: 17)
          t.text = words($0)
          return (t, { t.text = words($0) })
        }
      ),
      (
        "button config",
        {
          var c = UIButton.Configuration.plain()
          c.title = words($0)
          let b = UIButton(configuration: c)
          return (b, { b.configuration?.title = words($0) })
        }
      ),
      (
        "button lines",
        {
          let b = UIButton(type: .system)
          b.titleLabel?.numberOfLines = 0
          b.setTitle(words($0), for: .normal)
          return (b, { b.setTitle(words($0), for: .normal) })
        }
      ),
      ("layout", { let l = self.label($0); return (self.inner(l), { l.text = words($0) }) }),
      (
        "layout stack",
        {
          let l = self.label($0)
          return (self.inner(self.stack(.horizontal, [l, self.button()])), { l.text = words($0) })
        }
      ),
      (
        "HView with text",
        {
          let l = self.label($0)
          let h = HFrameLayout()
          h.addView(W(l), HFrameLayout.LayoutParams(width: wrap, height: wrap))
          return (h, { l.text = words($0) })
        }
      ),
      (
        "list content",
        {
          var c = UIListContentConfiguration.cell()
          c.text = words($0)
          let v = UIListContentView(configuration: c)
          return (
            v,
            {
              var c = UIListContentConfiguration.cell()
              c.text = words($0)
              v.configuration = c
            }
          )
        }
      ),
      (
        "label in control",
        {
          let l = self.label($0)
          let c = UIControl()
          self.pin(l, in: c)
          return (c, { l.text = words($0) })
        }
      ),
    ]
    let shapes: [(String, (UIView) -> UIView)] = [
      ("alone", { $0 }),
      ("row", { self.stack(.horizontal, [$0, self.button()]) }),
      ("row icon", { self.stack(.horizontal, [Small(), $0]) }),
      ("column", { self.stack(.vertical, [$0, self.button()]) }),
      ("row in column", { self.stack(.vertical, [self.stack(.horizontal, [$0, self.button()])]) }),
      ("card", { self.card($0) }),
      ("effect", { self.effect($0) }),
      ("effect in card", { self.card(self.effect($0)) }),
      ("row in card", { self.card(self.stack(.horizontal, [$0, self.button()])) }),
      ("with a label", { self.stack(.vertical, [$0, self.label(7)]) }),
    ]
    for (kind, make) in kinds {
      for (shape, around) in shapes {
        for (size, width) in [("match", match), ("wrap", wrap), ("exact", Int32(450))] {
          for framed in [false, true] {
            var (count, first, then, again, most, gap) = (0, 0, 0, 0, 0, 0)
            var example = ""
            broken = 0
            for (from, to) in [(9, 6), (1, 6), (6, 12), (1, 12), (12, 7)] {
              for width0 in stride(from: CGFloat(120), through: 360, by: 40) {
                autoreleasepool {
                  let (view, change) = make(from)
                  let group = XRoot(.vertical)
                  let item = around(view)
                  group.addView(W(item), LP(width: width, height: wrap))
                  root.addSubview(group)
                  if framed {
                    group.frame = CGRect(x: 0, y: 0, width: width0, height: 4000)
                  } else {
                    group.translatesAutoresizingMaskIntoConstraints = false
                    NSLayoutConstraint.activate([
                      group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                      group.topAnchor.constraint(equalTo: root.topAnchor),
                      group.widthAnchor.constraint(equalToConstant: width0),
                    ])
                  }
                  @MainActor func cut() -> Bool { texts(in: view).contains { lacking($0) > 1 } }
                  window.layoutIfNeeded()
                  count += 1
                  if cut() { first += 1 }
                  change(to)
                  ask(texts(in: view).first ?? view)
                  window.layoutIfNeeded()
                  if cut() {
                    then += 1
                    if example.isEmpty, let t = texts(in: view).first(where: { lacking($0) > 1 }) {
                      example = "\(from)>\(to) w\(Int(width0)) \(Int(t.bounds.width))x\(Int(t.bounds.height)) lacks \(Int(lacking(t)))"
                    }
                  }
                  if texts(in: view).contains(where: { lacking($0) < -1 }) { gap += 1 }
                  ask(texts(in: view).first ?? view)
                  window.layoutIfNeeded()
                  if cut() { again += 1 }
                  most = group.hung ? 99999 : max(most, group.count)
                  group.removeFromSuperview()
                }
              }
            }
            out(
              "X1|\(kind)|\(shape)|\(size) \(framed ? "frame" : "constraints")|of \(count) first \(first) then \(then) again \(again) gap \(gap) most \(most) broken \(broken)|\(example)")
          }
        }
      }
    }
    window.isHidden = true
  }

  // Views that come, go and hide, in any order.
  private func moves(_ seeds: Range<Int>) {
    _ = watch
    var (cuts, looks, most, hung, allBroken) = (0, 0, 0, 0, 0)
    var byStep: [String: Int] = [:]
    var lines: [String] = []
    for seed in seeds {
      out("X2|b|\(seed)")
      autoreleasepool {
        var state = UInt64(seed) &* 104_729 &+ 77
        func rand(_ most: Int) -> Int {
          state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
          return Int((state >> 33) % UInt64(most))
        }
        let (window, root) = screen()
        broken = 0
        let group = XRoot(.vertical)
        let own = [Float(750), 750, 1000, 749, 1][rand(5)]
        let labels = (0..<(1 + rand(3))).map { _ -> UILabel in
          let l = label(1 + rand(14))
          l.setContentCompressionResistancePriority(UILayoutPriority(own), for: .horizontal)
          return l
        }
        let text = UITextView()
        text.isScrollEnabled = false
        text.text = words(1 + rand(9))
        var others: [UIView] = [button(), Small(), UISwitch()]
        if rand(3) == 0 { others.append(text) }
        let stacks = (0..<3).map { _ in stack(rand(2) == 0 ? .horizontal : .vertical, []) }
        let wrappers: [UIView] = [stacks[0], card(stacks[1]), rand(2) == 0 ? effect(stacks[2]) : card(stacks[2])]
        for view in labels + others { stacks[rand(3)].addArrangedSubview(view) }
        if rand(3) == 0 { stacks[0].addArrangedSubview(stacks[1]) }
        for w in wrappers {
          group.addView(W(w), LP(width: [match, wrap, Int32(450)][rand(3)], height: wrap))
        }
        root.addSubview(group)
        group.translatesAutoresizingMaskIntoConstraints = false
        let width = group.widthAnchor.constraint(equalToConstant: CGFloat(140 + rand(250)))
        NSLayoutConstraint.activate([
          group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
          group.topAnchor.constraint(equalTo: root.topAnchor), width,
        ])
        window.layoutIfNeeded()
        var did: [String] = []
        @MainActor func askAll() { for s in stacks { ask(s) } }
        for _ in 0..<14 {
          let l = labels[rand(labels.count)]
          let any = (labels as [UIView] + others)[rand(labels.count + others.count)]
          var step = ""
          @MainActor func act() {
            switch rand(11) {
            case 0, 1, 2:
              l.text = words(1 + rand(14))
              step = "text"
            case 3:
              any.isHidden.toggle()
              step = "hide"
            case 4:
              any.removeFromSuperview()
              step = "leave"
            case 5:
              stacks[rand(3)].addArrangedSubview(any)
              step = "move"
            case 6:
              let s = stacks[rand(3)]
              s.insertArrangedSubview(any, at: 0)
              step = "insert"
            case 7:
              stacks[rand(3)].axis = rand(2) == 0 ? .horizontal : .vertical
              step = "axis"
            case 8:
              width.constant = CGFloat(140 + rand(250))
              step = "width"
            case 9:
              if let s = any.superview as? UIStackView { s.removeArrangedSubview(any) }
              step = "unarrange"
            default:
              l.numberOfLines = l.numberOfLines == 0 ? 1 : 0
              step = "lines"
            }
          }
          let animates = rand(6) == 0
          if animates {
            UIView.animate(withDuration: 0.01) {
              act()
              askAll()
              window.layoutIfNeeded()
            }
          } else {
            act()
            if rand(5) > 0 { askAll() }
          }
          did.append(step)
          group.count = 0
          if rand(6) > 0 {
            askAll()
            window.layoutIfNeeded()
            looks += 1
            most = max(most, group.count)
            let cut = labels.filter {
              guard let s = $0.superview as? UIStackView else { return false }
              return s.arrangedSubviews.contains($0) && !$0.isHidden && $0.window != nil
                && $0.numberOfLines == 0 && $0.bounds.width > 40 && lacking($0) > 1
            }
            if !cut.isEmpty {
              cuts += 1
              byStep[step, default: 0] += 1
              if lines.count < 12 { lines.append("\(seed) \(did.count) \(step)") }
            }
          }
          if rand(8) == 0 { RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.002)) }
        }
        if group.hung {
          hung += 1
          lines.append("HUNG \(seed)")
        }
        allBroken += broken
        group.removeFromSuperview()
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.001))
        window.isHidden = true
      }
    }
    out(
      "X2|\(seeds)|looks \(looks) cut \(cuts) most \(most) hung \(hung) broken \(allBroken)|\(byStep.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" })|\(lines)")
  }
  func testX2a() { moves(0..<250) }
  func testX2b() { moves(250..<500) }
  func testX2c() { moves(500..<750) }
  func testX2d() { moves(750..<1000) }

  // What a list content is measured with, alone in the layout, and what UIKit has.
  func testY1ListContent() {
    let configs: [(String, UIListContentConfiguration)] = [
      ("cell", UIListContentConfiguration.cell()),
      ("subtitle", UIListContentConfiguration.subtitleCell()),
      ("header", UIListContentConfiguration.groupedHeader()),
      ("footer", UIListContentConfiguration.groupedFooter()),
    ]
    for (name, config) in configs {
      for count in [1, 6, 12] {
        for top in [CGFloat(0), 300, 760] {
          for width0 in [CGFloat(200), 390] {
            @MainActor func make() -> UIListContentView {
              var c = config
              c.text = words(count)
              return UIListContentView(configuration: c)
            }
            @MainActor func look(_ v: UIView) -> String {
              let inner = texts(in: v).map { "\(Int($0.bounds.width))x\(Int($0.bounds.height)) lacks \(Int(lacking($0)))" }
              return "\(Int(v.bounds.width))x\(Double(v.bounds.height.rounded())) m\(Int(v.layoutMargins.top)),\(Int(v.layoutMargins.bottom)) s\(Int(v.safeAreaInsets.top)),\(Int(v.safeAreaInsets.bottom)) \(inner.joined(separator: " "))"
            }
            let (window, root) = screen()
            let group = XRoot(.vertical)
            let v = make()
            let p = LP(width: match, height: wrap)
            p.topMargin = Int32(top * 3)
            group.addView(W(v), p)
            group.frame = CGRect(x: 0, y: 0, width: width0, height: 844)
            root.addSubview(group)
            window.layoutIfNeeded()
            let first = look(v)
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            window.layoutIfNeeded()
            let later = look(v)
            ask(v)
            window.layoutIfNeeded()
            let asked = look(v)
            group.removeFromSuperview()
            let plain = make()
            plain.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(plain)
            NSLayoutConstraint.activate([
              plain.topAnchor.constraint(equalTo: root.topAnchor, constant: top),
              plain.leadingAnchor.constraint(equalTo: root.leadingAnchor),
              plain.widthAnchor.constraint(equalToConstant: width0),
            ])
            window.layoutIfNeeded()
            out("Y1|\(name) \(count) top \(Int(top)) w\(Int(width0))|first \(first)|later \(later)|asked \(asked)|uikit \(look(plain))")
            window.isHidden = true
          }
        }
      }
    }
  }

  // A text view that gets another text, beside something, with the constraints of UIKit alone too.
  func testY2TextView() {
    for shape in ["icon first", "button last", "alone in stack"] {
      for (from, to) in [(1, 6), (9, 6), (6, 12)] {
        for width0 in [CGFloat(120), 200, 280, 360] {
          var line: [String] = []
          for who in ["uikit", "layout", "layout frame"] {
            let (window, root) = screen()
            let t = UITextView()
            t.isScrollEnabled = false
            t.font = .systemFont(ofSize: 17)
            t.text = words(from)
            let views: [UIView] =
              shape == "icon first" ? [Small(), t] : shape == "button last" ? [t, button()] : [t]
            let s = stack(.horizontal, views)
            var holder: UIView = s
            if who != "uikit" {
              let g = XRoot(.vertical)
              g.addView(W(s), LP(width: match, height: wrap))
              holder = g
            }
            root.addSubview(holder)
            if who == "layout frame" {
              holder.frame = CGRect(x: 0, y: 0, width: width0, height: 4000)
            } else {
              holder.translatesAutoresizingMaskIntoConstraints = false
              NSLayoutConstraint.activate([
                holder.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                holder.topAnchor.constraint(equalTo: root.topAnchor),
                holder.widthAnchor.constraint(equalToConstant: width0),
              ])
            }
            window.layoutIfNeeded()
            @MainActor func look() -> String { "\(Int(t.bounds.width))x\(Int(t.bounds.height)) lacks \(Int(lacking(t)))" }
            let first = look()
            t.text = words(to)
            if who != "uikit" { ask(t) }
            window.layoutIfNeeded()
            let then = look()
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
            window.layoutIfNeeded()
            let later = look()
            if who != "uikit" { ask(t) }
            window.layoutIfNeeded()
            line.append("\(who): \(first) > \(then) > \(later) > \(look())")
            window.isHidden = true
          }
          out("Y2|\(shape) \(from)>\(to) w\(Int(width0))|\(line.joined(separator: " | "))")
        }
      }
    }
  }
}
