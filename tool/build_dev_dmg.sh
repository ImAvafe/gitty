#!/bin/zsh
# Builds "GitDash Dev.dmg": a small launcher app that runs `flutter run -d
# macos` in this checkout, in the background with no Terminal window, so the
# app starts from source. Flutter's output goes to ~/Library/Logs/GitDash
# Dev.log. The checkout's path and this shell's PATH (for flutter, git and
# CocoaPods) are built in: run this again if either changes.
#
#   tool/build_dev_dmg.sh        → GitDash Dev.dmg, at the project root
set -euo pipefail

repo=$(cd "$(dirname "$0")/.." && pwd)
out="$repo/build/dev-launcher"
app="$out/stage/GitDash Dev.app"
dmg="$repo/GitDash Dev.dmg"

rm -rf "$out"
mkdir -p "$out/stage"

# The launcher: an AppleScript applet. It starts flutter detached, with its
# output in a log, and quits; a second press while it runs does nothing.
cat > "$out/launcher.applescript" <<APPLESCRIPT
on run
	set repo to "$repo"
	set envPath to "$PATH"
	set logFile to (POSIX path of (path to library folder from user domain)) & "Logs/GitDash Dev.log"
	try
		do shell script "test -f " & quoted form of (repo & "/pubspec.yaml")
	on error
		display alert "GitDash's source isn't at " & repo message "Move it back, or run tool/build_dev_dmg.sh again from its new place." as critical
		return
	end try
	try
		do shell script "pgrep -f " & quoted form of ("[f]lutter_tools.snapshot run -d macos") & " >/dev/null"
		return
	end try
	do shell script "cd " & quoted form of repo & " && export PATH=" & quoted form of envPath & " && nohup flutter run -d macos > " & quoted form of logFile & " 2>&1 < /dev/null &"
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
