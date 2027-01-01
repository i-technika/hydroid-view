/// Where something goes in a larger space, with the bits of `android.view.Gravity`.
public struct HGravity: OptionSet, Sendable {
  public let rawValue: Int32

  public init(rawValue: Int32) {
    self.rawValue = rawValue
  }

  /// None set in layout params, whose parent then decides.
  public static let unspecified = HGravity(rawValue: -1)

  public static let left = HGravity(rawValue: 0x03)
  public static let right = HGravity(rawValue: 0x05)
  public static let top = HGravity(rawValue: 0x30)
  public static let bottom = HGravity(rawValue: 0x50)
  /// Left, or right where the layout goes from right to left.
  public static let start = HGravity(rawValue: 0x0080_0003)
  /// Right, or left where the layout goes from right to left.
  public static let end = HGravity(rawValue: 0x0080_0005)
  public static let centerHorizontal = HGravity(rawValue: 0x01)
  public static let centerVertical = HGravity(rawValue: 0x10)
  public static let center = HGravity(rawValue: 0x11)
  public static let fillHorizontal = HGravity(rawValue: 0x07)
  public static let fillVertical = HGravity(rawValue: 0x70)
  public static let fill = HGravity(rawValue: 0x77)
}
