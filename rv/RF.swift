import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

private class Card: UIView {
  /// Layouts of all the cards, which end a layout that never does.
  nonisolated(unsafe) static var total = 0
  override func layoutSubviews() {
    super.layoutSubviews()
    Card.total += 1
    if Card.total > 20000 { insetsLayoutMarginsFromSafeArea = false }
  }
  let label = UILabel()
  convenience init(_ words: String, preserves: Bool = false) {
    self.init(frame: .zero)
    preservesSuperviewLayoutMargins = preserves
    label.text = words
    label.numberOfLines = 0
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)
    let g = layoutMarginsGuide
    NSLayoutConstraint.activate([
      label.topAnchor.constraint(equalTo: g.topAnchor),
      label.bottomAnchor.constraint(equalTo: g.bottomAnchor),
      label.leadingAnchor.constraint(equalTo: g.leadingAnchor),
      label.trailingAnchor.constraint(equalTo: g.trailingAnchor),
    ])
  }
}

/// How often the layout has measured them again for the safe area, or -1 where it has no count.
@MainActor private func rounds(_ v: UIView) -> Int {
  var mirror: Mirror? = Mirror(reflecting: v)
  while let m = mirror {
    for c in m.children where c.label == "newViews" {
      let parts = Array(Mirror(reflecting: c.value).children)
      if parts.count == 2, let r = parts[1].value as? Int { return r }
    }
    mirror = m.superclassMirror
  }
  return -1
}

private class Root: HLinearLayout {
  var count = 0
  var mostRounds = 0
  var after: ((Root) -> Void)?
  override func layoutSubviews() {
    count += 1
    super.layoutSubviews()
    mostRounds = max(mostRounds, rounds(self))
    after?(self)
  }
}

/// Does something after its own layout.
private class Container: UIView {
  var count = 0
  var after: ((Container) -> Void)?
  override func layoutSubviews() {
    count += 1
    super.layoutSubviews()
    after?(self)
  }
}

private class Controller: UIViewController {
  var after: (() -> Void)?
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    after?()
  }
}

private class Scroll: UIScrollView {
  var after: (() -> Void)?
  override func layoutSubviews() {
    super.layoutSubviews()
    after?()
  }
}

private struct Random {
  var state: UInt64
  init(_ seed: Int) { state = UInt64(seed) &* 104_729 &+ 991 }
  mutating func callAsFunction(_ most: Int) -> Int {
    state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((state >> 33) % UInt64(most))
  }
}

@MainActor
final class RF: XCTestCase {
  private func spin(_ seconds: TimeInterval = 0.01) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  private func screen(
    _ size: CGSize = CGSize(width: 390, height: 844),
    _ more: UIEdgeInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
  ) -> (UIWindow, Controller) {
    let window = UIWindow(frame: CGRect(origin: .zero, size: size))
    let controller = Controller()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = more
    window.layoutIfNeeded()
    return (window, controller)
  }

  private func pin(_ v: UIView, to other: UIView, bottom: Bool = true, top: Bool = true) {
    v.translatesAutoresizingMaskIntoConstraints = false
    var all = [
      v.leadingAnchor.constraint(equalTo: other.leadingAnchor),
      v.trailingAnchor.constraint(equalTo: other.trailingAnchor),
    ]
    if top { all.append(v.topAnchor.constraint(equalTo: other.topAnchor)) }
    if bottom { all.append(v.bottomAnchor.constraint(equalTo: other.bottomAnchor)) }
    NSLayoutConstraint.activate(all)
  }

  private func at(_ v: UIView, _ w: UIWindow) -> CGRect { v.convert(v.bounds, to: w) }

  /// Views one below the other, as UIKit has them.
  private class Stack: UIView {
    var last: UIView?
    var end: NSLayoutConstraint?
    var wraps = true
    func add(_ v: UIView, top: CGFloat = 0) {
      v.translatesAutoresizingMaskIntoConstraints = false
      addSubview(v)
      end?.isActive = false
      NSLayoutConstraint.activate([
        v.topAnchor.constraint(equalTo: last?.bottomAnchor ?? topAnchor, constant: top),
        v.leadingAnchor.constraint(equalTo: leadingAnchor),
        v.trailingAnchor.constraint(equalTo: trailingAnchor),
      ])
      end = v.bottomAnchor.constraint(equalTo: bottomAnchor)
      end?.isActive = wraps
      last = v
    }
  }

