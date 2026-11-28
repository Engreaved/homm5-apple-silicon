#!/bin/bash
# @name: homm5-make-app
# @description: Wrap the built port in a double-clickable .app bundle with an icon, baking in the game path so Finder, the Dock and a Steam non-Steam shortcut all launch it the same way. No game files are copied; the bundle only holds a launcher and an icon.
# @tags: homm5, app-bundle, mac, steam

set -uo pipefail
REPO="${REPO:-$HOME/src/HommaRe-public}"
GAME="${GAME:-$HOME/src/homm5-flat/H5_Game.exe}"
OUT="${OUT:-$HOME/Applications/HoMM V (Native).app}"
ICON="${ICON:-$REPO/icon.png}"

mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"

cat > "$OUT/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>HoMM V (Native)</string>
  <key>CFBundleIdentifier</key><string>local.homm5.native</string>
  <key>CFBundleExecutable</key><string>launch</string>
  <key>CFBundleIconFile</key><string>icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
</dict>
</plist>
PLIST

cat > "$OUT/Contents/MacOS/launch" <<LAUNCH
#!/bin/bash
APP="\$HOME/src/HommaRe-public/build/HommaRe.app/Contents/MacOS/HommaRe"
GAME="\${HOMM5_GAME:-$GAME}"
[ -x "\$APP" ] || { osascript -e 'display alert "Port not built" message "No HommaRe binary."'; exit 2; }
[ -f "\$GAME" ] || { osascript -e 'display alert "Game files missing" message "No H5_Game.exe."'; exit 2; }
exec "\$APP" --exe "\$GAME" "\$@"
LAUNCH
chmod +x "$OUT/Contents/MacOS/launch"

if [ -f "$ICON" ]; then
  rm -rf /tmp/homm5.iconset && mkdir -p /tmp/homm5.iconset
  sips -z 1024 1024 "$ICON" --out /tmp/homm5-1024.png >/dev/null 2>&1
  for pair in "16 16x16" "32 16x16@2x" "32 32x32" "64 32x32@2x" "128 128x128" "256 128x128@2x" "256 256x256" "512 256x256@2x" "512 512x512" "1024 512x512@2x"; do
    set -- $pair
    sips -z "$1" "$1" /tmp/homm5-1024.png --out "/tmp/homm5.iconset/icon_$2.png" >/dev/null 2>&1
  done
  iconutil -c icns /tmp/homm5.iconset -o "$OUT/Contents/Resources/icon.icns" 2>/dev/null
fi

touch "$OUT"
echo "built: $OUT"
echo "add it to Steam with Games > Add a Non-Steam Game to My Library"
