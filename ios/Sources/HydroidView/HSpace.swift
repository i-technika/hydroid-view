import CHydroidView
import UIKit

/// `android.widget.Space`: a gap between views, as large as its layout params or its minimum size
/// ask for. It draws nothing and takes no touches.
open class HSpace: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_SPACE }

  // Not hidden, though Android has it invisible: a UIStackView would leave it out.
  public override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    isUserInteractionEnabled = false
  }
}