  // Cards that come one at a time to a scroll view, and what each has then.
  func testW1Trace() {
    for spins in [true, false] {
      for preserves in [false, true] {
        let (window, controller) = screen()
        let (window2, controller2) = screen()
        func scroll(_ c: UIViewController, _ v: UIView) {
          let s = UIScrollView(frame: c.view.bounds)
          s.contentInsetAdjustmentBehavior = .never
          c.view.addSubview(s)
          s.addSubview(v)
          pin(v, to: s)
          v.widthAnchor.constraint(equalToConstant: 390).isActive = true
        }
        let g = Root(.vertical)
        let plain = Stack()
        scroll(controller, g)
        scroll(controller2, plain)
        var (cards, same): ([Card], [Card]) = ([], [])
        var line: [String] = []
        var wrong = 0
        for i in 0..<40 {
          let (a, b) = (Card("words \(i)", preserves: preserves), Card("words \(i)", preserves: preserves))
          cards.append(a)
          same.append(b)
          let before = g.count
          g.mostRounds = 0
          var steps: [String] = []
          g.after = { g in
            steps.append(
              cards.suffix(2).map { "\(n($0.bounds.height))/\(n($0.safeAreaInsets.bottom))" }
                .joined(separator: ",") + " g\(n(g.bounds.height)) r\(rounds(g)) e\(pendingReach(g))")
          }
          g.addView(W(a), LP(width: match, height: wrap))
          plain.add(b)
          window.layoutIfNeeded()
          window2.layoutIfNeeded()
          if spins { spin(0.002) }
          let now = zip(cards, same).filter { abs($0.bounds.height - $1.bounds.height) > 0.7 }
          if !now.isEmpty { wrong += 1 }
          line.append(
            "\(g.count - before)/\(g.mostRounds)\(now.isEmpty ? "" : " wrong \(now.count): last \(now.suffix(2).map { "\(n($0.bounds.height)) want \(n($1.bounds.height))" })")")
          if [24, 30].contains(i) { out("W1|spins \(spins) pres \(preserves) card \(i) steps \(steps.joined(separator: " > "))") }
        }
        out("W1|spins \(spins) pres \(preserves)|wrong after \(wrong) of 40|layouts/rounds \(line.joined(separator: "; "))")
        window.isHidden = true
        window2.isHidden = true
      }
    }
  }

  private indirect enum Item {
    case card(Int, Bool, CGFloat)
    case group([Item], CGFloat)
    case row([Int], CGFloat)
    case spacer
  }

  // The app has the card somewhere that goes by its height, after each layout.
  func testW9PlacedByHeight() {
    for who in ["group", "controller", "container"] {
      for how in ["bottom", "above", "center", "under", "middle+", "fitting"] {
        for preserves in [false, true] {
          for from in [CGFloat(0), 300, 760] {
            for others in [0, 3] {
              let (window, controller) = screen()
              let root = controller.view!
              let card = Card("words", preserves: preserves)
              let g = Root(.vertical)
              let p = LP(width: match, height: wrap)
              p.topMargin = Int32(from * 3)
              g.addView(W(card), p)
              var rest: [Card] = []
              for i in 0..<others {
                let c = Card("w \(i)", preserves: preserves)
                rest.append(c)
                g.addView(W(c), LP(width: match, height: wrap))
              }
              var moves = 0
              let limit = 1500
              func move() {
                moves += 1
                if moves >= limit { return }
                let v = inGroup(card)
                let (all, h) = (g.bounds.height, v.frame.height)
                switch how {
                case "bottom": v.frame.origin.y = all - h
                case "above": v.frame.origin.y = all - g.safeAreaInsets.bottom - h
                case "center": v.frame.origin.y = (all - h) / 2
                case "under": v.frame.origin.y = (rest.last.map { inGroup($0).frame.maxY } ?? 100) + 8
                case "middle+": v.frame.origin.y = v.frame.origin.y + 10
                default:
                  let fit = card.systemLayoutSizeFitting(
                    CGSize(width: 390, height: 0), withHorizontalFittingPriority: .required,
                    verticalFittingPriority: .fittingSizeLevel).height
                  v.frame = CGRect(x: 0, y: all - fit, width: 390, height: fit)
                }
              }
              g.frame = root.bounds
              switch who {
              case "controller":
                root.addSubview(g)
                controller.after = { move() }
              case "container":
                let c = Container(frame: root.bounds)
                c.addSubview(g)
                c.after = { _ in move() }
                root.addSubview(c)
              default:
                root.addSubview(g)
                g.after = { _ in move() }
              }
              let begin = CACurrentMediaTime()
              window.layoutIfNeeded()
              let first = g.count
              let hung = moves >= limit
              spin(0.03)
              let got = at(card, window)
              ask(card)
              window.layoutIfNeeded()
              let later = at(card, window)
              controller.after = nil
              let plain = Card("words", preserves: preserves)
              root.addSubview(plain)
              plain.translatesAutoresizingMaskIntoConstraints = false
              plain.topAnchor.constraint(equalTo: root.topAnchor, constant: got.minY).isActive = true
              plain.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
              plain.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
              window.layoutIfNeeded()
              out(
                "W9|\(who) \(how) pres \(preserves) from \(n(from)) +\(others)|\(hung ? "HUNG" : "ends") "
                  + "layouts \(first) then \(g.count) got \(f(got)) later \(f(later)) want \(n(plain.bounds.height)) "
                  + "ms \(Int((CACurrentMediaTime() - begin) * 1000))")
              window.isHidden = true
            }
          }
        }
      }
    }
  }

