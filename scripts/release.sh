#!/usr/bin/env bash
# Builds a release that opens on anyone's Mac without warnings: signed with your
# Developer ID, notarised by Apple, stapled, and packed into a DMG.
#
# One-time setup:
#   1. A "Developer ID Application" certificate in your keychain (Xcode ▸ Settings ▸ Accounts).
#   2. Save notarisation credentials (use an app-specific password from appleid.apple.com):
#        xcrun notarytool store-credentials hushfall-notary \
#            --apple-id you@example.com --team-id ABCDE12345 --password abcd-efgh-ijkl-mnop
#
# Then:
#   DEVELOPER_ID="Developer ID Application: Your Name (ABCDE12345)" ./scripts/release.sh
set -euo pipefail
cd "$(dirname "$0")/.."

: "${DEVELOPER_ID:?Set DEVELOPER_ID to your signing identity, e.g. \"Developer ID Application: Your Name (TEAMID)\"}"
NOTARY_PROFILE="${NOTARY_PROFILE:-hushfall-notary}"
export VERSION="${VERSION:-1.0.0}"
export APP_NAME="${APP_NAME:-Hushfall}"

echo "→ Testing"
swift test

./scripts/build-app.sh
APP="build/$APP_NAME.app"
DMG="build/$APP_NAME-$VERSION.dmg"

echo "→ Signing with $DEVELOPER_ID (hardened runtime)"
codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$APP"
codesign --verify --strict --verbose=2 "$APP"

echo "→ Notarising the app (this takes a few minutes)"
ditto -c -k --keepParent "$APP" "build/$APP_NAME-notarize.zip"
xcrun notarytool submit "build/$APP_NAME-notarize.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$APP"
rm -f "build/$APP_NAME-notarize.zip"

echo "→ Making $DMG"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
rm -f "$DMG"
hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
rm -rf "$STAGE"
codesign --force --timestamp --sign "$DEVELOPER_ID" "$DMG"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"

echo "→ Checking Gatekeeper accepts it"
spctl --assess --type execute -v "$APP"
spctl --assess --type open --context context:primary-signature -v "$DMG"

echo "✓ Ready to ship: $DMG"
