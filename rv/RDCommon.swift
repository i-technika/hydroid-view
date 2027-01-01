import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

/// A card with a label within its margins.
private class Card: UIView {
  var count = 0
  let label = UILabel()
  convenience init(_ words: String) {
    self.init(frame: .zero)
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
  override func layoutSubviews() {
    count += 1
    super.layoutSubviews()
  }
}

/// Counts its layouts, and does something after each.
private class Root: HLinearLayout {
  var count = 0
  var after: ((Root) -> Void)?
  override func layoutSubviews() {
    count += 1
    super.layoutSubviews()
    after?(self)
  }
}

private class OnLayoutRoot: HLinearLayout {
  var count = 0
  var after: ((OnLayoutRoot) -> Void)?
  override func layoutSubviews() {
    count += 1
    super.layoutSubviews()
  }
  override func onLayout(_ c: Bool, _ l: Int32, _ t: Int32, _ r: Int32, _ b: Int32) {
    super.onLayout(c, l, t, r, b)
    after?(self)
  }
}

private class Source: NSObject, UITableViewDataSource {
  let rows: Int
  let fill: (UIView, Int) -> Void
  init(_ rows: Int, _ fill: @escaping (UIView, Int) -> Void) {
    self.rows = rows
    self.fill = fill
  }
  func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { rows }
  func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
    let cell = t.dequeueReusableCell(withIdentifier: "c") ?? UITableViewCell(style: .default, reuseIdentifier: "c")
    fill(cell.contentView, i.row)
    return cell
  }
}

