import UIKit
import XCTest

@testable import HydroidView

@MainActor
final class SATests: XCTestCase {
  func testAll() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
    window.layoutIfNeeded()
    for way in ["", "layout", "limit", "both"] {
      HNode.way = way
      for kind in ["margins", "safe"] {
        for count in [8, 10, 12, 14, 16] {
          let cards = (0..<count).map { _ -> UIView in
            let card = UIView()
            let label = UILabel()
            label.text = "words"
            label.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(label)
            let guide = kind == "safe" ? card.safeAreaLayoutGuide : card.layoutMarginsGuide
            NSLayoutConstraint.activate([
              label.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 10),
              label.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -10),
              label.topAnchor.constraint(equalTo: guide.topAnchor, constant: 10),
              label.bottomAnchor.constraint(equalTo: guide.bottomAnchor, constant: -10),
            ])
            return card
          }
          let group = HLinearLayout(.vertical)
          for card in cards {
            group.addView(HNativeView(card), HLinearLayout.LayoutParams(width: -1, height: -2))
          }
          group.frame = controller.view.bounds
          controller.view.addSubview(group)
          HNode.rounds = []
          HNode.stale = []
          window.layoutIfNeeded()
          func heights() -> String {
            cards.map { String(format: "%.1f", $0.bounds.height) }.joined(separator: " ")
          }
          let first = heights()
          let rounds = HNode.rounds
          let now = cards.map { String(format: "%.0f", $0.safeAreaInsets.bottom) }
            .joined(separator: " ")
          // What each had at the end of each pass.
          let passes: [String] = stride(from: 0, to: HNode.stale.count, by: count).map { begin in
            HNode.stale[begin..<min(begin + count, HNode.stale.count)]
              .map { String(format: "%.1f/%.1f", ($0.1 / 1000).rounded(.down), $0.1.truncatingRemainder(dividingBy: 1000)) }.joined(separator: " ")
          }
          for _ in 0..<4 {
            for card in cards { (card.superview as? HView)?.requestLayout() }
            window.layoutIfNeeded()
          }
          let last = heights()
          print("SA|\(way)|\(kind)|\(count)|\(first == last ? "same" : "DIFF")|rounds \(rounds)|\(first)|\(last)|insets \(now)")
          if count == 16 { for (i, pass) in passes.enumerated() { print("SA|\(way)|\(kind)|pass \(String(format: "%02d", i))|\(pass)") } }
          group.removeFromSuperview()
        }
      }
    }
  }
}
