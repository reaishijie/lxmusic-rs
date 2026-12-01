#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> [1/4] Building Rust lx-ffi (release)..."
cargo build -p lx-ffi --release

echo "==> [2/4] Generating UniFFI Swift bindings..."
mkdir -p apple/Generated apple/Sources/CLxCoreFFI/include apple/Sources/LxCoreFFI
cargo run -p lx-ffi --bin uniffi-bindgen -- generate \
  --library target/release/liblx_ffi.dylib \
  --language swift \
  --out-dir apple/Generated

cp apple/Generated/lx_ffiFFI.h apple/Sources/CLxCoreFFI/include/
cp apple/Generated/lx_ffiFFI.modulemap apple/Sources/CLxCoreFFI/include/module.modulemap
cp apple/Generated/lx_ffi.swift apple/Sources/LxCoreFFI/

echo "==> [3/4] Building SwiftUI macOS binary (release)..."
cd "$ROOT_DIR/apple"
swift build -c release

BIN_PATH="$(swift build -c release --show-bin-path)/LxMusicApp"

echo "==> [4/4] Packaging self-contained macOS .app bundle..."
APP_DIR="$ROOT_DIR/dist/LX Music Me.app"
rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Frameworks" "$APP_DIR/Contents/Resources"
cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/LXMusicMe"
cp "$ROOT_DIR/target/release/liblx_ffi.dylib" "$APP_DIR/Contents/Frameworks/liblx_ffi.dylib"

# Bundle selectable app icons (512x512) and build AppIcon.icns from default icon
if [ -d "$ROOT_DIR/apple/Resources/AppIcons" ]; then
  mkdir -p "$APP_DIR/Contents/Resources/AppIcons"
  for png in "$ROOT_DIR/apple/Resources/AppIcons"/*.png; do
    base="$(basename "$png")"
    sips -z 512 512 "$png" --out "$APP_DIR/Contents/Resources/AppIcons/$base" >/dev/null
  done

  ICONSET_DIR="/tmp/lxmusic_appicon.iconset"
  rm -rf "$ICONSET_DIR"
  mkdir -p "$ICONSET_DIR"
  DEFAULT_PNG="$ROOT_DIR/apple/Resources/AppIcons/emerald.png"
  if [ -f "$DEFAULT_PNG" ]; then
    sips -z 16 16     "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_16x16.png" >/dev/null
    sips -z 32 32     "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_16x16@2x.png" >/dev/null
    sips -z 32 32     "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_32x32.png" >/dev/null
    sips -z 64 64     "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_32x32@2x.png" >/dev/null
    sips -z 128 128   "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_128x128.png" >/dev/null
    sips -z 256 256   "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_128x128@2x.png" >/dev/null
    sips -z 256 256   "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_256x256.png" >/dev/null
    sips -z 512 512   "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_256x256@2x.png" >/dev/null
    sips -z 512 512   "$DEFAULT_PNG" --out "$ICONSET_DIR/icon_512x512.png" >/dev/null
    cp "$DEFAULT_PNG" "$ICONSET_DIR/icon_512x512@2x.png"
    iconutil -c icns "$ICONSET_DIR" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
    rm -rf "$ICONSET_DIR"
  fi
fi

# Rewrite dynamic library install name so the .app is 100% self-contained
OLD_DYLIB_PATH="$(otool -L "$APP_DIR/Contents/MacOS/LXMusicMe" | grep 'liblx_ffi.dylib' | awk '{print $1}')"
if [ -n "$OLD_DYLIB_PATH" ]; then
  install_name_tool -change "$OLD_DYLIB_PATH" "@executable_path/../Frameworks/liblx_ffi.dylib" "$APP_DIR/Contents/MacOS/LXMusicMe"
fi
install_name_tool -id "@executable_path/../Frameworks/liblx_ffi.dylib" "$APP_DIR/Contents/Frameworks/liblx_ffi.dylib"
strip -x "$APP_DIR/Contents/MacOS/LXMusicMe" || true

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>zh_CN</string>
    <key>CFBundleDisplayName</key>
    <string>LX Music Me</string>
    <key>CFBundleExecutable</key>
    <string>LXMusicMe</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>me.lxmusic.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>LX Music Me</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR"
echo "==> App bundle ready:"
du -sh "$APP_DIR"

echo "==> [5/5] Creating macOS DMG installer..."
DMG_STAGING="/tmp/lxmusic_dmg_staging"
DMG_OUT="$ROOT_DIR/dist/LX-Music-Me-1.0.0-arm64.dmg"
rm -rf "$DMG_STAGING" "$DMG_OUT"
mkdir -p "$DMG_STAGING"
cp -R "$APP_DIR" "$DMG_STAGING/"
ln -s /Applications "$DMG_STAGING/Applications"
hdiutil create -volname "LX Music Me" -srcfolder "$DMG_STAGING" -ov -format UDZO "$DMG_OUT" >/dev/null
rm -rf "$DMG_STAGING"
echo "==> Done! DMG installer size:"
ls -lh "$DMG_OUT"
