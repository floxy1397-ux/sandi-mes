# Sandi для iPhone — нативное приложение 2.6.0 (Liquid Glass + анимации Telegram)

**Статус:** собрано и опубликовано 26.12.2026. Актуальная версия — **2.6.1 (build 10)**: GitHub Release [`v2.6.1-ios`](https://github.com/floxy1397-ux/sandi-mes/releases/tag/v2.6.1-ios); релиз 2.6.0 — [`v2.6.0-ios`](https://github.com/floxy1397-ux/sandi-mes/releases/tag/v2.6.0-ios). AltStore-источник: `https://floxy1397-ux.github.io/sandi-mes/stores/altstore.json`.
**Платформа:** iOS 18.0+ (Liquid Glass — на iOS 26/27; на iOS 18–25 — стеклянный fallback). Сборка: Xcode 27.1 (27A9275), iOS SDK 27.1, GitHub Actions (раннер `xcode-27`); также компилируется на `macos-26`/Xcode 26.6.
**Бесплатно:** без Apple Developer Program ($99), без App Store. Установка через AltStore/SideStore или Sideloadly с обычным Apple ID (подпись 7 дней, до 3 приложений; продлевается в AltStore).

---

## 0. 2.9.0 / 2.9.1 — визуал, подарки, бейджи, фоновая доставка звонков и уведомлений (26.12.2026)

**2.9.0 (build 14):**
- Нижняя панель: **«Чаты · Настройки · Звонки»** (`AppTab` + `.settings/.calls`; подарки/боты/профиль доступны из настроек и меню «+»). `SettingsView(asTab:)` — без «Готово», `openRoot` в rootModal; настройки очищены от пунктов «Контакты/Новый чат/группа/канал/ИИ/Уведомления/Редактор ботов» — они в окне чатов (меню «+») и над чатами. Добавлены «Мой профиль», «Мои подарки», «Заблокированные», «Проверить уведомление», «Проверить звонок/видеозвонок».
- Над списком чатов (`ChatListView` → `ChatsStoriesStrip` + `ChatsAIButton` из `ChatsTopNative.swift`): лента историй с кружками и «＋ История», кнопка ИИ; при прокрутке естественно уезжают (внутри ScrollView), при поиске скрыты. `StoriesView(initialUsername:)` — прямое открытие историй автора (`StoriesNative`), `AddStoryView` для добавления.
- **Корона и «Владыка мира» убраны:** в `ProfileView` — золотая галочка `checkmark.seal.fill` рядом с ником и пилюля «Создатель · Администратор»; `PeerProfileView` — роль через `/badges` (`Создатель · Администратор` / `Администратор`), короны ролей каналов/групп заменены на золотую галочку. Web/Android/Windows — золотая галочка ✓ и те же подписи (бейджи, статусы, `Badges.cs`, `Loc.Channels.cs`, `app.js/.css`). Сервер: `/badges` без изменений семантики.
- **Меню витрины «у ника»** (`ShowcaseMenuNative.swift`): нажатие на закреплённый подарок в своём профиле/профиле собеседника открывает карусель крупных подарков (свайп, скин/фон, номер, редкость, «3D-просмотр» с выбранным скином, «Открыть подарок» — в своём профиле). `ProfileView`/`PeerProfileView` передают записи; `GiftSkinArt` для витрины.
- **Подарки:** все 208 названий переименованы в базовые (Сердце, Звезда, Перо, Капля, Медведь, Заяц, Кот, Лиса, Сова, Торт…), id/эмодзи/цены/редкости сохранены; обновлены `SandiServer/Program.cs` (источник `/gifts`), `SandiClient/Gifts.Catalog.cs`, `stores/gifts-catalog.json` — совпадение 208/208/208. Сервер перезапущен с новыми названиями.
- **Скины для каждого подарка:** `GiftSkinNative.swift` (14 скинов × 208 подарков: duotone/градиент по яркости, hue/sat/contrast, металл, узоры, свечение, per-gift seed); `Gift3DView` — ленты 14 скинов и 20 фонов, текстура/кант/искры/свечение по скину; `GiftHeroCard` в `GiftsView` — скин/фон в карточке; `GiftSkinArt` в витрине/меню. Web/Android: `webapp/gifts-skin.js/.css`, 2D-карточки/чат/«у меня»/«у ника»/композер/3D (все 14 скинов на 208 подарков, проверено 2704/2704); Windows: `SandiClient/Gifts.Skins.cs` + `MainWindow.Gifts.cs` (duotone/узоры/свечение, все 14 скинов; мини-«у ника» в шапке Windows пока базовые PNG).
- 3D-просмотр (SceneKit) и 2.5D-карточка остаются; 2.9.0 собрана (iOS run alt #6, Xcode 26, IPA 46,13 МБ, build 14), релиз `v2.9.0-ios` (id 498698962); Windows/Android 2.9.0: Setup/MSI/exe/APK (release `v2.9.0` id 498694016; APK versionCode 15, 2 836 145 б); сайт/AltStore/канал.

**2.9.1 (build 15) — звонки и уведомления в фоне + проверки:**
- `BackgroundRuntimeNative.swift`: `NotificationRuntime` (UNUserNotificationCenter delegate, разрешение, локальные уведомления с баннером/звуком даже в foreground, бейдж, роутинг тапа: чат / вкладка «Звонки» / уведомления; холодный старт — pendingRoute), `BackgroundKeepAlive` (тихий WAV 1 с в цикле, `.playback` + `.mixWithOthers`, `UIBackgroundModes: audio`; старт в `scenePhase == .background`, стоп в `.active`/логауте; не мешает звонкам/записи, возобновляется после `sandi.call.ended`), `BackgroundAlertPoller` (long-poll `/alerts/wait?after=` — сообщения/группы/каналы, `sandi.alertLast`; `/calls` каждые ~15 с — пропущенные `missed/canceled`, `sandi.seenCallIds`; дедуп с `CallCenter.wasCallHandled`, с `refreshChats` по источнику; первый запуск — seed без спама).
- `AppModel`: `startBackgroundServices/stopBackgroundServices/onAppForeground`, `NoticeSource`, дедуп уведомлений; `init` — `NotificationRuntime.configure()`; `loadAll` — старт; `logout` — стоп/очистка; `UIApplication` import.
- `CallsNative`: `isTest`, `simulateTestCall(video:)` (через 1 с локальный входящий от «Sandi Тест», рингтон/вибрация; accept — без сервера/медиа, таймер; decline/end — локально; в фоне — локальное уведомление), рингтон-цикл (Haptics + AudioServicesPlaySystemSound 1007 каждые ~2 с), локальное уведомление «Входящий звонок» при `callIncoming` в фоне, `sandi.call.ended` во всех завершениях; `wasCallHandled`.
- `ShellView`: `@Environment(\.scenePhase)`, keep-alive по background/active, `onOpen`/`consumePendingRoute`, `onAppForeground`, остановка chat-polling в фоне/рестарт в active; `SettingsView`: «Проверить уведомление» (in-app + системный баннер через 1.5 с + запись + список; алерт при запрете), «Проверить звонок», «Проверить видеозвонок», `.overlay(CallOverlayHost())`; кнопки в обоих вариантах настроек.
- **Сервер (офлайн-звонки):** `CallStart` больше не отклоняет звонок офлайн-собеседнику (`if (!Presence.IsOnline(other))` удалён); звонок и запись создаются, `Notifier.Alert` сохраняется; в `ChatHub.OnConnectedAsync` — догон `callIncoming`, если пользователю звонят в момент подключения (`Calls.ForUser(id)`, `Callee == id`, `!Accepted`). Проверено скриптом (Node + SignalR): CallStart офлайн → id; connect во время дозвона → `callIncoming`; `/calls` → `incoming=true, status=missed`; тестовые звонки/сессии удалены.
- **Ограничения:** без APNs/платного Apple Developer при **полностью закрытом** приложении реального времени нет — звонок становится пропущенным, сообщение непрочитанным, уведомление приходит при следующем открытии (или в фоне при keep-alive); keep-alive расходует батарею, iOS может усыпить; CallKit не используется; проверочный звонок локальный (без звука собеседника); «Проверить звонок» в фоне — окно 1 с; серверный missed-фикс работает для всех клиентов.
- **Сборка/публикация 2.9.1:** run #69 `ios.yml` (Xcode 27.1) — успех; IPA **48 450 644 б (46,21 МБ)**, SHA-256 `7D1135D24A0F618C5FBB50AA7D4C2A04BFB39F8A0C1EE4F41F0A5B8DC16584E9`, 2.9.1/15, 208 подарков, 217 файлов. Релиз `v2.9.1-ios` (id 498733521, ассет 948076517); AltStore 2.9.1 build 15 size 48 450 644, news `sandi-ios-2-9-1` (ISO-дата, схема `appID/notify` без `image`); Netlify + Pages; канал **#51** (pinned; #50 сохранён); сайт: раздел «Помощь с установкой» (Windows/Android/iPhone, 3 карточки + 7 FAQ), «Что нового», 2.9.1; БД 9/72/46/46, calls 0 (тестовые удалены), pinned 51, integrity ok. Windows/Android остаются 2.9.0. На устройстве 2.9.1 не проверялась — проверяет владелец.



**2.9.1 для всех устройств (22:34):** закрыт остаток цели — меню закреплённых подарков «у ника» теперь и в web/Android, и в Windows; скины работают на мини-подарках «у ника» Windows.
- **Web/Android:** `webapp/gifts-showcase.js` (`window.GiftShowcase`, оверлей-витрина поверх профиля/инфо: крупный подарок со скином/фоном, свайп/стрелки/точки, счётчик, редкость, скин, фон, `#номер` при наличии, «3D-просмотр» с тем же оформлением, «Закрыть»/Esc/«Назад»). `gifts.js` `miniHtml(..., {showcase: owner})` → `.gmini-btn[data-showcase-gift]`; `app.js` — `openGiftShowcase`, capture-перехват клика/Enter, `opts.showcase` в профиле/инфо/шапке/списке, `popstate`; `app.css` — `.gshow*`; `sw.js` cache v32; `index.html` — `gifts-showcase.js`. DOM-стенд Chromium: **21/21 PASS**, 0 JS-ошибок; скриншоты в `_backup/2026-12-26-web-showcase/evidence/`.
- **Windows:** `GiftShowcaseOverlay` в `MainWindow` (z=450; крупная модель 208 px `SkinnedModel` + `BackdropBrush`, редкость, `#номер`, чипы «Скин/Фон», стрелки/точки/←/→, «3D-просмотр» → `ShowGiftViewer` с возвратом, Esc/крестик/клик вне; из списка чатов, шапки, профиля, панели собеседника, «Избранного»); `MiniGifts` → `Gifts.SkinnedModel(id, skin, 32, backdrop)`; `displayGiftItems` проброшены из `/me`, `/users/{u}`, `/chats` в `MeInfo`/`ChatDto`/`ProfileDto`/`ChatVm`; `Loc.En.cs` переводы. `dotnet build -c Release`: 0 ошибок/0 предупреждений; харнесс 16/16; рендеры в `_backup/2026-12-26-win-showcase/renders/`.
- **Сборки/публикация:** Windows **2.9.1** — `Sandi-Setup.exe` 120 586 560 б (SHA256 `CA18F4B9…431C`), `Sandi.msi` 120 406 016 б (`014E7726…BBA2`), `Sandi.exe` 130 105 029 б; Android **2.9.1** — `Sandi.apk` 2 836 145 б, versionCode 16; релиз `v2.9.1` (id 498777580; ассеты 948221529/948224132/948227053/948230930); сайт: `RELEASE` → v2.9.1, Windows/Android 2.9.1, «Что нового» дополнено; webapp с витриной на Netlify/Pages/сервере (`/app/gifts-showcase.js` 200); AltStore 2.9.1 (build 15); канал **#52** (pinned; #51 сохранён); БД 9/72/46/46, posts 50, pinned 52, calls 0, integrity ok. Осталось: акцент/обои/светлая тема/язык (не в этой цели), CallKit/APNs, проверка на реальном iPhone владельцем; `#номер` у чужих «у ника» сервер пока не отдаёт (готова поддержка `num`), «у ника» в Windows без `#` у чужих.



**2.9.2 (27.12, 12:45) — гудки при звонке и новый рингтон; Netlify на лимите → GitHub Pages:**
- **iOS:** новый `CallTonesNative.swift` (`CallTonePlayer`: генерация WAV в памяти; `.ringback` — 425 Гц 1 с + пауза 2,2 с; `.ringtone` — три сигнала 880/660 Гц; AVAudioSession `.playback` + `.mixWithOthers`, стоп перед медиа). `CallsNative`: `startRingbackLoop()` в `startCall`, `stopRingLoop()` останавливает и тон; `handleAccepted`/`accept`/`failBeforeStart`/`finishWithNotice`/`resetCall` гасят гудки; входящий — новый рингтон + вибрация (вместо AudioServices 1007); тестовый звонок звонит новым рингтоном; 2.9.2/build 16. Сборка: ios.yml #74 и #75 — успех (Xcode 27.1); IPA 48 458 176 б (46,21 МБ), SHA-256 `AC81B8B23C102B12B8E2A5898358502C65090093F7F8A6F473DE368892041A4C`, 2.9.2/16, 208 подарков.
- **Windows:** `Sounds.cs` — `Ringback()` (425 Гц ~0,9 с; длинные ноты с медленным затуханием), `MainWindow.Media.cs` — гудок сразу в `StartCall` и в `ringTimer` для исходящего (`!callActive`); входящий рингтон прежний; 2.9.2 (exe 130 105 029 б; Setup 120 584 230 б SHA `A6C6FB2B…FEC1`; MSI 120 406 016 б SHA `5088CB59…59AF`).
- **Android:** 2.9.2, versionCode 17 (APK 2 836 145 б); веб-часть с гудками уже была.
- **Веб/PWA:** гудки/рингтон уже были (440/660 Гц каждые 2,5 с); PWA + Web Push (сервер: `vapid.key`, `/push/key`, `/push/subscribe`, `Notifier.Alert` → push с `call:true`, `sw.js`); подписки сейчас только у @sinned (2), у @sayzz — 0.
- **Релизы:** `v2.9.2-ios` id 499380913 (ассет IPA 951399383); `v2.9.2` id 499380937 (Setup 951402979, MSI 951404552, exe 951406246, APK 951419062). AltStore 2.9.2 build 16 size 48 458 176.
- **Хостинг:** Netlify деплой отклонён: `Account credit usage exceeded — new deploys are blocked until credits are added`; Netlify остаётся на 2.9.1 (сайт/PWA/altstore backup). Актуальный сайт/помощь/PWA/AltStore-источник — **GitHub Pages** `https://floxy1397-ux.github.io/sandi-mes/` (2.9.2, altstore 2.9.2 build 16, PWA app полный: gifts-showcase/extra/sw и др.); в помощи ссылка на Netlify-зеркало заменена; канал #56 (pinned) — оповещение о переносе; релиз-ноты обновлены. Netlify заработает после пополнения кредитов — тогда обновить и его.
- **Проверки/статус:** Pages 2.9.2 (help, гудки, note), altstore 2.9.2, ассеты 200; PWA-файлы на Pages 200; БД: 9 пользователей, 76 сообщений, 46 подарков, 54 поста, pinned 56, integrity ok. Не проверено на устройстве: звук гудков/рингтона, PWA web push, фоновая доставка (у владельца не пришло в фоне: между 12:11:38 и 12:13:45 не было фоновых опросов — приложение было закрыто/усыплено; нужно проверить разрешение на уведомления и «свернуть, не свайпать», либо PWA Web Push). AltStore/SideStore -20970: PR #68 всё ещё open, релизов нет (проверено 11:36/12:36); обход — siboot Custom .ipa. SideInstaller 2.7.2: вход по Apple ID чинится, но у владельца anisette-серверы не отвечают (timeout) — поэтому siboot.



**2.9.3 (27.12, 12:58) — фиксы кружка и голосовых (iPhone):**
- Жалоба владельца: кружок долго висит «Готовим камеру…», голосовое не начинается даже после произнесения слов. Вероятные причины: разрешения камеры/микрофона (могли остаться запрещёнными с прошлой установки) и/или аудиосессия, занятая гудками/keep-alive. В 2.9.3: `CircleNative` — таймаут подготовки 20 с (`prepareTimeoutTask`) с ошибкой и кнопкой «Открыть Настройки»; `CallTonePlayer.shared.stop()` перед камерой; аудиосессия деактивируется и настраивается с повтором; при отказе камеры/микрофона — ошибка + кнопка настроек. `MediaNative` — проверка `AVAudioApplication.shared.recordPermission` до запроса, таймаут 20 с (`requestMicPermission`), `CallTonePlayer.stop()` перед записью, повтор `beginRecording()` после деактивации; кнопка «Открыть Настройки» в ошибке; `VoiceRecorderSheet` и `CircleRecorderSheet` показывают понятные ошибки вместо вечного спиннера.
- Сборка: alt-runner #9 успех; IPA 48 472 574 б, SHA-256 `5409B4F58C9EA79CFE960FE04028DF9125A7722A55E7379E1E982A7015BCA183`, 2.9.3/17. Релиз `v2.9.3-ios` id 499398797, ассет 951488779; AltStore 2.9.3 build 17; сайт/страница «Где скачать» — iPhone 2.9.3, Windows/Android 2.9.2; канал #58 (pinned); Netlify по-прежнему заблокирован по кредитам → GitHub Pages. На устройстве не проверено: нужно подтвердить разрешения Камера/Микрофон/Распознавание речи и прислать точный экран, если зависание осталось.



**2.9.4 (27.12, 13:33) — кружок/голосовое: причина найдена (переиспользование состояния листа):**
- Владелец: 2.9.3 установлена, камера/микрофон включены, «набор голосом» работает, но кружок висит «Готовим камеру…», голосовое — мёртвый экран 00:00/волна/неактивная кнопка (скриншоты от 12:11 — до 2.9.3; но проблема осталась). Причина: SwiftUI переиспользовал состояние листа/`@StateObject` после отмены/повторного открытия (переход attach→voice/circle в одном `.sheet`): `isStarting=false`/`isRecording=false` без ошибки; `CircleRecorderController` с `started=true`/cancelled → `.preparing` навсегда. Плюс возможный spurious `onDisappear` → `cleanup()`/`cancel()`.
- Исправления: `ChatScreenView` — `sheetToken = UUID()` на каждое открытие + `Group{...}.id(sheetToken)`; `attach` delay 0.45s; `VoiceRecorderSheet` — `resetForAppearance()` в `.task`, `isDead`/`deadMessage`, кнопка «Повторить» (`retryRecording`), ошибка вместо мёртвого экрана; `CircleRecorderController.start()` сбрасывает прошлую попытку при `started`, `retry()`; в ошибках обеих — «Повторить» (+ «Открыть Настройки»); сохранены таймауты 20 с из 2.9.3.
- Сборка: ios.yml #83 успех; IPA 48 470 008 б, SHA-256 `6D3370FF184E288AFAA5E0A54C0A658A03F485C5ECFB90CF54F7165FC2E62028`, 2.9.4/18. Релиз `v2.9.4-ios` id 499427411, ассет 951637827; AltStore 2.9.4 build 18; сайт/«Где скачать» iPhone 2.9.4 (Windows/Android 2.9.2); канал #59 (pinned); Netlify по-прежнему заблокирован → Pages. На устройстве не проверено; владельцу: установить 2.9.4, свайпнуть Sandi и открыть заново, проверить голосовое (красная точка/таймер) и кружок (превью/«Записать» либо ошибка через 20 с), при повторении прислать версию/экран/статус камеры в других приложениях.



**2.9.5 (27.12, 18:37) — Оформление на iPhone: цвета и свои обои чата:**
- Вопрос владельца: «где функция изменения цветов оформления и своих обоев?» — на iPhone нативного «Оформления» не было (в 2.9.0 настройки чистили, порт так и не сделали); в веб/Android — Настройки → Оформление (тема, цвета, стекло, анимации, обои+своё фото, размер текста, язык), в Windows — тема/цвета логотипа.
- Новый `AppearanceNative.swift` (495 стр.): `SandiLook` (UserDefaults `sandi.look.c1/c2/c3/wall/rev`; своё фото → Application Support/Sandi/wallpaper.jpg, уменьшение до 1600 px, JPEG 0.82; 10 палитр; 4 пресета обоев; сброс), `ChatWallpaperView` (фон в чате: пресет/своё фото + затемнение), `AppearanceView` (экран «Оформление»: превью, палитры, 2 ColorPicker, обои, «Свои обои» PhotosPicker, «Без обоев», сброс, заметка). `Color.hexString`.
- `Core.swift`: Sandi.accent/accent2/accent3 и accentGradient/bubbleOut/brandGradient теперь динамические из SandiLook; свечения `SandiBackground` — accent/accent2/accent3. `AppModel.appearanceRevision` (@Published) — тик перерисовки. `SettingsView`: строка «Оформление» в «Внешний вид и уведомления» + sheet `AppearanceView`. `ChatScreenView`: `ChatWallpaperView()` первым слоем в ZStack. Тёмная тема; светлая/стекло/анимации/размер текста/язык — web.
- Сборка: alt #12 успех; IPA 48 571 966 б, SHA-256 `731100C99A938AA69C01E1E6846F6E22941B53F3E275497567E71B5D98B83821`, 2.9.5/19. Релиз `v2.9.5-ios` id 499696950, ассет 952948442; AltStore 2.9.5 build 19; сайт/«Где скачать» iPhone 2.9.5 (Windows/Android 2.9.2); канал #60 (pinned); Netlify по-прежнему на лимите → Pages. На устройстве не проверено — владельцу: установить, Настройки → Оформление, выбрать цвета/обои, открыть чат; если где-то цвета не обновились — прислать экран.



**2.9.6 (27.12, 22:46) — «Готово» в Оформлении после выбора своих обоев:**
- Владелец: после выбора «Свои обои» обои применяются, но кнопка «Готово» не закрывает экран. Причина: `@Environment(\.dismiss)` после `PhotosPicker` иногда остаётся привязан к пикеру. Фикс: `AppearanceView` получает `@Binding var isPresented` от `SettingsView`; общий `close()` сбрасывает `showPhotoPicker=false`, `photoItem=nil`, ставит `isPresented=false` и вызывает `dismiss()`; `PhotosPicker`-хендлер также гасит `showPhotoPicker`; добавлена нижняя кнопка «Готово» (PrimaryButton).
- Сборка alt #13 успех; IPA 48 573 126 б, SHA-256 `500A34CE0A02B510A0EAE2B2BF5709D1A87A3E762959A461F3EAD88AE6BC0648`, 2.9.6/20. Релиз `v2.9.6-ios` id 499935123, ассет 954080847; AltStore 2.9.6 build 20; сайт/страница «Где скачать» iPhone 2.9.6 (Windows/Android 2.9.2); канал #61 (pinned); Pages 2.9.6. Netlify по-прежнему 2.9.1 (кредиты); AltStore/SideStore -20970. Открыто: проверка кнопки на устройстве; Windows 2.9.5 с обоями и Android 2.9.5 — по запросу.



**2.9.7 iPhone / 2.9.3 Windows / web — Адвент-календарь (28.12.2026–01.01.2027, тест; пост в канал НЕ делали):**
- Владелец: «сделать адвент-календарь на оставшиеся дни до 1 января; у каждого пользователя кнопка; рандомный подарок (не дороже 400 звёзд, включая меня) или коины; пост — когда убежусь».
- Сервер (`Program.cs`, `release/server` собран; живой PID 37680): таблица `advent_claims(user_id,day UNIQUE,kind,coins,gift,...,created_at)`; `GET /advent` (5 дверей 28/29/30/31/1, active 28.12–01.01 МСК, unopened=available); `POST /advent/open {day}`; 40% подарок (цена ≤400 и ценность с фоном/стилем ≤400, включая owner; фон/стиль перебираются с value≤400, fallback classic), 60% коины 20–100; догон прошлых дверей до 1 января; будущая 400, повтор 409, вне окна 410; замок `giftLock`; подарок в `gift_items` (from_id NULL) + «Мои подарки», коины в `users.coins`; владелец без исключений. ВАЖНО: сервер запускать с WorkingDirectory `SandiServer` (живая БД `SandiServer/sandi.db`, `vapid.key`, `..\webapp`); `release/server/sandi.db` — пустая случайная, удалена.
- Проверка API (живая БД, 6 временных пользователей, затем удалены): GET ok (active, today 2026-12-28, 1 available, 4 locked); future 400, invalid 400, repeat 409; подарки `blackrose` 110→121 и `lollipop` 48→53; коины 95/38/23/97; 0 нарушений ≤400; `gift_items` созданы; все тестовые записи/пользователи удалены (advent_claims=0, users=9, msgs=82).
- Web/Android: новый `webapp/advent.js` (кнопка-пилюля над списком чатов, шит 5 дверей, результат, ошибки, догон, 401/410), `app.css`, `index.html`, `sw.js` (v33), `deploy_pages.py` whitelist + `advent.js`; Pages app задеплоен (site news пока 2.9.6). Живой браузерный тест (temp user): после закрытия стартового шита разрешений — пилюля → шит → дверь 28 → «+95 scoins», баланс 195, дверь opened, 0 ошибок; скриншот `adv-live-web.png`; temp user удалён. Мок-стенд агента 24/24. Android 2.9.2 грузит `/app/` с сервера → кнопка уже есть; APK не пересобирался.
- iPhone: `AdventNative.swift` (AdventBannerButton, AdventView, модели), `AppModel.advent`/`loadAdvent`, `ChatListView` (кнопка над историями + `.advent` sheet + loadAdvent), 2.9.7/21; сборка #91 success; IPA 48 669 441 б SHA `809A6163448C2B659C97EA9D73AC083EA1A8A81226575BEFEABF138CD6671A65`; **prerelease** `v2.9.7-ios` id 501109129, ассет 959409331; сайт/AltStore/канал НЕ обновлялись.
- Windows: агент `win-advent`: `AdventModels.cs`, `AdventUi.cs`, `MainWindow.Advent.cs`, `MainWindow.xaml/.cs`, `Api.cs`, `Loc.En.cs`; кнопка в левом меню под «Подарки»; шит/результат/ошибки/догон; mock 34/34; live WPF не проверялся. `dotnet build` 0/0; csproj 2.9.3; publish self-contained 130 150 085 б SHA `DEB5E823…30AF`; Setup 120 595 862 б SHA `05A74977…6763`; MSI 120 422 400 б SHA `24D8B6DA…B1FD`; **prerelease** `v2.9.3-win` id 501131712 (ассеты 959497727/959499301/959507640); сайт/канал не обновлялись.
- Решение владельца: 5 дверей с догоном (до 5 призов на пользователя), 40/60, коины 20–100, подарок ≤400 включая владельца. Ожидает проверки; после «ок» — пост в канал, сайт/NEWS/AltStore (iPhone 2.9.7, Windows 2.9.3), при желании Android 2.9.3 APK. Netlify — 2.9.1 (кредиты); AltStore/SideStore -20970.



**Адвент-календарь опубликован (28.12, 20:22):** владелец подтвердил («делай пост»). Установлено на ПК владельца: owner-сборка 2.9.3 в `%LOCALAPPDATA%\Programs\Sandi\Sandi.exe` и `release\Sandi.exe` (бэкапы 2.2.2/2.5.1/settings в `_backup/2026-12-28-advent/owner/`); PID 42376, вход @sinned, сервер PID 37680/ngrok живы, crash.log не обновлялся.
- Релизы: `v2.9.7-ios` (id 501109129, публичный, IPA 48 669 441 б SHA `809A6163…1A65`, 2.9.7/21); `v2.9.3` (id 501188741, публичный, Windows+Android): Setup 120 595 862 (959729689), MSI 120 422 400 (959751248), exe 130 150 085 SHA `DEB5E823…30AF` (959823325), APK 2 836 145 SHA `B0A6375D…3189` vc18 (959826057); prerelease `v2.9.3-win` удалён. Все ссылки проверены (206 range).
- AltStore: 2.9.7 build 21 size 48 669 441. Сайт Pages: pill/NEWS/ссылки 2.9.7/2.9.3; stores: Windows 2.9.3, Android 2.9.3 vc18, iPhone 2.9.7; `RELEASE`=v2.9.3, `IOS_RELEASE`=v2.9.7-ios. Netlify по-прежнему 2.9.1 (кредиты).
- Канал: пост **#62** (🎄 Адвент-календарь…), закреплён (channels.pinned_id=62); #61 снят с закрепления. Android 2.9.3 APK собран (веб-часть та же); Windows 2.9.3 установлен владельцу.
- Дальше: наблюдать за отзывами/багами адвента; при необходимости менять правила (5 дверей+догон, 40/60, 20–100, лимит 400 включая владельца); Netlify — кредиты; AltStore/SideStore -20970.

---

## 0. 2.8.0 — полностью без веб-режима (26.12.2026, build 13)

Запрос владельца: «сделай так, чтобы не было никаких задач в веб-версии. НИ ОДНОЙ». Веб-режим удалён полностью; все оставшиеся веб-функции переписаны нативно.

**Удалено:** `WebScreen.swift` (файл удалён из репозитория), `Route.web`, `WebTarget`, `SandiConfig.webApp`, `AppModel.openWeb/openWebFeature`, `sandi.fullmode`/«полный режим», QA-хук `SANDI_QA_WEB`, все веб-кнопки/ссылки в чатах, меню, профиле, настройках, ботах, профиле собеседника, «Веб-функции» в настройках; `-framework WebKit` убран из сборки. Внешние документы (правила/политика/сайт) открываются в Safari (`UIApplication.open`) — это не веб-режим приложения.

**Новые нативные модули:**
- **`CallsNative.swift`** (~2400 строк): `SignalRClient` (WebSocket `/hub`, handshake/type 1/3/6, invoke/send, reconnect 1/2/4 с), `CallCenter` (CallStart/CallAccept/CallEnd + callIncoming/callAccepted/callEnded, таймаут 45 с, busy/declined/no-answer, mute/speaker/flip), аудио PCM 16 кГц Int16 40-мс кусками (AVAudioEngine → AVAudioConverter → base64 → CallAudio; приём → AVAudioPlayerNode), видео JPEG ≤320 px ~12 fps через AVCaptureSession/AVCaptureVideoDataOutput → CallVideo, `CallOverlayHost` (входящий/исходящий/активный экран, PiP, таймер), `CallsHistoryView` (`GET /calls`). Интеграция: `RootView.overlay(CallOverlayHost())`, `CallCenter.shared.configure` в bootstrap/acceptAuth, `disconnect` в logout, кнопки в шапке чата и профиле. Ограничения: без CallKit/рингтона/фоновых входящих; оверлей под шторками (кроме истории звонков); 5 warnings в сборке (фиксы `@preconcurrency`, `@unknown default`, `@unchecked Sendable` — локально, в IPA не входили).
- **`CircleNative.swift`** (~2240 строк): `sendNativeCircle` (kind circle, ≤25 МБ, «id|секунды»), `sendNativeVideo` (kind video, ≤60 МБ), `NativePlayableVideo` (кружок 190×190 — автоплей/loop/прогресс/mute; видео — AVPlayerLayer, play/pause, кэш в tmp), `CircleRecorderSheet` (фронтальная камера, AVCaptureMovieFileOutput, до 60 с, звук, смена камеры, таймер), `NativeVideoPicker` (PHPicker videos). В ChatScreen: `.photosPicker(.videos)` + `handleVideoItem`, лист «Вложения» → Видео/Кружок, ветки `circle`/`video` в MessageRow и канале.
- **`StoriesNative.swift`** (~2670 строк): `StoriesView` (лента/список, «Добавить историю», свои/чужие, seen/views), `StoryViewer` (фото AuthImage, видео AVPlayerLayer, текст, прогресс, тапы/свайп, отметка просмотра, удаление своих), `AddStoryView` (текст/фото/видео, лимит 400 UTF-16, загрузка `/media` → `/stories`, 24 ч), удаление `DELETE /stories/{id}`.
- **`BotStudioNative.swift`** (~2740 строк): `BotStudioView` — список ботов, ИИ-мастер (план `/bots/ai/plan` → правка → создание через `POST /bots`, быстрый путь `/bots/ai/create`), ручная форма, редактирование (`PUT /bots/{id}`), удаление (`DELETE`), токен, команды, валидация по серверу; `BotCommandsSheet` — панель `/cmd` в чате бота (GET `/bots/user/{username}`), onSend → `model.sendText`.
- **`ChannelNative.swift`** (~2780 строк): `ChannelPostComposer` (роль owner/admin, текст 1–4000, фото ≤20 МБ, `POST /channels/{id}/posts`), `ChannelPostDetailView` (пост, реакции 8 эмодзи → POST react, комментарии GET/POST, редактирование POST edit для text, удаление POST delete, просмотры POST view), `ChannelSearchView` (поиск `/channels/search`, join, `+код` → `/channels/invite/{code}` + join). В ChatScreen: футер «Написать пост» + поиск; тап по посту/меню → детальный лист; PeerProfile: «Новый пост».
- **`Gift3DView.swift`** (~2060 строк): нативный SceneKit-просмотр подарка — объёмная карточка с PNG (лицо/оборот), PBR-золото/фаска, сгенерированная среда, key/fill/rim, искры, автоповорот ~14°/с, drag с инерцией, pinch-зум, двойной тап/сброс, Reduce Motion (пауза рендера, ручное вращение), кнопки «Автоповорот/Сбросить/Подарить». Это 2.5D-карточка, а не полноценная 3D-модель; PNG-каталог сохранён.
- **`DictationNative.swift`** (~1150 строк): `DictationSheet` — Speech ru-RU + AVAudioEngine, живой текст, правка, лимит 4000, разрешения, ошибки/повтор, вставка в сообщение; в ChatScreen «Набор голосом»; в Info.plist `NSSpeechRecognitionUsageDescription`; `-framework Speech`.
- **Интеграция/чистка:** `RootModal` + `StoriesView/CallsHistoryView/ChannelSearchView/BotStudioView`; меню «+» и чата — только нативные пункты; `ChatAttachSheet`: Фото, Видео, Файл, Голосовое, Кружок, Набор голосом, Стикеры, Команды бота (без веба); `MessageRow`: `NativePlayableVideo` для circle/video, `NativeMediaContent` для фото/файла/голоса/стикера, посты канала кликабельны → реакции/комментарии; `PeerProfileView`: звонки через `CallCenter`, «Подарить» → вкладка «Подарки» с подсказкой получателя (`AppModel.giftRecipientHint`), «Настроить бота» → rootModal, «Новый пост»; `ProfileView`: нативное удаление аккаунта (`POST /me/delete` с вводом «УДАЛИТЬ»), документы в Safari; `BotsView`: «Создать»/«Редактировать» → `BotStudioView`; `GiftDetailView`: кнопка «3D-просмотр» + `Gift3DView`; `SettingsView`: раздел «Сервисы» (Звонки, Истории, Найти канал, Редактор ботов), без веб-раздела и полного режима; `build.sh`/`ios-sim.yml`: `-framework Speech/SceneKit/AVKit/AudioToolbox/PhotosUI/UniformTypeIdentifiers/CoreMotion`, убран WebKit.

**Сборка/публикация:** run `ios.yml` **#61** (Xcode 27.1 / iOS SDK 27.1) — **успех**; IPA **48 121 225 б (45,89 МБ)**, SHA-256 `2BC3F461438A69CFEF473C16ECA5B58B81019372ACBE7A5C42CA94D4A4C34308`, 2.8.0/13, 208 подарков, 217 файлов, `NSSpeechRecognitionUsageDescription` в plist. Релиз `v2.8.0-ios` (id 498623959, ассет 947463450); AltStore 2.8.0 build 13 size 48 121 225 (2.7.0/2.6.2/2.6.1/2.6.0 сохранены); Netlify + Pages; канал #50 (pinned; #46–#49 оставлены); БД 9/72/46/48, pinned 50, integrity ok; `release/public/Sandi.ipa` обновлён. В логе — только warnings (CallsNative 5, CircleNative/EditProfile и др.), ошибок нет. `ios-sim` run #5 упал (симуляторный QA-харнесс; не влияет на релиз). На устройстве 2.8.0 не запускалось — проверяет владелец.

**Осталось (вне 2.8.0):** акцентные цвета, обои, светлая тема, английский язык (сейчас тёмная тема/RU); управление каналом (редактирование/приглашения/админы); полировка звонков (AEC/CallKit/BT-маршруты/фон), оверлей поверх любых шторок; удаление/редактирование постов — есть, управление участниками группы/канала — нет; 3D — карточка, не модель; APNs/фоновые пуши недоступны без Apple Developer.

---

## 0. 2.7.0 — максимум нативного, минимум веба (26.12.2026, build 12)

Запрос владельца: «как сделать так, чтобы получилось вернуть все и чтобы веб-версия не открывалась каждая настройка; меняй пожалуйста». Сделан большой шаг к полному отказу от веба.

**Нативно (новое в 2.7.0):**
- **Вложения:** `MediaNative.swift` — `AppModel.sendNativePhoto/File/Voice/Sticker`, `NativeMediaContent` (фото `AuthImage`, файл-карточка, голосовое с play/pause через `AVAudioPlayer`, стикер), `VoiceRecorderSheet` (WAV 16 кГц/моно/16 бит, `AVAudioRecorder`, permission, таймер, «Стоп и отправить»), `StickerPickerSheet`; в `ChatScreen` — `.photosPicker` (UIImage→JPEG), `.fileImporter` (до 100 МБ, MIME через UTType), удаление временного WAV после отправки; лист «Вложения»: Фото · Файл · Голосовое · Стикеры (нативно), Кружок/Команды бота (веб).
- **Настройки — полностью нативные** (`SettingsView.swift` переписан, ~420 строк): снег, звук/вибрация (`sandi.notifySound/Haptics`), промокод (`redeemPromo`), контакты, новый чат, новая группа, новый канал, ИИ-помощник, уведомления, заблокированные, редактирование профиля, «О приложении», выход. Веб — только в разделе «Веб-функции» (звонки, истории, кружки, 3D, редактор ботов, обои/тема/язык) + «Полный режим».
- **`PeopleViews.swift`:** `ContactsView` (контакты из чатов, онлайн, поиск, профиль), `NewChatView` (поиск `/users/search`), `BlockedView` (`/blocked`, разблокировка), `AIAssistantView` (`/ai/ask`), `NotificationsView` (`model.notices`).
- **`EditProfileView.swift`:** аватар (PHPicker → `/media?kind=avatar` → `/me/avatar`, удаление), `@username`, пароль, витрина (`/me/display-gifts`).
- **`CreateViews.swift`:** `CreateGroupView` (`POST /groups`), `CreateChannelView` (`POST /channels`, публичный/приватный, username 5–32).
- **`AppModel`:** `notices`, `addNotice/clearNotices`, `rootModal` (глобальные листы из настроек), обнаружение новых непрочитанных в `refreshChats` → уведомление + звук/вибрация по настройкам.
- **`RootView`/`ShellView`:** `.sheet(item: $model.rootModal)` для экранов из настроек; `ChatList`/`ChatScreen` меню переведены на нативные экраны; `SettingsView` избавился от вложенных листов (dismiss → `rootModal`).
- **`ChatScreen`:** тумблеры/состояния mediaBusy, нативные pickers, `NativeMediaContent` в пузырях, `MessageRow.token`.

**Осталось веб (честно):** звонки (WebRTC — нужен фреймворк/SPM), кружки (запись камеры), истории, 3D-подарки (RealityKit/SceneKit), редактор ботов, обои/тема/язык/размер текста, публикация/реакции/комментарии каналов. План: 1) кружки/видео; 2) истории; 3) редактор ботов; 4) звонки (WebRTC+CallKit); 5) 3D; 6) оформление. Все доступны в один тап в «Веб-функциях» и полном режиме.

