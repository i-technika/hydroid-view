import CHydroidView
import UIKit

/// `androidx.constraintlayout.widget.Placeholder`: a place in an `HConstraintLayout` that another
/// subview of it can be moved to. It draws nothing and takes no touches.
open class HPlaceholder: HView {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_PLACEHOLDER }

  public override init(frame: CGRect) {
    super.init(frame: frame)
    startUp()
  }

  public required init?(coder: NSCoder) {
    super.init(coder: coder)
    startUp()
  }

  private func startUp() {
    isUserInteractionEnabled = false
    isHidden = visibility != .visible
  }

  /// The `viewId` of the view that comes here, or `HView.noId`. The view stays a subview of the
  /// layout.
  public var contentId: Int32 {
    get { node[HYDROID_VIEW_PLACEHOLDER_CONTENT_ID] }
    set { node[HYDROID_VIEW_PLACEHOLDER_CONTENT_ID] = newValue }
  }

  /// What it is with no content: invisible, unless this is set.
  public var emptyVisibility: HVisibility {
    get { HVisibility(rawValue: node[HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY]) ?? .invisible }
    set { node[HYDROID_VIEW_PLACEHOLDER_EMPTY_VISIBILITY] = newValue.rawValue }
  }
}
