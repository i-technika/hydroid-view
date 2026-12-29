import XCTest

@testable import HydroidView

@MainActor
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

  func testResolvesASize() {
    let tooSmall = HView.measuredStateTooSmall
    let limit = HMeasureSpec(size: 40, mode: .atMost)
    let exact = HMeasureSpec(size: 40, mode: .exactly)
    let open = HMeasureSpec(size: 40, mode: .unspecified)
    XCTAssertEqual(HView.resolveSizeAndState(30, limit), 30)
    XCTAssertEqual(HView.resolveSizeAndState(30, limit, tooSmall), 30 | tooSmall)
    XCTAssertEqual(HView.resolveSizeAndState(50, limit), 40 | tooSmall)
    XCTAssertEqual(HView.resolveSizeAndState(50, exact), 40)
    XCTAssertEqual(HView.resolveSizeAndState(50, open), 50)
    XCTAssertEqual(HView.resolveSize(50, limit), 40)
    XCTAssertEqual(HView.getDefaultSize(30, limit), 40)
    XCTAssertEqual(HView.getDefaultSize(30, exact), 40)
    XCTAssertEqual(HView.getDefaultSize(30, open), 30)
  }

  func testCombinesTheStatesOfAWidthAndAHeight() {
    let tooSmall = HView.measuredStateTooSmall
    let shift = HView.measuredHeightStateShift
    let wide = HView()
    wide.setMeasuredDimension(10 | tooSmall, 20)
    let high = HView()
    high.setMeasuredDimension(10, 20 | tooSmall)
    XCTAssertEqual(wide.measuredState, tooSmall)
    XCTAssertEqual(high.measuredState, tooSmall >> shift)
    let state = HView.combineMeasuredStates(wide.measuredState, high.measuredState)
    XCTAssertEqual(state & HView.measuredStateMask, tooSmall)
    XCTAssertEqual((state << shift) & HView.measuredStateMask, tooSmall)
  }

  func testWantsItsMinimumSize() {
    let view = HView()
    view.minimumWidth = 7
    view.minimumHeight = 9
    XCTAssertEqual(view.suggestedMinimumWidth, 7)
    XCTAssertEqual(view.suggestedMinimumHeight, 9)
  }
}
