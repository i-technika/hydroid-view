#!/bin/bash
set -uo pipefail
device=$1
python3 rv/patch.py
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/new > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/HNativeViewTests/testHasItsHeightWhereItGoesToWithTheLayoutAroundIt -derivedDataPath build/new 2>&1 | grep -aE "^DBG|error:|Executed|Fatal"