**Сборка/публикация 2.7.0:** run `ios-mac26` (macos-26, Xcode 26.6 / iOS SDK 26.5) — успех; IPA **46 540 861 б (44,38 МБ)**, SHA-256 `25646A401984E6F4725146318C64CF44765EC8BF826895E01098601711171969`, 208 подарков, 217 файлов, 2.7.0/12. Релиз `v2.7.0-ios` (id 498575335, ассет 947235567); AltStore 2.7.0 build 12 size 46 540 861 (2.6.2/2.6.1/2.6.0/2.1.6 сохранены); Netlify + Pages; канал #49 (pinned; #46–#48 оставлены); БД 9/72/46/47, pinned 49, integrity ok. Примечание: в собранном IPA футер настроек ещё говорит «Xcode 27.1 / iOS 27.1» (косметика; в исходниках для следующей сборки исправлено на 26.6/26.5). На iPhone не запускалось — проверяет владелец.

---

## 0. 2.6.2 — возврат функций старой версии + фиксы (26.12.2026, build 11)

После теста 2.6.1 владелец перечислил пропавшие функции старой IPA (настройки, промокоды, истории, контакты, уведомления, ИИ-помощник, звонки, создание чата/канала, вложения/кружки/голос, снег, профиль по нику) и баги (список чатов на мгновение «схлопывается» до «Избранного» при обновлении; закрытие чата не с первого раза; иногда не грузятся сообщения; вложение уводит в веб). Аудит: `docs/IOS-FEATURE-PARITY.md` (какие функции есть в веб-слое 2.5.1, точные JS-команды, ограничения WKWebView).

