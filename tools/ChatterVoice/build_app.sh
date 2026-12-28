#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd -P)"
ROOT="$(cd "$DIR/../.." && pwd -P)"
SRC="$DIR/ChatterVoiceApp.swift"
PLIST="$DIR/Info.plist"

OUT_DIR="$ROOT/dist"
APP_BUNDLE="$OUT_DIR/ChatterVoice.app"
INSTALL_APP="/Applications/ChatterVoice.app"

mkdir -p "$OUT_DIR"
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$PLIST" "$APP_BUNDLE/Contents/Info.plist"

echo "🔨 正在编译 ChatterVoice.app (macOS 原生离线语音菜单栏应用)..."
swiftc -O "$SRC" \
    -framework AppKit \
    -framework ApplicationServices \
    -framework AVFoundation \
    -framework GameController \
    -framework Speech \
    -o "$APP_BUNDLE/Contents/MacOS/ChatterVoice"

# Prefer valid local Apple Development certificate so macOS TCC permissions persist across rebuilds
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Apple Development:/ { print $2; exit }')"
if [[ -n "$IDENTITY" ]]; then
    echo "🔏 使用本地开发者证书签名: $IDENTITY"
    codesign --force --deep --sign "$IDENTITY" "$APP_BUNDLE"
else
    echo "🔏 使用本地 Ad-hoc 签名"
    codesign --force --deep --sign - "$APP_BUNDLE"
fi

echo "✅ 已生成应用包: $APP_BUNDLE"

if [[ "${1:-}" == "--install" ]]; then
    pkill -x ChatterVoice 2>/dev/null || true
    rm -rf "$INSTALL_APP"
    cp -R "$APP_BUNDLE" "$INSTALL_APP"
    echo "🚀 已安装到 $INSTALL_APP"
    if [[ "${2:-}" == "--open" ]]; then
        open "$INSTALL_APP"
        echo "🎤 ChatterVoice 已在右上角菜单栏启动！"
    fi
fi
