#!/bin/bash
# Build & run DownloadManager as a proper .app bundle
# This ensures keyboard input and all AppKit features work correctly.

set -e

cd "$(dirname "$0")"
BUILD_DIR=".build"
APP_NAME="DownloadManager"
APP_BUNDLE="$BUILD_DIR/$APP_NAME.app"

echo "==> Building..."
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift build

echo "==> Creating .app bundle..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

# Copy binary
cp "$BUILD_DIR/debug/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"

# Copy Info.plist (if available from resources)
if [ -f "Sources/$APP_NAME/Resources/Info.plist" ]; then
    cp "Sources/$APP_NAME/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"
else
    # Minimal Info.plist
    cat > "$APP_BUNDLE/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>
    <string>com.dm.app</string>
    <key>CFBundleName</key>
    <string>Download Manager</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSSupportsAutomaticTermination</key>
    <true/>
</dict>
</plist>
EOF
fi

# Copy resources
if [ -f "Sources/$APP_NAME/Resources/logo.png" ]; then
    cp "Sources/$APP_NAME/Resources/logo.png" "$APP_BUNDLE/Contents/Resources/logo.png"
fi

echo "==> Ad-hoc signing (local dev)..."
codesign --force --deep --sign - "$APP_BUNDLE" 2>/dev/null || true

echo "==> Launching $APP_NAME.app..."
open "$APP_BUNDLE"

echo ""
echo "App launched from: $APP_BUNDLE"
echo "To add a download: click [+] or [添加下载] button"
