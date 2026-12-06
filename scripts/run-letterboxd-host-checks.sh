#!/bin/bash
# Letterboxd feed parsing, per-profile settings, refresh limits, reuse, and backup/restore. Runs the XCTest file on the Mac
# without a simulator.
set -euo pipefail
cd "$(dirname "$0")/.."
OUTPUT="$(mktemp -d /private/tmp/kyro-letterboxd-checks.XXXXXX)"
PLATFORM="$(xcrun --show-sdk-platform-path)/Developer"
BUNDLE="$OUTPUT/Letterboxd.xctest"
mkdir -p "$BUNDLE/Contents/MacOS"
plutil -create xml1 "$BUNDLE/Contents/Info.plist"
plutil -insert CFBundleExecutable -string Letterboxd "$BUNDLE/Contents/Info.plist"
plutil -insert CFBundleIdentifier -string com.kyro.letterboxd-checks "$BUNDLE/Contents/Info.plist"
plutil -insert CFBundlePackageType -string BNDL "$BUNDLE/Contents/Info.plist"
xcrun swiftc -D KYRO_STANDALONE_TESTS -swift-version 5 -parse-as-library -emit-library -Xlinker -bundle \
  -F "$PLATFORM/Library/Frameworks" -I "$PLATFORM/usr/lib" -L "$PLATFORM/usr/lib" \
  -Xlinker -rpath -Xlinker "$PLATFORM/Library/Frameworks" -Xlinker -rpath -Xlinker "$PLATFORM/usr/lib" \
  -o "$BUNDLE/Contents/MacOS/Letterboxd" \
  iosApp/iosApp/Kyro/Social/Letterboxd{Feed,SocialStore,Backup}.swift \
  iosApp/iosApp/Kyro/Settings/Backup/SettingsBackup{Core,Restore}.swift \
  iosApp/Tests/Letterboxd{Social,Backup}Tests.swift
xcrun xctest "$BUNDLE"
