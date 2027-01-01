#!/bin/bash
# Runs the tests of the review for the code of this branch ("new") and of the base ("old").
set -uo pipefail
device=$1
tests_dir=ios/Tests/HydroidViewTests
for code in new; do
  echo "##### $code"
  if [ $code != new ]; then
    find ios/Sources -name '*.swift' -delete
    if [ $code = old ]; then base=4b88520; else base=980b524; fi
    git checkout -q $base -- ios/Sources
  fi
  git show HEAD:$tests_dir/Natives.swift > natives.txt
  find ios/Tests/HydroidViewTests -name '*.swift' -delete
  cp rv/RCCommon.swift rv/Helpers.swift $tests_dir/
  if [ $code != old ]; then
    cp natives.txt $tests_dir/Natives.swift
    cp rv/ShimNew.swift $tests_dir/
    sed -i '' "s/let isNewCode = true/let isNewCode = true; let codeName = \"$code\"/" $tests_dir/ShimNew.swift
  else
    cp rv/ShimOld.swift $tests_dir/
    echo 'let codeName = "old"' >> $tests_dir/ShimOld.swift
  fi
  ls ios/Sources/HydroidView | tr '\n' ' '
  xcodebuild build-for-testing -scheme hydroid-view -destination "id=$device" \
    -derivedDataPath build/$code > build.log 2>&1 \
    || { grep -E "error:" build.log | sort -u; exit 1; }
  for file in RCCommon; do
    [ $code$file = oldRACommon ] && continue
    [ -f $tests_dir/$file.swift ] || continue
    for t in $(grep -ohE "func test(S1|S2|S3|M1|M2)[A-Za-z0-9]*" $tests_dir/$file.swift | sed 's/func //'); do
      echo "== $t"
      TEST_RUNNER_RV_NIB=$PWD/$code.nib xcodebuild test-without-building -scheme hydroid-view \
        -destination "id=$device" -only-testing:HydroidViewTests/$file/$t \
        -test-timeouts-enabled YES -default-test-execution-time-allowance 900 \
        -maximum-test-execution-time-allowance 900 -derivedDataPath build/$code 2>&1 \
        | grep -aE "^RV\||error:|Executed|crash|Restarting|Fatal" | awk '!seen[$0]++' \
        | cut -c1-2400 || true
    done
  done
done
