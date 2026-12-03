#!/bin/bash
# Собирает Sandi.ipa без подписи (её делает Sideloadly твоим Apple ID).
# Нужен Mac с Xcode — например, облачный Mac в Codemagic (см. codemagic.yaml).
set -euo pipefail
cd "$(dirname "$0")"

rm -rf build
APP=build/Payload/Sandi.app
mkdir -p "$APP"

# 1. код
SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
xcrun --sdk iphoneos swiftc -sdk "$SDK" -target arm64-apple-ios14.0 -O -parse-as-library -module-name Sandi Sandi.swift -o "$APP/Sandi"

# 2. описание приложения и значки
cp Info.plist "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
for s in "60x60@2x:120" "60x60@3x:180" "76x76~ipad:76" "76x76@2x~ipad:152" "83.5x83.5@2x~ipad:167"; do
  name="${s%%:*}"; px="${s##*:}"
  sips -s format png -z "$px" "$px" icon.png --out "$APP/AppIcon$name.png" >/dev/null
done
printf 'APPL????' > "$APP/PkgInfo"

# 3. упаковка: .ipa — это zip с папкой Payload
(cd build && zip -qry Sandi.ipa Payload)
ls -la build/Sandi.ipa
echo "Готово: build/Sandi.ipa"
