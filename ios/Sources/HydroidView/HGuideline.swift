import CHydroidView
import UIKit

/// `androidx.constraintlayout.widget.Guideline`: a line across an `HConstraintLayout`, that other
/// subviews can be connected to. It is always gone.
open class HGuideline: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_GUIDELINE }

  /// A line with layout params for one, which still need a position.
  public convenience init(_ orientation: HConstraintLayout.Orientation) {
    self.init(frame: .zero)
    let params = HConstraintLayout.LayoutParams(
      width: HConstraintLayout.LayoutParams.wrapContent,
      height: HConstraintLayout.LayoutParams.wrapContent)
    params.orientation = orientation
    layoutParams = params
  }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    isHidden = true
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    isHidden = true
  }

  /// `setGuidelineBegin`: from the start or the top.
  public var guideBegin: Int32? {
    get { guide(\.guideBegin) }
    set { setGuide(\.guideBegin, newValue) }
  }

  /// `setGuidelineEnd`: from the end or the bottom. It counts where there is no `guideBegin`.
  public var guideEnd: Int32? {
    get { guide(\.guideEnd) }
    set { setGuide(\.guideEnd, newValue) }
  }

  /// `setGuidelinePercent`: as a part of the layout. It goes before the others.
  public var guidePercent: Float? {
    get { guide(\.guidePercent) }
    set { setGuide(\.guidePercent, newValue) }
  }

  private typealias Guide<Value> = ReferenceWritableKeyPath<HConstraintLayout.LayoutParams, Value?>

  private func guide<Value>(_ path: Guide<Value>) -> Value? {
    (layoutParams as? HConstraintLayout.LayoutParams)?[keyPath: path]
  }

  private func setGuide<Value: Equatable>(_ path: Guide<Value>, _ value: Value?) {
    guard let params = layoutParams as? HConstraintLayout.LayoutParams else {
      preconditionFailure("An HGuideline needs the layout params of an HConstraintLayout")
    }
    if params[keyPath: path] == value { return }
    params[keyPath: path] = value
    layoutParams = params
  }
}
