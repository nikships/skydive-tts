#!/bin/sh
# Builds, signs, notarizes and zips TTS.app.
#   SIGN_IDENTITY  Developer ID Application certificate (name or SHA-1)
#   NOTARY_PROFILE notarytool keychain profile
set -eu
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?set SIGN_IDENTITY to a Developer ID Application certificate}"
: "${NOTARY_PROFILE:?set NOTARY_PROFILE to a notarytool keychain profile}"

sh build.sh
app=.build/TTS.app
codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$app"

# A fixed name keeps the releases/latest/download/TTS.zip link stable.
zip=.build/TTS.zip
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"

# notarytool can exit 0 for a rejected submission, so check the status text.
result=$(xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait)
echo "$result"
echo "$result" | grep -q "status: Accepted"

xcrun stapler staple "$app"
rm "$zip"
ditto -c -k --keepParent "$app" "$zip"
echo "$zip"
