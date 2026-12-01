#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
export IPHONEOS_DEPLOYMENT_TARGET=17.0
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> [1/4] Building Rust lx-ffi static library for iOS (aarch64-apple-ios)..."
cargo build -p lx-ffi --lib --release --target aarch64-apple-ios

echo "==> [2/4] Ensuring UniFFI Swift bindings are up to date..."
if [ ! -f "apple/Sources/LxCoreFFI/lx_ffi.swift" ]; then
  cargo build -p lx-ffi --release
  mkdir -p apple/Generated apple/Sources/CLxCoreFFI/include apple/Sources/LxCoreFFI
  cargo run -p lx-ffi --bin uniffi-bindgen -- generate \
    --library target/release/liblx_ffi.dylib \
    --language swift \
    --out-dir apple/Generated
  cp apple/Generated/lx_ffiFFI.h apple/Sources/CLxCoreFFI/include/
  cp apple/Generated/lx_ffiFFI.modulemap apple/Sources/CLxCoreFFI/include/module.modulemap
  cp apple/Generated/lx_ffi.swift apple/Sources/LxCoreFFI/
fi

echo "==> [3/4] Compiling SwiftUI iOS arm64 binary..."
IOS_SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
BUILD_TMP="/tmp/lxmusic_ios_build"
rm -rf "$BUILD_TMP"
mkdir -p "$BUILD_TMP"

# 1. Compile LxCoreFFI Swift module for arm64-apple-ios17.0
xcrun --sdk iphoneos swiftc \
  -O \
  -target arm64-apple-ios17.0 \
  -sdk "$IOS_SDK" \
  -module-name LxCoreFFI \
  -emit-module \
  -emit-module-path "$BUILD_TMP/LxCoreFFI.swiftmodule" \
  -emit-object \
  -o "$BUILD_TMP/LxCoreFFI.o" \
  -I "$ROOT_DIR/apple/Sources/CLxCoreFFI/include" \
  -Xcc -fmodule-map-file="$ROOT_DIR/apple/Sources/CLxCoreFFI/include/module.modulemap" \
  -parse-as-library \
  "$ROOT_DIR/apple/Sources/LxCoreFFI/lx_ffi.swift"

# 2. Collect all LxMusicApp Swift source files
SWIFT_FILES=()
while IFS= read -r -d '' f; do
  SWIFT_FILES+=("$f")
done < <(find "$ROOT_DIR/apple/Sources/LxMusicApp" -name "*.swift" -print0)

# 3. Compile & link LxMusicMe iOS executable
xcrun --sdk iphoneos swiftc \
  -O \
  -target arm64-apple-ios17.0 \
  -sdk "$IOS_SDK" \
  -module-name LxMusicMe \
  -parse-as-library \
  -I "$BUILD_TMP" \
  -I "$ROOT_DIR/apple/Sources/CLxCoreFFI/include" \
  -Xcc -fmodule-map-file="$ROOT_DIR/apple/Sources/CLxCoreFFI/include/module.modulemap" \
  "$BUILD_TMP/LxCoreFFI.o" \
  "${SWIFT_FILES[@]}" \
  "$ROOT_DIR/target/aarch64-apple-ios/release/liblx_ffi.a" \
  -lz -liconv \
  -framework UIKit \
  -framework SwiftUI \
  -framework Foundation \
  -framework AVFoundation \
  -framework MediaPlayer \
  -framework Security \
  -framework SystemConfiguration \
  -framework CoreFoundation \
  -o "$BUILD_TMP/LXMusicMe"

echo "==> [4/4] Packaging unsigned iOS .ipa..."
PAYLOAD_DIR="$BUILD_TMP/Payload"
APP_BUNDLE="$PAYLOAD_DIR/LXMusicMe.app"
mkdir -p "$APP_BUNDLE"
cp "$BUILD_TMP/LXMusicMe" "$APP_BUNDLE/LXMusicMe"

# Bundle AppIcon PNGs for iOS
DEFAULT_PNG="$ROOT_DIR/apple/Resources/AppIcons/emerald.png"
if [ -f "$DEFAULT_PNG" ]; then
  sips -z 120 120 "$DEFAULT_PNG" --out "$APP_BUNDLE/AppIcon60x60@2x.png" >/dev/null
  sips -z 180 180 "$DEFAULT_PNG" --out "$APP_BUNDLE/AppIcon60x60@3x.png" >/dev/null
  sips -z 152 152 "$DEFAULT_PNG" --out "$APP_BUNDLE/AppIcon76x76@2x~ipad.png" >/dev/null
fi

cat > "$APP_BUNDLE/Info.plist" << 'EOF'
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
    <key>CFBundleIdentifier</key>
    <string>me.lxmusic.ios</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>LXMusicMe</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSRequiresIPhoneOS</key>
    <true/>
    <key>MinimumOSVersion</key>
    <string>17.0</string>
    <key>UIDeviceFamily</key>
    <array>
        <integer>1</integer>
        <integer>2</integer>
    </array>
    <key>UILaunchScreen</key>
    <dict/>
    <key>UIBackgroundModes</key>
    <array>
        <string>audio</string>
    </array>
    <key>CFBundleIcons</key>
    <dict>
        <key>CFBundlePrimaryIcon</key>
        <dict>
            <key>CFBundleIconFiles</key>
            <array>
                <string>AppIcon60x60</string>
            </array>
        </dict>
    </dict>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

mkdir -p "$ROOT_DIR/dist"
IPA_OUT="$ROOT_DIR/dist/LX-Music-Me-1.0.0-ios.ipa"
rm -f "$IPA_OUT"
(cd "$BUILD_TMP" && zip -qry "$IPA_OUT" Payload)
rm -rf "$BUILD_TMP"

echo "==> Done! iOS IPA size:"
ls -lh "$IPA_OUT"
