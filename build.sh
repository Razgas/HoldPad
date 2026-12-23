#!/bin/zsh
# Builds HoldPad.app and its System Settings pane next to this script.
# "./build.sh install" also copies them to ~/Applications and ~/Library/PreferencePanes and opens the app.
set -e
cd "${0:A:h}"
APP=build/HoldPad.app
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp Resources/HoldPad.icns "$APP/Contents/Resources/"
PANE=build/HoldPad.prefPane
rm -rf "$PANE"; mkdir -p "$PANE/Contents/MacOS" "$PANE/Contents/Resources"
cp Resources/HoldPad.icns "$PANE/Contents/Resources/"
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 Sources/*.swift -o "$APP/Contents/MacOS/HoldPad" &
APP_BUILD=$!
# The page is the app's own settings view, built as a bundle that System Settings can load.
swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 -parse-as-library -module-name HoldPadPane -emit-library -Xlinker -bundle \
  Pane/SettingsPane.swift ${(f)"$(ls Sources/*.swift | grep -vE '/(main|SelfTest)\.swift$')"} -o "$PANE/Contents/MacOS/HoldPad" &
PANE_BUILD=$!
wait $APP_BUILD; wait $PANE_BUILD
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.holdpad</string>
<key>CFBundleName</key><string>HoldPad</string>
<key>CFBundleExecutable</key><string>HoldPad</string>
<key>CFBundleIconFile</key><string>HoldPad</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.3</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
# A real certificate keeps macOS permissions valid across rebuilds; otherwise sign for this Mac only.
ID=$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')
codesign --force --sign "${ID:--}" "$APP" 2>/dev/null || codesign --force --sign - "$APP"
"$APP/Contents/MacOS/HoldPad" --selftest

cat > "$PANE/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.holdpad.settings</string>
<key>CFBundleName</key><string>HoldPad</string>
<key>CFBundleExecutable</key><string>HoldPad</string>
<key>CFBundlePackageType</key><string>BNDL</string>
<key>CFBundleShortVersionString</key><string>1.3</string>
<key>CFBundleVersion</key><string>4</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSPrincipalClass</key><string>HoldPadSettingsPane</string>
<key>NSPrefPaneIconFile</key><string>HoldPad.icns</string>
<key>NSPrefPaneIconLabel</key><string>HoldPad</string>
</dict></plist>
P
codesign --force --sign "${ID:--}" "$PANE" 2>/dev/null || codesign --force --sign - "$PANE"
if [[ "$1" == install ]]; then
  mkdir -p ~/Applications
  pkill -x HoldPad && sleep 1 || true
  rm -rf ~/Applications/HoldPad.app
  cp -R "$APP" ~/Applications/
  mkdir -p ~/Library/PreferencePanes
  rm -rf ~/Library/PreferencePanes/HoldPad.prefPane
  cp -R "$PANE" ~/Library/PreferencePanes/
  open ~/Applications/HoldPad.app
fi
