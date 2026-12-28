import XCTest

@testable import HydroidView

final class HMeasureSpecTests: XCTestCase {
  func testHasTheBitsOfAndroid() {
    XCTAssertEqual(HMeasureSpec(size: 5, mode: .unspecified).rawValue, 5)
    XCTAssertEqual(HMeasureSpec(size: 5, mode: .exactly).rawValue, 0x4000_0005)
    XCTAssertEqual(HMeasureSpec(size: 5, mode: .atMost).rawValue, Int32.min + 5)
  }

  func testGivesBackSizeAndMode() {
    for mode in [HMeasureSpec.Mode.unspecified, .exactly, .atMost] {
      let spec = HMeasureSpec(size: 42, mode: mode)
      XCTAssertEqual(spec.size, 42)
      XCTAssertEqual(spec.mode, mode)
    }
  }
}
