#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=.build/TTS.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 6 -target arm64-apple-macos14.0 TTS.swift Theme.swift Setup.swift Speech.swift Playback.swift -o "$app/MacOS/TTS"
cp Info.plist "$app/"
cp voice.py setup.sh "$app/Resources/"
swiftc -swift-version 6 -parse-as-library -target arm64-apple-macos14.0 Icon.swift Theme.swift -o .build/icon
.build/icon
iconutil -c icns .build/TTS.iconset -o "$app/Resources/TTS.icns"
codesign --force --sign - .build/TTS.app
