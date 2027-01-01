import CHydroidView
import UIKit
import XCTest

@testable import HydroidView

/// Wants what the data says, as `Leaf` in golden/ does on Android.
private class Leaf: HView {
  var wanted: (width: Int32, height: Int32, area: Int32, baseline: Int32) = (0, 0, 0, -1)

  override func onMeasure(_ widthSpec: HMeasureSpec, _ heightSpec: HMeasureSpec) {
    let width = HView.resolveSizeAndState(max(wanted.width, suggestedMinimumWidth), widthSpec)
    let got = max(width & HView.measuredSizeMask, 1)
    let height = wanted.area == 0 ? wanted.height : (wanted.area + got - 1) / got
    setMeasuredDimension(
      width, HView.resolveSizeAndState(max(height, suggestedMinimumHeight), heightSpec))
  }

  override var baseline: Int32 { wanted.baseline }
}

/// A view of a tree, made from the tokens that golden/README.md has.
@MainActor
private class Item {
  let depth: Int
  let view: HView
  private var params: HViewGroup.LayoutParams?

  init(depth: Int, kind: Substring) {
    self.depth = depth
    switch hydroid_view_kind(rawValue: UInt32(kind)!) {
    case HYDROID_VIEW_KIND_VIEW: view = Leaf()
    case HYDROID_VIEW_KIND_FRAME_LAYOUT: view = HFrameLayout()
    case HYDROID_VIEW_KIND_LINEAR_LAYOUT: view = HLinearLayout()
    case HYDROID_VIEW_KIND_RELATIVE_LAYOUT: view = HRelativeLayout()
    case HYDROID_VIEW_KIND_TABLE_LAYOUT: view = HTableLayout()
    case HYDROID_VIEW_KIND_TABLE_ROW: view = HTableRow()
    case HYDROID_VIEW_KIND_GRID_LAYOUT: view = HGridLayout()
    case HYDROID_VIEW_KIND_SPACE: view = HSpace()
    case HYDROID_VIEW_KIND_CONSTRAINT_LAYOUT: view = HConstraintLayout()
    case HYDROID_VIEW_KIND_GUIDELINE: view = HGuideline(frame: .zero)
    case HYDROID_VIEW_KIND_PLACEHOLDER: view = HPlaceholder()
    case HYDROID_VIEW_KIND_BARRIER: view = HBarrier()
    case HYDROID_VIEW_KIND_CONSTRAINT_GROUP: view = HGroup()
    case HYDROID_VIEW_KIND_FLOW: view = HFlow()
    default: fatalError("No view of kind \(kind)")
    }
  }

  func apply(_ tokens: ArraySlice<Substring>) {
    params = nil
    for token in tokens { apply(token) }
    if let params = params { view.layoutParams = params }
  }

  private func apply(_ token: Substring) {
    let parts = token.dropFirst().split(separator: "=", maxSplits: 1)
    let list = (parts.last ?? "").split(separator: ",")
    let ints = list.compactMap { Int32($0) }
    // Of an attribute.
    let key = parts.count == 2 ? Int32(parts[0])! : 0
    let attr = UInt32(key)
    let float = list.count == 1 ? Float(list[0]) ?? 0 : 0
    let handle = view.node.handle
    switch token.first! {
    case "L":
      (view as! Leaf).wanted = (ints[0], ints[1], ints[2], ints[3])
      view.requestLayout()
    case "l": view.requestLayout()
    case "i" where key == 0: view.visibility = HVisibility(rawValue: ints[0])!
    case "i": view.node[hydroid_view_attr(rawValue: attr)] = ints[0]
    case "f": hydroid_view_set_float(handle, hydroid_view_attr(rawValue: attr), float)
    case "P": view.setPadding(ints[0], ints[1], ints[2], ints[3])
    case "Q": view.setPaddingRelative(ints[0], ints[1], ints[2], ints[3])
    case "D": hydroid_view_linear_set_divider_size(handle, ints[0], ints[1])
    case "t":
      let table = view as! HTableLayout
      switch ints[0] {
      case 0: table.setColumnCollapsed(ints[1], true)
      case 1: table.setColumnShrinkable(ints[1], true)
      default: table.setColumnStretchable(ints[1], true)
      }
    case "I": (view as! HConstraintHelper).referencedIds = ints
    case "w": apply(ints[0], to: view as! HFlow, hydroid_view_flow_attr(rawValue: attr))
    case "x": apply(float, to: view as! HFlow, hydroid_view_flow_attr(rawValue: attr))
    case "p":
      let kind = hydroid_view_params_kind(rawValue: UInt32(ints[0]))
      params = .wrap(hydroid_view_params_create(kind, ints[1], ints[2]))
    default: applyToParams(token, attr, ints, float)
    }
  }

