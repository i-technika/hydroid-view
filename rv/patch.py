p="ios/Sources/HydroidView/HNode.swift"; s=open(p).read()
s=s.replace("  /// A view is new in the layout, which may move this one.\n","""  var isReq: Int32 { self[HYDROID_VIEW_LAYOUT_REQUESTED] }
  var trace: String {
    let v = view!
    return "parent \\(parent != nil) new \\(isNew) req \\(self[HYDROID_VIEW_LAYOUT_REQUESTED]) frame \\(v.frame) wrapper \\(v.superview?.frame ?? .zero) safe \\(v.safeAreaInsets.bottom) outer \\(v.superview?.safeAreaInsets.bottom ?? -1) outer2 \\(v.superview?.superview?.safeAreaInsets.bottom ?? -1) measured \\(measuredHeight) as \\(insetsAsMeasured?.map { $0.bottom } ?? []) first \\(insetsAsFirstMeasured?.map { $0.bottom } ?? []) growths \\(growths) excess \\(String(describing: excess))"
  }
  /// A view is new in the layout, which may move this one.
""",1)
s=s.replace("    fitting.width += excess?","    if debugOn { print(\"DBG measure\", view.safeAreaInsets.bottom, view.frame, fitting, width, height, excess as Any) }\n    fitting.width += excess?",1)
open(p,"w").write("nonisolated(unsafe) var debugOn = false\n"+s)
p="ios/Sources/HydroidView/HView.swift"; s=open(p).read()
s=s.replace("    for new in newViews.nodes { new.updateInsets() }\n","""    if debugOn { for n in newViews.nodes { print("DBG note0", tag, newViews.rounds, isLastForInsets, n.trace) } }
    for new in newViews.nodes { new.updateInsets() }
    if debugOn { for n in newViews.nodes { print("DBG note1", tag, newViews.rounds, n.trace) } }
""",1)
open(p,"w").write(s)
p="ios/Tests/HydroidViewTests/HNativeViewTests.swift"; s=open(p).read()
i=s.index("func testHasItsHeightWhereItGoesToWithTheLayoutAroundIt")
t=s[i:]
t=t.replace("for isLate in [false, true] {","for isLate in [true] {",1).replace("for count in 1...6 {","for count in 4...5 {",1)
t=t.replace("        group.actions[count] = {","        debugOn = true; group.tag = 1; second.tag = 2; print(\"DBG ==== \", count)\n        group.actions[count] = {\n          print(\"DBG action\", card.hydroidNode.trace)",1)
t=t.replace("        if inner.superview !== second {","        print(\"DBG gone\", group.layouts, card.hydroidNode.trace)\n        if inner.superview !== second {",1)
t=t.replace("        for _ in 1...3 {\n          card","        for _ in 1...3 {\n          print(\"DBG before\", card.hydroidNode.trace, second.node.isReq)\n          card",1)
t=t.replace("          window.layoutIfNeeded()\n        }\n        XCT","          print(\"DBG req\", second.node.isReq, inner.node.isReq)\n          window.layoutIfNeeded()\n          print(\"DBG after\", card.hydroidNode.trace, inner.frame, second.node.isReq)\n        }\n        debugOn = false\n        XCT",1)
open(p,"w").write(s[:i]+t)
