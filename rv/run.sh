#!/bin/bash
# run.sh <device> <group>: the tests of the fourth round on this code
set -uo pipefail
device=$1; T=ios/Tests/HydroidViewTests
cp $T/Natives.swift natives.txt; find $T -name '*.swift' -delete; cp natives.txt $T/Natives.swift
cp rv/ShimNew.swift $T/; echo 'let codeName = "new"' >> $T/ShimNew.swift
case $2 in
  moves) cp rv/{RF,RDCommon,Helpers,RENew,ShimExcess}.swift $T/; tests="RF/testW1Trace RF/testW5ManyGrowths RF/testW8MovedFromOutside RF/testW9PlacedByHeight RF/testW3MovedBetween RENew/testV1Leftovers RENew/testV2AskedThenMoved RF/testW4AddedWhileScrolled RF/testW2Bar RF/testW2Scroll RF/testW2Spacer";;
  places) cp rv/{RF,RDCommon,Helpers,RENew,ShimExcess}.swift $T/; tests="RDCommon/testU2Bars RDCommon/testU3Animation RDCommon/testU1bPixels RDCommon/testU1Nested RDCommon/testU6MovedAfterwards RDCommon/testU12CostAtTheEdge RDCommon/testU11OneAtATime RF/testW7AskedForSize RF/testW2Nested";;
  again) cp rv/{RZ,ZA,RDCommon,Helpers,ShimExcess}.swift $T/; tests="RZ/testZ2Limits RZ/testZ1StaysNew RZ/testZ3Edge RZ/testZ4Shown RZ/testZ6Sizes RZ/testZ7Events ZA/testScrollViews RZ/testZ8Time RZ/testZ5Asking";;
  texts) cp rv/{TX,RVTests,TCTests}.swift $T/; tests="TX/testY1ListContent TX/testY2TextView TCTests/testChanges TX/testX1Kinds RVTests/testH1Trees RVTests/testF1Shapes RVTests/testK1Nested RVTests/testK5NestedInUIKit RVTests/testJ1Screens RVTests/testJ3Ties RVTests/testJ4Areas RVTests/testD1Moves RVTests/testS16Screens TX/testX2b";;
esac
xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" -derivedDataPath build/new > build.log 2>&1 || { grep -E "error:" build.log | sort -u; exit 1; }
for t in $tests; do
  echo "== $t $(date +%T)"
  xcodebuild test-without-building -scheme hydroid-view -destination "id=$device" -only-testing:HydroidViewTests/$t \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 480 -maximum-test-execution-time-allowance 480 -derivedDataPath build/new 2>&1 \
    | grep -aE "^RV\||error:|Executed|crash|Restarting|Fatal|reason:" | awk '!seen[$0]++' | cut -c1-3000 || true
done
