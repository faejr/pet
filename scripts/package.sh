#!/bin/bash
# Builds pet.app — a double-clickable macOS app bundle around the SPM binary.
set -euo pipefail

cd "$(dirname "$0")/.."

APP_NAME="Pet"
BUNDLE_ID="com.annieversary.pet"
EXEC_NAME="pet"
CONFIG="${1:-release}"

BUILD_DIR=".build/$CONFIG"
APP="$BUILD_DIR/$APP_NAME.app"
CONTENTS="$APP/Contents"

echo "Building ($CONFIG)…"
swift build -c "$CONFIG"

echo "Assembling ${APP}…"
rm -rf "$APP"
mkdir -p "$CONTENTS/MacOS" "$CONTENTS/Resources" "$CONTENTS/Frameworks"

# The executable.
cp "$BUILD_DIR/$EXEC_NAME" "$CONTENTS/MacOS/$EXEC_NAME"

# SPM's resource bundle (cat.lottie lives here; the binary looks for it by name).
cp -R "$BUILD_DIR/${EXEC_NAME}_${EXEC_NAME}.bundle" "$CONTENTS/Resources/"

# App icon (first frame of the cat). Build it if it isn't there yet.
[ -f Resources/AppIcon.icns ] || ./scripts/make-icon.sh
cp Resources/AppIcon.icns "$CONTENTS/Resources/AppIcon.icns"

# Embed Lottie.framework and teach the binary to find it under Frameworks/.
cp -R "$BUILD_DIR/Lottie.framework" "$CONTENTS/Frameworks/"
install_name_tool -add_rpath "@executable_path/../Frameworks" "$CONTENTS/MacOS/$EXEC_NAME" 2>/dev/null || true

# Info.plist. LSUIElement keeps it out of the Dock (it's an accessory/agent app).
cat > "$CONTENTS/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>            <string>$APP_NAME</string>
    <key>CFBundleDisplayName</key>     <string>$APP_NAME</string>
    <key>CFBundleIdentifier</key>      <string>$BUNDLE_ID</string>
    <key>CFBundleExecutable</key>      <string>$EXEC_NAME</string>
    <key>CFBundleIconFile</key>        <string>AppIcon</string>
    <key>CFBundlePackageType</key>     <string>APPL</string>
    <key>CFBundleVersion</key>         <string>1</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>LSMinimumSystemVersion</key>  <string>26.0</string>
    <key>LSUIElement</key>             <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>Pet reads what app you're in so the cat can react.</string>
</dict>
</plist>
PLIST

# Ad-hoc code sign so Accessibility / Apple Events permissions persist across launches.
echo "Signing…"
codesign --force --deep --sign - "$APP"

echo "Done: $APP"
