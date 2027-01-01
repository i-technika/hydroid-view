import UIKit
import XCTest

@testable import HydroidView

private var lines: [String] = []
private func f(_ v: CGFloat) -> String { String(format: "%.0f", v) }

private final class Text: UITextView {
  func note(_ what: String) {
    lines.append(
      "\(what) y\(f(bounds.minY)) h\(f(bounds.height)) cy\(f(center.y)) s\(f(safeAreaInsets.top))/\(f(safeAreaInsets.bottom)) a\(f(adjustedContentInset.top)) c\(f(contentSize.height))")
  }
  override var bounds: CGRect { didSet { if bounds != oldValue { note("bounds") } } }
  override var center: CGPoint { didSet { if center != oldValue { note("center") } } }
  override var frame: CGRect { didSet { if frame != oldValue { note("frame") } } }
  override func safeAreaInsetsDidChange() { super.safeAreaInsetsDidChange(); note("safe") }
  override func adjustedContentInsetDidChange() {
    super.adjustedContentInsetDidChange(); note("adjusted")
  }
  override func sizeThatFits(_ size: CGSize) -> CGSize {
    note("fits>"); defer { note("fits<") }
    return super.sizeThatFits(size)
  }
  override func layoutSubviews() { super.layoutSubviews(); note("laid") }
}

private final class Measures: UIView {
  override func layoutSubviews() {
    super.layoutSubviews()
    for view in subviews { _ = view.sizeThatFits(bounds.size); view.frame = bounds }
  }
}

private final class Controller: UIViewController {
  let content: UIView
  init(_ content: UIView) { self.content = content; super.init(nibName: nil, bundle: nil) }
  required init?(coder: NSCoder) { fatalError() }
  override func viewDidLoad() {
    super.viewDidLoad()
    title = "title"
    content.translatesAutoresizingMaskIntoConstraints = false
    view.addSubview(content)
    NSLayoutConstraint.activate([
      content.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      content.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      content.topAnchor.constraint(equalTo: view.topAnchor),
      content.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
  }
}

@MainActor
final class TXTests: XCTestCase {
  func testAll() {
    for way in ["", "center", "frame"] {
      HNode.way = way
      for bar in [false, true] {
        for kind in ["only", "label", "weight", "wrap", "stack", "plain", "measures"] {
          for count in [20, 60, 300] {
            if way != "" && ["stack", "plain", "measures"].contains(kind) { continue }
            lines = []
            let text = Text()
            text.font = .systemFont(ofSize: 17)
            text.text = (0..<count).map { "line \($0)" }.joined(separator: "\n")
            let label = UILabel()
            label.text = "label"
            let content: UIView
            switch kind {
            case "stack":
              let stack = UIStackView(arrangedSubviews: [label, text])
              stack.axis = .vertical
              content = stack
            case "plain":
              content = UIView()
              text.frame = content.bounds
              text.autoresizingMask = [.flexibleWidth, .flexibleHeight]
              content.addSubview(text)
            case "measures":
              content = Measures()
              content.addSubview(text)
            default:
              let group = HLinearLayout(.vertical)
              if kind != "only" && kind != "wrap" {
                group.addView(HNativeView(label), HLinearLayout.LayoutParams(width: -1, height: -2))
              }
              let params = HLinearLayout.LayoutParams(
                width: -1, height: kind == "weight" ? 0 : kind == "wrap" ? -2 : -1)
              if kind == "weight" { params.weight = 1 }
              group.addView(HNativeView(text), params)
              content = group
            }
            let controller = Controller(content)
            let window = UIWindow(frame: UIScreen.main.bounds)
            window.rootViewController =
              bar ? UINavigationController(rootViewController: controller) : controller
            window.isHidden = false
            window.layoutIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            window.layoutIfNeeded()
            let off = text.contentOffset.y + text.adjustedContentInset.top
            print("TX|\(way)|\(bar ? "bar" : "none")|\(kind)|\(count)|off \(f(off)) inset \(f(text.adjustedContentInset.top))")
            if off != 0 && count == 60 {
              for (i, line) in lines.enumerated() {
                print("TX|\(way)|\(bar ? "bar" : "none")|\(kind)|\(count)|.\(String(format: "%03d", i)) \(line)")
              }
            }
            window.isHidden = true
          }
        }
      }
    }
  }
}
