import UIKit

@testable import HydroidView

/// To put views of UIKit in groups in a line: each goes in an `HNativeView` of its own.
extension HViewGroup {
  func addView(_ view: UIView, _ params: LayoutParams? = nil) {
    let child: HView = (view as? HView) ?? HNativeView(view)
    addView(child, params)
  }

  func insertView(_ view: UIView, at index: Int, _ params: LayoutParams? = nil) {
    let child: HView = (view as? HView) ?? HNativeView(view)
    insertView(child, at: index, params)
  }
}

extension UIView {
  /// The `HNativeView` this view is the one of.
  var wrapper: HNativeView {
    guard let wrapper = superview as? HNativeView, wrapper.nativeView === self else {
      fatalError("\(self) is in no HNativeView")
    }
    return wrapper
  }

  /// Where it is in the layout that the `HNativeView` around it is in, or in its superview.
  var frameInLayout: CGRect {
    guard let wrapper = superview as? HNativeView else { return frame }
    return frame.offsetBy(dx: wrapper.frame.minX, dy: wrapper.frame.minY)
  }

  /// The subview at `index`, or the view of UIKit in it.
  func content(at index: Int) -> UIView {
    (subviews[index] as? HNativeView)?.nativeView ?? subviews[index]
  }

  /// As an app does for a change in a view of UIKit, which no layout hears of.
  func requestLayoutAround() {
    var next: UIView? = self
    while let view = next {
      if let view = view as? HView { return view.requestLayout() }
      next = view.superview
    }
  }
}
