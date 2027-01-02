f='ios/Sources/HydroidView/HNode.swift'; s=open(f,encoding='utf-8').read()
def r(a,b):
    global s
    assert s.count(a)==1,a; s=s.replace(a,b)
r('resistanceStep = count > 1 ? 1 / steps : 0','resistanceStep = count > 1 ? 1 / steps : 0.5 / steps')
open(f,'w',encoding='utf-8',newline='\n').write(s)