**Стратегия 2.6.2:** нативно — настройки-меню (снег вкл/выкл, промокод, полный режим), снег, профиль пользователя/бота/канала/группы, промокоды; всё остальное — те же функции веб-слоя, но с кнопками в нативном UI и автоматическим переходом на нужный экран/действие в веб-режиме (без ручного «зайди в веб и найди»).

**Новое:**
- `SettingsView.swift` — настройки: полный режим (`sandi.fullmode`), снег (`sandi.snow`), промокод (нативно, `POST /coins/promo`), разделы «Основное / Общение / Аккаунт»: новый чат/группа/канал, боты, контакты, истории, добавить историю, ИИ-помощник, звонки, уведомления, оформление/обои/тема/язык, уведомления/звук, профиль/аватар/юзернейм/пароль, блокировки, удаление аккаунта, правила/политика/сайт, «Полная версия (веб)», выход, «О приложении» (2.6.2/11).
- `SnowOverlay.swift` — нативный снег (Canvas + TimelineView, 30 fps, 60–90 частиц; Reduce Motion — статичный кадр; `sandi.snow`), в RootView за контентом (виден в чатах и списке).
- `PeerProfileView.swift` — лист профиля: пользователь/бот (аватар, @username, онлайн/был, витрина подарков; написать, аудио/видеозвонок, подарить, заблокировать), канал (инфо, подписчики, закреп, звук, выйти), группа (участники, выйти). Открывается по тапу на аватар/имя в шапке чата, по нику автора в группе, из контекстного меню чата, из «Профиль» в меню «⋯».
- `WebScreen`: JS-переход (`triggerJS`) после загрузки и подстановки токена; `isRoot` для полного режима; UA `SandiIOS/2.6.2 (iPhone; iOS …)` (включает iOS-режим веба); `runOpenPanelWith` (iOS 18.4+) — PHPicker (фото/видео) + UIDocumentPicker (файлы) для вложений, аватарки, историй, обоев; аудиосессия `.playAndRecord` для звонков/голосовых; внешние ссылки — в Safari; `createWebViewWith` — внешние тоже в Safari.
- `ShellView`/`RootView`: полный режим (`WebScreen(isRoot: true)`), снег, меню «+» в чатах (новый чат/группа/канал, боты, контакты, истории, добавить историю, ИИ, уведомления, звонки, настройки, полная версия), шестерёнка в профиле.
- `ChatScreenView`: телефон в шапке ЛС, видеозвонок в меню; лист «Вложения» (фото/видео/файл, голосовое, кружок, набор голосом, стикеры, команды бота) → открывает веб-чат и жмёт нужную кнопку; профиль по тапу; ретраи загрузки (3 попытки) + авто-догрузка; поллинг 1.8 с; в меню — настройки, контакты, истории, ИИ, полная версия.
- `ChatListView`: «+»-меню, шестерёнка/настройки через меню, «Профиль» в контекстном меню; убран `matchedTransitionSource`.
- `AppModel`: `refreshChats` — частичные ответы объединяются со старыми записями, при полном сбое список не заменяется «Избранным»; поллинг списка 6 с и только при открытом списке чатов; `openWeb(js:)`, `openWebFeature`, `redeemPromo`.
- `ChatScreen`: убран zoom-переход (в 2.6.0–2.6.1 он иногда «отпрыгивал» при закрытии) — обычный системный push/pop.
- Надёжные JS-цепочки: ждут `me && chats.size`, добавляют временный чат для нового ЛС, ждут `current`, для звонка — `hub.state === 'Connected'`, для кнопок — их появления; больше не полагаются на фиксированный `setTimeout`.

