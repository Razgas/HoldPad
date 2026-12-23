#!/bin/zsh
# Builds HoldPad.app next to this script. "./build.sh install" also copies it to ~/Applications and opens it.
set -e
cd "${0:A:h}"
APP=build/HoldPad.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/HoldPad.icns "$APP/Contents/Resources/"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift -o "$APP/Contents/MacOS/HoldPad"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.holdpad</string>
<key>CFBundleName</key><string>HoldPad</string>
<key>CFBundleExecutable</key><string>HoldPad</string>
<key>CFBundleIconFile</key><string>HoldPad</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# A real certificate keeps macOS permissions valid across rebuilds; otherwise sign for this Mac only.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP" 2>/dev/null || codesign --force --sign - "$APP"
"$APP/Contents/MacOS/HoldPad" --selftest
if [[ "$1" == install ]]; then
  mkdir -p ~/Applications
  pkill -x HoldPad && sleep 1 || true
  rm -rf ~/Applications/HoldPad.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/HoldPad.app
fi
