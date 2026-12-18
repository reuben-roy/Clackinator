#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")/.."
version=${1:?usage: package_direct_release.sh VERSION PREVIOUS_BUILD}
previous=${2:?supply the highest previously allocated build number}
identity=${DEVELOPER_ID_APPLICATION:?set Developer ID Application signing identity}
profile=${NOTARY_KEYCHAIN_PROFILE:?set notarytool Keychain profile}
[[ "$version" =~ ^[0-9]+(\.[0-9]+)+$ && "$previous" =~ ^[0-9]+$ ]] || { echo "Validation failed at $0:$LINENO" >&2; exit 1; }
account=com.clackinator.direct
derived="$PWD/build/DirectDerivedData"
bin="$derived/SourcePackages/artifacts/sparkle/Sparkle/bin"
mkdir -p build
work=$(mktemp -d "$PWD/build/candidate.XXXXXX")
export_dir="$work/export"
mkdir "$work/stage" "$export_dir"
app="$work/stage/Clackinator.app"
image="ClackinatorDirect-$version.dmg"
dmg="$export_dir/$image"
feed="$export_dir/appcast.xml"

xcodebuild -project Clackinator.xcodeproj -scheme ClackinatorDirect \
  -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath "$derived" -onlyUsePackageVersionsFromResolvedFile \
  CODE_SIGNING_ALLOWED=NO ONLY_ACTIVE_ARCH=NO build

ditto "$derived/Build/Products/Release/Clackinator.app" "$app"
info() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
build=$(info CFBundleVersion)
[[ "$build" =~ ^[0-9]+$ && "$build" -gt "$previous" ]] || { echo "Build $build must exceed $previous" >&2; exit 1; }
[[ $(info CFBundleShortVersionString) == "$version" && $(info CFBundleIdentifier) == "$account" ]] || { echo "Validation failed at $0:$LINENO" >&2; exit 1; }
[[ $("$bin/generate_keys" --account "$account" -p) == "$(info SUPublicEDKey)" ]] || { echo "Validation failed at $0:$LINENO" >&2; exit 1; }
./script/check_update_channels.sh "$app" direct

sign() { codesign --force --sign "$identity" --options runtime --timestamp "$1"; }
frameworks="$app/Contents/Frameworks"
sparkle="$frameworks/Sparkle.framework/Versions/B"
for component in XPCServices/Downloader.xpc XPCServices/Installer.xpc Autoupdate Updater.app; do
  sign "$sparkle/$component"
done
sign "$frameworks/Sparkle.framework"
sign "$frameworks/ClackinatorCore.framework"
sign "$app"
codesign --verify --deep --strict "$app"
for binary in "$app/Contents/MacOS/Clackinator" "$frameworks/ClackinatorCore.framework/ClackinatorCore" "$sparkle/Sparkle"; do
  lipo -archs "$binary" | grep -E 'arm64.*x86_64|x86_64.*arm64'
done

notarize() {
  xcrun notarytool submit "$1" --keychain-profile "$profile" --wait --output-format json > "$1.json"
  [[ $(plutil -extract status raw "$1.json") == Accepted ]] || { cat "$1.json"; exit 1; }
  xcrun stapler staple "$2"
  xcrun stapler validate "$2"
}

ditto -c -k --keepParent "$app" "$work/app.zip"
notarize "$work/app.zip" "$app"
spctl -a -vv -t execute "$app"
ln -s /Applications "$work/stage/Applications"
hdiutil create -srcfolder "$work/stage" -volname Clackinator -format UDZO -fs HFS+ "$dmg"
codesign --sign "$identity" --timestamp "$dmg"
notarize "$dmg" "$dmg"
mv "$dmg.json" "$work/image.json"
spctl -a -vv -t open --context context:primary-signature "$dmg"
hdiutil verify "$dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$work/mounted" "$dmg"
detach_image() {
  for delay in 1 2 4; do
    hdiutil detach "$work/mounted" && return 0
    sleep "$delay"
  done
  hdiutil detach "$work/mounted"
}
trap detach_image EXIT
[[ $(readlink "$work/mounted/Applications") == /Applications ]] || { echo "Validation failed at $0:$LINENO" >&2; exit 1; }
mounted="$work/mounted/Clackinator.app"
codesign --verify --deep --strict "$mounted"
xcrun stapler validate "$mounted"
spctl -a -vv -t execute "$mounted"
detach_image
trap - EXIT

url="https://github.com/reuben-roy/Clackinator/releases/download/v$version-build.$build/"
"$bin/generate_appcast" --account "$account" --download-url-prefix "$url" "$export_dir"
"$bin/sign_update" --account "$account" --verify "$feed"
swift script/verify_appcast.swift "$feed" "$dmg" "$version" "$build"
(cd "$export_dir" && shasum -a 256 "$image" > "$image.sha256")
echo "Verified candidate in $export_dir"
