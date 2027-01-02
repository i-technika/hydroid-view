#!/bin/bash
set -uo pipefail
device=$1
for code in new old; do
  [ $code = old ] && git checkout -q $(git rev-parse a0d7b9f) -- ios/Sources
  echo "##### $code"
  xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/$code > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
  for t in HNativeViewTests $([ $code = new ] && echo HViewTests); do
  xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/$t \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 480 -maximum-test-execution-time-allowance 480 -derivedDataPath build/$code 2>&1 \
    | grep -aE "error:|Executed|crash|Restarting|Fatal" | awk '!seen[$0]++' | cut -c1-400
  done
done