  // The core does not tell what a Flow has, so that only its layout says whether the properties are
  // the right ones.

  private func apply(_ value: Int32, to flow: HFlow, _ attr: hydroid_view_flow_attr) {
    let style = HFlow.ChainStyle(rawValue: value)
    switch attr {
    case HYDROID_VIEW_FLOW_ORIENTATION: flow.orientation = HFlow.Orientation(rawValue: value)!
    case HYDROID_VIEW_FLOW_WRAP_MODE: flow.wrapMode = HFlow.WrapMode(rawValue: value)!
    case HYDROID_VIEW_FLOW_HORIZONTAL_ALIGN:
      flow.horizontalAlign = HFlow.HorizontalAlign(rawValue: value)!
    case HYDROID_VIEW_FLOW_VERTICAL_ALIGN:
      flow.verticalAlign = HFlow.VerticalAlign(rawValue: value)!
    case HYDROID_VIEW_FLOW_HORIZONTAL_GAP: flow.horizontalGap = value
    case HYDROID_VIEW_FLOW_VERTICAL_GAP: flow.verticalGap = value
    case HYDROID_VIEW_FLOW_MAX_ELEMENTS_WRAP: flow.maxElementsWrap = value
    case HYDROID_VIEW_FLOW_HORIZONTAL_STYLE: flow.horizontalStyle = style!
    case HYDROID_VIEW_FLOW_VERTICAL_STYLE: flow.verticalStyle = style!
    case HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_STYLE: flow.firstHorizontalStyle = style
    case HYDROID_VIEW_FLOW_FIRST_VERTICAL_STYLE: flow.firstVerticalStyle = style
    case HYDROID_VIEW_FLOW_LAST_HORIZONTAL_STYLE: flow.lastHorizontalStyle = style
    case HYDROID_VIEW_FLOW_LAST_VERTICAL_STYLE: flow.lastVerticalStyle = style
    default: fatalError("No attribute \(attr.rawValue) of a flow")
    }
  }

  private func apply(_ value: Float, to flow: HFlow, _ attr: hydroid_view_flow_attr) {
    switch attr {
    case HYDROID_VIEW_FLOW_HORIZONTAL_BIAS: flow.horizontalBias = value
    case HYDROID_VIEW_FLOW_VERTICAL_BIAS: flow.verticalBias = value
    case HYDROID_VIEW_FLOW_FIRST_HORIZONTAL_BIAS: flow.firstHorizontalBias = value
    case HYDROID_VIEW_FLOW_FIRST_VERTICAL_BIAS: flow.firstVerticalBias = value
    case HYDROID_VIEW_FLOW_LAST_HORIZONTAL_BIAS: flow.lastHorizontalBias = value
    case HYDROID_VIEW_FLOW_LAST_VERTICAL_BIAS: flow.lastVerticalBias = value
    default: fatalError("No attribute \(attr.rawValue) of a flow")
    }
  }

  private func applyToParams(_ token: Substring, _ attr: UInt32, _ ints: [Int32], _ float: Float) {
    let handle = params!.handle
    switch token.first! {
    case "a": params![hydroid_view_params_attr(rawValue: attr)] = ints[0]
    case "b": hydroid_view_params_set_float(handle, hydroid_view_params_attr(rawValue: attr), float)
    case "r": hydroid_view_params_set_rule(handle, Int32(attr), ints[0])
    case "g":
      let weight = Float(token.split(separator: ",").last!)!
      let spec = hydroid_view_grid_spec(
        start: ints[0], size: ints[1], alignment: ints[2], weight: weight)
      hydroid_view_params_set_grid_spec(handle, attr != 0, spec)
    case "c":
      hydroid_view_params_set_constraint(
        handle, hydroid_view_constraint_attr(rawValue: attr), ints[0])
    case "d":
      hydroid_view_params_set_constraint_float(
        handle, hydroid_view_constraint_attr(rawValue: attr), float)
    case "R":
      (params as! HConstraintLayout.LayoutParams).dimensionRatio = String(token.dropFirst())
    default: fatalError("No token \(token)")
    }
  }
}

/// `tests/GoldenTest.cpp` for the views of UIKit: the same data, up to the frames UIKit has.
@MainActor
final class HGoldenTests: XCTestCase {
  /// Of the 400 in a file, as all of them take over a minute. The core is compared with all.
  private let treesOfFile = 80

  private var items: [Item] = []

