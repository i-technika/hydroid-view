import HydroidView
import UIKit

/// A view of an app, with a size of its own.
open class Dot: HView {
  public var side: Int32 = 30 { didSet { requestLayout() } }

  open override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    setMeasuredDimension(
      HView.resolveSizeAndState(max(side, suggestedMinimumWidth), widthSpec),
      HView.resolveSizeAndState(max(side, suggestedMinimumHeight), heightSpec))
  }

  open override func onSizeChanged(
    _ width: Int32, _ height: Int32, _ oldWidth: Int32, _ oldHeight: Int32
  ) {
    layer.cornerRadius = bounds.width / 2
  }

  open override var baseline: Int32 { measuredHeight }
}

/// A layout of an app: each view is below and to the right of the one before, with a gap of its own.
open class Staircase: HViewGroup {
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    public var gap: Int32 = 0
  }

  open override func checkLayoutParams(_ params: HViewGroup.LayoutParams) -> Bool {
    params is LayoutParams
  }

  open override func generateDefaultLayoutParams() -> HViewGroup.LayoutParams {
    LayoutParams(width: LayoutParams.wrapContent, height: LayoutParams.wrapContent)
  }

  open override func generateLayoutParams(
    from params: HViewGroup.LayoutParams
  ) -> HViewGroup.LayoutParams {
    LayoutParams(params)
  }

  private var steps: [(view: HView, params: LayoutParams)] {
    (0..<childCount).compactMap { index in
      guard let view = getChildAt(index), view.visibility != .gone,
        let params = view.layoutParams as? LayoutParams
      else {
        return nil
      }
      return (view, params)
    }
  }

  open override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    var width = paddingLeft + paddingRight
    var height = paddingTop + paddingBottom
    var state: Int32 = 0
    for (view, params) in steps {
      measureChildWithMargins(view, widthSpec, widthUsed: 0, heightSpec, heightUsed: 0)
      width += view.measuredWidth + params.leftMargin + params.rightMargin + params.gap
      height += view.measuredHeight + params.topMargin + params.bottomMargin
      state = HView.combineMeasuredStates(state, view.measuredState)
    }
    setMeasuredDimension(
      HView.resolveSizeAndState(max(width, suggestedMinimumWidth), widthSpec, state),
      HView.resolveSizeAndState(
        max(height, suggestedMinimumHeight), heightSpec, state << HView.measuredHeightStateShift))
  }

  open override func onLayout(
    _ changed: Bool, _ left: Int32, _ top: Int32, _ right: Int32, _ bottom: Int32
  ) {
    var x = paddingLeft
    var y = paddingTop
    for (view, params) in steps {
      x += params.leftMargin + params.gap
      y += params.topMargin
      view.layout(x, y, x + view.measuredWidth, y + view.measuredHeight)
      x += view.measuredWidth + params.rightMargin
      y += view.measuredHeight + params.bottomMargin
    }
  }
}

/// A layout of the library with something else about it.
open class Row: HLinearLayout {
  open override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    super.onMeasure(widthSpec, HMeasureSpec(size: 90, mode: .exactly))
  }
}

/// A screen of an app, with views of its own, of the library and of UIKit.
public func makeScreen() -> UIView {
  let layout = HConstraintLayout()
  let line = HGuideline(.vertical)
  line.viewId = 1
  line.guidePercent = 0.5
  layout.addView(line)

  let dot = Dot()
  let params = HConstraintLayout.LayoutParams(width: 50, height: 50)
  params.startToStart = 1
  params.topToTop = HConstraintLayout.LayoutParams.parentId
  layout.addView(dot, params)

  let title = UILabel()
  title.text = "title"
  let row = Row(.horizontal)
  row.setPadding(24, 24, 24, 24)
  row.gravity = [.centerVertical, .end]
  row.addView(
    HNativeView(title),
    HLinearLayout.LayoutParams(width: 0, height: HViewGroup.LayoutParams.wrapContent, weight: 1))
  layout.addView(row)
  layout.addView(Staircase())
  return layout
}