  // Any layout of cards, as UIKit has it, and as it is after more requests.
  func testW2Center() { random(["center"]) }
  func testW2Spacer() { random(["spacer"]) }
  func testW2Scroll() { random(["scroll"]) }
  func testW2Bar() { random(["bar"]) }
  func testW2Nested() { random(["nestedroot"]) }

  private func random(_ hosts: [String]) {
    for host in hosts {
      for (shape, size, more) in [
        ("tall", CGSize(width: 390, height: 844), UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)),
        ("wide", CGSize(width: 844, height: 390), UIEdgeInsets(top: 0, left: 59, bottom: 21, right: 59)),
      ] {
        for late in [false, true] {
          var (all, wrong, unsettled, most, mostRounds, atLimit, left) = (0, 0, 0, 0, 0, 0, 0)
          var lines: [String] = []
          for seed in 0..<70 {
            var hung: Set<String> = []
            func lay(_ w: UIWindow, _ who: String) {
              Card.total = 0
              w.layoutIfNeeded()
              if Card.total > 20000, hung.insert(who).inserted {
                out("W2|\(host) \(shape) late \(late)|HUNG \(who) seed \(seed)")
              }
            }
            var rand = Random(seed)
            var words: Int { 1 + rand(4) * rand(12) }
            func margin() -> CGFloat { rand(2) == 0 ? 0 : CGFloat(rand(60)) }
            func item(_ depth: Int) -> Item {
              switch rand(depth > 1 ? 3 : 6) {
              case 0...2: return .card(words, rand(2) == 0, margin())
              case 3: return .group((0..<(1 + rand(3))).map { _ in item(depth + 1) }, margin())
              case 4: return .row((0..<(2 + rand(2))).map { _ in words }, margin())
              default: return .card(words, rand(2) == 0, margin())
              }
            }
            var items = (0..<(1 + rand(5))).map { _ in item(0) }
            // Near the edge.
            let (window, controller) = screen(size, more)
            let (window2, controller2) = screen(size, more)
            if host == "top" || host == "scroll" || host == "nestedroot" {
              items.insert(
                .card(1, false, CGFloat(rand(Int(size.height) - 120)) + CGFloat(rand(3)) / 3), at: 0)
            }
            if host == "spacer" { items.insert(.spacer, at: rand(items.count)) }
            var (cards, same): ([UIView], [UIView]) = ([], [])
            func text(_ count: Int) -> String { String(repeating: "word ", count: count) }
            func fill(_ g: HLinearLayout, _ items: [Item]) {
              for i in items {
                switch i {
                case .card(let count, let preserves, let top):
                  let c = Card(text(count), preserves: preserves)
                  cards.append(c)
                  let p = LP(width: match, height: wrap)
                  p.topMargin = Int32((top * 3).rounded())
                  g.addView(W(c), p)
                case .group(let inner, let top):
                  let next = HLinearLayout(.vertical)
                  let p = LP(width: match, height: wrap)
                  p.topMargin = Int32((top * 3).rounded())
                  fill(next, inner)
                  g.addView(next, p)
                case .row(let counts, let top):
                  let next = HLinearLayout(.horizontal)
                  let p = LP(width: match, height: wrap)
                  p.topMargin = Int32((top * 3).rounded())
                  for c in counts {
                    let card = Card(text(c))
                    cards.append(card)
                    next.addView(W(card), LP(width: 0, height: wrap, weight: 1))
                  }
                  g.addView(next, p)
                case .spacer:
                  g.addView(W(UIView()), LP(width: match, height: 0, weight: 1))
                }
              }
            }
            func fill(_ g: Stack, _ items: [Item]) {
              for i in items {
                switch i {
                case .card(let count, let preserves, let top):
                  let c = Card(text(count), preserves: preserves)
                  same.append(c)
                  g.add(c, top: (top * 3).rounded() / 3)
                case .group(let inner, let top):
                  let next = Stack()
                  fill(next, inner)
                  g.add(next, top: (top * 3).rounded() / 3)
                case .row(let counts, let top):
                  let next = UIView()
                  var before: UIView?
                  for c in counts {
                    let card = Card(text(c))
                    same.append(card)
                    card.translatesAutoresizingMaskIntoConstraints = false
                    next.addSubview(card)
                    card.topAnchor.constraint(equalTo: next.topAnchor).isActive = true
                    card.bottomAnchor.constraint(lessThanOrEqualTo: next.bottomAnchor).isActive = true
                    card.leadingAnchor.constraint(equalTo: before?.trailingAnchor ?? next.leadingAnchor)
                      .isActive = true
                    if let b = before { card.widthAnchor.constraint(equalTo: b.widthAnchor).isActive = true }
                    before = card
                  }
                  before?.trailingAnchor.constraint(equalTo: next.trailingAnchor).isActive = true
                  let low = next.heightAnchor.constraint(equalToConstant: 0)
                  low.priority = UILayoutPriority(2)
                  low.isActive = true
                  g.add(next, top: (top * 3).rounded() / 3)
                case .spacer:
                  let v = UIView()
                  let low = v.heightAnchor.constraint(equalToConstant: 2000)
                  low.priority = UILayoutPriority(1)
                  low.isActive = true
                  g.add(v)
                }
              }
            }
            let (g, plain) = (Root(.vertical), Stack())
            if late {
              // One is there already.
              let first = items.removeFirst()
              fill(g, [first])
              fill(plain, [first])
            } else {
              fill(g, items)
              fill(plain, items)
            }
            func place(_ v: UIView, _ c: UIViewController) {
              let root = c.view!
              switch host {
              case "scroll":
                let s = UIScrollView(frame: root.bounds)
                s.contentInsetAdjustmentBehavior = .never
                root.addSubview(s)
                s.addSubview(v)
                pin(v, to: s)
                v.widthAnchor.constraint(equalToConstant: size.width).isActive = true
              case "bar":
                root.addSubview(v)
                pin(v, to: root, top: false)
              case "nestedroot":
                let between = UIView(frame: root.bounds)
                root.addSubview(between)
                between.addSubview(v)
                pin(v, to: between, bottom: false)
              default:
                v.frame = root.bounds
                root.addSubview(v)
              }
            }
            switch host {
            case "bottom": g.gravity = .bottom
            case "center": g.gravity = .centerVertical
            default: break
            }
            // What UIKit does with the same gravity.
            let holder = UIView()
            switch host {
            case "bottom", "center":
              plain.translatesAutoresizingMaskIntoConstraints = false
              holder.addSubview(plain)
              plain.leadingAnchor.constraint(equalTo: holder.leadingAnchor).isActive = true
              plain.trailingAnchor.constraint(equalTo: holder.trailingAnchor).isActive = true
              if host == "bottom" {
                plain.bottomAnchor.constraint(equalTo: holder.bottomAnchor).isActive = true
              } else {
                plain.centerYAnchor.constraint(equalTo: holder.centerYAnchor).isActive = true
              }
              place(holder, controller2)
            case "top":
              plain.wraps = false
              plain.end?.isActive = false
              place(plain, controller2)
            default: place(plain, controller2)
            }
            place(g, controller)
            if late {
              lay(window, "layout")
              lay(window2, "uikit")
              spin(0.002)
              fill(g, items)
              fill(plain, items)
              g.count = 0
              g.mostRounds = 0
            }
            lay(window, "layout")
            lay(window2, "uikit")
            let layouts = g.count
            let r = g.mostRounds
            spin(0.003)
            lay(window, "layout")
            let got = cards.map { at($0, window) }
            let want = same.map { at($0, window2) }
            let excess = pendingReach(g)
            for _ in 0..<5 {
              for c in cards { ask(c) }
              lay(window, "layout")
            }
            let later = cards.map { at($0, window) }
            window.isHidden = true
            window2.isHidden = true
            // Where not all of it fits, the layout cuts what UIKit has beyond the edge.
            let fits =
              host == "scroll"
              || (want.allSatisfy { $0.maxY <= size.height + 0.4 && $0.minY >= -0.4 }
                && want.allSatisfy { $0.height > 1 })
            if excess > 0 { left += 1 }
            if !fits { continue }
            if !hung.isEmpty { continue }
            all += 1
            most = max(most, layouts)
            mostRounds = max(mostRounds, r)
            if r >= 10 { atLimit += 1 }
            func off(_ a: [CGRect], _ b: [CGRect]) -> [Int] {
              a.indices.filter {
                abs(a[$0].height - b[$0].height) > 0.7 || abs(a[$0].minY - b[$0].minY) > 1.1
              }
            }
            let bad = off(got, want)
            let moved = off(got, later)
            if !moved.isEmpty { unsettled += 1 }
            if !bad.isEmpty {
              wrong += 1
              let i = bad.max { abs(got[$0].height - want[$0].height) < abs(got[$1].height - want[$1].height) }!
              lines.append(
                "seed \(seed) r\(r) l\(layouts) \(bad.count)/\(cards.count) got \(f(got[i])) want \(f(want[i])) later \(f(later[i]))")
            }
          }
          out(
            "W2|\(host) \(shape) late \(late)|all \(all) wrong \(wrong) unsettled \(unsettled) "
              + "limit \(atLimit) layouts \(most) rounds \(mostRounds) left \(left)")
          for l in lines.prefix(7) { out("W2|\(host) \(shape) late \(late)|- \(l)") }
        }
      }
    }
  }

  // Others that are there already, as one more comes, in a scroll view that the user has moved.
  func testW4AddedWhileScrolled() {
    for behavior in [UIScrollView.ContentInsetAdjustmentBehavior.never, .automatic] {
      for preserves in [false, true] {
        for where_ in ["end", "start", "gone one shown"] {
          for offset in [CGFloat(0), 300, 500] {
            var line: [String] = []
            for kind in ["uikit", "layout"] {
              let (window, controller) = screen()
              let s = UIScrollView(frame: controller.view.bounds)
              s.contentInsetAdjustmentBehavior = behavior
              controller.view.addSubview(s)
              let cards = (0..<50).map { Card("words \($0)", preserves: preserves) }
              let new = Card("new", preserves: preserves)
              let (g, plain) = (Root(.vertical), Stack())
              let holder: UIView = kind == "uikit" ? plain : g
              for c in cards {
                if kind == "uikit" { plain.add(c) } else { g.addView(W(c), LP(width: match, height: wrap)) }
              }
              s.addSubview(holder)
              pin(holder, to: s)
              holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
              window.layoutIfNeeded()
              spin()
              // As a finger does it.
              var y: CGFloat = s.contentOffset.y
              let end = y + offset
              while y < end {
                y = min(y + 25, end)
                s.contentOffset.y = y
                window.layoutIfNeeded()
              }
              spin()
              let before = cards.map { at($0, window) }
              g.count = 0
              if kind == "uikit" { plain.add(new) } else {
                switch where_ {
                case "start": g.insertView(W(new), at: 0, LP(width: match, height: wrap))
                case "end": g.addView(W(new), LP(width: match, height: wrap))
                default:
                  // No new view.
                  ask(cards[25])
                }
              }
              window.layoutIfNeeded()
              spin()
              let after = cards.map { at($0, window) }
              let seen = before.indices.filter { before[$0].maxY > 0 && before[$0].minY < 844 }
              let jumps = seen.map { after[$0].minY - before[$0].minY }
              let most = jumps.max { abs($0) < abs($1) } ?? 0
              let odd = after.filter { $0.minY > 110 && $0.maxY < 790 && $0.height > 37 }.count
              line.append(
                "\(kind) jump \(n(most)) tall in the middle \(odd) layouts \(g.count) seen heights "
                  + "\(Set(seen.map { n(before[$0].height) }).sorted())->\(Set(seen.map { n(after[$0].height) }).sorted())")
              window.isHidden = true
            }
            if where_ == "start" { line.removeFirst() }
            out("W4|\(behavior.rawValue) pres \(preserves) \(where_) at \(n(offset))|\(line.joined(separator: "|"))")
          }
        }
      }
    }
  }

  // A view that has got more of the safe area a few times before.
  func testW5ManyGrowths() {
    for over in [CGFloat(1.0 / 3), 2, 10] {
      for before in [0, 1, 2, 3] {
        let (window, controller) = screen()
        let root = controller.view!
        let edge = 844 - root.safeAreaInsets.bottom
        let g = Root(.vertical)
        g.frame = root.bounds
        root.addSubview(g)
        let card = Card("words")
        let p = LP(width: match, height: wrap)
        p.topMargin = Int32(300 * 3)
        g.addView(W(card), p)
        window.layoutIfNeeded()
        spin()
        let free = card.bounds.height
        func banner(_ height: CGFloat) -> UIView {
          let v = UIView()
          g.insertView(W(v), at: 0, LP(width: match, height: Int32((height * 3).rounded())))
          // Something that is new and goes by the safe area.
          let c = Card("x")
          let q = LP(width: match, height: wrap)
          q.topMargin = -Int32(free * 3)
          g.insertView(W(c), at: 1, q)
          window.layoutIfNeeded()
          spin()
          return v
        }
        func clear() {
          while g.subviews.count > 1 {
            let others = g.subviews.filter { $0 !== inGroup(card) }
            for v in others { v.removeFromSuperview() }
          }
        }
        for _ in 0..<before {
          _ = banner(edge - 300 - free + 20)
          clear()
          _ = banner(10)
          clear()
          window.layoutIfNeeded()
          spin()
        }
        let start = f(at(card, window))
        g.count = 0
        g.mostRounds = 0
        _ = banner(edge - 300 - free + over)
        let first = f(at(card, window))
        for _ in 0..<3 {
          ask(card)
          window.layoutIfNeeded()
        }
        out(
          "W5|over \(n(over)) after \(before) before|start \(start) got \(first) later \(f(at(card, window))) "
            + "want \(n(free + 74)) at most, cut at \(n(844 - at(card, window).minY)) layouts \(g.count) rounds \(g.mostRounds)")
        window.isHidden = true
      }
    }
  }

  // Apps that ask for the size and set the frame.
  func testW7AskedForSize() {
    for how in ["container bar", "container below", "controller bar", "fitting bar", "table footer", "table header", "cells"] {
      for preserves in [false, true] {
        for count in [1, 3] {
          for gap in [CGFloat(0), 1.0 / 3, 20, 43, 200] {
            var line: [String] = []
            for kind in ["uikit", "layout"] {
              let (window, controller) = screen()
              let root = controller.view!
              let g = Root(.vertical)
              let plain = Stack()
              var cards: [Card] = []
              func add() {
                let c = Card("words", preserves: preserves)
                cards.append(c)
                if kind == "uikit" { plain.add(c) } else { g.addView(W(c), LP(width: match, height: wrap)) }
              }
              for _ in 0..<count { add() }
              let v: UIView = kind == "uikit" ? plain : g
              func height() -> CGFloat {
                let size = CGSize(width: 390, height: 0)
                if kind == "uikit" || how == "fitting bar" {
                  return v.systemLayoutSizeFitting(
                    size, withHorizontalFittingPriority: .required, verticalFittingPriority: .fittingSizeLevel
                  ).height
                }
                return v.sizeThatFits(size).height
              }
              func set() {
                let h = height()
                v.frame = CGRect(x: 0, y: how == "container below" ? 844 - 36.3 - gap : 844 - h - gap, width: 390, height: h)
              }
              var keep: [Any] = []
              var asked = 0
              switch how {
              case "controller bar":
                root.addSubview(v)
                controller.after = { asked += 1; if asked < 300 { set() } }
              case "table footer", "table header":
                let table = UITableView(frame: root.bounds)
                let source = Rows(how == "table footer" ? 16 : 3) { c, _ in c.textLabel?.text = "row" }
                keep.append(source)
                table.dataSource = source
                table.rowHeight = (844 - 36.3 - gap) / 16
                table.contentInsetAdjustmentBehavior = .never
                v.frame = CGRect(x: 0, y: 0, width: 390, height: height())
                if how == "table footer" { table.tableFooterView = v } else { table.tableHeaderView = v }
                root.addSubview(table)
              case "cells":
                let table = UITableView(frame: root.bounds)
                var isUsed = false
                let source = Rows(3) { c, row in
                  if row == 1, !isUsed {
                    isUsed = true
                    c.contentView.addSubview(v)
                    self.pin(v, to: c.contentView)
                  }
                }
                keep.append(source)
                table.dataSource = source
                let heights = Heights([844 - 36.3 - gap, UITableView.automaticDimension, 50])
                keep.append(heights)
                table.delegate = heights
                table.contentInsetAdjustmentBehavior = .never
                root.addSubview(table)
              default:
                let c = Container(frame: root.bounds)
                c.addSubview(v)
                c.after = { _ in asked += 1; if asked < 300 { set() } }
                root.addSubview(c)
              }
              window.layoutIfNeeded()
              spin()
              window.layoutIfNeeded()
              let first = at(v, window)
              let heights = cards.map { n($0.bounds.height) }
              // The app lays it out again.
              (v.superview as? Container)?.setNeedsLayout()
              root.setNeedsLayout()
              window.layoutIfNeeded()
              spin()
              add()
              window.layoutIfNeeded()
              (v.superview as? Container)?.setNeedsLayout()
              root.setNeedsLayout()
              window.layoutIfNeeded()
              spin()
              line.append(
                "\(kind) \(n(first.minY)) \(n(first.height)) \(heights) then \(n(at(v, window).minY)) \(n(v.bounds.height)) "
                  + "\(cards.map { n($0.bounds.height) }) l\(g.count) a\(asked) e\(pendingReach(v))")
              withExtendedLifetime(keep) { window.isHidden = true }
            }
            out("W7|\(how) pres \(preserves) \(count) gap \(n(gap))|\(line.joined(separator: "|"))")
          }
        }
      }
    }
  }

  // Apps that move a view after the layout of something around it.
  func testW8MovedFromOutside() {
    for who in ["controller", "container", "scroll", "layout", "two"] {
      for preserves in [false, true] {
        for (from, to) in [(CGFloat(0), CGFloat(200)), (300, 0), (0, 800), (700, 790), (300, 400), (0, 780)] {
          for others in [0, 20] {
            let (window, controller) = screen()
            let root = controller.view!
            let card = Card("words", preserves: preserves)
            let g = Root(.vertical)
            let p = LP(width: match, height: wrap)
            p.topMargin = Int32(from * 3)
            g.addView(W(card), p)
            for i in 0..<others { g.addView(W(Card("w \(i)", preserves: preserves)), LP(width: match, height: wrap)) }
            var moves = 0
            let limit = 1500
            func move() {
              moves += 1
              if moves < limit { inGroup(card).frame.origin.y = to }
            }
            g.frame = root.bounds
            switch who {
            case "controller":
              root.addSubview(g)
              controller.after = { move() }
            case "container":
              let c = Container(frame: root.bounds)
              c.addSubview(g)
              c.after = { _ in move() }
              root.addSubview(c)
            case "scroll":
              let s = Scroll(frame: root.bounds)
              s.contentInsetAdjustmentBehavior = .never
              s.contentSize = CGSize(width: 390, height: 2000)
              g.frame.size.height = 2000
              s.addSubview(g)
              s.after = { move() }
              root.addSubview(s)
            case "two":
              // Each time another place.
              root.addSubview(g)
              g.after = { _ in
                moves += 1
                if moves < limit { inGroup(card).frame.origin.y = moves % 2 == 0 ? to : from + 37 }
              }
            default:
              root.addSubview(g)
              g.after = { _ in move() }
            }
            let begin = CACurrentMediaTime()
            window.layoutIfNeeded()
            let first = g.count
            spin(0.03)
            let y = at(card, window).minY
            let plain = Card("words", preserves: preserves)
            plain.frame = .zero
            root.addSubview(plain)
            plain.translatesAutoresizingMaskIntoConstraints = false
            plain.topAnchor.constraint(equalTo: root.topAnchor, constant: y).isActive = true
            plain.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
            plain.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
            controller.after = nil
            let height = card.bounds.height
            window.layoutIfNeeded()
            out(
              "W8|\(who) pres \(preserves) \(n(from))->\(n(to)) +\(others)|\(moves >= limit ? "HUNG" : "ends") layouts \(first)+\(g.count - first) "
                + "at \(n(y)) height \(n(height)) want \(n(min(plain.bounds.height, 844 - y))) ms \(Int((CACurrentMediaTime() - begin) * 1000))")
            window.isHidden = true
          }
        }
      }
    }
  }

  // Groups with cards in them that go elsewhere between two of the layouts.
  func testW3MovedBetween() {
    var (all, left, tall) = (0, 0, 0)
    var lines: [String] = []
    for delta in [CGFloat(1.0 / 3), 10] {
      for nth in 1...6 {
        for what in ["other root", "same root", "gone", "gone for good", "out", "window", "animate", "sub root", "new one", "remove others", "ask"] {
          for host in ["fixed", "scroll"] {
            let (window, controller) = screen()
            let root = controller.view!
            let edge = 844 - root.safeAreaInsets.bottom
            let (g, second) = (Root(.vertical), Root(.vertical))
            second.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
            root.addSubview(second)
            second.addView(W(Card("there")), LP(width: match, height: wrap))
            window.layoutIfNeeded()
            spin(0.003)
            let free = second.subviews[0].bounds.height - root.safeAreaInsets.top
            let inner = HLinearLayout(.vertical)
            let card = Card("words")
            inner.addView(W(card), LP(width: match, height: wrap))
            let p = LP(width: match, height: wrap)
            p.topMargin = Int32(((edge - free + delta) * 3).rounded())
            g.addView(inner, p)
            if host == "fixed" {
              g.frame = root.bounds
              root.addSubview(g)
            } else {
              let s = UIScrollView(frame: root.bounds)
              s.contentInsetAdjustmentBehavior = .never
              root.addSubview(s)
              s.addSubview(g)
              pin(g, to: s)
              g.widthAnchor.constraint(equalToConstant: 390).isActive = true
            }
            var isDone = false
            var pendingThen = 0
            var later: (() -> Void)?
            let q = LP(width: match, height: wrap)
            q.topMargin = 300 * 3
            g.after = { g in
              guard g.count == nth, !isDone else { return }
              isDone = true
              pendingThen = pendingReach(g)
              switch what {
              case "other root": second.addView(inner, q)
              case "same root":
                inner.removeFromSuperview()
                g.addView(inner, q)
              case "gone":
                inner.visibility = .gone
                later = {
                  inner.layoutParams = q
                  inner.visibility = .visible
                }
              case "gone for good":
                inner.visibility = .gone
                later = {
                  window.layoutIfNeeded()
                  self.spin()
                  inner.removeFromSuperview()
                  second.addView(inner, q)
                }
              case "out":
                inner.removeFromSuperview()
                later = { second.addView(inner, q) }
              case "window":
                let outer = g.superview!
                g.removeFromSuperview()
                later = {
                  inner.layoutParams = q
                  outer.addSubview(g)
                  if host == "scroll" {
                    self.pin(g, to: outer)
                  }
                }
              case "animate":
                UIView.animate(withDuration: 0.02) {
                  inner.layoutParams = q
                  window.layoutIfNeeded()
                }
              case "sub root":
                let plain = UIView()
                let sub = Root(.vertical)
                plain.addSubview(sub)
                self.pin(sub, to: plain)
                inner.removeFromSuperview()
                sub.addView(inner, LP(width: match, height: wrap))
                g.addView(W(plain), q)
              case "new one":
                inner.layoutParams = q
                g.addView(W(Card("more")), LP(width: match, height: wrap))
              case "remove others":
                inner.layoutParams = q
              default:
                inner.layoutParams = q
                _ = g.sizeThatFits(CGSize(width: 390, height: 0))
              }
            }
            window.layoutIfNeeded()
            if !isDone {
              window.isHidden = true
              continue
            }
            spin()
            later?()
            window.layoutIfNeeded()
            spin(0.03)
            window.layoutIfNeeded()
            let first = at(card, window)
            let pending = pendingReach(g) + pendingReach(second)
            for _ in 0..<3 {
              ask(card)
              window.layoutIfNeeded()
            }
            all += 1
            if pending > 0 { left += 1 }
            let last = at(card, window)
            let isTall = abs(first.height - last.height) > 0.7
            if isTall { tall += 1 }
            if pending > 0 || isTall {
              lines.append(
                "+\(n(delta)) \(nth) \(what) \(host): first \(f(first)) last \(f(last)) pending then \(pendingThen) now \(pending)")
            }
            window.isHidden = true
          }
        }
      }
    }
    out("W3|all \(all) left \(left) another height later \(tall)")
    for l in lines { out("W3|\(l)") }
  }
}

private class Rows: NSObject, UITableViewDataSource {
  let rows: Int
  let fill: (UITableViewCell, Int) -> Void
  init(_ rows: Int, _ fill: @escaping (UITableViewCell, Int) -> Void) {
    self.rows = rows
    self.fill = fill
  }
  func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows }
  func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
    let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
    fill(cell, i.row)
    return cell
  }
}

private class Heights: NSObject, UITableViewDelegate {
  let heights: [CGFloat]
  init(_ heights: [CGFloat]) { self.heights = heights }
  func tableView(_ t: UITableView, heightForRowAt i: IndexPath) -> CGFloat { heights[i.row] }
}
