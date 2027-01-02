import UIKit
import XCTest

@testable import HydroidView

@MainActor final class TVProbe: XCTestCase {
  func testOffsets() {
    for count in [60, 300] {
      for weighted in [false, true] {
        for asks in [false, true] {
          let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
          func text() -> UITextView {
            let t = UITextView()
            t.font = .systemFont(ofSize: 17)
            t.text = (0..<count).map { "line \($0)" }.joined(separator: "\n")
            return t
          }
          let controller = UIViewController()
          controller.additionalSafeAreaInsets.top = 70
          window.rootViewController = controller
          window.isHidden = false
          let view: UIView = controller.view
          let (mine, twin) = (text(), text())
          let group = HLinearLayout(.vertical)
          let m = HViewGroup.LayoutParams.matchParent
          let p = HLinearLayout.LayoutParams(width: m, height: weighted ? 0 : m)
          if weighted { p.weight = 1 }
          let w = HNativeView(mine)
          group.addView(w, p)
          for v in [twin, group] as [UIView] {
            v.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(v)
            NSLayoutConstraint.activate([
              v.leadingAnchor.constraint(equalTo: view.leadingAnchor), v.trailingAnchor.constraint(equalTo: view.trailingAnchor),
              v.topAnchor.constraint(equalTo: view.topAnchor), v.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
          }
          func settle() { window.layoutIfNeeded(); RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05)); window.layoutIfNeeded() }
          func step(_ s: String) { print("DBG \(count) weighted \(weighted) asks \(asks) \(s): mine \(mine.contentOffset.y) twin \(twin.contentOffset.y) top \(mine.adjustedContentInset.top) content \(mine.contentSize.height) \(twin.contentSize.height)") }
          settle(); step("first")
          for y in [CGFloat(-mine.adjustedContentInset.top), 200, 500] {
            mine.contentOffset.y = y; twin.contentOffset.y = y
            settle(); step("set \(y)")
            w.requestLayout()
            if asks { _ = twin.sizeThatFits(CGSize(width: 400, height: CGFloat.greatestFiniteMagnitude)) }
            settle(); step("measured again")
          }
          window.isHidden = true
        }
      }
    }
  }
}
