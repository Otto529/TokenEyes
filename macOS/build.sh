#!/bin/sh
set -eu
cd "$(dirname "$0")"
# Sign outside iCloud Drive so Finder metadata cannot invalidate the build.
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
contents="$stage/TokenEyes.app/Contents"
mkdir -p "$contents/MacOS" "$contents/Resources"
cp TokenEyes.icns "$contents/Resources/"
cp ../LICENSE "$contents/Resources/LICENSE"
swiftc -target "$(uname -m)-apple-macosx26.0" main.swift Usage.swift -o "$contents/MacOS/TokenEyes"
cat > "$contents/Info.plist" <<'PLIST'
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>TokenEyes</string>
<key>CFBundleIdentifier</key><string>local.tokeneyes.app</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleName</key><string>TokenEyes</string>
<key>CFBundleIconFile</key><string>TokenEyes.icns</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
</dict></plist>
PLIST
codesign --force --sign - "$stage/TokenEyes.app"
ditto --noextattr "$stage/TokenEyes.app" TokenEyes.app
codesign --verify TokenEyes.app
