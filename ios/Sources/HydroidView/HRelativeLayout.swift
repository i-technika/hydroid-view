import CHydroidView
import UIKit

/// `android.widget.RelativeLayout`: each subview by rules about the layout and the other subviews,
/// which are known by their `viewId`.
open class HRelativeLayout: HViewGroup {
  override class var kind: hydroid_view_kind { HYDROID_VIEW_KIND_RELATIVE_LAYOUT }

  /// Where the subviews go together, in a layout that is larger than them.
  public var gravity: HGravity {
    get { HGravity(rawValue: node[HYDROID_VIEW_RELATIVE_GRAVITY]) }
    set { node[HYDROID_VIEW_RELATIVE_GRAVITY] = newValue.rawValue }
  }

  /// The `viewId` of a subview the gravity does not move, or `HView.noId`.
  public var ignoreGravity: Int32 {
    get { node[HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY] }
    set { node[HYDROID_VIEW_RELATIVE_IGNORE_GRAVITY] = newValue }
  }

  /// With the values of `android.widget.RelativeLayout`.
  public enum Rule: Int32, CaseIterable, Sendable {
    // About another subview.
    case leftOf = 0
    case rightOf = 1
    case above = 2
    case below = 3
    case alignBaseline = 4
    case alignLeft = 5
    case alignTop = 6
    case alignRight = 7
    case alignBottom = 8
    // About the layout.
    case alignParentLeft = 9
    case alignParentTop = 10
    case alignParentRight = 11
    case alignParentBottom = 12
    case centerInParent = 13
    case centerHorizontal = 14
    case centerVertical = 15
    // About another subview.
    case startOf = 16
    case endOf = 17
    case alignStart = 18
    case alignEnd = 19
    // About the layout.
    case alignParentStart = 20
    case alignParentEnd = 21
  }

  /// `RelativeLayout.LayoutParams`.
  open class LayoutParams: HViewGroup.MarginLayoutParams {
    public override init(width: Int32, height: Int32) {
      super.init(owned: hydroid_view_params_create(HYDROID_VIEW_PARAMS_RELATIVE, width, height))
    }

    public override init(_ source: HViewGroup.LayoutParams) {
      super.init(owned: hydroid_view_params_convert(HYDROID_VIEW_PARAMS_RELATIVE, source.handle))
    }

    override init(owned: OpaquePointer) {
      super.init(owned: owned)
    }

    /// Adds a rule about the layout.
    public func addRule(_ rule: Rule) {
      hydroid_view_params_set_rule(handle, rule.rawValue, -1)
    }

    /// Adds a rule about the subview with `id` as its `viewId`.
    public func addRule(_ rule: Rule, _ id: Int32) {
      hydroid_view_params_set_rule(handle, rule.rawValue, id)
    }

    public func removeRule(_ rule: Rule) {
      hydroid_view_params_set_rule(handle, rule.rawValue, 0)
    }

    /// The `viewId` the rule is about, -1 for one about the layout, or 0 where there is none.
    /// A layout turns the rules of the start and the end into those of the left and the right.
    public func getRule(_ rule: Rule) -> Int32 {
      hydroid_view_params_get_rule(handle, rule.rawValue)
    }

    /// Whether a rule about a subview that is not there, or gone, is about the layout instead.
    public var alignWithParent: Bool {
      get { self[HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT] != 0 }
      set { self[HYDROID_VIEW_PARAMS_ALIGN_WITH_PARENT] = newValue ? 1 : 0 }
    }
  }
}
