#!/bin/bash
set -uo pipefail
device=$1; T=ios/Tests/HydroidViewTests
[ $2 = old ] && git checkout -q 53b96d62507532dba9bde9cde46b7d39a2c3117e -- ios/Sources
cp $T/Natives.swift natives.txt; find $T -name '*.swift' -delete; cp natives.txt $T/Natives.swift
cp rv/ShimNew.swift $T/; echo "let codeName = \"$2\"" >> $T/ShimNew.swift
cp rv/{RF,RDCommon,Helpers,RENew,ShimExcess}.swift $T/
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/x > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/RDCommon/testU11OneAtATime -derivedDataPath build/x > t.log 2>&1 &
p=$!
for i in $(seq 60); do sleep 5; grep -q "U11|scroll 100" t.log && break; done
sleep 15
x=$(pgrep -x xctest | tail -1); [ -z "$x" ] && x=$(pgrep -f "xctest" | tail -1); ps -p $x -o pid,command | cut -c1-200
sample $x 10 -file s.txt >/dev/null 2>&1
echo "SAMPLE top"; grep -n "Sort by top of stack" -A45 s.txt
echo "SAMPLE tree"; python3 - <<'PY'
import re,collections
c=collections.Counter(); tot=0; stack=[]
for l in open('s.txt',errors='replace'):
    if l.startswith('Total number'): break
    m=re.match(r'^([ +!:|]*)(\d+) (.*?)  \(in (.*?)\)(.*)',l)
    if not m: continue
    d=len(m[1]); n=int(m[2]); line=re.search(r'(\w+\.swift:\d+)',m[5]); name=m[3][:110]+' '+(line[1] if line else '')
    while stack and stack[-1][0]>=d: stack.pop()
    if name not in [s[1] for s in stack]: c[name]+=n
    stack.append((d,name))
for k,v in c.most_common(110): print('TREE',v,k)
PY
wait $p; grep -a "U11|" t.log
