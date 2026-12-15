#!/bin/zsh
# Builds "GitDash Dev.dmg": a small launcher app that opens Terminal and runs
# `flutter run -d macos` in this checkout, so the app starts from source with
# hot reload and its logs in view. The checkout's path is baked in: run this
# again if the repository moves.
#
#   tool/build_dev_dmg.sh        → GitDash Dev.dmg, at the project root
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
out="$repo/build/dev-launcher"
app="$out/stage/GitDash Dev.app"
dmg="$repo/GitDash Dev.dmg"

rm -rf "$out"
mkdir -p "$out/stage"

# The launcher: an AppleScript applet. Terminal runs the command in a login
# shell, so `flutter` resolves from the user's PATH.
cat > "$out/launcher.applescript" <<APPLESCRIPT
on run
	set repo to "$repo"
	try
		do shell script "test -f " & quoted form of (repo & "/pubspec.yaml")
	on error
		display alert "GitDash's source isn't at " & repo message "Move it back, or run tool/build_dev_dmg.sh again from its new place." as critical
		return
	end try
	tell application "Terminal"
		activate
		do script "cd " & quoted form of repo & " && flutter run -d macos"
	end tell
end run
APPLESCRIPT
osacompile -o "$app" "$out/launcher.applescript"

# Its own name, id and the app's icon.
plist="$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName GitDash Dev" "$plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string io.github.imavafe.gitdash.dev-launcher" "$plist" 2>/dev/null ||
  /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier io.github.imavafe.gitdash.dev-launcher" "$plist"
iconset="$out/AppIcon.iconset"
icons="$repo/macos/Runner/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$iconset"
for size in 16 32 128 256 512; do
  cp "$icons/app_icon_$size.png" "$iconset/icon_${size}x${size}.png"
  cp "$icons/app_icon_$((size * 2)).png" "$iconset/icon_${size}x${size}@2x.png" 2>/dev/null ||
    sips -z $((size * 2)) $((size * 2)) "$icons/app_icon_1024.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns -o "$app/Contents/Resources/applet.icns" "$iconset"
codesign --force --sign - "$app"

# The disk image: the launcher beside a link to Applications.
ln -s /Applications "$out/stage/Applications"
hdiutil create -volname "GitDash Dev" -srcfolder "$out/stage" -ov -format UDZO "$dmg" >/dev/null
echo "$dmg"
