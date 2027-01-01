import CHydroidView
import UIKit

/// `android.widget.FrameLayout`: each subview on its own, where its gravity puts it.
open class HFrameLayout: HViewGroup {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_FRAME_LAYOUT }

  /// Whether the subviews that are gone count for the size.
  public var measureAllChildren: Bool {
    get { node[HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN] != 0 }
    set { node[HYDROID_VIEW_FRAME_MEASURE_ALL_CHILDREN] = newValue ? 1 : 0 }
  }

  /// `FrameLayout.LayoutParams`.
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_FRAME, width, height))
    }

    public convenience init(width: Int32, height: Int32, gravity: HGravity) {
      self.init(width: width, height: height)
      self.gravity = gravity
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_FRAME, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    /// Where the view goes. The top and the start where it is `unspecified`.
    public var gravity: HGravity {
      get { HGravity(rawValue: self[HYDROID_VIEW_PARAMS_GRAVITY]) }
      set { self[HYDROID_VIEW_PARAMS_GRAVITY] = newValue.rawValue }
    }
  }
}
