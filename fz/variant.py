import sys
f='ios/Sources/HydroidView/HNode.swift'; s=open(f,encoding='utf-8').read()
def r(a,b):
    global s
    assert s.count(a)==1,a; s=s.replace(a,b)
r('''    let forLabels = sizeForWrappedLabels(of: view, width''','''    let labelsB = HNode.labelsThatWrap(in: view)
    let resistanceB = labelsB.map { $0.contentCompressionResistancePriority(for: .horizontal) }
    for (label, priority) in zip(labelsB, resistanceB) {
      label.setContentCompressionResistancePriority(
        UILayoutPriority(max(priority.rawValue - stepB / 2, 1)), for: .horizontal)
    }
    defer {
      for (label, priority) in zip(labelsB, resistanceB) {
        label.setContentCompressionResistancePriority(priority, for: .horizontal)
      }
    }
    let forLabels = sizeForWrappedLabels(of: view, width''')
r('''        given = UILayoutPriority(min(given.rawValue, max((Float(place) - 0.5) / steps, 1)))''','''        if place != first { given = UILayoutPriority(Float(place) / steps) }''')
r('''    let steps = Float(max(100, count + 1))''','''    let steps = Float(max(100, count + 1))
    stepB = 1 / steps''')
r('''  private var yielding: [Yielding] = []''','''  private var yielding: [Yielding] = []
  private var stepB: Float = 0.01''')
open(f,'w',encoding='utf-8',newline='\n').write(s)
