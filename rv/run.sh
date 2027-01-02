#!/bin/bash
set -uo pipefail
device=$1; cp rv/TVProbe.swift ios/Tests/HydroidViewTests/
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/new > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
for t in TVProbe HNativeViewTests HViewTests; do
xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/$t -derivedDataPath build/new 2>&1 | grep -aE "^DBG|error:|Executed|Fatal|Restarting" | awk '!s[$0]++'
done
