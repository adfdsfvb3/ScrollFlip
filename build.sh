#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

APP="ScrollFlip.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -o "$APP/Contents/MacOS/ScrollFlip" main.swift \
    -framework Cocoa -framework ApplicationServices

cp Info.plist "$APP/Contents/Info.plist"

# ad-hoc 签名，保证权限授权能稳定绑定到这个 App
codesign --force --deep --sign - "$APP"

echo "构建完成: $(pwd)/$APP"
