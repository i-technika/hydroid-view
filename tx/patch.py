f='ios/Sources/HydroidView/HNode.swift'; s=open(f,encoding='utf-8').read()
a='''      if view.bounds.size != size { view.bounds.size = size }
      if view.center != center { view.center = center }
'''
assert s.count(a)==1
s=s.replace(a,'''      switch HNode.way {
      case "center":
        if view.center != center { view.center = center }
        if view.bounds.size != size { view.bounds.size = size }
      case "frame":
        view.frame = CGRect(x: left / scale, y: top / scale, width: size.width, height: size.height)
      default:
        if view.bounds.size != size { view.bounds.size = size }
        if view.center != center { view.center = center }
      }
''')
a='  /// Puts the view where the core has it.'
assert s.count(a)==1
s=s.replace(a,'  static var way = ""\n\n'+a)
open(f,'w',encoding='utf-8',newline='\n').write(s)
