#!/usr/bin/env bash
# Builds build/Hushfall.app from the Swift package.
# Requires macOS 14+ and Xcode (or the Xcode command line tools).
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${VERSION:-1.0.0}"
BUILD_NUMBER="${BUILD_NUMBER:-1}"
# The name people see. Change it here to rename the app.
APP_NAME="${APP_NAME:-Hushfall}"
BUNDLE_ID="${BUNDLE_ID:-app.hushfall.Hushfall}"
APP="build/$APP_NAME.app"

echo "→ Building (release)…"
UNIVERSAL=(--arch arm64 --arch x86_64)
if swift build -c release "${UNIVERSAL[@]}"; then
    # Ask SwiftPM where it put the product rather than guessing the folder.
    BIN="$(swift build -c release "${UNIVERSAL[@]}" --show-bin-path)"
    echo "  universal binary (Apple silicon + Intel)"
else
    echo "  universal build unavailable here; building for this Mac only"
    swift build -c release
    BIN="$(swift build -c release --show-bin-path)"
fi

if [[ ! -x "$BIN/Hushfall" ]]; then
    echo "✗ Couldn't find the built Hushfall binary in $BIN" >&2
    exit 1
fi

echo "→ Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Hushfall" "$APP/Contents/MacOS/$APP_NAME"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
mkdir -p "$APP/Contents/Resources/Wallpapers"
cp Resources/Wallpapers/*.jpg "$APP/Contents/Resources/Wallpapers/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>                <string>${APP_NAME}</string>
    <key>CFBundleDisplayName</key>         <string>${APP_NAME}</string>
    <key>CFBundleIdentifier</key>          <string>${BUNDLE_ID}</string>
    <key>CFBundleExecutable</key>          <string>${APP_NAME}</string>
    <key>CFBundleIconFile</key>            <string>AppIcon</string>
    <key>CFBundlePackageType</key>         <string>APPL</string>
    <key>CFBundleShortVersionString</key>  <string>${VERSION}</string>
    <key>CFBundleVersion</key>             <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>      <string>14.0</string>
    <key>LSApplicationCategoryType</key>   <string>public.app-category.entertainment</string>
    <key>NSHighResolutionCapable</key>     <true/>
    <key>NSHumanReadableCopyright</key>    <string>MIT License</string>
</dict>
</plist>
PLIST

echo "→ Signing (ad-hoc)"
codesign --force --sign - "$APP"

echo "✓ Done: $APP"
echo "  Run it:     open $APP"
echo "  Install it: cp -R $APP /Applications/"
