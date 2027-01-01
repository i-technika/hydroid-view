V='ios/Sources/HydroidView/HView.swift'; N='ios/Sources/HydroidView/HNode.swift'
def sub(f,a,b):
    s=open(f,encoding='utf-8').read(); assert s.count(a)==1,(s.count(a),a); open(f,'w',encoding='utf-8',newline='\n').write(s.replace(a,b))
sub(V,'''  private func noteSafeAreas() {
''','''  private func noteSafeAreas() {
    HNode.rounds.append(newViews.nodes.count)
    for node in newViews.nodes { if let view = node.view { HNode.stale.append((view, view.safeAreaInsets.bottom)) } }
    if HNode.way == "layout" { for node in newViews.nodes { node.view?.superview?.layoutIfNeeded() } }
''')
sub(V,'if newViews.rounds < 10 &&','if newViews.rounds < (HNode.way == "limit" ? 40 : 10) &&')
sub(N,'  /// Puts the view where the core has it.','''  static var way = ""
  static var rounds: [Int] = []
  static var stale: [(UIView, CGFloat)] = []

  /// Puts the view where the core has it.''')