  func testPutsViewsWhereAndroidDoes() throws {
    let data = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../golden/data").standardizedFileURL
    let files = try FileManager.default.contentsOfDirectory(atPath: data.path)
      .filter { $0.hasSuffix(".txt") }.sorted()
    XCTAssertGreaterThanOrEqual(files.count, 10)
    let differences = try String(
      contentsOf: data.appendingPathComponent("../differences.txt").standardizedFileURL,
      encoding: .utf8
    )
    .split(separator: "\n").filter { !$0.hasPrefix("#") }.map { $0.split(separator: " ") }
    var skipped = 0
    for file in files {
      let text = try String(contentsOf: data.appendingPathComponent(file), encoding: .utf8)
      var layouts = 0
      var tree = ""
      var problem: String?
      var measures = 0
      var isDifferent = false
      for line in text.split(separator: "\n") {
        let words = line.split(separator: " ")
        if words[0] == "C" {
          if let problem = problem { XCTFail("\(file), \(tree): \(problem)") }
          tree = String(line)
          problem = nil
          measures = 0
          items = []
          if Int(words[1])! == treesOfFile { break }
        } else if problem == nil {
          if words[0] == "M" {
            measures += 1
            isDifferent = differences.contains {
              "\($0[0]).txt" == file && "C \($0[1])" == tree && Int($0[2]) == measures
            }
          } else if words[0] == "F" {
            layouts += 1
            if isDifferent {
              // The tests of the core see to what it is instead.
              skipped += 1
              continue
            }
          }
          problem = run(words, comparing: !isDifferent)
        }
      }
      XCTAssertGreaterThan(layouts, treesOfFile * 3, file)
    }
    items = []
    XCTAssertGreaterThan(skipped, 0)
  }

  /// Does what the line says, and gives what is not as on Android.
  private func run(_ words: [Substring], comparing: Bool) -> String? {
    func item(_ word: Int) -> Item { items[Int(words[word])!] }
    switch words[0] {
    case "X": return nil
    case "V":
      let new = Item(depth: Int(words[1])!, kind: words[2])
      new.apply(words[3...])
      if let parent = items.last(where: { $0.depth == new.depth - 1 }) {
        parent.view.addSubview(new.view)
      }
      items.append(new)
    case "A":
      let new = Item(depth: item(1).depth + 1, kind: words[3])
      new.apply(words[4...])
      insert(new.view, in: item(1).view, at: Int(words[2])!)
      items.append(new)
    case "R": item(1).view.removeFromSuperview()
    case "B":
      item(1).view.removeFromSuperview()
      insert(item(1).view, in: item(2).view, at: Int(words[3])!)
    case "S": item(1).apply(words[2...])
    case "M":
      let node = items[0].view.node
      node.whileLayingOut {
        node.measure(
          HMeasureSpec(rawValue: Int32(words[1])!), HMeasureSpec(rawValue: Int32(words[2])!))
        node.layout(0, 0, node.measuredWidth, node.measuredHeight)
      }
      if !comparing { return nil }
      let size = [
        node[HYDROID_VIEW_MEASURED_WIDTH_AND_STATE], node[HYDROID_VIEW_MEASURED_HEIGHT_AND_STATE],
      ]
      if size != words[3...].map({ Int32($0)! }) { return "measured \(size), not \(words[3...])" }
    case "F":
      for (index, wanted) in words[1...].enumerated() {
        if let problem = compare(items[index].view, with: wanted) {
          return "view \(index) \(problem)"
        }
      }
    default: return "has a line \(words[0])"
    }
    return nil
  }

  private func insert(_ view: UIView, in parent: UIView, at index: Int) {
    if index < 0 { parent.addSubview(view) } else { parent.insertSubview(view, at: index) }
  }

  private func compare(_ view: HView, with wanted: Substring) -> String? {
    let node = view.node
    if wanted == "-" { return view.visibility == .gone ? nil : "is not gone" }
    if wanted == "." { return nil }
    let sides = [HYDROID_VIEW_LEFT, HYDROID_VIEW_TOP, HYDROID_VIEW_RIGHT, HYDROID_VIEW_BOTTOM]
      .map { node[$0] }
    if sides != wanted.split(separator: ",").map({ Int32($0)! }) {
      return "is at \(sides), not \(wanted)"
    }
    // The first one is in no group that would place it.
    if view === items[0].view { return nil }
    let frame = view.frame
    let shown = [frame.minX, frame.minY, frame.width, frame.height].map {
      Int(($0 * view.pixelScale).rounded())
    }
    // One that is less than nothing on Android is nothing in UIKit.
    let (left, top) = (Int(sides[0]), Int(sides[1]))
    let expected = [left, top, max(0, Int(sides[2]) - left), max(0, Int(sides[3]) - top)]
    return shown == expected ? nil : "has the frame \(shown), not \(expected)"
  }
}