**Исправления багов 2.6.1:** мерцание списка при pull-to-refresh; закрытие с первого раза; загрузка сообщений; вложения/файлы/звонки в веб-режиме; ссылки; iOS-режим веба.

**Публикация 2.6.2 (18:03):** сборка run #52 (Xcode 27.1 / iOS SDK 27.1) — успех; IPA **45 758 727 б (43,64 МБ)**, SHA-256 `65B005071F6ABC48BAA8C76F77F39B278A273774BFE067CC074D697EB91221C0`, 208 подарков, 217 файлов; релиз [`v2.6.2-ios`](https://github.com/floxy1397-ux/sandi-mes/releases/tag/v2.6.2-ios) (id 498531194, ассет 947029413); AltStore — 2.6.2 (build 11, size 45 758 727, также 2.6.1/2.6.0/2.1.6); сайт/`stores.html`/`altstore.json` + `release/public/Sandi.ipa` обновлены (Netlify + Pages); канал — пост **#48** (закреплён; #46/#47 оставлены); БД: 9 users, 72 msg, 46 gifts, 46 posts, pinned 48, integrity ok.

**Ограничения:** медиа/голос/кружки/звонки/истории/ИИ/часть настроек — по-прежнему веб-движок (как в старой IPA), но открываются в один тап; полный режим возвращает всё на одном экране; нативный снег шире веба (виден и в списке); `sandi.snow` не синхронизирован с localStorage веба; мост `window.SandiIOS` (фоновые уведомления/звонки, вибрация) не портирован — уведомления только в веб-режиме/на других платформах; APNs по-прежнему нет.

