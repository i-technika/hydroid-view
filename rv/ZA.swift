import UIKit
import XCTest

@testable import HydroidView

private typealias LP = HLinearLayout.LayoutParams
private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private class OwnText: UITextView {}
private class OwnTable: UITableView {
  override var intrinsicContentSize: CGSize {
    layoutIfNeeded()
    return CGSize(
      width: UIView.noIntrinsicMetric,
      height: contentSize.height + adjustedContentInset.top + adjustedContentInset.bottom)
  }
}
private class Rows: NSObject, UITableViewDataSource {
  func tableView(_ t: UITableView, numberOfRowsInSection section: Int) -> Int { 3 }
  func tableView(_ t: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
    let cell = UITableViewCell(style: .default, reuseIdentifier: nil)
    cell.textLabel?.text = "row"
    return cell
  }
}

// What a scroll view gets in its first layout and after it was asked again, and where it begins.
@available(iOS 16, *)
@MainActor
final class ZA: XCTestCase {
  private let rows = Rows()
  func testScrollViews() {
    let behaviors: [(String, UIScrollView.ContentInsetAdjustmentBehavior)] = [
      ("automatic", .automatic), ("always", .always), ("never", .never),
      ("axes", .scrollableAxes),
    ]
    for kind in ["text still", "text", "own text still", "own text", "table", "own table", "list"] {
      for (name, behavior) in behaviors {
        if kind == "list" && name != "automatic" { continue }
        for lines in [3, 300] {
          if kind != "text" && kind != "own text" && lines == 300 { continue }
          for top in [CGFloat(0), 300, 800] {
            for (size, height) in [("wrap", wrap), ("match", match)] {
              let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 900))
              let controller = UIViewController()
              window.rootViewController = controller
              window.isHidden = false
              controller.additionalSafeAreaInsets = UIEdgeInsets(top: 70, left: 0, bottom: 40, right: 0)
              window.layoutIfNeeded()
              let view: UIView
              switch kind {
              case "table", "own table":
                let t = kind == "table" ? UITableView() : OwnTable()
                t.dataSource = rows
                view = t
              case "list":
                var c = UIListContentConfiguration.cell()
                c.text = "words"
                view = UIListContentView(configuration: c)
              default:
                let t = kind.hasPrefix("own") ? OwnText() : UITextView()
                t.isScrollEnabled = !kind.hasSuffix("still")
                t.font = .systemFont(ofSize: 17)
                t.text = (0..<lines).map { "line \($0)" }.joined(separator: "\n")
                view = t
              }
              (view as? UIScrollView)?.contentInsetAdjustmentBehavior = behavior
              let group = HLinearLayout(.vertical)
              let p = LP(width: match, height: height)
              p.topMargin = Int32(top * window.screen.scale)
              group.addView(view, p)
              group.frame = controller.view.bounds
              controller.view.addSubview(group)
              window.layoutIfNeeded()
              RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.01))
              window.layoutIfNeeded()
              let first = view.bounds
              let begins = (view as? UIScrollView).map { -$0.adjustedContentInset.top } ?? 0
              for _ in 0..<3 {
                view.requestLayoutAround()
                window.layoutIfNeeded()
              }
              let last = view.bounds
              let isHigh = abs(first.height - last.height) > 0.5
              let isOff = view is UIScrollView && abs(first.minY - begins) > 0.5
              print(
                "RV|\(codeName)|ZA|\(kind) \(name) \(lines) at \(Int(top)) \(size)|"
                  + "\(isHigh ? "HEIGHT" : "") \(isOff ? "OFFSET" : "")|first \(first.height) y \(first.minY) "
                  + "begins \(begins) later \(last.height) y \(last.minY)")
              window.isHidden = true
            }
          }
        }
      }
    }
  }
}
