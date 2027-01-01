V='ios/Sources/HydroidView/HView.swift'; N='ios/Sources/HydroidView/HNode.swift'
def sub(f,a,b):
    s=open(f,encoding='utf-8').read(); assert s.count(a)==1,(s.count(a),a); open(f,'w',encoding='utf-8',newline='\n').write(s.replace(a,b))
import re
s=open(V,encoding='utf-8').read(); s=re.sub(r'(private func noteSafeAreas\(\) \{\n)(    //.*\n)+    for new in newViews.nodes \{.*\n',r'\1',s); open(V,'w',encoding='utf-8',newline='\n').write(s)
sub(V,'''  private func noteSafeAreas() {
''','''  private func noteSafeAreas() {
    if (HNode.way == "layout" || HNode.way == "both") { for node in newViews.nodes { if node.view?.superview !== self { node.view?.superview?.layoutIfNeeded() } } }
    HNode.rounds.append(newViews.nodes.count)
    for node in newViews.nodes { if let view = node.view { HNode.stale.append((view, view.safeAreaInsets.bottom * 1000 + view.bounds.height)) } }
    ''')
sub(V,'if newViews.rounds < 10 &&','if newViews.rounds < (HNode.way == "limit" || HNode.way == "both" ? 40 : 10) &&')
sub(N,'  /// Puts the view where the core has it.','''  static var way = ""
  static var rounds: [Int] = []
  static var stale: [(UIView, CGFloat)] = []

  /// Puts the view where the core has it.''')
