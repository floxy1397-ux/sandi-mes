# Sandi для iPhone и iPad — нативное приложение (iOS 18+)

Нативное SwiftUI-приложение: Liquid Glass (iOS 26/27), анимации по мотивам Telegram iOS, чаты, подарки, боты, профиль + веб-режим для звонков/историй/медиа/3D/создания ботов.

- **Версия:** 2.9.1 (build 15), bundle id `app.sandi.messenger`. 2.9.0 — панель «Чаты · Настройки · Звонки», истории/ИИ над чатами, золотая галочка «Создатель · Администратор», меню витрины, базовые названия и скины; 2.9.1 — фоновая доставка звонков/уведомлений, «Проверить уведомление» и «Проверить звонок/видеозвонок», офлайн-звонки на сервере. Web/Android/Windows 2.9.1 — витрина закреплённых подарков «у ника» и скины мини-подарков Windows.
- **Минимум:** iOS 18.0. Liquid Glass — на iOS 26+; на 18–25 — стеклянный fallback.
- **Бесплатно:** без Apple Developer Program. Установка через AltStore/SideStore (источник `https://floxy1397-ux.github.io/sandi-mes/stores/altstore.json`) или Sideloadly с обычным Apple ID (подпись 7 дней).
- **Релиз:** https://github.com/floxy1397-ux/sandi-mes/releases/tag/v2.8.0-ios
- **Подробности, что нативно/что в вебе, анимации, ограничения:** [`../docs/IOS-NATIVE-2.6.0.md`](../docs/IOS-NATIVE-2.6.0.md)
- **Контракт API:** [`../docs/ios-native-api.md`](../docs/ios-native-api.md)

## Сборка

Нужен Mac с Xcode 26+ (iOS 26 SDK) или Xcode 27 (iOS 27 SDK). В облаке — GitHub Actions: `ios.yml` (`macos-26`), `ios-x27.yml` (`xcode-27`, Xcode 27.1 / iOS 27.1), `ios-sim.yml` (QA в симуляторе).

```bash
bash ios/build.sh          # → ios/build/Sandi.ipa (unsigned)
```

Что делает `build.sh`:
1. `xcrun --sdk iphoneos swiftc -target arm64-apple-ios18.0 -O -swift-version 5 -parse-as-library -module-name Sandi ios/native/*.swift`.
2. Копирует `Info.plist`, делает иконки из `icon.png` через `sips`.
3. Скачивает 208 PNG подарков из release-архива `gifts-2.5.1.zip` (запасной путь — поштучно с Netlify/Pages; список — `gift_ids.txt`).
4. Пакует `Payload/Sandi.app` → `Sandi.ipa`.

CI: `.github/workflows/ios.yml` (push в `ios/**` или вручную `workflow_dispatch`), артефакт `Sandi-ipa`.

## Структура

- `native/Core.swift` — тема, `Motion` (пружины Telegram), haptics, Keychain, glass-хелперы (`sandiGlass`, `GlassGroup`), фон, кнопки, аватары, `GiftImage`, форматирование.
- `native/API.swift` — HTTP-клиент (Bearer, `ngrok-skip-browser-warning`, ошибки-строки), Codable-модели, `Route`, парсер подарков.
- `native/AppModel.swift` — состояние: auth, чаты/группы/каналы, подарки, боты, отправка, поллинг, навигация.
- `native/ShellView.swift` — `RootView`, `ShellView` (NavigationStack + zoom-переходы), `GlassTabBar`.
- `native/LoginView.swift`, `ChatListView.swift`, `ChatScreenView.swift`, `GiftsView.swift`, `BotsView.swift`, `ProfileView.swift`, `WebScreen.swift`.
- `build.sh`, `Info.plist`, `gift_ids.txt`; `Sandi.swift` — старая веб-оболочка (не участвует в сборке).

## Ограничения (кратко)

- Нет APNs/фоновых пушей (бесплатная подпись); чат и список обновляются поллингом, пока приложение открыто.
- История — последние 50 сообщений; только текст в нативном композере; каналы — только чтение; группы — чтение + текст.
- Звонки, истории, вложения, 3D-подарки, создание/редактор ботов, реакции/комментарии, поиск пользователей, настройки аккаунта — в веб-режиме внутри приложения.
- Сборка unsigned; установка через AltStore/SideStore/Sideloadly.
