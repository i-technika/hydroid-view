import UIKit
import XCTest

@testable import HydroidView

@MainActor
final class PerfTests: XCTestCase {
  typealias Params = HLinearLayout.LayoutParams

  func footprint() -> Double {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    _ = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    return Double(info.phys_footprint) / 1_048_576
  }

  func ms(_ work: () -> Void) -> Double {
    let start = CACurrentMediaTime()
    work()
    return (CACurrentMediaTime() - start) * 1000
  }

  func testManyRows() {
    let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
    window.rootViewController = UIViewController()
    window.isHidden = false
    let text = "a text that is long enough for two or three lines of the label in the row"
    for count in [20, 20, 1000] {
      for round in 0..<3 {
        autoreleasepool {
          let before = footprint()
          var labels: [UILabel] = []
          let list = HLinearLayout(.vertical)
          let make = ms {
            for index in 0..<count {
              let row = HLinearLayout(.horizontal)
              let icon = UIImageView()
              row.addView(icon, Params(width: 72, height: 72))
              let title = UILabel()
              title.numberOfLines = 0
              title.text = "\(index) \(text)"
              row.addView(title, Params(width: 0, height: Params.wrapContent, weight: 1))
              let date = UILabel()
              date.text = "\(index)"
              row.addView(date, Params(width: Params.wrapContent, height: Params.wrapContent))
              list.addView(row, Params(width: Params.matchParent, height: Params.wrapContent))
              labels.append(title)
            }
          }
          let host = window.rootViewController!.view!
          list.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
          let first = ms {
            host.addSubview(list)
            host.layoutIfNeeded()
          }
          let wider = ms {
            list.frame.size.width = 380
            host.layoutIfNeeded()
          }
          let one = ms {
            labels[count / 2].text = "short"
            var view: UIView = labels[count / 2]
            while !(view is HView) { view = view.superview! }
            (view as! HView).setNeedsLayout()
            host.layoutIfNeeded()
          }
          let memory = footprint() - before
          let remove = ms { list.removeFromSuperview() }
          print(
            String(
              format: "PERF n=%d round=%d make=%.1f first=%.1f wider=%.1f one=%.2f remove=%.1f MB=%.1f",
              count, round, make, first, wider, one, remove, memory))
        }
        RunLoop.main.run(until: Date() + 0.2)
      }
    }
  }
}
