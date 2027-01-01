#!/bin/bash
set -uo pipefail
device=$1; d=ios/Tests/HydroidViewTests
cp $d/Natives.swift n.txt; find $d -name '*.swift' -delete; cp n.txt $d/Natives.swift; cp rv/*.swift $d/; echo 'let codeName = "new"' >> $d/ShimNew.swift
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/new > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
for t in RDCommon/testTrace; do
  echo "== $t $(date +%T)"
  xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/$t \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 480 -maximum-test-execution-time-allowance 480 -derivedDataPath build/new 2>&1 \
    | grep -aE "^DBG|error:|Executed|crash|Restarting|Fatal" | cut -c1-2400 || true
done
