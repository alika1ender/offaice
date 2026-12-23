#!/bin/bash
set -eu
cd "$(dirname "$0")"
. Tools/env.sh
export MACOSX_DEPLOYMENT_TARGET=14.0
export CARGO_TARGET_DIR="${CARGO_TARGET_DIR:-$PWD/Core/target}"
app="$PWD/build/offaice.app"
flags=(-O)
if [ "${1:-}" = test ]; then
    app="$PWD/build/OfficeTest.app"
    flags=(-D TESTING Tests/*.swift)
fi
cargo build --locked --release --manifest-path Core/Cargo.toml
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/"
if [ "${1:-}" = test ]; then
    plutil -replace CFBundleIdentifier -string local.pixeloffice.testing "$app/Contents/Info.plist"
fi
cp icon.icns "$app/Contents/Resources/"
install -m 755 Tools/pixel-office "$app/Contents/Resources/"
ditto assets "$app/Contents/Resources/assets"
swiftc -j 2 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -import-objc-header Mac/Core.h Mac/*.swift "${flags[@]}" \
    "$CARGO_TARGET_DIR/release/liboffice_core.a" -framework CoreServices -framework Carbon -framework Security -framework SystemConfiguration -liconv -Xlinker -dead_strip -o "$app/Contents/MacOS/PixelOffice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