---

## 0. 2.6.1 — фикс таб-бара (26.12.2026, build 10)

**Симптом (2.6.0):** на первом запуске стеклянный таб-бар растягивался на весь экран: выбранная вкладка (синяя «линза») и стеклянная капсула занимали почти всю высоту, размывали список чатов, а иконки вкладок оказывались посередине экрана (скриншот владельца).

**Причина:** в `GlassTabBar` `Capsule` выбранной вкладки лежал внутри `ZStack`, у которого высоту задавала только `VStack` (`.frame(height: 50)`). `HStack`/`Button` в `ZStack(alignment: .bottom)` получали предложенную высоту во весь экран, `Shape` (`Capsule`) принимает любую предложенную высоту → `ZStack` вырастал до полного экрана, вместе с ним `HStack`, стеклянная капсула и `matchedGeometryEffect`-линза.

**Фикс:** у `ZStack` кнопки вкладки теперь явно заданы `.frame(maxWidth: .infinity)` и `.frame(height: 50)` (капсула и линза получают ровно 50 pt), плюс комментарий в коде. Проверено сборкой 2.6.1 (Xcode 27.1 / iOS SDK 27.1, 208 подарков, IPA 45 374 117 б, SHA-256 `7FC5E44D…0E39FE`). На устройстве проверяет владелец.

