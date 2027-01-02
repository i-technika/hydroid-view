import UIKit
import XCTest

@testable import HydroidView

private typealias LP = HLinearLayout.LayoutParams
private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private class ZRoot: HLinearLayout {
  var count = 0
  var depth = 0
  var deepest = 0
  var limit = 3000
  var hung = false
  var after: ((ZRoot) -> Void)?
  override func layoutSubviews() {
    count += 1
    depth += 1
    deepest = max(deepest, depth)
    defer { depth -= 1 }
    if count > limit {
      hung = true
      return
    }
    super.layoutSubviews()
    after?(self)
  }
}

/// Asks for another layout as an app may, where its safe area or its size changes.
private class Asking: UIView {
  var how = ""
  var times = 0
  private func ask(_ which: String) {
    if how != which { return }
    times += 1
    requestLayoutAround()
  }
  override func safeAreaInsetsDidChange() {
    super.safeAreaInsetsDidChange()
    ask("safe")
  }
  override func layoutMarginsDidChange() {
    super.layoutMarginsDidChange()
    ask("margins")
  }
  override func layoutSubviews() {
    super.layoutSubviews()
    ask("layout")
  }
}

private class Plain: UIView {}

private struct Rand {
  var s: UInt64
  mutating func next(_ n: Int) -> Int {
    s = s &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
    return Int((s >> 33) % UInt64(n))
  }
}

