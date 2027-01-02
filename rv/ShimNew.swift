import UIKit

@testable import HydroidView

let isNewCode = true
@MainActor func W(_ v: UIView) -> HView { (v as? HView) ?? HNativeView(v) }
@MainActor func inGroup(_ v: UIView) -> UIView { (v.superview as? HNativeView) ?? v }
@MainActor func ask(_ v: UIView) { v.requestLayoutAround() }
