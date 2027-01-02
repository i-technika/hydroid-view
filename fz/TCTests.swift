import UIKit
import XCTest

@testable import HydroidView

private typealias LP = HLinearLayout.LayoutParams
private func out(_ text: String) {
  print("RV|" + text)
  fflush(stdout)
}
private func words(_ count: Int) -> String {
  Array(repeating: "words", count: count).joined(separator: " ")
}

/// A text that is changed, in the usual shapes: is it cut then?
final class TCTests: XCTestCase {
  private class Fixed: UIView {
    override var intrinsicContentSize: CGSize { CGSize(width: 24, height: 24) }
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
  private func pin(_ view: UIView, in card: UIView, _ space: CGFloat) {
    view.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(view)
    NSLayoutConstraint.activate([
      view.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: space),
      view.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -space),
      view.topAnchor.constraint(equalTo: card.topAnchor, constant: space),
      view.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -space),
    ])
  }
  private func card(_ view: UIView, _ space: CGFloat = 8) -> UIView {
    let card = UIView()
    pin(view, in: card, space)
    return card
  }

  func testChanges() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
    let controller = UIViewController()
    window.rootViewController = controller
    window.isHidden = false
    window.layoutIfNeeded()
    let root = controller.view!
    let shapes: [(String, (UILabel) -> UIView)] = [
      ("label", { $0 }),
      ("row label button", { self.stack(.horizontal, [$0, self.button()]) }),
      ("row icon label", { self.stack(.horizontal, [Fixed(), $0]) }),
      ("column label button", { self.stack(.vertical, [$0, self.button()]) }),
      ("column row label button", { self.stack(.vertical, [self.stack(.horizontal, [$0, self.button()])]) }),
      (
        "column row icon label, button",
        { self.stack(.vertical, [self.stack(.horizontal, [Fixed(), $0]), self.button()]) }
      ),
      ("row column label button", { self.stack(.horizontal, [self.stack(.vertical, [$0]), self.button()]) }),
      ("card label", { self.card($0) }),
      ("card row label button", { self.card(self.stack(.horizontal, [$0, self.button()])) }),
      ("card column label button", { self.card(self.stack(.vertical, [$0, self.button()])) }),
      ("card card label", { self.card(self.card($0)) }),
      (
        "effect label",
        {
          let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
          self.pin($0, in: effect.contentView, 8)
          return effect
        }
      ),
      (
        "card effect label",
        {
          let effect = UIVisualEffectView(effect: UIBlurEffect(style: .light))
          self.pin($0, in: effect.contentView, 8)
          return self.card(effect)
        }
      ),
      (
        "constraints label button",
        {
          let card = UIView()
          let button = self.button()
          for view in [$0, button] as [UIView] {
            view.translatesAutoresizingMaskIntoConstraints = false
            card.addSubview(view)
            view.topAnchor.constraint(equalTo: card.topAnchor).isActive = true
            view.bottomAnchor.constraint(lessThanOrEqualTo: card.bottomAnchor).isActive = true
          }
          let low = card.heightAnchor.constraint(equalToConstant: 0)
          low.priority = .fittingSizeLevel
          NSLayoutConstraint.activate([
            low, $0.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            button.leadingAnchor.constraint(equalTo: $0.trailingAnchor, constant: 8),
            button.trailingAnchor.constraint(equalTo: card.trailingAnchor),
          ])
          return card
        }
      ),
    ]
    let changes = [(9, 6), (9, 3), (6, 9), (1, 6), (1, 12), (3, 4), (12, 7), (6, 6)]
    for (name, make) in shapes {
      for (kind, width) in [
        ("match", HViewGroup.LayoutParams.matchParent), ("wrap", HViewGroup.LayoutParams.wrapContent),
        ("exact", Int32(150 * root.pixelScale)),
      ] {
        for framed in [false, true] {
          var count = 0
          var first = (cut: 0, gap: 0)
          var then = (cut: 0, gap: 0)
          var wider = (cut: 0, gap: 0)
          var examples: [String] = []
          for (from, to) in changes {
            for most in stride(from: CGFloat(110), through: 390, by: kind == "exact" ? 80 : 8) {
              autoreleasepool {
                let label = UILabel()
                label.numberOfLines = 0
                label.text = words(from)
                let group = HLinearLayout(.vertical)
                group.addView(make(label), LP(width: width, height: HViewGroup.LayoutParams.wrapContent))
                root.addSubview(group)
                var constraint: NSLayoutConstraint?
                if framed {
                  group.frame = CGRect(x: 0, y: 0, width: most, height: 4000)
                } else {
                  group.translatesAutoresizingMaskIntoConstraints = false
                  constraint = group.widthAnchor.constraint(equalToConstant: most)
                  NSLayoutConstraint.activate([
                    group.leadingAnchor.constraint(equalTo: root.leadingAnchor),
                    group.topAnchor.constraint(equalTo: root.topAnchor), constraint!,
                  ])
                }
                func look(_ result: inout (cut: Int, gap: Int), _ part: String) {
                  window.layoutIfNeeded()
                  let need = label.sizeThatFits(CGSize(width: label.bounds.width, height: 1e6)).height
                  if label.bounds.height < need - 1 {
                    result.cut += 1
                    if examples.count < 4 {
                      examples.append(
                        "\(part) \(from)>\(to) w\(Int(most)) \(Int(label.bounds.width))x\(Int(label.bounds.height)) need \(Int(need))")
                    }
                  }
                  if label.bounds.height > need + 1 { result.gap += 1 }
                }
                count += 1
                look(&first, "first")
                label.text = words(to)
                label.requestLayoutAround()
                look(&then, "then")
                if let constraint = constraint {
                  constraint.constant = most * 0.8
                } else {
                  group.frame.size.width = most * 0.8
                }
                look(&wider, "width")
                group.removeFromSuperview()
              }
            }
          }
          out(
            "TC|\(name)|\(kind) \(framed ? "frame" : "constraints")|of \(count) cut \(first.cut) \(then.cut) \(wider.cut) gap \(first.gap) \(then.gap) \(wider.gap)|\(examples.joined(separator: "; "))"
          )
        }
      }
    }
    window.isHidden = true
  }
}
