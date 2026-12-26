#!/bin/bash
# Собирает Sandi.ipa (нативное SwiftUI-приложение, Liquid Glass + анимации Telegram)
# без подписи — подпись и установку делает AltStore / Sideloadly твоим Apple ID.
# Нужен Mac с Xcode 26+ (в облаке: GitHub Actions macos-26 или Codemagic).
set -euo pipefail
cd "$(dirname "$0")"

rm -rf build
APP=build/Payload/Sandi.app
mkdir -p "$APP/gifts"

SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
echo "Xcode: $(xcodebuild -version | tr '\n' ' ')"
echo "iOS SDK: $(xcrun --sdk iphoneos --show-sdk-version)"

# 1. Код: все Swift-файлы ios/native/*.swift одним модулем
SWIFT_FILES=(native/*.swift)
echo "Swift files: ${#SWIFT_FILES[@]}"
xcrun --sdk iphoneos swiftc \
  -sdk "$SDK" \
  -target arm64-apple-ios18.0 \
  -O -swift-version 5 -parse-as-library \
  -module-name Sandi \
  -framework SwiftUI -framework UIKit -framework Security -framework AVFoundation \
  -framework Speech -framework SceneKit -framework AVKit -framework AudioToolbox \
  -framework PhotosUI -framework UniformTypeIdentifiers -framework CoreMotion \
  "${SWIFT_FILES[@]}" \
  -o "$APP/Sandi"

# 2. Info.plist и значки
cp Info.plist "$APP/Info.plist"
plutil -lint "$APP/Info.plist"
for s in "60x60@2x:120" "60x60@3x:180" "76x76~ipad:76" "76x76@2x~ipad:152" "83.5x83.5@2x~ipad:167"; do
  name="${s%%:*}"; px="${s##*:}"
  sips -s format png -z "$px" "$px" icon.png --out "$APP/AppIcon$name.png" >/dev/null
done
cp icon.png "$APP/icon.png"
printf 'APPL????' > "$APP/PkgInfo"

# 3. PNG подарков (208 шт.) — основной источник: zip в release v2.5.1; запасной — поштучно с сайта
ok=0
GIFTS_ZIP="https://github.com/floxy1397-ux/sandi-mes/releases/download/v2.5.1/gifts-2.5.1.zip"
if curl -fsSL --retry 3 --max-time 240 -o build/gifts.zip "$GIFTS_ZIP"; then
  if unzip -q -o build/gifts.zip -d "$APP/gifts"; then
    ok="$(find "$APP/gifts" -name '*.png' | wc -l | tr -d ' ')"
    echo "Gift PNGs из release-архива: $ok"
  fi
fi
if [ "${ok:-0}" -lt 200 ] && [ -f gift_ids.txt ]; then
  echo "Архив не сработал ($ok) — пробуем поштучно (Netlify, затем GitHub Pages)…"
  ok=0; total=0
  while IFS= read -r id; do
    [ -z "$id" ] && continue
    total=$((total + 1))
    if curl -fsSL --retry 1 --max-time 20 "https://sandi-messenger.netlify.app/app/gifts/${id}.png" -o "$APP/gifts/${id}.png" \
      || curl -fsSL --retry 1 --max-time 20 "https://floxy1397-ux.github.io/sandi-mes/app/gifts/${id}.png" -o "$APP/gifts/${id}.png"; then
      ok=$((ok + 1))
    fi
  done < gift_ids.txt
  echo "Gift PNGs поштучно: $ok / $total"
fi
if [ "${ok:-0}" -eq 0 ]; then echo "WARN: подарки не скачались — будут символы-заглушки"; fi

# 4. Упаковка: .ipa — это zip с папкой Payload
(cd build && zip -qry Sandi.ipa Payload)
ls -la build/Sandi.ipa
echo "Готово: build/Sandi.ipa"
