#!/bin/sh
set -eu
cd "$(dirname "$0")"
sparkle_version=2.11.1
sparkle_sha=d1ab0b72bb04127d1bc3c530a65521a69399149c772d18937e4b5a18a73ade98
sparkle=.build/Sparkle-$sparkle_version
if [ ! -d "$sparkle" ]; then
    mkdir -p .build
    archive=.build/Sparkle.tar.xz
    curl -fsSL "https://github.com/sparkle-project/Sparkle/releases/download/$sparkle_version/Sparkle-$sparkle_version.tar.xz" -o "$archive"
    echo "$sparkle_sha  $archive" | shasum -a 256 -c - >/dev/null
    rm -rf "$sparkle.partial"
    mkdir "$sparkle.partial"
    tar -xJf "$archive" -C "$sparkle.partial"
    mv "$sparkle.partial" "$sparkle"
    rm "$archive"
fi
ln -sfn "Sparkle-$sparkle_version" .build/Sparkle

app=.build/TTS.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 6 -target arm64-apple-macos14.0 -F "$sparkle" -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    TTS.swift Theme.swift Setup.swift Speech.swift Playback.swift ReadAlong.swift Updates.swift -o "$app/MacOS/TTS"
rm -rf "$app/Frameworks"
mkdir "$app/Frameworks"
ditto "$sparkle/Sparkle.framework" "$app/Frameworks/Sparkle.framework"
# Only sandboxed apps use Sparkle's XPC services.
rm -rf "$app/Frameworks/Sparkle.framework/XPCServices" "$app/Frameworks/Sparkle.framework/Versions/B/XPCServices"
cp Info.plist "$app/"
cp voice.py setup.sh "$app/Resources/"
cp "$sparkle/LICENSE" "$app/Resources/Sparkle-LICENSE.txt"
swiftc -swift-version 6 -parse-as-library -target arm64-apple-macos14.0 Icon.swift Theme.swift -o .build/icon
.build/icon
iconutil -c icns .build/TTS.iconset -o "$app/Resources/TTS.icns"
codesign --force --sign - "$app/Frameworks/Sparkle.framework"
codesign --force --sign - .build/TTS.app
