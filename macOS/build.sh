#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
# Sign outside iCloud Drive so Finder metadata cannot invalidate the build.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
contents="$stage/TokenEyes.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp macOS/TokenEyes.icns LICENSE docs/THIRD_PARTY_NOTICES.txt "$contents/Resources/"
export PATH="$PATH:$HOME/.cargo/bin"
export MACOSX_DEPLOYMENT_TARGET=26.0
# Keep developer paths out of release binaries.
export RUSTFLAGS="${RUSTFLAGS:-} --remap-path-prefix=$HOME=/home/build"
cargo build --manifest-path core/Cargo.toml --locked --release --target-dir core/target
swiftc -target "$(uname -m)-apple-macosx$MACOSX_DEPLOYMENT_TARGET" \
    -file-prefix-map "$PWD=." -import-objc-header core/tokeneyes.h macOS/*.swift core/target/release/libtokeneyes_core.a \
    -lsqlite3 -Xlinker -dead_strip -o "$contents/MacOS/TokenEyes"
cat > "$contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TokenEyes</string>
<key>CFBundleIdentifier</key><string>local.tokeneyes.app</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleName</key><string>TokenEyes</string>
<key>CFBundleIconFile</key><string>TokenEyes.icns</string>
<key>CFBundleShortVersionString</key><string>1.2.0</string>
<key>CFBundleVersion</key><string>3</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
</dict></plist>
PLIST
codesign --force --sign - "$stage/TokenEyes.app"
ditto --noextattr "$stage/TokenEyes.app" TokenEyes.app
codesign --verify TokenEyes.app
