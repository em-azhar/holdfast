#!/bin/zsh
# Makes the finished app in dist/Holdfast.app, or in the folder you name: Tools/build.sh dist/1.1
cd "${0:A:h}/.." || exit 1
out="${1:-dist}"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; unset SDKROOT
mkdir -p build; xcodegen generate --quiet
xcodebuild -project Holdfast.xcodeproj -scheme Holdfast -configuration Release -derivedDataPath build/release \
  ONLY_ACTIVE_ARCH=NO build > build/release.log 2>&1 || { grep -E "error:" build/release.log | sort -u; echo "BUILD FAILED"; exit 1; }
mkdir -p "$out" && rm -rf "$out/Holdfast.app" && ditto build/release/Build/Products/Release/Holdfast.app "$out/Holdfast.app"
codesign --verify --strict --verbose=1 "$out/Holdfast.app" 2>&1
lipo -archs "$out/Holdfast.app/Contents/MacOS/Holdfast"; du -sh "$out/Holdfast.app" | cut -f1
