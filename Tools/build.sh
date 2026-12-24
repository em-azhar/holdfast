#!/bin/zsh
# Makes the finished app in dist/Holdfast.app
cd "${0:A:h}/.." || exit 1
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; unset SDKROOT
mkdir -p build; xcodegen generate --quiet
xcodebuild -project Holdfast.xcodeproj -scheme Holdfast -configuration Release -derivedDataPath build/release \
  ONLY_ACTIVE_ARCH=NO build > build/release.log 2>&1 || { grep -E "error:" build/release.log | sort -u; echo "BUILD FAILED"; exit 1; }
mkdir -p dist && rm -rf dist/Holdfast.app && ditto build/release/Build/Products/Release/Holdfast.app dist/Holdfast.app
codesign --verify --strict --verbose=1 dist/Holdfast.app 2>&1
lipo -archs dist/Holdfast.app/Contents/MacOS/Holdfast; du -sh dist/Holdfast.app | cut -f1