**Публикация 2.6.1:** релиз `v2.6.1-ios` (id 498473248, ассет 946764473); AltStore — версия 2.6.1 (build 10, size 45 374 117), в источнике также 2.6.0 и 2.1.6; сайт/`stores.html`/`stores/altstore.json` и `release/public/Sandi.ipa` обновлены (Netlify + Pages `186562646e`); канал — пост **#47** (закреплён; #46 оставлен).

---

## 1. Что это

Раньше `Sandi.ipa` (2.1.6) был веб-оболочкой: WKWebView открывал `/app/`. Теперь это **нативное приложение на SwiftUI**:

- 4 вкладки: **Чаты · Подарки · Боты · Профиль**;
- свой **Liquid Glass**-таб-бар с линзой выбора (iOS 26+), стеклянные кнопки/шапки/карточки/шиты;
- **анимации по мотивам Telegram iOS** (константы из [`docs/TELEGRAM-IOS-ANIMATIONS.md`](TELEGRAM-IOS-ANIMATIONS.md));
- нативные чаты (личные, группы, каналы, «Избранное»), отправка текста, подарки (208/20/14), «Мои подарки», restyle/продажа, боты, профиль;
- **веб-режим внутри приложения** — для того, что осталось в вебе: звонки, истории, вложения, 3D, создание ботов, реакции/комментарии и т.п. (тот же аккаунт, токен подставляется автоматически).

Общий аккаунт и переписка с Windows/Android/веб — те же. Windows/Android/веб остались на 2.5.1; iOS — отдельный релиз `v2.6.0-ios`.

---

## 2. Установка (владельцу — на iPhone с iOS 27)

> Актуально: **2.6.1 (build 10)**. В AltStore: Sources → обновить источник → My Apps → Sandi → **Update**. Либо переустановить `Sandi.ipa` из релиза `v2.6.1-ios` через Sideloadly/AltServer.

