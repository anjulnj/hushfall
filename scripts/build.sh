#!/bin/bash
# Builds the app into build/ and runs its self-test.
# Needs Xcode or the Command Line Tools:  xcode-select --install
set -e
cd "$(dirname "$0")/.."
NAME="$(cat NAME)"
ID="app.$(echo "$NAME" | tr '[:upper:]' '[:lower:]')"

SWIFTC="$(xcrun -f swiftc 2>/dev/null || true)"
SDK="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null || true)"
if [ -z "$SWIFTC" ] || [ -z "$SDK" ]; then
    DEV="$(xcode-select -p)"
    SWIFTC="$DEV/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc"
    SDK="$DEV/Platforms/MacOSX.platform/Developer/SDKs/MacOSX.sdk"
fi
[ -x "$SWIFTC" ] || { echo "No Swift compiler found. Run: xcode-select --install"; exit 1; }

WORK="${TMPDIR:-/tmp}/$ID-build"
rm -rf "$WORK" && mkdir -p "$WORK" build
FLAGS=(-sdk "$SDK" -target "$(uname -m)-apple-macos14.0" -swift-version 5 -module-cache-path "$WORK/cache")

echo "Compiling…"
"$SWIFTC" "${FLAGS[@]}" -Osize -whole-module-optimization Sources/*.swift -o "$WORK/$NAME"
echo "Drawing the icon…"
"$SWIFTC" "${FLAGS[@]}" scripts/icon.swift -o "$WORK/makeicon"
"$WORK/makeicon" "$WORK/Icon.icns"

APP="build/$NAME.app"
rm -rf "$APP" && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$WORK/$NAME" "$APP/Contents/MacOS/$NAME"
cp "$WORK/Icon.icns" "$APP/Contents/Resources/Icon.icns"
cat > "$APP/Contents/Info.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>$NAME</string>
<key>CFBundleDisplayName</key><string>$NAME</string>
<key>CFBundleIdentifier</key><string>$ID</string>
<key>CFBundleExecutable</key><string>$NAME</string>
<key>CFBundleIconFile</key><string>Icon</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PL
codesign --force --sign - "$APP"

echo "Testing…"
"$APP/Contents/MacOS/$NAME" --selftest
echo "Built $APP"
