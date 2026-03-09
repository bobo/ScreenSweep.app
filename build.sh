#!/bin/bash
set -e

cd "$(dirname "$0")"

echo "Building ScreenSweep..."
swift build -c release

APP_DIR="build/ScreenSweep.app/Contents"
mkdir -p "$APP_DIR/MacOS"
mkdir -p "$APP_DIR/Resources"

cp .build/release/ScreenSweep "$APP_DIR/MacOS/ScreenSweep"
cp ScreenSweep/Info.plist "$APP_DIR/Info.plist"

cat > "$APP_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>ScreenSweep</string>
    <key>CFBundleIdentifier</key>
    <string>com.local.screensweep</string>
    <key>CFBundleVersion</key>
    <string>1.0</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>ScreenSweep</string>
    <key>LSUIElement</key>
    <true/>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
</dict>
</plist>
EOF

echo ""
echo "Done! App bundle at: build/ScreenSweep.app"
echo ""
echo "To install, run:"
echo "  cp -r build/ScreenSweep.app /Applications/"
echo ""
echo "To launch:"
echo "  open build/ScreenSweep.app"
