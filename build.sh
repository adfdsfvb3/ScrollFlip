#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")"

APP="ScrollFlip.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"

swiftc -O -o "$APP/Contents/MacOS/ScrollFlip" main.swift \
    -framework Cocoa -framework ApplicationServices

cp Info.plist "$APP/Contents/Info.plist"

# 用自签名证书签名（身份稳定，重新编译后系统授权不会失效）
# 没有该证书时退回 ad-hoc 签名
if security find-certificate -c "ScrollFlip Dev" ~/Library/Keychains/login.keychain-db >/dev/null 2>&1; then
    codesign --force --deep --sign "ScrollFlip Dev" "$APP"
else
    codesign --force --deep --sign - "$APP"
fi

echo "构建完成: $(pwd)/$APP"
