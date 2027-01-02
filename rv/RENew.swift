import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

/// Does something as it is measured.
private class ActingCard: UIView {
  static var acting: (() -> Void)?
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
  override func systemLayoutSizeFitting(
    _ s: CGSize, withHorizontalFittingPriority h: UILayoutPriority, verticalFittingPriority v: UILayoutPriority
  ) -> CGSize {
    let size = super.systemLayoutSizeFitting(
      s, withHorizontalFittingPriority: h, verticalFittingPriority: v)
    ActingCard.acting?()
    return size
  }
}

func crumb(_ t: String) { try? t.write(toFile: "/tmp/crumb.txt", atomically: false, encoding: .utf8) }

@MainActor
final class RENew: XCTestCase {
  // New cards that are asked for their size, hidden, moved and removed in any order.
  func testV1Leftovers() {
    for (mode, seeds) in [("safe", 2500), ("acting", 2500)] {
      var bad: [String: [String]] = [:]
      for seed in 0..<seeds {
        var state = UInt64(seed) &* 104_729 &+ 77
        func rand(_ most: Int) -> Int {
          state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
          return Int((state >> 33) % UInt64(most))
        }
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        window.layoutIfNeeded()
        let root = controller.view!
        let hasSafe = mode == "safe"
        if hasSafe {
          controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
        }
        let cards = (0..<4).map { ActingCard(String(repeating: "many words ", count: 1 + $0 * 4)) }
        let wraps = cards.map { HNativeView($0) }
        if !hasSafe {
          for c in cards { c.insetsLayoutMarginsFromSafeArea = false }
        }
        let groups = (0..<3).map { _ in HLinearLayout(.vertical) }
        // The last one is for in another.
        for g in groups.prefix(2) {
          g.frame = CGRect(x: 0, y: 0, width: 390, height: hasSafe ? 844 : 2000)
          root.addSubview(g)
          if hasSafe { g.setPadding(0, Int32(CGFloat(500 + rand(290)) * g.pixelScale), 0, 0) }
        }
        groups[2].frame = .zero
        var log: [String] = []
        func op(_ isInner: Bool) {
          let i = rand(4)
          let w = wraps[i]
          let g = groups[rand(3)]
          let k = groups.firstIndex { $0 === g }!
          let pre = isInner ? ">" : ""
          switch rand(isInner ? 5 : 15) {
          case 0, 1:
            log.append("\(pre)add w\(i) g\(k)")
            g.addView(w, LP(width: match, height: wrap))
          case 2:
            log.append("\(pre)w\(i) gone")
            w.visibility = .gone
          case 3:
            log.append("\(pre)w\(i) out")
            w.removeFromSuperview()
          case 4:
            log.append("\(pre)w\(i) visible")
            w.visibility = rand(4) == 0 ? .invisible : .visible
          case 5, 6:
            log.append("fits g\(k)")
            _ = g.sizeThatFits(CGSize(width: 390, height: 0))
          case 7:
            log.append("intrinsic g\(k)")
            _ = g.intrinsicContentSize
          case 8:
            log.append("g2 in g\(k)")
            if k < 2 { g.addView(groups[2], LP(width: match, height: wrap)) }
          case 9:
            log.append("layout")
            window.layoutIfNeeded()
          case 10:
            log.append("animate")
            UIView.animate(withDuration: 0.001) { window.layoutIfNeeded() }
          case 11:
            log.append("spin")
            RunLoop.current.run(until: Date())
          case 12:
            log.append("g\(k) out and in")
            if k < 2 {
              g.removeFromSuperview()
              if rand(2) == 0 { _ = g.sizeThatFits(CGSize(width: 390, height: 0)) }
              root.addSubview(g)
            }
          case 13:
            log.append("w\(i) anchor")
            w.layer.anchorPoint = CGPoint(x: 0.3, y: 0.8)
            cards[i].layer.anchorPoint = CGPoint(x: 0.1, y: 0.2)
          default:
            let j = rand(4)
            log.append("c\(j) in w\(i)")
            w.nativeView = cards[j]
          }
        }
        var isIn = false
        if mode == "acting" {
          ActingCard.acting = {
            if isIn || rand(5) != 0 { return }
            isIn = true
            op(true)
            isIn = false
          }
        }
        for _ in 0..<12 { op(false); crumb("\(mode) \(seed) \(log.joined(separator: ", "))") }; crumb("\(mode) \(seed) spins")
        ActingCard.acting = nil
        for _ in 0..<2 {
          RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.002))
          window.layoutIfNeeded()
        }
        var wrong: [String] = []
        func check(_ v: UIView, _ name: String) {
          if v.bounds.width > 2500 || v.bounds.height > 2500 { wrong.append("ROOM \(name) \(f(v.bounds))") }
        }
        for (i, c) in cards.enumerated() { check(c, "c\(i)") }
        for (i, w) in wraps.enumerated() {
          check(w, "w\(i)")
          if w.bounds.size == .zero && w.center != .zero {
            wrong.append("CENTER w\(i) \(n(w.center.x)),\(n(w.center.y)) in \(w.superview is HLinearLayout)")
          }
        }
        for (k, g) in groups.enumerated() where g.window != nil {
          var y = CGFloat(g.paddingTop) / g.pixelScale
          for v in g.subviews {
            guard let h = v as? HView, h.visibility != .gone else { continue }
            if abs(v.frame.minY - y) > 0.7 { wrong.append("PLACE in g\(k) \(f(v.frame)) want y \(n(y))") }
            if let w = v as? HNativeView, let c = w.nativeView {
              if c.frame.integral != w.bounds.integral { wrong.append("FRAME c \(f(c.frame)) in \(f(w.bounds))") }
            }
            y += v.frame.height
          }
          if pendingReach(g) != 0 { wrong.append("REACH g\(k)") }
        }
        let before = (cards as [UIView] + wraps).map { f($0.frame) }
        for _ in 0..<4 {
          for c in cards { c.requestLayoutAround() }
          window.layoutIfNeeded()
        }
        let after = (cards as [UIView] + wraps).map { f($0.frame) }
        if before != after { wrong.append("LATER \(zip(before, after).filter { $0 != $1 })") }
        if !wrong.isEmpty {
          let key = Set(wrong.map { $0.prefix { $0 != " " } }).sorted().joined(separator: "+")
          bad[key, default: []].append("seed \(seed): \(wrong.joined(separator: "; ")) AFTER \(log.joined(separator: ", "))")
        }
        window.isHidden = true
      }
      out("V1|\(mode)|seeds \(seeds) bad \(bad.values.map(\.count).reduce(0, +)) \(bad.mapValues(\.count))")
      let others = bad.filter { $0.key != "FRAME" }.values.flatMap { $0 }.compactMap { Int($0.dropFirst(5).prefix { $0 != ":" }) }.sorted()
      out("V1|\(mode)|seeds not only FRAME \(others.map(String.init).joined(separator: " "))")
      for (k, v) in bad.sorted(by: { $0.key < $1.key }) {
        for line in v.sorted(by: { $0.count < $1.count }).prefix(5) { out("V1|\(mode)|\(k)|\(line.prefix(1500))") }
      }
    }
  }

  // A new card whose size was asked for, which then goes to a layout where it is over the edge.
  func testV2AskedThenMoved() {
    for asked in [false, true] {
      for delta in [CGFloat(-700), -20, 1, 30] {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
        window.layoutIfNeeded()
        let root = controller.view!
        let edge = 844 - root.safeAreaInsets.bottom
        let groups = (0..<2).map { _ in HLinearLayout(.vertical) }
        for g in groups {
          g.frame = root.bounds
          root.addSubview(g)
        }
        window.layoutIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
        let w = HNativeView(ActingCard("words"))
        groups[0].addView(w, LP(width: match, height: wrap))
        if asked { _ = groups[0].sizeThatFits(CGSize(width: 390, height: 0)) }
        let p = LP(width: match, height: wrap)
        p.topMargin = Int32((edge - 36.3 + delta) * root.pixelScale)
        groups[1].addView(w, p)
        window.layoutIfNeeded()
        let first = f(w.frame)
        for _ in 0..<3 {
          w.requestLayout()
          window.layoutIfNeeded()
        }
        out("V2|asked \(asked) \(n(delta))|\(first) then \(f(w.frame))")
        window.isHidden = true
      }
    }
  }
}
