import CHydroidView

/// What a parent asks of a child's width or height, as `android.view.View.MeasureSpec`: a size in
/// pixels and a mode.
public struct HMeasureSpec: Equatable, Sendable {
  public enum Mode: Sendable {
    /// As large as it likes.
    case unspecified
    /// This size.
    case exactly
    /// Up to this size.
    case atMost
  }

  /// The int Android has for it.
  public let rawValue: Int32

  public init(rawValue: Int32) {
    self.rawValue = rawValue
  }

  public init(size: Int32, mode: Mode) {
    let coreMode: hydroid_view_measure_mode
    switch mode {
    case .unspecified: coreMode = HYDROID_VIEW_MEASURE_UNSPECIFIED
    case .exactly: coreMode = HYDROID_VIEW_MEASURE_EXACTLY
    case .atMost: coreMode = HYDROID_VIEW_MEASURE_AT_MOST
    }
    rawValue = hydroid_view_measure_spec_make(size, coreMode)
  }

  /// As large as the view likes.
  public static let unspecified = HMeasureSpec(size: 0, mode: .unspecified)

  public var size: Int32 { hydroid_view_measure_spec_size(rawValue) }

  public var mode: Mode {
    switch hydroid_view_measure_spec_mode(rawValue) {
    case HYDROID_VIEW_MEASURE_EXACTLY: return .exactly
    case HYDROID_VIEW_MEASURE_AT_MOST: return .atMost
    default: return .unspecified
    }
  }
}
