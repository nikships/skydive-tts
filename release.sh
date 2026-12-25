#!/bin/sh
# Builds, signs, notarizes and zips TTS.app, then writes the Sparkle appcast.
# Attach both files in .build/release to a GitHub release tagged v<version>.
#   SIGN_IDENTITY   Developer ID Application certificate (name or SHA-1)
#   NOTARY_PROFILE  notarytool keychain profile
#   SPARKLE_ACCOUNT keychain account of the Sparkle signing key (default: skydive-tts)
#   RELEASE_NOTES   optional Markdown file to show in the update window
set -eu
cd "$(dirname "$0")"
: "${SIGN_IDENTITY:?set SIGN_IDENTITY to a Developer ID Application certificate}"
: "${NOTARY_PROFILE:?set NOTARY_PROFILE to a notarytool keychain profile}"

sh build.sh
app=.build/TTS.app
framework=$app/Contents/Frameworks/Sparkle.framework
# Nested code has to be signed before the bundle that contains it.
for code in "$framework/Versions/B/Autoupdate" "$framework/Versions/B/Updater.app" "$framework" "$app"; do
    codesign --force --options runtime --timestamp --sign "$SIGN_IDENTITY" "$code"
done

# Fixed names keep the releases/latest/download links stable.
release=.build/release
zip=$release/TTS.zip
rm -rf "$release"
mkdir "$release"
# Without --norsrc --noextattr ditto stores extended attributes as AppleDouble
# ._ files. Other unzip tools extract those into Sparkle.framework, which
# breaks the code signature.
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"

# notarytool can exit 0 for a rejected submission, so check the status text.
result=$(xcrun notarytool submit "$zip" --keychain-profile "$NOTARY_PROFILE" --wait)
echo "$result"
echo "$result" | grep -q "status: Accepted"

xcrun stapler staple "$app"
rm "$zip"
ditto -c -k --norsrc --noextattr --keepParent "$app" "$zip"

# Check the zip the way other unzip tools extract it.
if unzip -l "$zip" | grep -qE '(^|/)(\._|__MACOSX)'; then
    echo "error: $zip contains AppleDouble entries" >&2
    exit 1
fi
check=$(mktemp -d)
trap 'rm -rf "$check"' EXIT
unzip -q "$zip" -d "$check"
codesign --verify --deep --strict "$check/TTS.app"
spctl -a -vv -t exec "$check/TTS.app"
xcrun stapler validate "$check/TTS.app"
rm -rf "$check"
trap - EXIT

version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
[ -z "${RELEASE_NOTES:-}" ] || cp "$RELEASE_NOTES" "$release/TTS.md"
.build/Sparkle/bin/generate_appcast --account "${SPARKLE_ACCOUNT:-skydive-tts}" --embed-release-notes \
    --download-url-prefix "https://github.com/nikships/skydive-tts/releases/download/v$version/" \
    --link https://github.com/nikships/skydive-tts "$release"
rm -f "$release/TTS.md"
grep -q "sparkle:edSignature" "$release/appcast.xml"
ls "$release"
