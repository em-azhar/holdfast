#!/bin/zsh
# Builds once, then runs the test groups side by side. Usage: Tools/test.sh [group ...]
cd "${0:A:h}/.." || exit 1
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; unset SDKROOT
mkdir -p build; xcodegen generate --quiet
groups=("$@"); [ $# -eq 0 ] && groups=(EngineTests ShapeTests SystemTests RenderTests/testWindows RenderTests/testIndicators)
xcodebuild -project Holdfast.xcodeproj -scheme Holdfast -configuration Debug -derivedDataPath build build-for-testing > build/build.log 2>&1 \
  || { grep -E "error:" build/build.log | sort -u | head -30; echo "BUILD FAILED"; exit 1; }
run=$(ls -t build/Build/Products/*.xctestrun | head -1)
pids=()
for g in $groups; do
  log=build/test-${g//\//-}.log
  xcodebuild test-without-building -xctestrun "$run" -destination 'platform=macOS,arch=arm64' -only-testing:HoldfastTests/$g > $log 2>&1 &
  pids+=($!)
done
bad=0
for p in $pids; do wait $p || bad=1; done
for g in $groups; do
  log=build/test-${g//\//-}.log
  echo "== $g: $(grep -E 'Executed [0-9]+ test' $log | tail -1 | xargs)"
  grep -E "error:|SHAPES|SCRIBBLES|RECOGNISE|TEMPLATES|CONTROL|SETUPCPU" $log | sort -u | cut -c1-300
done
[ $bad -eq 0 ] && echo "ALL PASSED" || { echo "SOMETHING FAILED"; exit 1; }
