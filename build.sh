#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/Core/target}"
app="$PWD/build/Pixel Office.app"
flags=(-O)
if [ "${1:-}" = test ]; then
    app="$PWD/build/OfficeTest.app"
    flags=(-D TESTING Tests/Test.swift)
fi
cargo build --locked --release --manifest-path Core/Cargo.toml
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
cp icon.icns "$app/Contents/Resources/"
ditto assets "$app/Contents/Resources/assets"
swiftc -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -import-objc-header Mac/Core.h Mac/*.swift "${flags[@]}" \
    "$CARGO_TARGET_DIR/release/liboffice_core.a" -framework CoreServices -framework Security -framework SystemConfiguration -liconv -Xlinker -dead_strip -o "$app/Contents/MacOS/PixelOffice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
