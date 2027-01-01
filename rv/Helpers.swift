import SwiftUI
import UIKit
import XCTest

@testable import HydroidView

private let match = HViewGroup.LayoutParams.matchParent
private let wrap = HViewGroup.LayoutParams.wrapContent
private typealias LP = HLinearLayout.LayoutParams

func out(_ text: String) {
  print("RV|\(codeName)|" + text)
  fflush(stdout)
}
func n(_ value: CGFloat) -> String {
  let r = (value * 10).rounded() / 10
  return r == r.rounded() && abs(r) < 1e9 ? "\(Int(r))" : "\(r)"
}
func f(_ r: CGRect) -> String { "\(n(r.minX)),\(n(r.minY)),\(n(r.width)),\(n(r.height))" }

@MainActor func text(_ s: String, lines: Int = 0) -> UILabel {
  let label = UILabel()
  label.text = s
  label.numberOfLines = lines
  return label
}

class Leaf: HView {
  var name = ""
  var size: (Int32, Int32) = (30, 20)
  convenience init(_ name: String) {
    self.init(frame: .zero)
    self.name = name
  }
  override func onMeasure(_ w: HMeasureSpec, _ h: HMeasureSpec) {
    setMeasuredDimension(HView.resolveSize(size.0, w), HView.resolveSize(size.1, h))
  }
}

