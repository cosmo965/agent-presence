#!/bin/sh
# Builds "dist/Agent Presence.app". Pass --install to copy it to /Applications and open it.
set -eu
cd "$(dirname "$0")/.."

swift build -c release --product AgentPresence
app="dist/Agent Presence.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/AgentPresence" "$app/Contents/MacOS/"

iconset="$(mktemp -d)/AppIcon.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
  sips -z $size $size assets/art/app-icon.png --out "$iconset/icon_${size}x${size}.png" >/dev/null
  sips -z $((size * 2)) $((size * 2)) assets/art/app-icon.png --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleIdentifier</key><string>io.github.cosmo965.agent-presence</string>
  <key>CFBundleName</key><string>Agent Presence</string>
  <key>CFBundleExecutable</key><string>AgentPresence</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
scripts/sign-local.sh "$app"
echo "Built $app"

if [ "${1:-}" = "--install" ]; then
  installed="/Applications/Agent Presence.app"
  old="$HOME/Applications/Agent Presence.app"
  # Copied beside the installed one first, so a failed copy leaves that one alone.
  new="/Applications/.Agent Presence.new.app"
  rm -rf "$new"
  cp -R "$app" "$new"
  pkill -x AgentPresence || true
  n=0
  while pgrep -qx AgentPresence && [ $n -lt 25 ]; do n=$((n + 1)); sleep 0.2; done
  rm -rf "$installed"
  mv "$new" "$installed"
  # Earlier versions installed here. Two copies could both open at login.
  if [ -d "$old" ]; then mv "$old" "$HOME/.Trash/Agent Presence $(date +%Y%m%d-%H%M%S).app"; fi
  open "$installed"
  echo "Installed to /Applications"
fi
