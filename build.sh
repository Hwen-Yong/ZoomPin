#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

# Pin the public certificate fingerprint. Never silently fall back to ad hoc signing.
identity="E57C1BC35DAAAD979DEAD051D9E7960F98CE5057"
if ! security find-identity -p codesigning | grep -F "$identity" >/dev/null; then
    echo "找不到 ZoomPin Local Development 签名身份，请检查登录钥匙串。已保留原应用。" >&2
    exit 1
fi

mkdir -p dist .build
stage=$(mktemp -d .build/zoompin-build.XXXXXX)
trap 'rm -rf "$stage"' EXIT
app="$stage/ZoomPin.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
swiftc -target "$(uname -m)-apple-macos14.0" -O -module-name ZoomPin Sources/ZoomPin/*.swift -o "$app/Contents/MacOS/ZoomPin"
cp Info.plist "$app/Contents/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
codesign --force --timestamp=none --sign "$identity" "$app"
requirement="identifier \"local.yong.ZoomPin\" and certificate leaf = H\"$identity\""
codesign --verify --strict -R="$requirement" "$app"

if [[ -d dist/ZoomPin.app ]]; then
    mv dist/ZoomPin.app "$stage/previous.app"
fi
if ! mv "$app" dist/ZoomPin.app; then
    if [[ -d "$stage/previous.app" ]]; then
        mv "$stage/previous.app" dist/ZoomPin.app || { trap - EXIT; echo "原应用保留在 $stage/previous.app" >&2; }
    fi
    exit 1
fi
codesign -d -r- dist/ZoomPin.app
