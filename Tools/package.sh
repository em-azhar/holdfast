#!/bin/zsh
# Makes the download for other people: build/public/Holdfast.dmg
# It is signed without a certificate on purpose. A development certificate would put
# the owner's email address inside the app.
cd "${0:A:h}/.." || exit 1
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer; unset SDKROOT
xcodegen generate --quiet
out=build/public; mkdir -p $out
xcodebuild -project Holdfast.xcodeproj -scheme Holdfast -configuration Release -derivedDataPath build/public-derived \
  ONLY_ACTIVE_ARCH=NO CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build > $out/build.log 2>&1 \
  || { grep -E "error:" $out/build.log | sort -u; echo "BUILD FAILED"; exit 1; }
stage=$out/stage; rm -rf $stage $out/Holdfast.dmg; mkdir -p $stage
ditto build/public-derived/Build/Products/Release/Holdfast.app $stage/Holdfast.app
# Debug entries list folders on the Mac that built it, so take them out and sign again.
bin=$stage/Holdfast.app/Contents/MacOS/Holdfast
xcrun strip -S $bin 2>/dev/null || { echo "STRIP FAILED"; exit 1; }
codesign --force --sign - --options runtime --entitlements Holdfast/Holdfast.entitlements $stage/Holdfast.app 2>/dev/null || exit 1
codesign --verify --strict $stage/Holdfast.app || exit 1
if grep -rqa "$HOME" $stage/Holdfast.app; then echo "STOP: the app still contains paths from this Mac"; exit 1; fi
if codesign -dvv $stage/Holdfast.app 2>&1 | grep -q '^Authority='; then echo "STOP: signed with a personal certificate"; exit 1; fi
ln -s /Applications $stage/Applications
cp Tools/first-open.txt "$stage/How to open it.txt"
hdiutil create -quiet -volname Holdfast -srcfolder $stage -fs HFS+ -format UDZO $out/Holdfast.dmg || exit 1
hdiutil verify -quiet $out/Holdfast.dmg || exit 1
lipo -archs $stage/Holdfast.app/Contents/MacOS/Holdfast
shasum -a 256 $out/Holdfast.dmg; du -h $out/Holdfast.dmg | cut -f1
