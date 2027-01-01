import UIKit
import XCTest

@testable import HydroidView

private final class Counted: UILabel {
  static var asks = 0
  override var intrinsicContentSize: CGSize {
    Counted.asks += 1
    return Counted.asks > 10_000 ? .zero : super.intrinsicContentSize
  }
}

@MainActor
final class SWTests: XCTestCase {
  private func column(_ row: UIView) -> UIView {
    let column = UIStackView(arrangedSubviews: [row])
    column.axis = .vertical
    return column
  }
  private func card(_ row: UIView) -> UIView {
    let card = UIView()
    row.translatesAutoresizingMaskIntoConstraints = false
    card.addSubview(row)
    NSLayoutConstraint.activate([
      row.leadingAnchor.constraint(equalTo: card.leadingAnchor),
      row.trailingAnchor.constraint(equalTo: card.trailingAnchor),
      row.topAnchor.constraint(equalTo: card.topAnchor),
      row.bottomAnchor.constraint(equalTo: card.bottomAnchor),
    ])
    return card
  }
  private func scroll(_ row: UIView) -> UIView {
    let scroll = UIScrollView()
    let inner = column(row)
    inner.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(inner)
    NSLayoutConstraint.activate([
      inner.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      inner.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      inner.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      inner.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      inner.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor),
    ])
    return scroll
  }
  private func inScrolledCard(_ row: UIView) -> UIView { card(scroll(row)) }

  private func sweep(_ kind: String, _ make: (UIView) -> UIView) {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
    window.isHidden = false
    for way in ["match", "fixed", "wrap", "plain"] {
      var never: [String: [Int]] = [:]
      for width in 150...390 {
        let labels = (0..<2).map { _ -> UILabel in
          let label = Counted()
          label.text = "words words words"
          label.font = .systemFont(ofSize: 17)
          label.numberOfLines = 0
          return label
        }
        let box = UIView()
        box.widthAnchor.constraint(equalToConstant: 40).isActive = true
        let button = UIButton(type: .system)
        button.setTitle("words", for: .normal)
        let buttons = UIStackView(arrangedSubviews: [button])
        buttons.axis = .vertical
        buttons.alignment = .leading
        let row = UIStackView(arrangedSubviews: [box] + labels + [buttons])
        row.spacing = 4
        let native = make(row)
        let frame = CGRect(x: 0, y: 0, width: width, height: 800)
        let ask: () -> Void
        let root: UIView
        if way == "plain" {
          native.frame = CGRect(x: 0, y: 0, width: width, height: 300)
          root = native
          ask = {}
        } else {
          let group = HLinearLayout(.vertical)
          group.frame = frame
          let wrapper = HNativeView(native)
          let height: Int32 =
            way == "match" ? -1 : way == "wrap" ? -2 : Int32(300 * UIScreen.main.scale)
          group.addView(wrapper, HLinearLayout.LayoutParams(width: -1, height: height))
          root = group
          ask = { wrapper.requestLayout() }
        }
        window.addSubview(root)
        for (step, text) in ["words words words", "words words", "words words words words"]
          .enumerated()
        {
          Counted.asks = 0
          labels[0].text = text
          ask()
          window.layoutIfNeeded()
          RunLoop.main.run(until: Date())
          window.layoutIfNeeded()
          if Counted.asks > 10_000 { never["\(step)", default: []].append(width) }
        }
        for (step, hide) in [true, false].enumerated() {
          Counted.asks = 0
          buttons.isHidden = hide
          ask()
          window.layoutIfNeeded()
          RunLoop.main.run(until: Date())
          window.layoutIfNeeded()
          if Counted.asks > 10_000 { never["hide\(step)", default: []].append(width) }
        }
        root.removeFromSuperview()
      }
      print("SW|\(kind)|\(way)|\(never.sorted { $0.key < $1.key })")
    }
  }

  func testCard() { sweep("card", card) }
  func testColumn() { sweep("column", column) }
  func testScroll() { sweep("scroll", scroll) }
  func testScrollInCard() { sweep("scroll in card", inScrolledCard) }
}