@available(iOS 16, *)
@MainActor
final class RZ: XCTestCase {
  private func screen() -> (UIWindow, UIViewController) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    return (window, controller)
  }
  private func spin(_ seconds: TimeInterval = 0.02) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }
  private func fill(_ card: UIView, _ string: String = "words") {
    let label = UILabel()
    label.text = string
    label.numberOfLines = 0
    label.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(label)
    let guide = card.layoutMarginsGuide
    NSLayoutConstraint.activate([
      label.topAnchor.constraint(equalTo: guide.topAnchor),
      label.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
      label.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
      label.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
    ])
  }
  private func card(_ string: String = "words") -> UIView {
    let card = UIView()
    fill(card, string)
    return card
  }
  private func full(_ height: Int32 = wrap) -> LP { LP(width: match, height: height) }
  private func px(_ v: UIView, _ points: CGFloat) -> Int32 {
    Int32((points * v.traitCollection.displayScale).rounded())
  }
  private func kind(_ name: String) -> UIView {
    switch name {
    case "text":
      let t = UITextView()
      t.isScrollEnabled = false
      t.text = "words words"
      return t
    case "list":
      var c = UIListContentConfiguration.cell()
      c.text = "words"
      return UIListContentView(configuration: c)
    case "plain": return Plain(frame: CGRect(x: 0, y: 0, width: 50, height: 50))
    case "label":
      let l = UILabel()
      l.text = "words"
      return l
    case "stack":
      let l = UILabel()
      l.text = "words"
      return UIStackView(arrangedSubviews: [l])
    case "control":
      let c = UIControl()
      fill(c)
      return c
    default: return card()
    }
  }

  // Which views stay new after a layout, as they are shown again or go elsewhere with their group.
  func testZ1StaysNew() {
    for name in ["card", "text", "list", "plain", "label", "stack"] {
      for how in ["none", "wrapper gone", "group gone", "group gone 2", "group readded", "group to other"] {
        let (window, controller) = screen()
        let root = ZRoot(.vertical)
        root.frame = controller.view.bounds
        controller.view.addSubview(root)
        let (group, inner, other) = (
          HLinearLayout(.vertical), HLinearLayout(.vertical), HLinearLayout(.vertical)
        )
        let space = HView()
        let p = full(px(root, 300))
        root.addView(space, p)
        root.addView(other, full())
        root.addView(group, full())
        group.addView(inner, full())
        let view = kind(name)
        inner.addView(view, full())
        window.layoutIfNeeded()
        spin()
        let before = root.node.newViews.count
        switch how {
        case "wrapper gone":
          view.wrapper.visibility = .gone
          window.layoutIfNeeded()
          view.wrapper.visibility = .visible
        case "group gone":
          inner.visibility = .gone
          window.layoutIfNeeded()
          inner.visibility = .visible
        case "group gone 2":
          group.visibility = .gone
          window.layoutIfNeeded()
          group.visibility = .visible
        case "group readded":
          group.removeFromSuperview()
          window.layoutIfNeeded()
          root.addView(group, full())
        case "group to other":
          group.removeFromSuperview()
          window.layoutIfNeeded()
          other.addView(group, full())
        default: break
        }
        var news: [Int] = []
        for _ in 0..<4 {
          window.layoutIfNeeded()
          spin()
          news.append(root.node.newViews.count)
          root.requestLayout()
        }
        out("Z1|\(name) \(how)|before \(before) after \(news)")
        window.isHidden = true
      }
    }
  }

  // The limits with a view that stays new in the layout.
  func testZ2Limits() {
    for stale in ["no", "card", "text"] {
      for (from, tops) in [
        (0, [200, 37]), (300, [0, 337]), (0, [800, 37]), (700, [790, 737]), (0, [200]), (700, [790]),
      ] as [(CGFloat, [CGFloat])] {
        for preserves in [false, true] {
          for readded in [false, true] where stale != "no" || !readded {
            let (window, controller) = screen()
            let root = ZRoot(.vertical)
            root.frame = controller.view.bounds
            controller.view.addSubview(root)
            let frame = HFrameLayout()
            root.addView(frame, full(match))
            if stale != "no" {
              let page = HLinearLayout(.vertical)
              let inner = HLinearLayout(.vertical)
              page.addView(inner, full())
              let view = kind(stale)
              inner.addView(view, full())
              let fp = HFrameLayout.LayoutParams(width: match, height: wrap)
              fp.topMargin = px(root, 400)
              frame.addView(page, fp)
              window.layoutIfNeeded()
              spin()
              if readded {
                page.removeFromSuperview()
                window.layoutIfNeeded()
                frame.addView(page, fp)
              } else {
                page.visibility = .gone
                window.layoutIfNeeded()
                page.visibility = .visible
              }
              window.layoutIfNeeded()
              spin()
            }
            let new = card()
            new.preservesSuperviewLayoutMargins = preserves
            let fp = HFrameLayout.LayoutParams(width: match, height: wrap)
            fp.topMargin = px(root, from)
            frame.addView(new, fp)
            root.after = { r in new.wrapper.frame.origin.y = tops[r.count % tops.count] }
            root.count = 0
            window.layoutIfNeeded()
            let first = root.count
            spin()
            window.layoutIfNeeded()
            out(
              "Z2|stale \(stale) readded \(readded) pres \(preserves) \(n(from))->\(tops)|"
                + "\(root.hung ? "HUNG" : "ends") layouts \(first)+\(root.count - first) new "
                + "\(root.node.newViews.count) height \(n(new.bounds.height))")
            window.isHidden = true
          }
        }
      }
    }
  }

  // No app moves anything here: cards that come to the edge, with a page that was shown again.
  func testZ3Edge() {
    for stale in [false, true] {
      for host in ["fixed", "scroll", "bottom", "center"] {
        var (hung, most, wrong, all) = (0, 0, 0, 0)
        var lines: [String] = []
        for seed in 0..<60 {
          var r = Rand(s: UInt64(seed + 1))
          let (window, controller) = screen()
          let root = ZRoot(.vertical)
          if host == "scroll" {
            let scroll = UIScrollView(frame: controller.view.bounds)
            scroll.contentInsetAdjustmentBehavior = .never
            controller.view.addSubview(scroll)
            root.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(root)
            NSLayoutConstraint.activate([
              root.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
              root.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
              root.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
              root.widthAnchor.constraint(equalToConstant: 400),
            ])
          } else {
            root.frame = controller.view.bounds
            controller.view.addSubview(root)
          }
          if host == "bottom" { root.gravity = .bottom }
          if host == "center" { root.gravity = .centerVertical }
          let page = HLinearLayout(.vertical)
          let inner = HLinearLayout(.vertical)
          page.addView(inner, full())
          inner.addView(kind("text"), full())
          if host == "bottom" || host == "center" { root.addView(page, full()) }
          let space = HView()
          let height = host == "bottom" ? r.next(40) : 560 + r.next(200)
          root.addView(space, full(px(root, CGFloat(height)) + Int32(r.next(3))))
          if host == "fixed" || host == "scroll" { root.insertView(page, at: 0, full()) }
          window.layoutIfNeeded()
          spin(0.005)
          if stale {
            page.visibility = .gone
            window.layoutIfNeeded()
            page.visibility = .visible
            window.layoutIfNeeded()
            spin(0.005)
          }
          var cards: [UIView] = []
          root.count = 0
          root.limit = 1500
          var worst = 0
          for _ in 0..<(2 + r.next(4)) {
            let new = card(String(repeating: "words ", count: 1 + r.next(20)))
            new.preservesSuperviewLayoutMargins = r.next(2) == 0
            cards.append(new)
            root.addView(new, full())
            if r.next(2) == 0 {
              root.count = 0
              window.layoutIfNeeded()
              worst = max(worst, root.count)
            }
          }
          root.count = 0
          window.layoutIfNeeded()
          worst = max(worst, root.count)
          spin(0.005)
          window.layoutIfNeeded()
          all += 1
          if root.hung { hung += 1 }
          most = max(most, worst)
          let heights = cards.map { $0.bounds.height }
          root.hung = false
          for _ in 0..<3 {
            for c in cards { c.requestLayoutAround() }
            root.count = 0
            window.layoutIfNeeded()
          }
          let later = cards.map { $0.bounds.height }
          if zip(heights, later).contains(where: { abs($0 - $1) > 0.5 }) {
            wrong += 1
            lines.append("seed \(seed) \(heights.map { n($0) }) later \(later.map { n($0) })")
          }
          window.isHidden = true
        }
        out("Z3|\(host) stale \(stale)|all \(all) HUNG \(hung) most layouts \(most) other height later \(wrong)")
        for l in lines.prefix(4) { out("Z3|\(host) stale \(stale)|- \(l)") }
      }
    }
  }

  // Shown again after the safe area has changed, also in an animation, and by an HGroup.
  func testZ4Shown() {
    for what in ["wrapper", "group", "helper"] {
      for change in ["insets", "place", "none"] {
        for animated in [false, true] {
          for name in ["card", "list", "control"] {
            let (window, controller) = screen()
            let root = ZRoot(.vertical)
            root.frame = controller.view.bounds
            controller.view.addSubview(root)
            let layout = HConstraintLayout()
            let space = HView()
            let p = full(px(root, 300))
            root.addView(space, p)
            root.addView(layout, full())
            let (page, view) = (HLinearLayout(.vertical), kind(name))
            page.viewId = HView.generateViewId()
            page.addView(view, full())
            layout.addView(page, HConstraintLayout.LayoutParams(width: match, height: wrap))
            let helper = HGroup()
            layout.addView(helper, HConstraintLayout.LayoutParams(width: wrap, height: wrap))
            helper.referencedIds = [page.viewId]
            let edge = 900 - controller.view.safeAreaInsets.bottom
            window.layoutIfNeeded()
            let plain = view.bounds.height
            if change == "insets" {
              p.height = px(root, edge - plain - 10)
              space.layoutParams = p
              window.layoutIfNeeded()
            }
            spin()
            func set(_ v: HVisibility) {
              switch what {
              case "wrapper": view.wrapper.visibility = v
              case "group": page.visibility = v
              default: helper.visibility = v
              }
            }
            set(.gone)
            window.layoutIfNeeded()
            spin()
            if change == "insets" { controller.additionalSafeAreaInsets.bottom = 70 }
            if change == "place" {
              p.height = px(root, edge - plain + 1)
              space.layoutParams = p
            }
            window.layoutIfNeeded()
            spin()
            set(.visible)
            if animated {
              UIView.animate(withDuration: 0.01) { window.layoutIfNeeded() }
            } else {
              window.layoutIfNeeded()
            }
            spin(0.05)
            window.layoutIfNeeded()
            let first = view.bounds.height
            for _ in 0..<3 {
              view.requestLayoutAround()
              window.layoutIfNeeded()
            }
            spin()
            let last = view.bounds.height
            out(
              "Z4|\(what) \(change) animated \(animated) \(name)|\(abs(first - last) < 0.5 ? "ok" : "WRONG") "
                + "plain \(n(plain)) shown \(n(first)) later \(n(last))")
            window.isHidden = true
          }
        }
      }
    }
  }

  // Views that ask for a layout as UIKit tells them of a change.
  func testZ5Asking() {
    for how in ["", "safe", "margins", "layout"] {
      for count in [1, 10, 60] {
        for (host, preserves) in [("fixed", false), ("fixed", true), ("scroll", false), ("scroll", true)] {
          let (window, controller) = screen()
          let root = ZRoot(.vertical)
          root.limit = 1000
          let scroll = UIScrollView(frame: controller.view.bounds)
          scroll.contentInsetAdjustmentBehavior = .never
          if host == "scroll" {
            controller.view.addSubview(scroll)
            root.frame = CGRect(x: 0, y: 0, width: 400, height: 5000)
            scroll.addSubview(root)
            scroll.contentSize = root.frame.size
          } else {
            root.frame = controller.view.bounds
            controller.view.addSubview(root)
          }
          root.addView(HView(), full(px(root, 700)))
          var views: [Asking] = []
          let row = HFrameLayout()
          root.addView(row, full())
          for i in 0..<count {
            let v = Asking()
            v.how = how
            v.preservesSuperviewLayoutMargins = preserves
            fill(v)
            let fp = HFrameLayout.LayoutParams(width: match, height: wrap)
            fp.topMargin = px(root, CGFloat(i * 3))
            row.addView(v, fp)
            views.append(v)
          }
          window.layoutIfNeeded()
          let first = root.count
          spin()
          window.layoutIfNeeded()
          // All move at once, and have another safe area.
          root.count = 0
          (root.content(at: 0) as? HView)?.layoutParams = full(px(root, 830))
          row.addView(card())
          window.layoutIfNeeded()
          spin()
          out(
            "Z5|\(how.isEmpty ? "none" : how) \(count) \(host) pres \(preserves)|\(root.hung ? "HUNG" : "ends") "
              + "layouts \(first) then \(root.count) deepest \(root.deepest) asked \(views.map { $0.times }.reduce(0, +))")
          window.isHidden = true
        }
      }
    }
  }

  // The size a view came with, as it is shown again or goes elsewhere with its group.
  func testZ6Sizes() {
    let kinds: [(String, () -> UIView)] = [
      ("plain", { UIView(frame: CGRect(x: 0, y: 0, width: 50, height: 50)) }),
      ("own class", { Plain(frame: CGRect(x: 0, y: 0, width: 50, height: 50)) }),
      ("image", { UIImageView(frame: CGRect(x: 0, y: 0, width: 50, height: 50)) }),
      ("scroll", { UIScrollView(frame: CGRect(x: 0, y: 0, width: 50, height: 50)) }),
      ("table", { UITableView(frame: CGRect(x: 0, y: 0, width: 50, height: 50)) }),
      ("picker", { UIPickerView() }), ("date", { UIDatePicker() }), ("search", { UISearchBar() }),
      ("toolbar", { UIToolbar() }), ("navigation", { UINavigationBar() }), ("tab", { UITabBar() }),
      ("progress", { UIProgressView() }), ("slider", { UISlider() }), ("switch", { UISwitch() }),
      ("segments", { UISegmentedControl(items: ["a", "b"]) }), ("page", { UIPageControl() }),
      ("activity", { UIActivityIndicatorView(style: .large) }), ("field", { UITextField() }),
      ("effect", { UIVisualEffectView(effect: UIBlurEffect(style: .light)) }),
      ("text", { self.kind("text") }), ("list", { self.kind("list") }), ("card", { self.card() }),
      (
        "collection",
        {
          UICollectionView(
            frame: CGRect(x: 0, y: 0, width: 50, height: 50),
            collectionViewLayout: UICollectionViewFlowLayout())
        }
      ),
    ]
    for (name, make) in kinds {
      for how in ["wrapper", "group", "readded"] {
        for touch in ["no", "params", "bounds", "transform"] {
          let (window, controller) = screen()
          let root = ZRoot(.vertical)
          root.frame = controller.view.bounds
          controller.view.addSubview(root)
          root.addView(HView(), full(px(root, 300)))
          let (page, view) = (HLinearLayout(.vertical), make())
          root.addView(page, full())
          page.addView(view, LP(width: wrap, height: wrap))
          window.layoutIfNeeded()
          spin(0.005)
          let before = view.bounds.size
          if touch == "bounds" { view.bounds.size = CGSize(width: 90, height: 90) }
          if touch == "transform" { view.transform = CGAffineTransform(scaleX: 2, y: 2) }
          if touch == "params" {
            view.wrapper.layoutParams = LP(width: 200, height: 200)
            window.layoutIfNeeded()
          }
          switch how {
          case "wrapper":
            view.wrapper.visibility = .gone
            window.layoutIfNeeded()
            view.wrapper.visibility = .visible
          case "group":
            page.visibility = .gone
            window.layoutIfNeeded()
            page.visibility = .visible
          default:
            page.removeFromSuperview()
            window.layoutIfNeeded()
            root.addView(page, full())
          }
          window.layoutIfNeeded()
          if touch == "params" { view.wrapper.layoutParams = LP(width: wrap, height: wrap) }
          view.requestLayoutAround()
          window.layoutIfNeeded()
          spin(0.005)
          let after = view.bounds.size
          if abs(before.width - after.width) > 0.5 || abs(before.height - after.height) > 0.5 {
            out(
              "Z6|\(name) \(how) \(touch)|DIFFERS \(n(before.width))x\(n(before.height)) -> "
                + "\(n(after.width))x\(n(after.height))")
          }
          window.isHidden = true
        }
      }
    }
    out("Z6|done")
  }

  // Events one after the other, and then the same layout made anew.
  func testZ7Events() {
    for host in ["fixed", "scroll"] {
      var (hung, wrong, later, all, most) = (0, 0, 0, 0, 0)
      for seed in 0..<400 {
        var r = Rand(s: UInt64(seed * 7 + 3))
        let (window, controller) = screen()
        func make() -> (ZRoot, UIView) {
          let root = ZRoot(.vertical)
          root.limit = 1000
          if host == "scroll" {
            let scroll = UIScrollView(frame: controller.view.bounds)
            scroll.contentInsetAdjustmentBehavior = .never
            controller.view.addSubview(scroll)
            root.translatesAutoresizingMaskIntoConstraints = false
            scroll.addSubview(root)
            NSLayoutConstraint.activate([
              root.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
              root.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
              root.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
              root.widthAnchor.constraint(equalToConstant: 400),
            ])
            return (root, scroll)
          }
          root.frame = controller.view.bounds
          controller.view.addSubview(root)
          return (root, root)
        }
        let (root, outer) = make()
        let space = HView()
        var top = 500 + r.next(320)
        let p = full(px(root, CGFloat(top)))
        root.addView(space, p)
        struct Item {
          var page: HLinearLayout
          var view: UIView
          var text: String
          var preserves: Bool
          var gone = false
        }
        var items: [Item] = []
        var ops: [String] = []
        func addOne() {
          let text = String(repeating: "words ", count: 1 + r.next(16))
          let (page, view) = (HLinearLayout(.vertical), card(text))
          let preserves = r.next(3) == 0
          view.preservesSuperviewLayoutMargins = preserves
          page.addView(view, full())
          root.addView(page, full())
          items.append(Item(page: page, view: view, text: text, preserves: preserves))
        }
        addOne()
        for _ in 0..<(4 + r.next(8)) {
          switch r.next(9) {
          case 0, 1:
            addOne()
            ops.append("add")
          case 2:
            top = 500 + r.next(320)
            p.height = px(root, CGFloat(top))
            space.layoutParams = p
            ops.append("top \(top)")
          case 3:
            let i = r.next(items.count)
            items[i].gone.toggle()
            items[i].page.visibility = items[i].gone ? .gone : .visible
            ops.append("\(items[i].gone ? "hide" : "show") \(i)")
          case 4:
            let i = r.next(items.count)
            items[i].page.removeFromSuperview()
            if r.next(2) == 0 { window.layoutIfNeeded() }
            let item = items.remove(at: i)
            items.append(item)
            root.addView(item.page, full())
            ops.append("move \(i)")
          case 5:
            outer.removeFromSuperview()
            if r.next(2) == 0 { spin(0.002) }
            controller.view.addSubview(outer)
            ops.append("leave")
          case 6:
            root.requestLayout()
            ops.append("ask")
          default:
            root.count = 0
            window.layoutIfNeeded()
            most = max(most, root.count)
            if r.next(2) == 0 { spin(0.002) }
            ops.append("layout")
          }
        }
        // A new one has those there looked at again.
        addOne()
        root.count = 0
        window.layoutIfNeeded()
        most = max(most, root.count)
        spin(0.004)
        window.layoutIfNeeded()
        let heights = items.map { $0.gone ? 0 : $0.view.bounds.height }
        if root.hung { hung += 1 }
        for _ in 0..<3 {
          for item in items where !item.gone { item.view.requestLayoutAround() }
          root.count = 0
          window.layoutIfNeeded()
        }
        let asked = items.map { $0.gone ? 0 : $0.view.bounds.height }
        outer.removeFromSuperview()
        let (fresh, _) = make()
        fresh.addView(HView(), full(px(fresh, CGFloat(top))))
        var views: [UIView] = []
        for item in items {
          let (page, view) = (HLinearLayout(.vertical), card(item.text))
          view.preservesSuperviewLayoutMargins = item.preserves
          page.addView(view, full())
          page.visibility = item.gone ? .gone : .visible
          fresh.addView(page, full())
          views.append(view)
        }
        window.layoutIfNeeded()
        spin(0.004)
        window.layoutIfNeeded()
        let want = zip(items, views).map { $0.gone ? 0 : $1.bounds.height }
        all += 1
        let isWrong = zip(heights, want).contains { abs($0 - $1) > 0.5 }
        let isLater = zip(heights, asked).contains { abs($0 - $1) > 0.5 }
        if isWrong { wrong += 1 }
        if isLater { later += 1 }
        if isWrong || isLater || root.hung {
          out(
            "Z7-|\(host) \(seed)|\(isWrong ? "fresh" : "") \(isLater ? "later" : "")|got \(heights.map { n($0) }) "
              + "asked \(asked.map { n($0) }) fresh \(want.map { n($0) })|\(ops.joined(separator: ", "))")
        }
        window.isHidden = true
      }
      out("Z7|\(host)|all \(all) HUNG \(hung) other than fresh \(wrong) other later \(later) most layouts \(most)")
    }
  }

  // Cards that are added one by one below each other in a scroll view.
  func testZ8Time() {
    for round in 1...2 {
      let (window, controller) = screen()
      let scroll = UIScrollView(frame: controller.view.bounds)
      scroll.contentInsetAdjustmentBehavior = .never
      controller.view.addSubview(scroll)
      let root = ZRoot(.vertical)
      root.limit = 100000
      root.translatesAutoresizingMaskIntoConstraints = false
      scroll.addSubview(root)
      NSLayoutConstraint.activate([
        root.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
        root.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
        root.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
        root.widthAnchor.constraint(equalToConstant: 400),
      ])
      var time = 0.0
      for i in 0..<100 {
        root.addView(card("words \(i)"), full())
        let begin = CACurrentMediaTime()
        window.layoutIfNeeded()
        time += CACurrentMediaTime() - begin
        spin(0.001)
      }
      out("Z8|100 cards, round \(round)|ms \(Int(time * 1000)) layouts \(root.count)")
      window.isHidden = true
    }
  }
}
