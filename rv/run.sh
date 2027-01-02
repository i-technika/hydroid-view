#!/bin/bash
set -uo pipefail
device=$1; T=ios/Tests/HydroidViewTests
cp $T/Natives.swift natives.txt; find $T -name '*.swift' -delete; cp natives.txt $T/Natives.swift
cp rv/ShimNew.swift $T/; echo 'let codeName = "new"' >> $T/ShimNew.swift
cp rv/{RF,RDCommon,Helpers,RENew,ShimExcess}.swift $T/
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/new > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/RENew/testV1Leftovers -derivedDataPath build/new 2>&1 | cut -c1-600 > t.log
grep -aE "^RV\||error:|Executed|crash|Restarting|Fatal|reason:" t.log | awk '!seen[$0]++'
echo "CRUMB $(cat /tmp/crumb.txt)"
sleep 20; ls -t ~/Library/Logs/DiagnosticReports | head
for f in $(ls -t ~/Library/Logs/DiagnosticReports/*.ips | head -2); do python3 - "$f" <<'PY'
import json,sys
t=open(sys.argv[1]).read(); h,b=t.split('\n',1); j=json.loads(b)
print('CRASH',sys.argv[1],j.get('exception'),j.get('termination'),j.get('asi'))
th=[x for x in j['threads'] if x.get('triggered')][0]['frames']; im=j['usedImages']
print('CRASH frames',len(th))
for x in th[:70]+th[-25:]: print('CRASH',im[x['imageIndex']].get('name'),x.get('symbol','?')[:150],x.get('sourceFile',''),x.get('sourceLine',''))
PY
done
