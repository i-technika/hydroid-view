import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

/// A card with a label within its margins. It lets go of the safe area after many layouts, as it would
/// never end.
private class GuardedCard: UIView {
  var count = 0
  var isHung = false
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
    if count > 2000 && !isHung {
      isHung = true
      insetsLayoutMarginsFromSafeArea = false
    }
    super.layoutSubviews()
  }
}

/// How deep the layouts of one view are in each other.
private class DeepRoot: HLinearLayout {
  var depth = 0
  var most = 0
  var count = 0
  var stop: (() -> Void)?
  override func layoutSubviews() {
    depth += 1
    count += 1
    most = max(most, depth)
    if count == 4000 { stop?() }
    super.layoutSubviews()
    depth -= 1
  }
}

private class OneCell: UITableViewCell {}
private class Source: NSObject, UITableViewDataSource {
  let fill: (UIView) -> Void
  init(_ fill: @escaping (UIView) -> Void) { self.fill = fill }
  func tableView(_ t: UITableView, numberOfRowsInSection s: Int) -> Int { 1 }
  func tableView(_ t: UITableView, cellForRowAt i: IndexPath) -> UITableViewCell {
    let cell = UITableViewCell()
    fill(cell.contentView)
    return cell
  }
}

@MainActor
final class RCCommon: XCTestCase {
  private func spin(_ seconds: TimeInterval = 0.05) {
    RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
  }