### Вариант А: AltStore / SideStore (удобнее, обновления в один тап)

1. AltStore Classic (iOS 17.4+) или SideStore (iOS 15+); приложению нужен **iOS 18+**.
2. Sources → `+` → `https://floxy1397-ux.github.io/sandi-mes/stores/altstore.json`
3. Установить **Sandi 2.6.0** (build 9). AltStore подпишет приложение вашим Apple ID.
4. Через 7 дней AltStore продлит подпись (при включённом AltServer/SideStore; до 3 приложений одновременно).

Старая оболочка 2.1.6 (build 8) имеет тот же bundle id `app.sandi.messenger`, поэтому 2.6.0 встанет **обновлением** поверх; токен в Keychain может сохраниться (если нет — войти заново).

### Вариант Б: Sideloadly

1. Скачать `Sandi.ipa` (~42 МБ): https://github.com/floxy1397-ux/sandi-mes/releases/download/v2.6.0-ios/Sandi.ipa
2. Sideloadly (Windows/Mac) → Apple ID → Install.
3. При первом запуске: Настройки → Основные → VPN и управление устройством → доверять профилю.

**Не** нужно: App Store, TestFlight, платный сертификат, Mac.

---

## 3. Нативно vs веб-режим

### Нативно (SwiftUI)

| Экран | Что умеет |
|---|---|
| Вход | почта+пароль; вход/регистрация по коду на почту; выбор @username; выход |
| Чаты | личные, группы, каналы, «Избранное»; поиск; непрочитанные; онлайн-точка; превью; контекстное меню; pull-to-refresh; поллинг 4.5 с |
| Переписка | история (последние 50), отправка текста (оптимистично), приём (поллинг 1.4 с), автоскролл, даты-разделители, группы (автор, отправка), каналы (только чтение), подарки как нативные карточки, не-текстовые вложения — карточка «открыть в веб-версии» |
| Подарки | витрина 208 подарков (данные с `/coins`), фильтры по редкости, тираж/осталось; карточка подарка: PNG, редкость, цена, ценность фона/стиля, выбор получателя, отправка; «Мои подарки»: коллекция, restyle (фон+стиль с доплатой), продажа; конфетти и тосты |
| Боты | список `/bots`, открыть чат с ботом, создать — в веб-режиме |
| Профиль | аватар, имя, @username, баланс/∞, витрина, коллекция, ссылки (веб, политика, правила, удаление), выход, версия |
| Веб-режим | WKWebView с автоподстановкой токена в localStorage; звонки, истории, медиа, 3D, боты, реакции/комментарии, настройки |

### В веб-режиме (внутри приложения)

Звонки; истории; отправка фото/видео/голосовых/кружков/файлов; 3D-просмотр подарков; обмен 3→1; создание/редактор ботов; реакции и комментарии каналов; поиск пользователей; создание групп/каналов; смена аватара/юзернейма/пароля; блокировки/жалобы; промокоды; витрина (настройка); прочие редкие настройки.

Причина: у этих функций сложные медиа/3D/WebRTC-части; в первом нативном релизе они сознательно оставлены в вебе, чтобы не терять функциональность. Кнопки «Веб-версия» есть в профиле, чатах и шапке переписки; веб открывается с тем же токеном.

---

## 4. Liquid Glass

- Официальные API iOS 26 (публичные): `.glassEffect(.regular / .regular.tint(...) / .interactive(), in: shape)`, `GlassEffectContainer(spacing:)`; собраны в хелперы `sandiGlass`, `sandiGlassCapsule`, `sandiGlassCard`, `GlassGroup` (`ios/native/Core.swift`).
- Где: таб-бар (стеклянная капсула + линза выбранной вкладки), круглые кнопки (назад, поиск, обновить, «…», плюс), шапка переписки (капсула с аватаром/именем), поля входа, карточка профиля, шиты, тосты, кнопки.
- Fallback для iOS 18–25: `.ultraThinMaterial` + тонкая обводка + тень (тот же код, ветка `if #available(iOS 26.0, *)`).
- Фон: тёмный градиент Sandi + медленно плавающие цветные пятна (чтобы стекло «играло»); уважает Reduce Motion.
- Приватные API Telegram (`_UILiquidLensView`, `_UIContextMenuLiquidMorphPresentationAnimation`, `CABackdropLayer`/`CAFilter`, `_UIFlexInteraction`) **не используются** — только публичные API; нативные `.contextMenu`, `.sheet`, `Menu`, `confirmationDialog` на iOS 26 сами получают системный liquid-morph.

---

## 5. Анимации: что и как сделано

Константы — из исследования [`TELEGRAM-IOS-ANIMATIONS.md`](TELEGRAM-IOS-ANIMATIONS.md) (исходники Telegram iOS): push/pop — критически задемпфированная пружина response 0.3–0.4; отпускание 0.85/0.3; таб-бар 0.4; навбар-стекло 0.416/0.25; отправка ~0.3 c; реакции 0.32–0.4. В коде — `Motion` (`Core.swift`): `push 0.38/1.0`, `interactive 0.30/0.85`, `tab 0.40/0.82`, `glass 0.416/0.25`, `appear 0.35/0.80`, `send 0.34/0.72`, `pop 0.32/0.62`, `sheet 0.38/0.88`.

| Анимация | Реализация |
|---|---|
| Таб-бар / линза | `matchedGeometryEffect` линзы + пружина `Motion.tab`, haptic selection, bounce SF Symbol, скрытие таб-бара при push (`move+opacity`) |
| Переход чат → переписка | `matchedTransitionSource` на строке + `.navigationTransition(.zoom(sourceID:in:))` (iOS 18+): карточка «раскрывается» в экран; системный интерактивный свайп назад; своя стеклянная кнопка «назад» |
| Отправка сообщения | оптимистичный пузырь: `scale(0.86, anchor: .bottomTrailing) + offset(y: 26) + opacity` c `Motion.send`; список доезжает той же пружиной; спиннер «часики»; кнопка отправки 0.9 + haptic medium |
| Входящее сообщение | вставка `scale(0.86, anchor:.bottomLeading) + offset(y:22) + opacity` c `Motion.appear`; автоскролл, если пользователь внизу; haptic light; превью в списке чатов обновляется |
| Список чатов | плавная вставка/сортировка, `contentTransition(.numericText())` для счётчиков, точка онлайна, бейджи, обновление по pull-to-refresh |
| Контекстные меню | нативные `.contextMenu` (iOS 26 — системный liquid morph) |
| Шиты/диалоги | нативные `.sheet` + detents, `confirmationDialog`, `Menu` |
| Подарок | карточка с PNG, «дышащее» свечение редкости, конфетти/вспышка при отправке, haptic success, тост, pop; шит restyle; press-scale |
| Нажатия | `PressScaleStyle` (0.90–0.97) на кнопках/карточках; haptics light/medium/selection/success/error |
| Reduce Motion | отключает плавающий фон, конфетти, часть вставок/стаггеров |

**Не реализовано (в сравнении с Telegram):** кастомный UIKit-пуш с параллаксом 0.3 и собственными правилами свайпа (порог 187.5 pt, проекция 0.35 c) — вместо него системный zoom-переход и системный интерактивный pop; «полёт» пузыря из композера по точной геометрии Telegram; сворачивание таб-бара при скролле; реакции/пикер реакций; истории/галерея; Liquid Morph приватными API. Это кандидаты на 2.6.x/2.7.

---

## 6. Архитектура и файлы

```
ios/
  native/
    SandiApp.swift        @main SwiftUI App, WindowGroup, AppModel
    Core.swift            цвета Sandi, Motion, Haptics, Keychain, glass-хелперы, фон, кнопки, аватары, GiftImage, Fmt, тосты
    API.swift             транспорт (Bearer, ngrok-skip-browser-warning, ошибки-строки), Codable-модели, Route, парсер подарков
    AppModel.swift        @MainActor ObservableObject: auth, Keychain, чаты/группы/каналы, подарки, боты, отправка/поллинг, навигация
    ShellView.swift       RootView, OfflineView, ShellView (NavigationStack + destinations), GlassTabBar
    LoginView.swift       вход по паролю/коду, регистрация, @username, GlassField
    ChatListView.swift    список чатов, поиск, скелетоны, контекстные меню, zoom-источник
    ChatScreenView.swift  переписка: header, сообщения, подарки, композер, поллинг, группы/каналы
    GiftsView.swift       витрина, «Мои подарки», карточка подарка, restyle-шит, конфетти
    BotsView.swift        список ботов
    ProfileView.swift     профиль, коллекция, витрина, ссылки, выход
    WebScreen.swift       WKWebView + стеклянный header + инъекция токена + JS-диалоги/медиа-разрешения
  build.sh                swiftc → Sandi.app → Payload → Sandi.ipa (без подписи); иконки sips; подарки из release-архива/сайта
  Info.plist              bundle id app.sandi.messenger, 2.6.0 (9), min iOS 18.0, UIScene-манифест, UILaunchScreen, разрешения
  gift_ids.txt            208 id подарков (для загрузки PNG в CI)
```

