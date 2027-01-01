import UIKit

@testable import HydroidView

let isNewCode = false
@MainActor func W(_ v: UIView) -> UIView { v }
@MainActor func inGroup(_ v: UIView) -> UIView { v }
@MainActor func ask(_ v: UIView) { v.requestLayout() }
