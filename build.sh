#!/bin/bash
set -eu
cd "$(dirname "$0")"
mkdir -p Build
if [[ ! -f Build/Launch.icns || Tools/Tile.swift -nt Build/Launch.icns ]]; then
swift -module-cache-path Build/Modules Tools/Tile.swift
iconutil -c icns -o Build/Launch.icns Build/Launch.iconset
fi
name="Launchpad Again"
app="Build/$name.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/zh-Hans.lproj"
swiftc -swift-version 5 -module-cache-path Build/Modules -O -target arm64-apple-macosx15.0 \
  Source/*.swift -o "$app/Contents/MacOS/LaunchpadAgain"
cp Build/Launch.icns "$app/Contents/Resources/"
for locale in en zh-Hans zh-Hant; do
  label="$name"
  if [[ "$locale" == zh-* ]]; then label="启动台"; fi
  folder="$app/Contents/Resources/$locale.lproj"
  mkdir -p "$folder"
  printf '"CFBundleName" = "%s";\n"CFBundleDisplayName" = "%s";\n' "$label" "$label" > "$folder/InfoPlist.strings"
  plutil -lint "$folder/InfoPlist.strings"
done
cp LICENSE "$app/Contents/Resources/LICENSE"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.launchpadagain.launcher</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>LaunchpadAgain</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>LSHasLocalizedDisplayName</key><true/>
<key>CFBundleIconFile</key><string>Launch.icns</string>
<key>CFBundleVersion</key><string>9</string>
<key>LSUIElement</key><true/>
<key>LaunchpadAgainSupportsStandby</key><true/>
<key>CFBundleShortVersionString</key><string>1.2.5</string>
<key>CFBundleDevelopmentRegion</key><string>en</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --identifier org.launchpadagain.launcher "$app"
codesign --verify --strict --deep "$app"
