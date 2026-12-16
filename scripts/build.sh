#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version=${1:-1.3.0}
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 2
app=.build/OldSchool.app
mkdir -p "$app/Contents/"{MacOS,Resources} .build/AppIcon.iconset
clang -fobjc-arc scripts/icon.m -framework Cocoa -o .build/icon
.build/icon
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
clang -Wall -O2 -fobjc-arc -arch arm64 -arch x86_64 -mmacosx-version-min=14.2 Sources/main.m \
  -framework Cocoa -framework ServiceManagement -framework ScreenCaptureKit -framework CoreMedia -framework CoreVideo -framework QuartzCore \
  -o "$app/Contents/MacOS/OldSchool"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleLocalizations</key><array><string>en</string><string>zh-Hans</string></array>
<key>CFBundleName</key><string>OldSchool</string>
<key>CFBundleExecutable</key><string>OldSchool</string>
<key>CFBundleIdentifier</key><string>io.github.clovebreath.OldSchool</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$version</string>
<key>LSMinimumSystemVersion</key><string>14.2</string>
<key>LSUIElement</key><true/>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
plutil -lint "$app/Contents/Info.plist"
lipo "$app/Contents/MacOS/OldSchool" -verify_arch arm64 x86_64
codesign --force --sign - "$app"
codesign --verify --strict "$app"
cd .build
ditto -c -k --keepParent OldSchool.app OldSchool.zip
unzip -tq OldSchool.zip
shasum -a 256 OldSchool.zip > SHA256.txt
