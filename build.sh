#!/bin/sh
set -eu
cd "$(dirname "$0")"
app=.build/TTS.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 6 -target arm64-apple-macos14.0 TTS.swift Setup.swift Speech.swift Playback.swift -o "$app/MacOS/TTS"
cp Info.plist "$app/"
cp voice.py setup.sh "$app/Resources/"
swift Icon.swift
iconutil -c icns .build/TTS.iconset -o "$app/Resources/TTS.icns"
codesign --force --sign - .build/TTS.app