- Один модуль, 12 Swift-файлов (~5 400 строк), без внешних зависимостей и Xcode-проекта: `xcrun --sdk iphoneos swiftc -target arm64-apple-ios18.0 -O -swift-version 5 -parse-as-library -module-name Sandi …`.
- Сборка/доставка: `.github/workflows/ios.yml` → `runs-on: macos-26`; для iOS 27 — `.github/workflows/ios-x27.yml` → `runs-on: xcode-27` (Xcode 27.1, iOS SDK 27.1) → `bash ios/build.sh` → артефакт. macOS-раннер бесплатный для публичного репозитория; на xcode-27 очередь/сборка ~1.5 минуты, на macos-26 очередь бывает 10+ минут.
- Подарки: PNG (41,7 МБ) не хранятся в git; CI скачивает `gifts-2.5.1.zip` (release-ассет v2.5.1, 43,76 МБ) — проверено, 208/208; запасной путь — поштучно с Netlify/Pages.
- Токен — в Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`), не логируется; в веб-режиме подставляется в localStorage только для `/app/`.
- `ios/Sandi.swift` (старая веб-оболочка) и `ios/codemagic.yaml` оставлены как история/запасной вариант; в сборке не участвуют.

API-контракт (проверен на живом сервере, включая вход по коду, чаты, сообщения, группы, каналы, подарки, ботов): [`docs/ios-native-api.md`](ios-native-api.md).

---

## 7. Ограничения и что не проверено

**Ограничения:**
- **Нет APNs-пушей.** Сборка без подписи/сертификата APNs; push при закрытом приложении недоступен. В нативном клиенте уведомлений в фоне нет (в старой оболочке были локальные уведомления и BGAppRefresh по `/alerts/wait` — это регрессия, кандидат на следующий шаг; в веб-режиме/на других платформах всё как раньше).
- **iOS 18+** (Liquid Glass — iOS 26/27; на 18–25 fallback). Старый IPA 2.1.6 поддерживал iOS 14+, новый — нет.
- **История — последние 50 сообщений**, без подгрузки старых; без удаления сообщений, реакций, ответов, пересылки, поиска по сообщениям.
- **Поллинг вместо WebSocket/SignalR:** чат 1.4 с, список 4.5 с; задержка до ~1.5 с, лишние запросы (ngrok free: 120 req/min/IP — при активном чате ~43 req/min, ок; при нескольких устройствах/вкладках может приближаться к лимиту).
- **Только текст** в нативном композере; вложения/голосовые/кружки — веб-режим.
- **3D-просмотр** — только в веб-режиме; в нативном экране — PNG + свечение.
- **Каналы** — только чтение (публикация/комментарии/реакции — веб); **группы** — чтение + текст.
- Нет офлайн-кэша, оптимистичных подарков (ждём ответ сервера), витрина только отображается (настройка — веб), аватар/юзернейм/пароль — веб.
- **ngrok free** может рвать соединения/показывать предупреждение; заголовок `ngrok-skip-browser-warning` ставится везде; при недоступности сервера приложение показывает «Нет связи» с повтором.
- Сборка **unsigned**; установка только через AltStore/SideStore/Sideloadly (7 дней на подпись). App Store/TestFlight — платно ($99) и не требуется.

**Проверено:**
- CI-сборка: **Xcode 27.1 / iOS SDK 27.1** (раннер `xcode-27`), 12 Swift-файлов — **успешно** (run #1, 26.12.2026; основной `ios.yml` тоже переведён на `xcode-27` — run #45 успешен); также Xcode 26.6/iOS 26.5 (`macos-26`, run #41) — успешно. `ios-alt.yml` (`macos-15`) — запасной, не понадобился. Артефакт x27 скачан, IPA распакован и проверен: **43,27 МБ**, SHA-256 `5FEDD1DE…D68D8`, 217 файлов, arm64 Mach-O (`LC_BUILD_VERSION`: minos 18.0, sdk 27.1), Info.plist 2.6.0/9/min 18.0/UIScene, **208 PNG подарков** (41,72 МБ), иконки.
- API: живой сервер, реальные запросы; контракт и расхождения описаны в `ios-native-api.md`; тестовый аккаунт `iosqa` (потом удалить/оставить как QA — сейчас в БД, 3 подарка, ~14 сообщений себе; не влияет на владельца).
- Статически: баланс скобок, парсер Swift-дерева (tree-sitter) для агентских файлов, сверка всех обращений к `AppModel`/`Core`/`API`.
- **Симулятор:** `ios-sim.yml` собирает приложение под iOS-симулятор (сборка успешна) и запускает его на раннере `xcode-27` с QA-хуками; автопрогон 26.12 завис на загрузке симулятора iOS 27 — скриншоты снять не удалось, логи не сохранились. Харнесс оставлен для следующих попыток.
- **НЕ проверено:** запуск на реальном iPhone/iPad (в окружении нет устройства; симулятор не отработал), визуал Liquid Glass и анимаций, работа zoom-перехода, WebView-инъекция токена на ngrok, вход по коду (не отправляли письмо), звонки/медиа в веб-режиме, поведение на iOS 27. Всё это — на первом запуске владельцем; при ошибках — фиксим.

---

## 8. Следующие шаги (по приоритету)

1. **Первый запуск на iPhone (iOS 27):** проверить вход, чаты, отправку, подарки, таб-бар/стекло, zoom, веб-режим; прислать скриншоты/ошибки. Возможные быстрые правки: отступы, `Menu`/стекло, клавиатура, тёмная тема.
2. **Уведомления:** портировать локальные уведомления + BGAppRefresh (`/alerts/wait`) из старой оболочки; в перспективе — APNs (нужен платный аккаунт) или Web Push в веб-режиме.
3. **Чаты:** подгрузка истории (`?before=`), удаление сообщений, реакции, ответы, поиск по сообщениям, WebSocket (`/hub` SignalR) вместо поллинга для мгновенных сообщений и статуса «прочитано».
4. **Медиа:** нативные фото/видео/голосовые (PhotosPicker + загрузка `/media`), просмотр изображений, кружки.
5. **3D-подарки:** RealityKit/SceneKit-просмотр (или WebView с three.js как промежуточный шаг) и обмен 3→1.
6. **Навигация/анимации:** кастомный UIKit-пуш с параллаксом 0.3 и свайп-правилами Telegram, «полёт» пузыря из композера, сворачивание таб-бара при скролле, Liquid Morph через публичные `.contextMenu`/`.sheet` (уже есть) + более тонкая настройка стекла.
7. **iOS 16/17:** снизить минимальную версию (fallback уже есть; zoom-переход и `onScrollGeometryChange` требуют iOS 18 — обернуть `if #available`).
8. **QA-аккаунт `iosqa`:** удалить после приёмки; проверить, что тестовые подарки/сообщения не мешают (они в отдельном аккаунте).

---

## 9. Ссылки

- Релиз: https://github.com/floxy1397-ux/sandi-mes/releases/tag/v2.6.0-ios
- IPA: https://github.com/floxy1397-ux/sandi-mes/releases/download/v2.6.0-ios/Sandi.ipa
- AltStore-источник: https://floxy1397-ux.github.io/sandi-mes/stores/altstore.json
- Сайт: https://sandi-messenger.netlify.app/ · https://floxy1397-ux.github.io/sandi-mes/
- Инструкция по установке: https://floxy1397-ux.github.io/sandi-mes/stores.html
- Исследование анимаций Telegram: [`docs/TELEGRAM-IOS-ANIMATIONS.md`](TELEGRAM-IOS-ANIMATIONS.md)
- Контракт API: [`docs/ios-native-api.md`](ios-native-api.md)
- Сборка: `ios/build.sh`, `.github/workflows/ios.yml`