@MainActor
final class RDCommon: XCTestCase {
  private func spin(_ seconds: TimeInterval = 0.03) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  private func screen() -> (UIWindow, UIViewController, CGFloat) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    return (window, controller, 844 - controller.view.safeAreaInsets.bottom)
  }

  private func pin(_ v: UIView, to other: UIView, bottom: Bool = true, top: CGFloat = 0) {
    v.translatesAutoresizingMaskIntoConstraints = false
    var all = [
      v.topAnchor.constraint(equalTo: other.topAnchor, constant: top),
      v.leadingAnchor.constraint(equalTo: other.leadingAnchor),
      v.trailingAnchor.constraint(equalTo: other.trailingAnchor),
    ]
    if bottom { all.append(v.bottomAnchor.constraint(equalTo: other.bottomAnchor)) }
    NSLayoutConstraint.activate(all)
  }

  private func at(_ v: UIView, _ w: UIWindow) -> CGRect { v.convert(v.bounds, to: w) }

  private func freeHeight(_ words: String = "words") -> CGFloat {
    let free = Card(words)
    free.insetsLayoutMarginsFromSafeArea = false
    return free.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
  }

  // Cards in layouts that are in layouts, which are all new, or where only the card is.
  func testU1Nested() {
    var all = 0
    var bad: [String: [String]] = [:]
    var most: [String: Int] = [:]
    for depth in 0...2 {
      for late in [false, true] {
        for preserves in [false, true] {
          for host in ["fixed", "scroll"] {
            for delta in [CGFloat(-900), -700, -110, -90, -70, -50, -30, -10, -3, -0.34, 0, 0.34, 1, 10, 30] {
              var results: [(CGRect, CGRect)] = []
              var counted = 0
              for kind in ["uikit", "layout"] {
                let (window, controller, edge) = screen()
                let root = controller.view!
                let h = freeHeight()
                let scale = window.screen.scale
                let top = max(0, ((edge - h + delta) * scale).rounded() / scale)
                let card = Card("words")
                card.preservesSuperviewLayoutMargins = preserves
                let holder: UIView
                let put: () -> Void
                if kind == "uikit" {
                  holder = UIView()
                  var inner = holder
                  for i in 0..<depth {
                    let next = UIView()
                    inner.addSubview(next)
                    pin(next, to: inner, bottom: i > 0 || host == "scroll", top: i == 0 ? top : 0)
                    inner = next
                  }
                  put = {
                    inner.addSubview(card)
                    self.pin(card, to: inner, bottom: depth > 0 || host == "scroll", top: depth == 0 ? top : 0)
                  }
                } else {
                  let g = Root(.vertical)
                  holder = g
                  var inner: HLinearLayout = g
                  for i in 0..<depth {
                    let next = HLinearLayout(.vertical)
                    let p = LP(width: match, height: wrap)
                    if i == 0 { p.topMargin = Int32((top * scale).rounded()) }
                    inner.addView(next, p)
                    inner = next
                  }
                  put = {
                    let p = LP(width: match, height: wrap)
                    if depth == 0 { p.topMargin = Int32((top * scale).rounded()) }
                    inner.addView(W(card), p)
                  }
                }
                if !late { put() }
                if host == "fixed" {
                  holder.frame = root.bounds
                  root.addSubview(holder)
                } else {
                  let scroll = UIScrollView(frame: root.bounds)
                  scroll.contentInsetAdjustmentBehavior = .never
                  root.addSubview(scroll)
                  scroll.addSubview(holder)
                  pin(holder, to: scroll)
                  holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
                }
                if late {
                  window.layoutIfNeeded()
                  spin(0.005)
                  put()
                }
                window.layoutIfNeeded()
                spin(0.005)
                window.layoutIfNeeded()
                let first = at(card, window)
                for _ in 0..<4 {
                  ask(card)
                  window.layoutIfNeeded()
                }
                results.append((first, at(card, window)))
                if let g = holder as? Root { counted = g.count }
                window.isHidden = true
              }
              all += 1
              let name = "depth \(depth) late \(late) preserves \(preserves) \(host)"
              most[name] = max(most[name] ?? 0, counted)
              let (u, l) = (results[0], results[1])
              var want = u.0
              if host == "fixed" { want.size.height = min(want.height, 844 - want.minY) }
              let wrongFirst = abs(l.0.height - want.height) > 0.7 || abs(l.0.minY - want.minY) > 0.7
              let wrongLater = abs(l.1.height - want.height) > 0.7
              if wrongFirst || wrongLater {
                bad[name, default: []].append(
                  "\(n(delta)): uikit \(f(u.0)) got \(f(l.0)) then \(f(l.1))")
              }
            }
          }
        }
      }
    }
    out("U1|all \(all) bad \(bad.values.map(\.count).reduce(0, +))")
    for (k, v) in bad.sorted(by: { $0.key < $1.key }) { out("U1|\(k)|\(v.count)|\(v.joined(separator: " // "))") }
    out("U1|most layouts \(most.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" })")
  }

  // Each pixel above the edge, for a card with the margins of what it is in.
  func testU1bPixels() {
    for host in ["fixed", "scroll"] {
      for preserves in [true, false] {
        var wrong: [String] = []
        var total = 0
        for pixels in stride(from: -150, through: 6, by: 3) {
          var results: [(CGRect, CGRect)] = []
          for kind in ["uikit", "layout"] {
            let (window, controller, edge) = screen()
            let root = controller.view!
            let scale = window.screen.scale
            let top = ((edge - freeHeight()) * scale).rounded() / scale + CGFloat(pixels) / scale
            let card = Card("words")
            card.preservesSuperviewLayoutMargins = preserves
            let holder: UIView = kind == "uikit" ? UIView() : Root(.vertical)
            if let g = holder as? Root {
              let p = LP(width: match, height: wrap)
              p.topMargin = Int32((top * scale).rounded())
              g.addView(W(card), p)
            } else {
              holder.addSubview(card)
              pin(card, to: holder, bottom: host == "scroll", top: top)
            }
            if host == "fixed" {
              holder.frame = root.bounds
              root.addSubview(holder)
            } else {
              let scroll = UIScrollView(frame: root.bounds)
              scroll.contentInsetAdjustmentBehavior = .never
              root.addSubview(scroll)
              scroll.addSubview(holder)
              pin(holder, to: scroll)
              holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
            }
            window.layoutIfNeeded()
            spin(0.005)
            window.layoutIfNeeded()
            let first = at(card, window)
            for _ in 0..<4 {
              ask(card)
              window.layoutIfNeeded()
            }
            results.append((first, at(card, window)))
            window.isHidden = true
          }
          total += 1
          var want = results[0].0
          if host == "fixed" { want.size.height = min(want.height, 844 - want.minY) }
          if abs(want.height - results[1].0.height) > 0.7 || abs(want.height - results[1].1.height) > 0.7 {
            wrong.append("\(pixels): \(n(want.height)) got \(n(results[1].0.height)) then \(n(results[1].1.height))")
          }
        }
        out("U1b|\(host) preserves \(preserves)|\(total) wrong \(wrong.count)|\(wrong.joined(separator: " // "))")
      }
    }
  }

  // A bar at the bottom that is as high as what is in it, and gets another card later.
  func testU2Bars() {
    for preserves in [false, true] {
      for change in ["none", "second", "replace", "thin"] {
        for words in ["words", String(repeating: "many words in it ", count: 8)] {
          var results: [String] = []
          for kind in ["uikit", "layout"] {
            let (window, controller, _) = screen()
            let root = controller.view!
            func make(_ s: String) -> Card {
              let c = Card(s)
              c.preservesSuperviewLayoutMargins = preserves
              return c
            }
            var cards = [make(words)]
            let bar: UIView = kind == "uikit" ? UIView() : Root(.vertical)
            func bars() {
              // Anew with the cards.
              if let g = bar as? Root {
                for c in cards where !c.isDescendant(of: g) { g.addView(W(c), LP(width: match, height: wrap)) }
                return
              }
              for v in bar.subviews { v.removeFromSuperview() }
              var before = bar.topAnchor
              for c in cards {
                bar.addSubview(c)
                c.translatesAutoresizingMaskIntoConstraints = false
                c.topAnchor.constraint(equalTo: before).isActive = true
                c.leadingAnchor.constraint(equalTo: bar.leadingAnchor).isActive = true
                c.trailingAnchor.constraint(equalTo: bar.trailingAnchor).isActive = true
                before = c.bottomAnchor
              }
              before.constraint(equalTo: bar.bottomAnchor).isActive = true
            }
            if change == "thin" {
              let v = UIView()
              v.heightAnchor.constraint(equalToConstant: 20).isActive = true
              if let g = bar as? Root {
                g.addView(W(v), LP(width: match, height: Int32(20 * g.pixelScale)))
              } else {
                bar.addSubview(v)
                pin(v, to: bar)
              }
            } else {
              bars()
            }
            root.addSubview(bar)
            bar.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
              bar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
              bar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
              bar.trailingAnchor.constraint(equalTo: root.trailingAnchor),
            ])
            if change != "none" {
              window.layoutIfNeeded()
              spin(0.01)
              switch change {
              case "second": cards.append(make("words"))
              case "replace", "thin":
                for v in bar.subviews { v.removeFromSuperview() }
                cards = [make(words)]
              default: break
              }
              bars()
            }
            window.layoutIfNeeded()
            spin(0.01)
            window.layoutIfNeeded()
            func say() -> String { f(at(bar, window)) + " " + cards.map { f(at($0, window)) }.joined(separator: " ") }
            let first = say()
            for _ in 0..<4 {
              for c in cards { ask(c) }
              window.layoutIfNeeded()
            }
            results.append("\(first) then \(say()) layouts \((bar as? Root)?.count ?? 0)")
            window.isHidden = true
          }
          let same = results[0].components(separatedBy: " layouts")[0] == results[1].components(separatedBy: " layouts")[0]
          out("U2|pres \(preserves) \(change) \(words.count)|\(same ? "same" : "DIFF")|uikit \(results[0])|got \(results[1])")
        }
      }
    }
  }

  // A card that is added in an animation.
  func testU3Animation() {
    for preserves in [false, true] {
      for shown in [true, false] {
        for delta in [CGFloat(-900), -700, -300, -20, 1, 30] {
          var results: [String] = []
          for kind in ["uikit", "layout"] {
            let (window, controller, edge) = screen()
            let root = controller.view!
            let h = freeHeight()
            let top = max(0, (edge - h + delta).rounded())
            let card = Card("words")
            card.preservesSuperviewLayoutMargins = preserves
            let holder: UIView = kind == "uikit" ? UIView() : Root(.vertical)
            holder.frame = root.bounds
            if shown {
              root.addSubview(holder)
              window.layoutIfNeeded()
              spin(0.01)
            }
            if let g = holder as? Root {
              let p = LP(width: match, height: wrap)
              p.topMargin = Int32(top * g.pixelScale)
              g.addView(W(card), p)
            } else {
              holder.addSubview(card)
              pin(card, to: holder, bottom: false, top: top)
            }
            if !shown { root.addSubview(holder) }
            UIView.animate(withDuration: 0.05) { window.layoutIfNeeded() }
            let first = f(at(card, window))
            spin(0.12)
            window.layoutIfNeeded()
            let second = f(at(card, window))
            for _ in 0..<4 {
              ask(card)
              window.layoutIfNeeded()
            }
            results.append("\(first) / \(second) / \(f(at(card, window))) layouts \((holder as? Root)?.count ?? 0)")
            window.isHidden = true
          }
          out("U3|pres \(preserves) shown \(shown) \(n(delta))|uikit \(results[0])|got \(results[1])")
        }
      }
    }
  }

  // A scroll view that moves, in the event the cards come in and later.
  func testU4Scrolling() {
    for behavior in [UIScrollView.ContentInsetAdjustmentBehavior.never, .automatic] {
      for sameEvent in [true, false] {
        for preserves in [false, true] {
          var line: [String] = []
          for kind in ["uikit", "layout"] {
            let (window, controller, _) = screen()
            let root = controller.view!
            let scroll = UIScrollView(frame: root.bounds)
            scroll.contentInsetAdjustmentBehavior = behavior
            root.addSubview(scroll)
            let cards = (0..<40).map { i -> Card in
              let c = Card("words \(i) that are in it")
              c.preservesSuperviewLayoutMargins = preserves
              return c
            }
            let holder: UIView = kind == "uikit" ? UIView() : Root(.vertical)
            if let g = holder as? Root {
              for c in cards { g.addView(W(c), LP(width: match, height: wrap)) }
            } else {
              var before = holder.topAnchor
              for c in cards {
                holder.addSubview(c)
                c.translatesAutoresizingMaskIntoConstraints = false
                c.topAnchor.constraint(equalTo: before).isActive = true
                c.leadingAnchor.constraint(equalTo: holder.leadingAnchor).isActive = true
                c.trailingAnchor.constraint(equalTo: holder.trailingAnchor).isActive = true
                before = c.bottomAnchor
              }
              before.constraint(equalTo: holder.bottomAnchor).isActive = true
            }
            scroll.addSubview(holder)
            pin(holder, to: scroll)
            holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
            let begin = CACurrentMediaTime()
            window.layoutIfNeeded()
            let firstCount = (holder as? Root)?.count ?? 0
            if !sameEvent { spin(0.02) }
            for i in 0..<200 {
              scroll.contentOffset.y = CGFloat(i * 7 % 900)
              window.layoutIfNeeded()
            }
            let ms = Int((CACurrentMediaTime() - begin) * 1000)
            let count = (holder as? Root)?.count ?? 0
            line.append(
              "\(kind) root \(firstCount)+\(count - firstCount) cards \(cards.map(\.count).reduce(0, +)) "
                + "h \(n(holder.bounds.height)) ms \(ms)")
            window.isHidden = true
          }
          out("U4|\(behavior.rawValue) same event \(sameEvent) pres \(preserves)|\(line.joined(separator: "|"))")
        }
      }
    }
  }

  // Cells with a layout in each.
  func testU5Cells() {
    for spins in [false, true] {
      var line: [String] = []
      for kind in ["uikit", "layout"] {
        let (window, controller, _) = screen()
        let root = controller.view!
        var roots: [Root] = []
        var made = 0
        let source = Source(300) { [weak self] content, row in
          guard let self = self else { return }
          if let old = content.subviews.first(where: { $0.tag == 7 }) {
            func label(_ v: UIView) -> UILabel? {
              (v as? Card)?.label ?? v.subviews.lazy.compactMap { label($0) }.first
            }
            label(old)?.text = String(repeating: "row \(row) ", count: row % 20 + 1)
            if old is Root, let c = label(old)?.superview { ask(c) }
            return
          }
          made += 1
          let card = Card(String(repeating: "row \(row) ", count: row % 20 + 1))
          let holder: UIView
          if kind == "uikit" {
            holder = UIView()
            holder.addSubview(card)
            self.pin(card, to: holder)
          } else {
            let g = Root(.vertical)
            g.addView(W(card), LP(width: match, height: wrap))
            roots.append(g)
            holder = g
          }
          holder.tag = 7
          content.addSubview(holder)
          self.pin(holder, to: content)
        }
        let table = UITableView(frame: root.bounds)
        table.dataSource = source
        table.estimatedRowHeight = 60
        root.addSubview(table)
        let begin = CACurrentMediaTime()
        window.layoutIfNeeded()
        let first = roots.map(\.count).reduce(0, +)
        var sum: CGFloat = 0
        for i in 0..<250 {
          table.contentOffset.y = CGFloat(i * 40)
          window.layoutIfNeeded()
          if spins { spin(0.001) }
          for c in table.visibleCells { sum += c.frame.height }
        }
        let ms = Int((CACurrentMediaTime() - begin) * 1000)
        line.append("\(kind) made \(made) layouts \(first)+\(roots.map(\.count).reduce(0, +) - first) sum \(n(sum)) ms \(ms)")
        withExtendedLifetime(source) { window.isHidden = true }
      }
      out("U5|spins \(spins)|\(line.joined(separator: "|"))")
    }
  }

  // An app that moves a view after the layout, as a header that stays at the top.
  func testU6MovedAfterwards() {
    for how in ["frame", "center", "transform", "onLayout", "size"] {
      for host in ["fixed", "scroll"] {
        for (from, to) in [(CGFloat(0), CGFloat(200)), (300, 0), (0, 800), (700, 790), (300, 400)] {
          let (window, controller, _) = screen()
          let root = controller.view!
          let card = Card("words")
          let limit = 3000
          var stopped = false
          func move(_ v: UIView) {
            switch how {
            case "center": v.center.y = to + v.bounds.height / 2
            case "transform": v.transform = CGAffineTransform(translationX: 0, y: to - from)
            case "size": v.bounds.size.height = 10
            default: v.frame.origin.y = to
            }
          }
          let p = LP(width: match, height: wrap)
          let group: HLinearLayout
          let count: () -> Int
          if how == "onLayout" {
            let g = OnLayoutRoot(.vertical)
            g.after = { g in
              if g.count > limit { stopped = true } else { move(inGroup(card)) }
            }
            count = { [unowned g] in g.count }
            group = g
          } else {
            let g = Root(.vertical)
            g.after = { g in
              if g.count > limit { stopped = true } else { move(inGroup(card)) }
            }
            count = { [unowned g] in g.count }
            group = g
          }
          p.topMargin = Int32(from * group.pixelScale)
          group.addView(W(card), p)
          if host == "fixed" {
            group.frame = root.bounds
            root.addSubview(group)
          } else {
            let scroll = UIScrollView(frame: root.bounds)
            scroll.contentInsetAdjustmentBehavior = .never
            root.addSubview(scroll)
            group.frame = CGRect(x: 0, y: 0, width: 390, height: 2000)
            scroll.contentSize = group.frame.size
            scroll.addSubview(group)
          }
          let begin = CACurrentMediaTime()
          window.layoutIfNeeded()
          let first = count()
          spin()
          let ms = Int((CACurrentMediaTime() - begin) * 1000)
          out(
            "U6|\(how) \(host) \(n(from))->\(n(to))|\(stopped ? "HUNG" : "ends") layouts \(first) then \(count()) "
              + "card \(f(at(card, window))) ms \(ms)")
          window.isHidden = true
        }
      }
    }
  }

  // A layout in a view of UIKit in a layout.
  func testU7RootsInRoots() {
    for depth in 1...3 {
      for delta in [CGFloat(-700), -90, -50, -10, 0, 0.34, 1, 10, 30] {
        for preserves in [false, true] {
          var results: [String] = []
          var heights: [CGFloat] = []
          for kind in ["uikit", "layout"] {
            let (window, controller, edge) = screen()
            let root = controller.view!
            let scale = window.screen.scale
            let top = max(0, ((edge - freeHeight() + delta) * scale).rounded() / scale)
            let card = Card("words")
            card.preservesSuperviewLayoutMargins = preserves
            var roots: [Root] = []
            let holder: UIView
            if kind == "uikit" {
              holder = UIView()
              var inner = holder
              for i in 0..<(depth * 2) {
                let next = UIView()
                inner.addSubview(next)
                pin(next, to: inner, bottom: i > 0, top: i == 0 ? top : 0)
                inner = next
              }
              inner.addSubview(card)
              pin(card, to: inner)
            } else {
              let g = Root(.vertical)
              roots.append(g)
              holder = g
              var inner = g
              for i in 0..<depth {
                let plain = UIView()
                let next = Root(.vertical)
                roots.append(next)
                plain.addSubview(next)
                pin(next, to: plain)
                let p = LP(width: match, height: wrap)
                if i == 0 { p.topMargin = Int32((top * scale).rounded()) }
                inner.addView(W(plain), p)
                inner = next
              }
              inner.addView(W(card), LP(width: match, height: wrap))
            }
            holder.frame = root.bounds
            root.addSubview(holder)
            window.layoutIfNeeded()
            let counts = roots.map(\.count)
            spin(0.01)
            window.layoutIfNeeded()
            let first = at(card, window)
            heights.append(min(first.height, 844 - first.minY))
            for _ in 0..<4 {
              ask(card)
              for r in roots.dropFirst().reversed() { if let p = r.superview { ask(p) } }
              window.layoutIfNeeded()
            }
            results.append("\(f(first)) then \(f(at(card, window))) layouts \(counts) later \(roots.map(\.count))")
            window.isHidden = true
          }
          let same = abs(heights[0] - heights[1]) < 0.7
          out("U7|depth \(depth) \(n(delta)) pres \(preserves)|\(same ? "same" : "DIFF")|uikit \(results[0])|got \(results[1])")
        }
      }
    }
  }

  // Something happens after one of the layouts for the safe area.
  func testU9Interrupted() {
    for delta in [CGFloat(0.34), 10] {
      for nth in 1...4 {
        for what in ["gone", "gone+up", "again", "other", "up", "offscreen", "rotate", "animate", "shrink", "invisible", "anchor"] {
          let (window, controller, edge) = screen()
          let root = controller.view!
          let scale = window.screen.scale
          let top = ((edge - freeHeight() + delta) * scale).rounded() / scale
          let card = Card("words")
          let (group, second) = (Root(.vertical), Root(.vertical))
          second.frame = CGRect(x: 0, y: 0, width: 390, height: 600)
          root.addSubview(second)
          let p = LP(width: match, height: wrap)
          p.topMargin = Int32((top * scale).rounded())
          let w = W(card)
          group.addView(w, p)
          group.frame = root.bounds
          root.addSubview(group)
          var later: [() -> Void] = []
          var place = top
          var isDone = false
          func up() {
            let q = LP(width: match, height: wrap)
            q.topMargin = Int32(300 * scale)
            w.layoutParams = q
            place = 300
          }
          group.after = { g in
            guard g.count == nth, !isDone else { return }
            isDone = true
            switch what {
            case "gone", "gone+up":
              w.visibility = .gone
              ask(card)
              later.append {
                if what == "gone+up" { up() }
                w.visibility = .visible
                ask(card)
              }
            case "invisible":
              w.visibility = .invisible
              ask(card)
              later.append {
                w.visibility = .visible
                ask(card)
              }
            case "again":
              w.removeFromSuperview()
              later.append { g.addView(w, p) }
            case "other":
              let q = LP(width: match, height: wrap)
              q.topMargin = Int32(300 * scale)
              second.addView(w, q)
              place = 300
            case "up": up()
            case "offscreen":
              g.removeFromSuperview()
              later.append { root.addSubview(g) }
            case "rotate": g.frame = CGRect(x: 0, y: 0, width: 300, height: 844)
            case "animate": UIView.animate(withDuration: 0.02) { ask(card); window.layoutIfNeeded() }
            case "shrink": g.frame.size.height = 400
            case "anchor":
              w.layer.anchorPoint = CGPoint(x: 0.2, y: 0.9)
              w.transform = CGAffineTransform(rotationAngle: 0.001)
              ask(card)
            default: break
            }
          }
          window.layoutIfNeeded()
          spin(0.01)
          let between = "\(f(at(card, window))) wrap \(n(w.bounds.height)) pending \(pendingReach(group))"
          for l in later { l() }
          window.layoutIfNeeded()
          spin(0.04)
          window.layoutIfNeeded()
          let first = at(card, window)
          let pending = pendingReach(group) + pendingReach(second)
          for _ in 0..<4 {
            ask(card)
            window.layoutIfNeeded()
          }
          let last = at(card, window)
          let same = abs(first.height - last.height) < 0.7 && abs(first.minY - last.minY) < 0.7
          let isIn = what == "shrink" || abs(first.minY - place) < 0.7
          out(
            "U9|+\(n(delta)) \(nth) \(what)|\(same && isIn && pending == 0 ? "ok" : "BAD") done \(isDone) "
              + "between \(between) first \(f(first)) last \(f(last)) pending \(pending) layouts \(group.count)")
          window.isHidden = true
        }
      }
    }
  }

  // How long the first layout of many takes.
  func testU10Cost() {
    for host in ["fixed", "scroll", "auto"] {
      for what in ["plain", "margins", "label"] {
        for many in [100, 1000] {
          for kind in ["uikit", "layout"] {
            var best = 1e9
            var count = 0
            for _ in 0..<(many == 1000 && kind == "uikit" ? 1 : 3) {
              let (window, controller, _) = screen()
              let root = controller.view!
              let views = (0..<many).map { i -> UIView in
                if what == "label" { return text("words \(i)") }
                let c = Card("words \(i)")
                c.preservesSuperviewLayoutMargins = what == "margins"
                return c
              }
              let holder: UIView = kind == "uikit" ? UIView() : Root(.vertical)
              if let g = holder as? Root {
                for v in views { g.addView(W(v), LP(width: match, height: wrap)) }
              } else {
                var before = holder.topAnchor
                var all: [NSLayoutConstraint] = []
                for v in views {
                  holder.addSubview(v)
                  v.translatesAutoresizingMaskIntoConstraints = false
                  all += [
                    v.topAnchor.constraint(equalTo: before),
                    v.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
                    v.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
                  ]
                  before = v.bottomAnchor
                }
                if host != "fixed" { all.append(before.constraint(equalTo: holder.bottomAnchor)) }
                NSLayoutConstraint.activate(all)
              }
              if host == "fixed" {
                holder.frame = root.bounds
                root.addSubview(holder)
              } else {
                let scroll = UIScrollView(frame: root.bounds)
                scroll.contentInsetAdjustmentBehavior = host == "scroll" ? .never : .automatic
                root.addSubview(scroll)
                scroll.addSubview(holder)
                pin(holder, to: scroll)
                holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
              }
              let begin = CACurrentMediaTime()
              window.layoutIfNeeded()
              best = min(best, CACurrentMediaTime() - begin)
              count = (holder as? Root)?.count ?? 0
              spin(0.005)
              window.isHidden = true
            }
            out("U10|\(host) \(what) \(many) \(kind)|ms \(Int(best * 1000)) layouts \(count)")
          }
        }
      }
    }
  }

  // Cards that come one at a time, each with a layout, in one event or in many.
  func testTrace() {
    for many in [22] {
      let (window, controller, _) = screen()
      let root = controller.view!
      let g = Root(.vertical)
      let scroll = UIScrollView(frame: root.bounds)
      scroll.contentInsetAdjustmentBehavior = .never
      root.addSubview(scroll)
      scroll.addSubview(g)
      pin(g, to: scroll)
      g.widthAnchor.constraint(equalToConstant: 390).isActive = true
      for i in 0..<many {
        if i == many - 2 { dbgOn = true; print("DBG ==== one") }
        if i == many - 1 { print("DBG ==== two") }
        g.addView(W(Card("words \(i)")), LP(width: match, height: wrap))
        window.layoutIfNeeded()
        spin(0.001)
      }
      dbgOn = false
      window.isHidden = true
    }
  }

  func testU11OneAtATime() {
    for spins in [false, true] {
      for host in ["fixed", "scroll"] {
        for many in [100, 300] {
          let (window, controller, _) = screen()
          let root = controller.view!
          let g = Root(.vertical)
          if host == "fixed" {
            g.frame = root.bounds
            root.addSubview(g)
          } else {
            let scroll = UIScrollView(frame: root.bounds)
            scroll.contentInsetAdjustmentBehavior = .never
            root.addSubview(scroll)
            scroll.addSubview(g)
            pin(g, to: scroll)
            g.widthAnchor.constraint(equalToConstant: 390).isActive = true
          }
          var time = 0.0
          for i in 0..<many {
            g.addView(W(Card("words \(i)")), LP(width: match, height: wrap))
            let begin = CACurrentMediaTime()
            window.layoutIfNeeded()
            time += CACurrentMediaTime() - begin
            if spins { spin(0.001) }
          }
          out("U11|\(host) \(many) spins \(spins)|ms \(Int(time * 1000)) layouts \(g.count)")
          window.isHidden = true
        }
      }
    }
  }

  // A card over the edge in a scroll view with others, and many that are all over it.
  func testU12CostAtTheEdge() {
    for (host, many) in [("scroll", 0), ("scroll", 60), ("scroll", 200), ("nested", 60), ("nested", 200), ("row", 200)] {
      for over in [CGFloat(1), 30] {
        for kind in ["uikit", "layout"] {
          var best = 1e9
          var line = ""
          for _ in 0..<2 {
            let (window, controller, edge) = screen()
            let root = controller.view!
            let scale = window.screen.scale
            let h = freeHeight()
            let last = Card("words")
            let high: CGFloat = 3
            let top = ((edge - h) * scale).rounded() / scale + over / scale
            let holder: UIView
            var counter: Root?
            let isUIKit = kind == "uikit"
            if host == "row" {
              let cards = (0..<many).map { _ in Card("w") } + [last]
              holder = isUIKit ? UIView() : Root(.vertical)
              if let g = holder as? Root {
                counter = g
                let frame = HFrameLayout()
                g.addView(frame, LP(width: match, height: match))
                for c in cards {
                  let p = HFrameLayout.LayoutParams(width: match, height: wrap)
                  p.topMargin = Int32((top * scale).rounded())
                  frame.addView(W(c), p)
                }
              } else {
                for c in cards {
                  holder.addSubview(c)
                  pin(c, to: holder, bottom: false, top: top)
                }
              }
            } else {
              let others = (0..<many).map { i -> UIView in
                let l = text("some words \(i)", lines: 0)
                l.font = .systemFont(ofSize: 2)
                return UIStackView(arrangedSubviews: [l])
              }
              let gap = top - CGFloat(many) * high
              if isUIKit {
                let inner = UIView()
                holder = host == "nested" ? UIView() : inner
                if host == "nested" {
                  holder.addSubview(inner)
                  pin(inner, to: holder, bottom: false)
                }
                var before = inner.topAnchor
                for v in others + [last] {
                  inner.addSubview(v)
                  v.translatesAutoresizingMaskIntoConstraints = false
                  v.topAnchor.constraint(equalTo: before, constant: v === last ? gap : 0).isActive = true
                  v.leadingAnchor.constraint(equalTo: inner.leadingAnchor).isActive = true
                  v.trailingAnchor.constraint(equalTo: inner.trailingAnchor).isActive = true
                  if v !== last { v.heightAnchor.constraint(equalToConstant: high).isActive = true }
                  before = v.bottomAnchor
                }
                before.constraint(equalTo: inner.bottomAnchor).isActive = true
              } else {
                let g = Root(.vertical)
                counter = g
                holder = g
                var inner: HLinearLayout = g
                if host == "nested" {
                  inner = HLinearLayout(.vertical)
                  g.addView(inner, LP(width: match, height: wrap))
                }
                for v in others { inner.addView(W(v), LP(width: match, height: Int32(high * scale))) }
                let p = LP(width: match, height: wrap)
                p.topMargin = Int32((gap * scale).rounded())
                inner.addView(W(last), p)
              }
            }
            if host == "scroll" {
              let scroll = UIScrollView(frame: root.bounds)
              scroll.contentInsetAdjustmentBehavior = .never
              root.addSubview(scroll)
              scroll.addSubview(holder)
              pin(holder, to: scroll)
              holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
            } else {
              holder.frame = root.bounds
              root.addSubview(holder)
            }
            let begin = CACurrentMediaTime()
            window.layoutIfNeeded()
            best = min(best, CACurrentMediaTime() - begin)
            line = "layouts \(counter?.count ?? 0) card \(last.count) \(f(at(last, window)))"
            window.isHidden = true
          }
          out("U12|\(host) \(many) +\(n(over))px \(kind)|ms \(Int(best * 1000)) \(line)")
        }
      }
    }
  }
}
