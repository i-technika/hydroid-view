#!/bin/bash
set -uo pipefail
device=$1
go(){ echo "##### $1 $2"
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/$1 > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/HNativeViewTests/testHasTheHeightForWhereAnAppMovesANewView -test-iterations $2 -derivedDataPath build/$1 2>&1 | grep -aE "error:|Executed|Fatal|Restarting" | sed 's/.*HNativeViewTests //' | sort | uniq -c | cut -c1-260; }
sw(){ python3 - "$1" "$2" <<'P'
import sys
p="ios/Tests/HydroidViewTests/HNativeViewTests.swift"
s=open(p).read(); i=s.index("func testHasTheHeightForWhereAnApp"); t=s[i:]; assert sys.argv[1] in t
open(p,"w").write(s[:i]+t.replace(sys.argv[1],sys.argv[2],1))
P
}
go new 1500
sw "runMainQueue()" "RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))"
go old 1500
sw "RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.02))" "_ = 0"
go none 20