  private func screen(_ width: CGFloat = 390, bottom: CGFloat = 40, bar: Bool = false) -> (
    UIWindow, UIViewController
  ) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: width, height: 844))
    let controller = UIViewController()
    window.rootViewController = bar ? UINavigationController(rootViewController: controller) : controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 0, bottom: bottom, right: 0)
    window.layoutIfNeeded()
    return (window, controller)
  }

  private func pin(_ v: UIView, to other: UIView) {
    v.translatesAutoresizingMaskIntoConstraints = false
    v.superview!.addConstraints([
      v.topAnchor.constraint(equalTo: other.topAnchor),
      v.bottomAnchor.constraint(equalTo: other.bottomAnchor),
      v.leadingAnchor.constraint(equalTo: other.leadingAnchor),
      v.trailingAnchor.constraint(equalTo: other.trailingAnchor),
    ])
  }

  // A card that is higher for the safe area and so reaches further into it, where nothing limits it.
  func testS1GrowsIntoTheSafeArea() {
    for host in ["fixed", "tall", "scroll never", "scroll auto", "cell"] {
      for over in [CGFloat(-10), -3, -1, 0, 1, 2, 10, 30] {
        for kind in ["uikit", "layout"] {
          let (window, controller) = screen()
          let root = controller.view!
          let edge = 844 - root.safeAreaInsets.bottom
          let card = GuardedCard("words")
          let free = GuardedCard("words")
          free.insetsLayoutMarginsFromSafeArea = false
          let h = free.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
          let start = host == "scroll auto" || host == "cell" ? root.safeAreaInsets.top : 0
          let scale = window.screen.scale
          let top = ((edge - h - start) * scale).rounded() / scale + over / scale
          let holder: UIView
          var group: DeepRoot?
          if kind == "uikit" {
            holder = UIView()
            holder.addSubview(card)
            card.translatesAutoresizingMaskIntoConstraints = false
            var all = [
              card.topAnchor.constraint(equalTo: holder.topAnchor, constant: top),
              card.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
              card.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            ]
            if host != "fixed" && host != "tall" {
              all.append(card.bottomAnchor.constraint(equalTo: holder.bottomAnchor))
            }
            NSLayoutConstraint.activate(all)
          } else {
            let g = DeepRoot(.vertical)
            let params = LP(width: match, height: wrap)
            params.topMargin = Int32((top * scale).rounded())
            g.addView(W(card), params)
            group = g
            holder = g
          }
          let begin = Date()
          var source: Source?
          switch host {
          case "fixed":
            holder.frame = root.bounds
            root.addSubview(holder)
          case "tall":
            holder.frame = CGRect(x: 0, y: 0, width: 390, height: 3000)
            root.addSubview(holder)
          case "cell":
            source = Source { [weak self] content in
              content.addSubview(holder)
              self?.pin(holder, to: content)
            }
            let table = UITableView(frame: root.bounds)
            table.dataSource = source
            root.addSubview(table)
          default:
            let scroll = UIScrollView(frame: root.bounds)
            scroll.contentInsetAdjustmentBehavior = host == "scroll never" ? .never : .automatic
            root.addSubview(scroll)
            scroll.addSubview(holder)
            pin(holder, to: scroll)
            holder.widthAnchor.constraint(equalToConstant: 390).isActive = true
          }
          window.layoutIfNeeded()
          let once = card.convert(card.bounds, to: window)
          spin()
          window.layoutIfNeeded()
          let twice = card.convert(card.bounds, to: window)
          let hung = card.isHung || (group?.count ?? 0) >= 4000
          let ms = Int(Date().timeIntervalSince(begin) * 1000)
          out(
            "S1|\(host) +\(n(over))px \(kind)|\(hung ? "HUNG" : "ends") card \(f(once)) then \(f(twice)) "
              + "safe \(n(card.safeAreaInsets.bottom)) of \(n(844 - edge)) free h \(n(h)) layouts \(card.count) "
              + "root \(group?.count ?? 0) deep \(group?.most ?? 0) ms \(ms)")
          withExtendedLifetime(source) { window.isHidden = true }
        }
      }
    }
  }

  // Constraints that have the width go by the height, with a card that is new, so that the layout of
  // what is around it is called in that of the group.
  func testS2DepthOfLayouts() {
    for factor in [CGFloat(0.5), 1, 1.5, 3] {
      for asks in [false, true] {
        for at in [CGFloat(100), 640] {
          let (window, controller) = screen()
          let root = controller.view!
          let group = DeepRoot(.vertical)
          var cards: [GuardedCard] = []
          for i in 0..<3 {
            let card = GuardedCard(String(repeating: "many words in it ", count: 4 + i * 3))
            cards.append(card)
            group.addView(W(card), LP(width: match, height: wrap))
          }
          root.addSubview(group)
          group.translatesAutoresizingMaskIntoConstraints = false
          let width = group.widthAnchor.constraint(
            equalTo: group.heightAnchor, multiplier: factor, constant: 20)
          group.stop = { width.isActive = false }
          NSLayoutConstraint.activate([
            group.topAnchor.constraint(equalTo: root.topAnchor, constant: at),
            group.leadingAnchor.constraint(equalTo: root.leadingAnchor), width,
          ])
          window.layoutIfNeeded()
          if asks { for c in cards { ask(c) } }
          spin()
          window.layoutIfNeeded()
          let hung = group.count >= 4000 || cards.contains { $0.isHung }
          out(
            "S2|x\(n(factor)) at \(n(at)) asks \(asks)|\(hung ? "HUNG" : "ends") \(f(group.frame)) "
              + "layouts \(group.count) deep \(group.most)")
          window.isHidden = true
        }
      }
    }
  }

  // The same with many others around it, which are measured again for each pixel.
  func testS3Cost() {
    for many in [0, 20, 60] {
      for over in [CGFloat(-1), 1, 50] {
        for kind in ["uikit", "layout"] {
          for round in 0..<2 {
            let (window, controller) = screen()
            let root = controller.view!
            let edge = 844 - root.safeAreaInsets.bottom
            let scale = window.screen.scale
            let free = GuardedCard("words")
            free.insetsLayoutMarginsFromSafeArea = false
            let h = free.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
            let last = GuardedCard("words")
            let tops = (0..<many).map { _ in UILabel() }
            for (i, l) in tops.enumerated() {
              l.text = "some words \(i) that are in more than one line of it, or so"
              l.numberOfLines = 0
              l.font = .systemFont(ofSize: 5)
            }
            let high: CGFloat = 12
            let gap = ((edge - h) * scale).rounded() / scale + over / scale - CGFloat(many) * high
            let holder: UIView
            if kind == "uikit" {
              holder = UIView()
              var before = holder.topAnchor
              var all: [NSLayoutConstraint] = []
              for v in tops as [UIView] + [last] {
                holder.addSubview(v)
                v.translatesAutoresizingMaskIntoConstraints = false
                all += [
                  v.topAnchor.constraint(equalTo: before, constant: v === last ? gap : 0),
                  v.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
                  v.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
                ]
                if v !== last { all.append(v.heightAnchor.constraint(equalToConstant: high)) }
                before = v.bottomAnchor
              }
              NSLayoutConstraint.activate(all)
            } else {
              let g = HLinearLayout(.vertical)
              for v in tops {
                let box = UIStackView(arrangedSubviews: [v])
                g.addView(W(box), LP(width: match, height: Int32(high * scale)))
              }
              let p = LP(width: match, height: wrap)
              p.topMargin = Int32((gap * scale).rounded())
              g.addView(W(last), p)
              holder = g
            }
            holder.frame = root.bounds
            root.addSubview(holder)
            let begin = Date()
            window.layoutIfNeeded()
            let ms = Int(Date().timeIntervalSince(begin) * 1000)
            if round == 1 {
              let place = f(last.convert(last.bounds, to: window))
              out("S3|\(many) others +\(n(over))px \(kind)|ms \(ms) layouts \(last.count) card \(place)")
            }
            window.isHidden = true
          }
        }
      }
    }
  }

  // The margins of what is in a layout, against the same frames with UIKit alone.
  func testM1Margins() {
    var all = 0
    var bad: [String: [String]] = [:]
    let frames = [
      CGRect(x: 0, y: 0, width: 300, height: 700), CGRect(x: 20, y: 30, width: 200, height: 100),
      CGRect(x: 4, y: 560, width: 380, height: 284), CGRect(x: 0, y: 0, width: 390, height: 20),
    ]
    for host in ["view", "root", "scroll never", "scroll auto", "cell"] {
      for wide in [false, true] {
        for bits in 0..<32 {
          let (preserves, insets) = (bits & 1 != 0, bits & 2 != 0)
          let (holderInsets, holderPreserves) = (bits & 4 != 0, bits & 8 != 0)
          let own = bits & 16 != 0
          var results: [[String]] = []
          for kind in ["uikit", "layout"] {
            let (window, controller) = screen(wide ? 1000 : 390, bar: true)
            let holder: UIView = kind == "uikit" ? UIView() : HFrameLayout()
            holder.insetsLayoutMarginsFromSafeArea = holderInsets
            holder.preservesSuperviewLayoutMargins = holderPreserves
            if own { holder.layoutMargins = UIEdgeInsets(top: 40, left: 41, bottom: 42, right: 43) }
            var cards: [UIView] = []
            for (i, frame) in frames.enumerated() {
              let card = i == 3 ? UIScrollView() : UIView()
              card.preservesSuperviewLayoutMargins = preserves
              card.insetsLayoutMarginsFromSafeArea = insets
              cards.append(card)
              if let g = holder as? HFrameLayout {
                let s = g.pixelScale
                let p = HFrameLayout.LayoutParams(
                  width: Int32(frame.width * s), height: Int32(frame.height * s))
                p.leftMargin = Int32(frame.minX * s)
                p.topMargin = Int32(frame.minY * s)
                g.addView(W(card), p)
              } else {
                card.frame = frame
                holder.addSubview(card)
              }
            }
            var source: Source?
            let root = controller.view!
            func sized(_ v: UIView) {
              v.widthAnchor.constraint(equalToConstant: wide ? 1000 : 390).isActive = true
              let h = v.heightAnchor.constraint(equalToConstant: 844)
              h.priority = UILayoutPriority(999)
              h.isActive = true
            }
            switch host {
            case "view":
              holder.frame = root.bounds
              root.addSubview(holder)
            case "root": controller.view = holder
            case "cell":
              source = Source { [weak self] content in
                content.addSubview(holder)
                self?.pin(holder, to: content)
                holder.heightAnchor.constraint(equalToConstant: 844).isActive = true
              }
              let table = UITableView(frame: root.bounds)
              table.dataSource = source
              root.addSubview(table)
            default:
              let scroll = UIScrollView(frame: root.bounds)
              scroll.contentInsetAdjustmentBehavior = host == "scroll never" ? .never : .automatic
              root.addSubview(scroll)
              scroll.addSubview(holder)
              pin(holder, to: scroll)
              sized(holder)
            }
            window.layoutIfNeeded()
            spin(0.01)
            window.layoutIfNeeded()
            results.append(
              [holder].map { "holder \(s($0.layoutMargins)) \(f($0.frame))" }
                + cards.map { c in
                  let at = f(c.convert(c.bounds, to: window))
                  return
                    "\(at) margins \(s(c.layoutMargins)) readable \(f(c.readableContentGuide.layoutFrame))"
                })
            withExtendedLifetime(source) { window.isHidden = true }
          }
          for (i, pair) in zip(results[0], results[1]).enumerated() {
            all += 1
            if pair.0 == pair.1 { continue }
            let key = "\(host) \(i == 0 ? "holder" : "card\(i)") preserves \(preserves)"
            bad[key, default: []].append(
              "wide \(wide) insets \(insets) holder(ins \(holderInsets) pres \(holderPreserves) own \(own)): "
                + "uikit \(pair.0) got \(pair.1)")
          }
        }
      }
    }
    out("M1|total \(all) bad \(bad.values.map(\.count).reduce(0, +))")
    for (key, list) in bad.sorted(by: { $0.key < $1.key }) {
      out("M1|\(key)|\(list.count)|\(list.prefix(2).joined(separator: " // "))")
    }
  }
  private func s(_ i: UIEdgeInsets) -> String { "\(n(i.top)) \(n(i.left)) \(n(i.bottom)) \(n(i.right))" }

  // The height of a card that has the margins of what it is in around its text.
  func testM2HeightWithMargins() {
    for safe in [true, false] {
    for own in [CGFloat(0), 40] {
      for top in [CGFloat(0), 200, 680, 720, 740] {
        for kind in ["uikit", "layout"] {
          let (window, controller) = screen()
          let root = controller.view!
          let card = GuardedCard(String(repeating: "many words in it ", count: 6))
          card.preservesSuperviewLayoutMargins = true
          if !safe { card.insetsLayoutMarginsFromSafeArea = false }
          let holder: UIView
          if kind == "uikit" {
            holder = UIView()
            holder.addSubview(card)
            card.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
              card.topAnchor.constraint(equalTo: holder.topAnchor, constant: top),
              card.leadingAnchor.constraint(equalTo: holder.leadingAnchor),
              card.trailingAnchor.constraint(equalTo: holder.trailingAnchor),
            ])
          } else {
            let g = HLinearLayout(.vertical)
            let p = LP(width: match, height: wrap)
            p.topMargin = Int32(top * g.pixelScale)
            g.addView(W(card), p)
            holder = g
          }
          if own > 0 {
            holder.layoutMargins = UIEdgeInsets(top: own, left: own, bottom: own, right: own)
          }
          if !safe { holder.insetsLayoutMarginsFromSafeArea = false }
          holder.frame = root.bounds
          root.addSubview(holder)
          window.layoutIfNeeded()
          func say() -> String { "\(f(card.convert(card.bounds, to: window))) label \(f(card.label.frame))" }
          let first = say()
          for _ in 0..<3 {
            ask(card)
            window.layoutIfNeeded()
          }
          out("M2|safe \(safe) own \(n(own)) at \(n(top)) \(kind)|\(first) then \(say())")
          window.isHidden = true
        }
      }
    }
    }
  }
}
