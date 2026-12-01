#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.cargo/bin:$PATH"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building Rust static libs for iOS device & simulator..."
cargo build -p lx-ffi --release --target aarch64-apple-ios
cargo build -p lx-ffi --release --target aarch64-apple-ios-sim

mkdir -p dist
rm -rf dist/LxCoreFFI.xcframework

xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/release/liblx_ffi.a \
  -headers apple/Sources/CLxCoreFFI/include \
  -library target/aarch64-apple-ios-sim/release/liblx_ffi.a \
  -headers apple/Sources/CLxCoreFFI/include \
  -output dist/LxCoreFFI.xcframework

echo "==> Created dist/LxCoreFFI.xcframework:"
du -sh dist/LxCoreFFI.xcframework
