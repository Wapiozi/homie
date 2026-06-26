#!/bin/bash
# Homie installer — build, bundle, sign, install to /Applications, launch at login.
set -e
cd "$(dirname "$0")"

APP="Homie.app"
DEST="/Applications/Homie.app"

# Signing identity: override with HOMIE_IDENTITY, else auto-pick a local
# Developer ID / Apple Development cert, else fall back to ad-hoc ("-").
# A real identity is recommended so Accessibility permission persists across updates.
IDENTITY="${HOMIE_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
  | awk -F'"' '/Developer ID Application|Apple Development/{print $2; exit}')}"
IDENTITY="${IDENTITY:--}"
echo "▸ Signing identity: $IDENTITY"

echo "▸ Building (release)…"
swift build -c release

echo "▸ Generating icon…"
if [ ! -f Homie.icns ]; then
  swift generate-icon.swift
  iconutil -c icns Homie.iconset -o Homie.icns
fi

echo "▸ Assembling $APP…"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Homie "$APP/Contents/MacOS/Homie"
cp Homie.icns "$APP/Contents/Resources/Homie.icns"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Homie</string>
  <key>CFBundleDisplayName</key><string>Homie</string>
  <key>CFBundleIdentifier</key><string>com.homie.app</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleExecutable</key><string>Homie</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>Homie</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict></plist>
PLIST

echo "▸ Signing…"
codesign --force --deep --sign "$IDENTITY" "$APP"

echo "▸ Installing to /Applications…"
osascript -e 'quit app "Homie"' 2>/dev/null || pkill -f "Homie.app/Contents/MacOS/Homie" 2>/dev/null || true
sleep 1
rm -rf "$DEST"
cp -R "$APP" "$DEST"

# Launch at login
LA="$HOME/Library/LaunchAgents/com.homie.app.plist"
mkdir -p "$HOME/Library/LaunchAgents"
cat > "$LA" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.homie.app</string>
  <key>ProgramArguments</key><array><string>$DEST/Contents/MacOS/Homie</string></array>
  <key>RunAtLoad</key><true/>
  <key>KeepAlive</key><false/>
</dict></plist>
PLIST

echo "▸ Launching…"
open "$DEST"

echo "✓ Installed to $DEST (launches at login)."
echo "  Grant Accessibility once: System Settings → Privacy & Security → Accessibility → enable Homie."
