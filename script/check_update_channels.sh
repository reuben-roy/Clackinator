#!/usr/bin/env bash
set -euo pipefail
app=${1:?supply the built app path}
plist="$app/Contents/Info.plist"
value() { plutil -extract "$1" raw "$plist"; }
links() { otool -L "$1" | grep -F 'Sparkle.framework/'; }
main="$app/Contents/MacOS/Clackinator"
core="$app/Contents/Frameworks/ClackinatorCore.framework/ClackinatorCore"
[[ -x "$main" && -x "$core" ]]
if [[ -f "$main.debug.dylib" ]]; then main="$main.debug.dylib"; fi
if links "$core"; then echo 'Core must not link Sparkle' >&2; exit 1; fi
case "${2:?expected direct or appstore}" in
  direct)
    [[ $(value CFBundleIdentifier) == com.clackinator.direct ]]
    [[ -x "$app/Contents/Frameworks/Sparkle.framework/Sparkle" ]]
    links "$main"
    [[ $(value SUFeedURL) == https://github.com/reuben-roy/Clackinator/releases/latest/download/appcast.xml ]]
    [[ $(value SUPublicEDKey | base64 -D | wc -c) -eq 32 ]]
    for flag in SURequireSignedFeed SURequireFeedBundleIdentifier SUVerifyUpdateBeforeExtraction; do
      [[ $(value "$flag") == true ]]
    done
    for flag in SUEnableAutomaticChecks SUAllowsAutomaticUpdates SUAllowsPackageUpdates; do
      [[ $(value "$flag") == false ]]
    done
    ;;
  appstore)
    [[ $(value CFBundleIdentifier) == com.clackinator.appstore ]]
    [[ -z $(find "$app" -iname '*sparkle*' -print -quit) ]]
    if links "$main" || plutil -p "$plist" | grep -E '"SU[A-Z]'; then
      echo 'Updater found in App Store build' >&2
      exit 1
    fi
    ;;
  *) exit 2 ;;
esac
echo "Verified $2 update policy"
