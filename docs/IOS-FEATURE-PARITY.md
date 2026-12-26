# Паритет iOS: все функции старой IPA → веб-режим Sandi (JS-команды)

Дата проверки: 26.12.2026, ~17:20–17:35 (Europe/Moscow).
Проверены: `webapp/` (версия 2.5.1, `gifts.js:8`; `index.html` `?v=34`), `ios/native/` (2.6.1, `ios/Info.plist:10`), старая оболочка `_backup/2026-12-26-ios260/Sandi-shell-2.1.6.swift`.
Код приложения в рамках этой задачи **не менялся** — только исследование.
Важно: на момент проверки `ios/native/` параллельно правился другими агентами (см. §11), поэтому нативные номера строк могут «уехать»; номера строк веба стабильны.

---

## 0. Главное в пяти строках

1. Веб `app.js`, `extra.js`, `more.js` — **классические скрипты без внешней IIFE**: все `function …` на верхнем уровне доступны как глобальные (`window.openSettings === openSettings`), а `let/const` (`chats`, `current`, `me`, `msgs`, `storyFeed`, `notifications`, `input`, `$`, `store`, `native`, `IOS`) доступны по имени в глобальном контексте, но **не** как `window.chats`. Внутри `evaluateJavaScript` работают и те и другие.
2. `WebTarget.js` сейчас доезжает до `WebScreen` как `triggerJS` и выполняется **один раз через 1.1 с после `didFinish`** (после подстановки токена и перезагрузки) — `WebScreen.swift:245–258, 275–282`. Всё, что зависит от чатов/соединения, надо делать с ожиданием (`until`, §2), а не одним `setTimeout`.
3. Веб-режим **не имеет** моста `window.SandiIOS`, `runOpenPanelWith` (выбор файлов), настройки `AVAudioSession` и политики внешних ссылок. Это четыре главных риска паритета (детали — §11).
4. «Кто онлайн» (`#storiesBtn`) — это **контакты из ваших чатов**, а не истории. Истории — отдельная лента `#stories` (кружки под вкладками) + `addStory()`/`openStory()`. Отдельного экрана «Профиль другого пользователя» в вебе нет — есть только `openInfo()` (информация о чате/канале/группе).
5. Часть кнопок композера в 2.5.1 **скрыта**: `#stickerBtn` — всегда (`index.html:117`), `#circleBtn`/`#dictateBtn` — всегда скрываются в `updateSendIcon()` (`app.js:723–724`), но их `.click()` работает (через меню чата `⋮` или программно). `#cmdBtn` виден только у ботов, `#fileBtn` — у всех, кроме ботов (`updateBotUi()`, `app.js:1368–1375`).

---

## 1. Полный перечень функций старой версии

### 1.1. Что давала сама оболочка 2.1.6 (нативный слой, не веб)

| Функция | Где в оболочке | Комментарий |
|---|---|---|
| Полноэкранный WKWebView + сплэш | `Sandi-shell-2.1.6.swift:405–458` | нативного таб-бара/навбара не было |
| Офлайн-страница, авто-повтор через 15 с, кнопка «Попробовать снова» | `:395–403, 491–499` | при 5xx/`Ngrok-Error-Code` и ошибках сети |
| Автовход токеном из `UserDefaults`, выбор сервера | `:239–243, 545–554` (`setSession`) | без токена — обычный вход веба |
| Мост `window.SandiIOS` на `WKScriptMessageHandler` | `:373–393, 514–557` | методы: `notify`, `testNotify`, `vibrate`, `takeOpenChat`, `setNotifications`, `retry`, `version`, `openUrl`, `keepScreenOn`, `callSession`, `setSession` |
| Системные уведомления (локальные) + тест + тумблер | `:200–230`, `:526–531` | `notify` срабатывал, когда приложение не активно; тап по уведомлению открывал чат (`:93–100`) |
| Фоновый приём сообщений | `:232–361` | `BGAppRefresh` (`REFRESH_ID`) + опрос `/alerts/wait` (30 с после сворачивания и постоянно, пока живёт аудиосессия) |
| KeepAlive (тишина в аудиосессии) | `:118–195` | держит приложение в фоне; останавливается на время звонка |
| Аудиосессия звонка (`playAndRecord` + `voiceChat` + громкая связь) | `:40–58`, `:540–544` (`callSession`) | без неё звонок «немой» |
| Аудиосессия записи (`playAndRecord`) | `:25–39`, `:538–539` (обработчик `recordStart/Stop`) | **но в `bridgeJS` методы `recordStart/recordStop` не экспортированы** (`:379–391`) — из веба они не вызывались |
| Вибрация | `:528–529` | `UIImpactFeedbackGenerator` |
| Внешние ссылки — в Safari, свои (SERVER/about/blob/data) — в WebView | `:562–573` | чужие домены не открывались внутри |
| Разрешения камера/микрофон | `:613–617` | `decisionHandler(.grant)` |
| alert/confirm/prompt | `:620–642` | нативные `UIAlertController` |
| `sandiVisible` при сворачивании/возврате | `:471–482` | сообщает серверу, смотрит ли пользователь в приложение |
| `sandiOpenChat` + `__sandiOpen` + `takeOpenChat` | `:506–510`, `:588–592` | открыть чат по уведомлению/из натива. В вебе `sandiOpenChat` есть (`app.js:963`), но `__sandiOpen`/`takeOpenChat` в текущем `WebScreen` не заполняются |
| UA `SandiIOS/2.1.6 (iPhone; iOS …)` | `:422–424` | благодаря «iPhone» в UA веб ставил `IOS=true` |
| Тёмный фон и светлый статус-бар; нативного header/кнопки «Назад» нет | `:417–460` | назад — только системный жест/свайп по истории WebView |

### 1.2. Функции веб-приложения 2.5.1 (то, что открывалось в оболочке)

**Вход/аккаунт:** вход по паролю и по коду, регистрация, восстановление пароля, выбор юзернейма, смена пароля, удаление аккаунта, выход (`index.html:22–72`; `app.js:171–273`). В нативном приложении вход уже нативный, в WebScreen токен подставляется.

**Главный экран (вкладка «Чаты»)** — `index.html:75–93`:
- шапка: профиль `#meBtn`, «⋮» меню `#menuBtn`, поиск `#search`, «Кто онлайн» `#storiesBtn`, «Уведомления» `#notifBtn`, «ИИ-помощник» `#aiBtn`;
- лента историй `#stories` (кружки «История +» и людей);
- список чатов `#list` (личные, группы, каналы, «Избранное»), результаты поиска `#results`;
- FAB `#fab` (перенесён в шапку рядом с `#menuBtn`, `app.js:2852–2855`): «Найти человека», «Новая группа», «Новый канал», «Избранное».

**Чат** — `index.html:95–129`:
- шапка: назад `#backBtn`, инфо `#whoBtn` (`openInfo`), аудиозвонок `#audioCallBtn`, видеозвонок `#videoCallBtn`, меню `#chatMenuBtn`;
- закреплённое сообщение `#pinned` (каналы), сообщения `#msgs` (текст, стикер, голосовое, кружок, фото, видео, файл, подарок, посты канала с реакциями/комментариями/просмотрами);
- долгое нажатие/правый клик по сообщению → `openMsgSheet` (копировать, в избранное, переслать, изменить пост, закрепить, удалить, реакции);
- композер: файл `#fileBtn`, команды бота `#cmdBtn`, поле `#input`, стикеры `#stickerBtn` (скрыт), набор голосом `#dictateBtn` (скрыт), кружок `#circleBtn` (скрыт), микрофон/отправка `#sendBtn`, запись голосового `#recbar` (`#recCancel`/`#recSend`), подписка/уведомления канала `#subbar`/`#subBtn`;
- меню чата `#chatMenuBtn`: «Информация», «Выйти из группы»/«Отписаться», «Аудиозвонок», «Видеозвонок», «Подарить», «Записать кружок», «Набор голосом», «Заблокировать/Разблокировать», «Удалить переписку» (`app.js:1060–1075`).

**Вкладка «Звонки»** — `index.html:130–136`: история звонков `/calls`, обновление `#callsRefresh`, клик по записи открывает чат.

**Вкладка «Настройки»** — открывает `openSettings({page:true})` (`index.html:138–142`; `app.js:2760–2772`), все разделы — в §7.

**Звонки** — `index.html:146–165`, `extra.js:11–266`: исходящие аудио/видео, входящие (принять/отклонить/принять с видео), активный звонок (mute, камера, смена камеры, завершить), видео-превью, история.

**Кружок** — `index.html:168–176`, `extra.js:268–337`: запись до 60 с, камера/микрофон, отмена/переворот, отправка.

**Боты** — `app.js:1236–1676`: «Мои боты» (AI-создание по описанию, ручное создание, редактирование, пересоздание с ИИ, показ/копирование/перевыпуск токена, удаление, открыть чат), команды бота в чате (панель `#cmdBar`, подсказки по `/`), карточки бота в сообщениях.

**Подарки** — `gifts.js`, `gifts-*.js`, `app.js:1788–2675`: витрина (208 подарков, фильтры по редкости, тираж), «Мои подарки» (коллекция, обмен 3→1, продажа, закрепление на нике, restyle фон/стиль, 3D-просмотр), отправка подарка, подарок в сообщении, мини-модели у ника, «Подарки и scoins» в профиле.

**Личные сообщения и группы** — `app.js`: история, отправка текста/медиа/голоса/кружка/файла, пересылка, удаление у себя/у всех, избранное, реакции в каналах, непрочитанные, «печатает…»/онлайн, поиск по сообщениям.

**Каналы** — `app.js` + `more.js`: создание публичного/частного, подписка/отписка, mute, посты, комментарии, реакции, закрепление, редактирование/удаление постов, управление каналом (аватар/название/описание/тип/ссылка/комментарии/подписи/админы/передача/удаление/приглашение), поиск публичных каналов и вход по инвайту `+код`.

**Профиль** — `openProfile()` (`app.js:1154–1179`): аватар (эмодзи+градиент или фото), юзернейм, пароль, подарки и scoins, промокод, избранное, политика/правила, удаление аккаунта, выход.

**Оформление и настройки** — `more.js`: тема (тёмная/светлая), два акцентных цвета, плотность стекла, анимации, обои (4 пресета/своё фото/без), размер текста, язык RU/EN, звук уведомлений, снег, блокировки, кэш, диагностика звонка, «О приложении» (`more.js:296–348`; `app.js:2689–2754`).

**Истории (24 ч)** — `app.js:1684–1785`: лента, просмотр (текст/фото/видео, счётчик просмотров, отметка просмотра), добавление (текст + фото/видео).

**Уведомления (лист)** — `extra.js:362–381`: внутрисессионный список (до 100), бейдж, очистка, переход в чат.

**ИИ-помощник** — `extra.js:393–446`: вопрос по переписке (`POST /ai/ask`), поиск по сообщениям (`/messages/search`), новости (открывает Google News за 1/2/7/30/365 дней), примеры-подсказки.

**«Кто онлайн»** — `extra.js:383–391`: список контактов из чатов с онлайном/последним визитом/последним сообщением.

**Промокоды** — `openPromo()` (`app.js:2677–2687`), доступны из профиля и настроек.

**Чего в 2.5.1 нет** (чтобы не искать зря): отдельного API/экрана «Контакты» — только «Кто онлайн» из чатов; экрана профиля другого пользователя — только `openInfo`; видимой кнопки стикеров; видеосообщений (только кружки); голосовых для ботов; редактирования обычных сообщений (только посты каналов); ответов (reply) на сообщения; аватаров/описаний групп; облачной синхронизации оформления (всё в `localStorage` устройства); фоновых/пуш-уведомлений в WKWebView; звонков без открытой страницы; групповых звонков; «печатает…» в вебе не отправляется (только приём/отображение). «Реакции» — только к постам каналов (`[data-react]`, `app.js:523`).

---

## 2. Как исполнять JS в WebScreen

### 2.1. Глобальность

- `app.js` подключается как `<script src="app.js">` (`index.html:186`), без внешней IIFE. Внутренние IIFE только локальные: `swipeGestures` (`app.js:971–1042`), `moveFab` (`:2852–2855`), `settingsSwipeLeft` (`:2901–2941`), `storiesSwipeRight` (`:2942–2980`), `keyboardFix` (`:2982–3013`), стартовый async (`:3016–3024`).
- `extra.js` (`index.html:187`) и `more.js` (`:189`) — без IIFE, все функции глобальны.
- `gifts.js` — IIFE, наружу только `window.GiftsUI`; `gifts-viewer.js` грузится по требованию и выставляет `window.__giftViewerOpen` / `__giftViewerClose`.
- `window.*` явно: `sandiVisible` (`app.js:942`), `sandiOpenChat` (`:963`), `sandiDictation` (`extra.js:340`), `__sandiOpen`, `GiftsUI`, `SANDI_EN`.
- `native = window.SandiAndroid || window.SandiIOS || null` (`app.js:32`). В текущем `WebScreen` **`window.SandiIOS` не определяется** → `native === null`.
- `IOS` вычисляется **только по UA** (`app.js:11`). Текущий UA — `SandiIOS/2.6.1` (`WebScreen.swift:118`), без «iPhone» → **`IOS === false`** в вебе (см. §11).
- `openSettings`, `openPromo`, `openChat`, `startCall`, `addStory`, `runAssistant` и т.д. — это function declarations, поэтому `window.openSettings` существует. А `chats`, `current`, `msgs`, `me`, `storyFeed`, `notifications`, `giftsState`, `hub`, `$`, `store`, `post`, `api`, `input` — глобальные `let/const`; в `evaluateJavaScript` обращайтесь к ним **по имени**, не через `window.`.

### 2.2. Как сейчас передаётся команда

`ChatScreenView.webChatKey` + `openWebInChat`/`callWeb` (`ChatScreenView.swift:423–458`), меню `ChatListView.swift:116–128`, `AppModel.openWebFeature(_:js:)` (`AppModel.swift:152–154`), `WebTarget.js` (`API.swift:387–393`) → `WebScreen` `triggerJS` → `runTriggerJSIfNeeded` (`WebScreen.swift:245–258`): после `didFinish`, если токен уже был (т.е. на второй загрузке), через **1.1 с** один раз выполняется `evaluateJavaScript(js)`.

Особенности:
- `evaluateJavaScript` не ждёт возвращённый Promise — async-IIFE запускается «в фоне»; ошибки не видны в Swift.
- `triggerJS` выполняется **один раз** (`jsDone`); после `location.reload()` из веба (например, «Очистить кэш», смена языка на русский) повторно не выполнится.
- Команду лучше писать самодостаточной: дождаться готовности веба, открыть чат, дождаться `current`, затем действие.

### 2.3. Универсальная обёртка (рекомендуется для `js:`)

```js
(async () => {
  const until = (fn, ms = 10000) => new Promise(r => {
    const t0 = Date.now();
    (function tick() { fn() ? r(true) : Date.now() - t0 > ms ? r(false) : setTimeout(tick, 80); })();
  });
  const $ = s => document.querySelector(s);

  // 1) веб поднялся (чаты загружены)
  await until(() => typeof openChat === "function" && typeof chats !== "undefined" && chats.size > 0);

  // 2) открыть чат (пример: ЛС 'bob'; группа — '#g1'; канал — '#c1'; избранное — me.username)
  if (!chats.has("bob")) chats.set("bob", { key: "bob", type: "user", username: "bob", title: "bob", preview: "", lastAt: null, temp: true });
  openChat("bob");
  await until(() => current && current.key === "bob");

  // 3) действие (пример — вложение)
  $("#fileBtn")?.click();
})();
```

Почему важен шаг 2: `openChat(key)` для **незнакомого** пользователя/канала сам по себе не сработает — он ищет ключ в `chats` (`app.js:419–421`). Либо заранее положите временную запись в `chats` (как выше), либо идите через поиск (`#search` → `#results .item`), либо через `openBots`/список каналов. Ключи: ЛС — `username`, группа — `#g<id>`, канал — `#c<id>`, «Избранное» — `me.username` (`app.js:305–322`).

### 2.4. Что гарантированно доступно после загрузки

Проверка готовности: `me && chats.size > 0` (или `#main` без `hidden`). `hub` может быть ещё `Connecting`; для звонков нужно `hub.state === "Connected"` (`app.js:894–935`, `extra.js:57`). `current` выставляется синхронно в начале `openChat` (если чат уже в `chats`), `renderHead`/`updateComposer` — тоже синхронно; сообщения и `channelInfo` — после сетевых запросов. Признак бота `current.bot` появляется **асинхронно** (`lookupBot`, `app.js:443–447`) — для `#cmdBtn`/команд бота нужно дождаться `current.bot`.

---

## 3. Точные JS-команды по функциям

Формат: «что открывает» → JS. Если в JS есть `wait`, подразумевается обёртка из §2.3; готовые однострочники — в §5–§6.

### 3.1. Вкладки и шапка

| Функция | Веб | JS | Условия |
|---|---|---|---|
| Вкладка «Чаты» | `[data-tab="chats"]` | `setTab('chats')` | не закрывает открытый чат; чтобы вернуться к списку — `closeChat()` |
| Вкладка «Звонки» | `[data-tab="calls"]` | `setTab('calls')` | сам вызывает `loadCalls()`; повторно — `loadCalls()`; обновить — `#callsRefresh.click()` |
| Вкладка «Настройки» | `[data-tab="settings"]` | `openSettings({ page: true })` (или клик по `#tabbar [data-tab="settings"]`) | клик по вкладке делает `setTab('chats'); openSettings({page:true})` (`app.js:2769`) |
| Профиль | `#meBtn` | `openProfile()` / `#meBtn.click()` | нужен `me` |
| Меню «⋮» | `#menuBtn` | `#menuBtn.click()` → через ~150 мс `#menu button` (0 Профиль, 1 Мои боты, 2 Новая группа, 3 Новый канал, 4 Настройки) | лучше вызывать функции напрямую |
| FAB | `#fab` | `#fab.click()` → `#menu button` (0 Найти человека, 1 Новая группа, 2 Новый канал, 3 Избранное) | FAB перенесён в `.side-head` (`app.js:2852–2855`) |
| Поиск | `#search` | `#search.focus()`; для поиска: `const s=document.querySelector('#search'); s.value='bob'; s.dispatchEvent(new Event('input',{bubbles:true}));` | `runSearch(q)` работает только если в `#search` уже стоит `q` (`app.js:381`); результаты — `#results .item[data-key]`, клик открывает чат (`:394–407`) |
| «Кто онлайн» (контакты) | `#storiesBtn` | `#storiesBtn.click()` | лист «Кто сейчас онлайн» поверх текущего экрана; см. §4 |
| Уведомления | `#notifBtn` | `#notifBtn.click()` | лист из памяти; см. §4 |
| ИИ-помощник | `#aiBtn` | `#aiBtn.click()`; затем `runAssistant('вопрос')` или `#aiQ.value=...; #aiGo.click()` | `runAssistant` без открытого листа ничего не делает (`#aiOut` нет); см. §4 |
| История (кружок) | `#stories .story[data-user]` | `document.querySelector('#stories .story[data-user="bob"]').click()` | бар есть только на главном экране (`body.in-chat #side{display:none}`, `app.css:92`) |
| Добавить историю | «История +» | `addStory()` | см. §4 |
| «Избранное» | пункт FAB / профиля | `openChat(me.username)` | — |
| Закрыть лист/меню | — | `closeSheet()`; `hideCmdBar()` | `closeSheet` возвращает `false`, если лист уже закрыт |

### 3.2. Чат

| Функция | Веб | JS | Условия |
|---|---|---|---|
| Открыть ЛС | `#list .item` | `openChat('bob')` | `bob` в `chats`; иначе см. §2.3 |
| Открыть группу | — | `openChat('#g1')` | `#g<id>`; id из `chats`/API `/groups` |
| Открыть канал | — | `openChat('#c1')` | `#c<id>`; канал по `@username`: `[...chats.values()].find(c => c.type === 'channel' && String(c.username ?? '').toLowerCase() === 'name')?.key` |
| Закрыть чат | `#backBtn` | `closeChat()` (надёжнее, чем `#backBtn.click()`, который уходит в `history.back()`) | — |
| Информация о чате/канале/группе | `#whoBtn`, меню «Информация» | `openInfo()` / `#whoBtn.click()` | нужен `current`; для группы/канала — async (`app.js:1078–1138`) |
| Меню чата | `#chatMenuBtn` | `#chatMenuBtn.click()` | состав пунктов зависит от типа чата (`app.js:1060–1075`) |
| Аудиозвонок | `#audioCallBtn` | `startCall(false)` / `#audioCallBtn.click()` | только ЛС с человеком; `hub` Connected; см. §6 |
| Видеозвонок | `#videoCallBtn` | `startCall(true)` / `#videoCallBtn.click()` | то же + камера |
| Поиск в переписке | Инфо → «Найти в переписке» | `searchInChat(current)` | откроет `promptSheet`, затем лист результатов (`more.js:441–454`) |
| Переслать сообщение | долгое нажатие → «Переслать» | `forwardMessage(m)` | `m` — объект из `msgs`; откроет лист выбора чата `#sheet [data-k]`; только текст/стикер; каналы-цели — только где вы админ/владелец (`extra.js:449–465`) |
| Изменить пост канала | долгое нажатие → «Изменить» | `editPost(m)` | `m.post && m.kind==='text'`; вы owner/admin канала (`extra.js:466–472`) |
| Удалить сообщение | долгое нажатие → «Удалить…» | `deleteMessage(m, false)` / `deleteMessage(m, true)` | `false` — у себя, `true` — у всех (только своё, не пост) (`app.js:695–702`) |
| Меню сообщения (все действия) | долгое нажатие / правый клик | `openMsgSheet(msgs.find(x => x.kind === 'text'))` | затем кнопки `#sheet [data-mi]`; состав — `messageActions` (`app.js:654–673`) |
| Удалить пост канала | меню сообщения | `openMsgSheet(m)` → кнопка с текстом «Удалить пост»; либо `post('/channels/'+current.id+'/posts/'+m.id+'/delete', {})` | admin/owner |
| Закрепить пост | меню сообщения | `openMsgSheet(m)` → «Закрепить»; либо `post('/channels/'+current.id+'/pin', { postId: m.id })` | admin/owner |
| Реакция на пост | кнопка `[data-react]` | `react(m.post.id, '🔥')` | пост канала и `current.role` (подписчик тоже может, если есть роль); список `REACTIONS` (`app.js:28`) |
| Комментарии к посту | кнопка `[data-comments]` | `openComments(m.post.id)` | `m.post` — пост канала; лист с `#cmText`/`#cmSend`; ввод только при `current.role` (`app.js:1140–1152`) |
| Выйти из группы | меню чата | `#chatMenuBtn.click()` → пункт «Выйти из группы» | подтверждение `confirm` → нативный alert WebScreen |
| Отписаться от канала | меню чата | `#chatMenuBtn.click()` → «Отписаться» | для не-владельца |
| Подписаться на канал / mute | `#subbar`, `#subBtn` | `#subBtn.click()` | канал без роли или приглушённый; текст кнопки меняется (`app.js:484–501`) |
| Показать/скрыть закреплённое | — | `renderPinned()` | канал с pinned |
| Найти в чате | — | `searchInChat(current)` | — |

Объект `m` для действий: `msgs` — массив сообщений открытого чата (`app.js:81`), у поста канала есть `m.post`; последний пост — `msgs.filter(m=>m.post).at(-1)`.

### 3.3. Композер: текст, вложения, голос, стикеры, команды

| Функция | Веб | JS | Условия/особенности |
|---|---|---|---|
| Отправить текст | `#input` + `#sendBtn` | `const i=document.querySelector('#input'); i.value='Привет'; i.dispatchEvent(new Event('input',{bubbles:true})); document.querySelector('#sendBtn').click();` | `sendText()` берёт текст из `#input`; `send()` — низкоуровневая |
| Открыть выбор файла | `#fileBtn` → `#fileInput` | `#fileBtn.click()` | **выбор файла в WKWebView не откроется без `runOpenPanelWith`** (§11); обрабатывает `#fileInput.onchange` → `sendFile(f)` (`app.js:766–781`); фото ≤20 МБ, видео ≤60 МБ, файл ≤100 МБ |
| Стикеры | `#stickerBtn` (скрыт) | `#stickerBtn.click()` — откроет `#stickers` (клик работает и по скрытой кнопке); затем клик по эмодзи; либо сразу `send('🔥','sticker')` | `#stickerBtn` всегда `hidden` (`index.html:117`; `updateComposer` его не показывает), но `onclick` навешен (`app.js:758–763`); `STICKERS` — глобальный массив (`:27`) |
| Голосовое сообщение | `#sendBtn` с пустым полем | `startVoice()`; запись идёт (`#recbar`), отправить — `#recSend.click()` / `finishVoice(true)`, отменить — `#recCancel.click()` / `finishVoice(false)` | не для ботов (у бота `#sendBtn` всегда «➤»); `startVoice` сам запрашивает микрофон; длительность не ограничена, файл WAV 16 кГц (`app.js:785–852`) |
| Запись с `#sendBtn` | `#sendBtn` | `#sendBtn.click()` при пустом `#input` | для человека/группы/канала-админа; для бота — тост «Напишите сообщение…» |
| Кружок | `#circleBtn` (скрыт) / меню «Записать кружок» | `openCircle()` / `#circleBtn.click()`; затем `#circleGo.click()` — старт, повторный `#circleGo.click()` — стоп и отправка; `#circleCancel.click()` | нужен `current`, нет активного звонка; камера+микрофон; до 60 с; ошибка, если MediaRecorder не умеет mp4 (`extra.js:276–337`) |
| Набор голосом | `#dictateBtn` (скрыт) / меню «Набор голосом» | `#dictateBtn.click()`; либо вставить текст: `sandiDictation('привет')` | без `native.dictate` используется `SpeechRecognition`/`webkitSpeechRecognition`; на iOS при неудаче — тост «Нажмите 🎤 на клавиатуре» (`extra.js:340–360`); можно просто записать текст в `#input` |
| Команды бота | `#cmdBtn` | `#cmdBtn.click()` / `toggleCmdMenu()`; затем `#cmdBar .cmd-item` или `sendBotCommand('start')` | только бот и **дождаться `current.bot`**; при пустом списке команд — тост (`app.js:1345–1351`); панель `#cmdBar`; `sendBotCommand(cmd)` отправит `/cmd` (`:1361–1366`) |
| Подсказки `/` | ввод `/` в `#input` | достаточно `i.value='/'; i.dispatchEvent(new Event('input',{bubbles:true}))` | `updateCmdHint` (`app.js:1352–1360`) |
| Подарок | меню чата «Подарить» | `openGifts(current.username)` / `openGifts('bob')` | см. §3.5 |
| Кнопка «Отправить»/«Микрофон» | `#sendBtn` | `updateSendIcon()` | текст кнопки: «➤» если есть текст или бот; иначе «🎤» (`app.js:717–725`) |
| Доступность по типам чата | — | — | бот: `#fileBtn` скрыт, `#cmdBtn` виден, голос/кружок из UI недоступны; человек/группа: `#fileBtn` виден, `#cmdBtn` скрыт; канал: композер только owner/admin, иначе `#subbar` (`updateComposer`, `app.js:484–493`; `updateBotUi`, `:1368–1375`) |

### 3.4. Боты

| Функция | JS | Условия |
|---|---|---|
| «Мои боты» (страница) | `openBots()` | открывает лист `page-mode`; внутри AI-создание и список (`app.js:1603–1676`) |
| Создать бота с ИИ | `openBots()`; дождаться `#bIdea`; заполнить `#bIdea` (≥5 символов), при желании `#bTitle/#bName/#bEmoji`; `#bAiCreate.click()` | результат — `#bResult`; кнопки `[data-open-bot]`/`[data-edit-bot]` |
| Создать вручную | `openBotForm(null, true)` (или `openBots()` → `#bManual.click()`) | форма: `#bfTitle #bfName #bfEmoji #bfDesc #bfCmds #bfWelcome #bfPrompt #bfAi #bfSave`; после создания — `openBotCreated` (`#bcBack`/`#bcList`) (`app.js:1500–1601`) |
| Изменить бота | `openBotForm(bot, false)`; по имени: `openBots()` → на карточке `@name` клик `[data-bedit]`; либо `openBots()` → `[data-bedit]` карточки | `bot` — объект из `/bots` (есть `id`, `username`, …); в форме есть «Переделать с ИИ» `#bfIdea`/`#bfRedo` |
| Открыть чат с ботом | `openBotChat(b)` (если есть объект бота); иначе `openBots()` → `[data-bopen]`; или `openChat('botname')` после того, как бот есть в `chats` | `openBotChat` сам создаёт чат (`app.js:1298–1315`) |
| Токен: показать/копировать/перевыпустить | `openBots()` → `[data-bshow]` / `[data-bcopy]` / `[data-btoken]` (confirm) | `[data-bshow]` пишет токен в `.bot-tokenbox code` (`app.js:1463–1470`) |
| Удалить бота | `openBots()` → `[data-bdel]` (confirm) | `del('/bots/{id}')` |
| Команды в чате | `#cmdBtn.click()` (`toggleCmdMenu`) | см. §3.3; нужно `current.bot` |

### 3.5. Подарки

| Функция | JS | Примечания |
|---|---|---|
| Витрина (себе / выбрать получателя) | `openGifts()` | `openGifts(to, opts)` (`app.js:2095–2127`): `to` — получатель; без `to` — `current.username`, если открыт ЛС; `opts.tab` — `'mine'`; `opts.preselect` — id подарка |
| Подарить пользователю | `openGifts('bob')` | асинхронно грузит `/coins`; открывается лист `page-mode`, `gifts-mode` |
| «Мои подарки» | `openGifts(null, { tab: 'mine' })` или `openGifts()` → `[data-gtab="mine"]` | `giftsSetTab('mine')`; контент — `#gPane` |
| Обмен 3→1 / продажа / restyle / закрепление | внутри «Мои подарки»: `giftsToggleExMode(true)`; продажа — `.gitem--mine` → «Продать» (`giftsConfirmSell`); restyle — `openGiftRestyle(item)` / `openGiftDress`; закрепление — `giftsTogglePin(giftId)` | `item` — из `giftsState.mine.items` (`app.js:1870–2680`) |
| 3D-просмотр | клик по карточке подарка: `#gcard-<id>`, `.gitem--mine`; функции `openCatalogViewer(g)`, `openMineViewer(it)`, `openGiftMessage(card)` | подгружает `gifts-viewer.js`; нативно 3D сейчас только в вебе |
| Подарок в сообщении | в чате клик по `.gcard[data-msg]` → `openGiftMessage` | `GiftsUI.messageCardHtml` |

### 3.6. Профиль, аккаунт, промокод

| Функция | JS | Примечания |
|---|---|---|
| Профиль | `openProfile()` | лист: `#pAvatar #pName #pPass #pCoins #pPromo #pSaved #pPrivacy #pTerms #pDelete #pOut` (`app.js:1154–1179`) |
| Сменить аватарку | `openProfile()` → `#pAvatar.click()`; или `avatarEditor()` | эмодзи `[data-e]` + градиент `[data-g]` + `#avSave`; фото — `#avPhoto` → `#avFile` (нужен file picker; `uploadAvatarPhoto(file)`, `extra.js:475–489`) |
| Сменить юзернейм | `openProfile()` → `#pName.click()` | `promptSheet` → `#pv` + `#pOk`; API `POST /me/username` |
| Задать/сменить пароль | `openProfile()` → `#pPass.click()` | `POST /me/password`; 8+ символов |
| Подарки и scoins | `openProfile()` → `#pCoins.click()`; или `openGifts()` | — |
| Промокод | `openPromo()`; или `openProfile()` → `#pPromo.click()`; или Настройки → `#sPromo` | лист: `#pCode` (placeholder `SANDI100`), `#pOk`, `#pMsg`; `POST /coins/promo {code}`; ответ: `+N scoins. Теперь на балансе M` (`app.js:2677–2687`) |
| Избранное | `openProfile()` → `#pSaved.click()`; или `openChat(me.username)` | — |
| Политика / правила | `openProfile()` → `#pPrivacy`/`#pTerms`; `openExternal(PRIVACY_URL)` / `openExternal(TERMS_URL)` | `PRIVACY_URL`/`TERMS_URL` — `app.js:63–64`; в WebScreen без моста `openExternal` идёт через `window.open` → откроется **в том же WebView** (риск, §11) |
| Удалить аккаунт | `openProfile()` → `#pDelete.click()` → ввести `УДАЛИТЬ` в `#pv` → `#pOk.click()` | `POST /me/delete {confirm:'УДАЛИТЬ'}`; затем чистит токен и `location.reload()` (`app.js:1176`); **необратимо** |
| Выйти | `openProfile()` → `#pOut.click()` (confirm) | `POST /auth/logout`, `sessionExpired()`, чистит `token`; без моста нативный токен в Keychain останется → при следующем входе в веб-режим токен снова подставится (риск) |
| Блокировки | `toggleBlock('bob', true/false)`; список — `showBlockedList()` (или Настройки → `#sBlocked`) | `POST /users/{u}/block {on}`; `GET /blocked`; `showBlockedList` рисует лист `#blockedList` с `[data-unblock]` (`app.js:2807–2836`) |
| Удалить переписку | `deleteChatWith('bob')` (confirm) | `POST /chats/{u}/delete`; также из меню чата и `openInfo` → `#ciDelete` |

### 3.7. Группы и каналы

| Функция | JS | Примечания |
|---|---|---|
| Новая группа | `newGroup()` | лист: `#gTitle`, `#gMembers` (@через пробел/запятую, до 50), `#gOk`; после создания `openChat('#g'+id)` (`app.js:1206–1216`) |
| Новый канал | `newChannel()` | `#cTitle`, `#cAbout`, `#cPub`/`#cPriv`, `#cLink` (публичный), `#cMembers` (частный), `#cOk`; после — `openChat('#c'+id)` (`app.js:1217–1235`) |
| Инфо группы | `openChat('#g1')` → `openInfo()` | участники; владелец: `#gRename`/`#gRenameBtn`, `[data-remove]`, `#addMember`/`#addMemberBtn` (`app.js:1100–1113`) |
| Инфо канала | `openChat('#c1')` → `openInfo()` | описание, подписчики, `@username`/«частный канал», инвайт `#copyInv`, `#muteSw`, `#chManage` (owner/admin) (`app.js:1114–1125`) |
| Управление каналом | `channelManage(current)` (или `openInfo()` → `#chManage.click()`) | `#mTitle #mAbout #mType #mLink #mComments #mSign #mSave`, `#mPhoto`, `#mReset`, `#mAdd/#mAddBtn`, `[data-admin]`, `[data-transfer]`, `[data-kick]`, `#mDelete` (`more.js:351–422`) |
| Комментарии к постам | `openComments(postId)` | только канал |
| Вступить по инвайту | поиск `+CODE` → клик по `#results .item` | join + открытие канала (`app.js:370–374, 397–399`) |
| Найти публичный канал/человека | `#search` + input → `#results .item` | `runSearch` (`app.js:367–393`) |

### 3.8. Звонки: история

`setTab('calls')` → `loadCalls()` (`GET /calls`), `#callsList .call-item[data-user]` → `setTab('chats'); openChat(user)` (`app.js:2781–2804`). Пустой список — подсказка «Позвоните из любого чата».

---

## 4. «Кто онлайн» vs «Истории» vs «Контакты»; уведомления; ИИ

### 4.1. Кто онлайн / контакты

- Кнопка `#storiesBtn` (текст «◎ Кто онлайн», `index.html:85`) открывает лист **«Кто сейчас онлайн»** (`extra.js:383–391`).
- Источник — **только ваши чаты**: `[...chats.values()].filter(c => c.type === "user" && !c.saved)`; сортировка: онлайн, затем `lastSeen/lastAt` по убыванию. Показывается `@username`, `lastSeenText`, и «последнее сообщение <время>», если было.
- Отдельного API контактов и экрана «Контакты» в 2.5.1 **нет**; новых людей ищут через `#search` (`/users/search`).
- Клик по строке `[data-k]` → `closeSheet(); openChat(key)`.
- JS: `#storiesBtn.click()` (надёжно; `chats` уже загружены) либо `#storiesBtn.click()` после `until(() => chats.size > 0)`.

### 4.2. Истории

- Лента `#stories` — **отдельный горизонтальный бар** под вкладками в `#side` (`index.html:89`), а не кнопка `#storiesBtn`. На телефоне в открытом чате `#side` скрыт (`app.css:92`), поэтому бар виден на списке чатов.
- `loadStories()` (`app.js:1690–1695`) — `GET /stories`, затем `renderStories()`; вызывается при старте (`app.js:285`), при возврате `visibilitychange` (`:566`) и раз в 60 с (`:1785`). До ответа рисует только кружок «История +».
- `renderStories()` (`:1696–1717`): первый кружок `[data-mine]` — «История +» (если своих нет) или «Моя»; далее `[data-user="bob"]` по пользователям. Клик по своему кружку: без своих историй или по «+» → `addStory()`, иначе `openStory(mine, 0)`; по чужому → `openStory(groups.get(user), 0)`.
- `openStory(list, start)` (`:1718–1748`): полноэкранный оверлей `.story-view`, прогресс-бары, `@username`, `✕` (`.sv-close`), стрелки `.sv-prev`/`.sv-next`, текст/фото/видео (`/media`), «N мин назад», для своих — 👁 просмотры; для чужих `POST /stories/{id}/view`.
- `addStory()` (`:1755–1784`): лист «Новая история» (`page-mode`): `#stText` (до 400), `#stPhotoBtn` → `#stFile` (фото/видео; **нужен file picker**), `#stOk` «Опубликовать на 24 часа», `#stBack`. `POST /stories {kind,text,mediaId}`.
- JS:
  - открыть ленту/чужие истории:
    ```js
    loadStories(); // async
    // через ~800 мс или после until(() => document.querySelector('#stories .story[data-user="bob"]'))
    document.querySelector('#stories .story[data-user="bob"]')?.click();
    ```
  - напрямую: `await loadStories(); openStory(storyFeed.filter(s => s.username === 'bob'), 0)` (внутри async-IIFE).
  - добавить: `addStory()`; текст без файла: после появления `#stText` — `#stText.value='...'; #stOk.click()`.
  - свои: `openStory(storyFeed.filter(s => s.username === me.username), 0)`.
- В нативном приложении: «Истории» = `addStory()`/`openStory`/бар; «Кто онлайн» = `#storiesBtn`. Не смешивать.

### 4.3. Уведомления

- `#notifBtn` (`index.html:86`) открывает лист «Уведомления» (`extra.js:375–381`): список `notifications` (в памяти, до 100), бейдж `#notifCount` (`updateNotifBadge`, `:370–374`), кнопка `#nClear` «Очистить», клик по `[data-n]` → `closeSheet(); openChat(key)`.
- Наполняется в `onIncoming` (`app.js:943–962`): на каждое входящее не-своё сообщение, если чат не открыт/приложение скрыто; даже если уведомления выключены — список пополняется, системный сигнал подавляется (`store "notif" === "0"`).
- **Список не сохраняется**: после перезагрузки страницы пуст. Системные уведомления — только через `native.notify` (в текущем WebScreen моста нет) или старый фоновый `/alerts/wait`.
- Настройки уведомлений — в `openSettings`: `#sNotif` (вкл/выкл), `#nTest` «Проверить уведомление», `#sVib` (только не-iOS по коду!), `#sSound` (звук), `#sTest` «Показать пример уведомления» (`more.js:300–326`).
- `addNotification(key, title, text, at, avatar)` (`extra.js:364`) — можно вызвать для теста; `removeNotifications(key)`.
- JS: `#notifBtn.click()`; настройки — `openSettings()` → `#sNotif`/`#nTest`.

### 4.4. ИИ-помощник

- `#aiBtn` (`index.html:87`) открывает лист «✦ ИИ-помощник» (`extra.js:395–405`): поле `#aiQ`, кнопка `#aiGo`, примеры `[data-ex]`, вывод `#aiOut`.
- `runAssistant(query)` (`extra.js:406–446`):
  - если в запросе «новост»/`news` — вычисляет период (`1h/1d/2d/7d/30d/365d`) и открывает Google News через `openUrl()`; **в WebScreen без моста откроется в том же WebView**;
  - иначе — `POST /ai/ask {question}` (ответ ИИ по переписке, DeepSeek на сервере); при 429/401 — сообщение; при прочих ошибках — fallback `GET /messages/search?q=...` со списком найденных сообщений `[data-k]` → `openChat`.
- JS:
  ```js
  document.querySelector('#aiBtn')?.click();
  // дождаться #aiQ
  document.querySelector('#aiQ').value = 'о чём мы договаривались с Катей?';
  document.querySelector('#aiGo')?.click(); // или runAssistant('...')
  ```
  `runAssistant` без открытого листа бесполезен (нет `#aiOut`).
- «ИИ-помощник» в шапке списка чатов; отдельного чата с ИИ нет.

---

## 5. Вложения и голос: готовые строки и ограничения

### 5.1. Что от чего зависит

- Композер есть, только если `current` и `canWrite` (`app.js:486–489`): ЛС/группа — всегда; канал — owner/admin; иначе `#subbar`.
- `#fileBtn` скрыт у бота (`updateBotUi`, `app.js:1372`); `#cmdBtn` виден только у бота (`:1371`).
- `#stickerBtn`, `#circleBtn`, `#dictateBtn` имеют класс `hidden` в разметке; кружок/диктовка дополнительно скрываются в `updateSendIcon` (`app.js:723–724`). Их `.click()` всё равно срабатывает; в вебе они доступны через меню чата `⋮` (кружок/набор голосом) — `app.js:1071–1072`.
- Голосовое: `#sendBtn.click()` при пустом `#input` (кроме бота). Бот: `#sendBtn` всегда «➤», при пустом поле — тост.
- Файл: `#fileBtn.click()` → `#fileInput.click()`. **В WKWebView без `runOpenPanelWith` системный picker не появится**; это касается также аватара (`#avFile`), историй (`#stFile`), обоев (`#sWallFile`), фото канала (`pickPhoto` создаёт свой `input[type=file]`).
- Нативный обход: `POST /media?kind=photo|video|file|voice|circle|avatar` (тело — файл; заголовки `X-File-Name`, `X-File-Type`), затем отправить сообщение `send('<mediaId>|<name>', kind)` / для историй `POST /stories`, для аватара `POST /me/avatar {avatar:'img:<id>'}`. Это требует нативной загрузки и передачи id в веб — надёжнее, чем чинить picker только для веба.
- Для каналов: отправка медиа идёт постами (`send()` → `/channels/{id}/posts`), нужно быть owner/admin.

### 5.2. Готовые JS-строки (вставлять в `WebTarget.js`/`openWebFeature`)

**Файл в чат (после открытия чата):**
```js
// чат должен существовать в chats; иначе — §2.3 (временная запись или поиск)
openChat('bob');
setTimeout(function(){ document.querySelector('#fileBtn')?.click(); }, 1200);
```
`#fileBtn` есть в DOM всегда, но до `openChat` действие бессмысленно (композер скрыт/относится к другому чату). Лучше — `until(() => current && current.key === 'bob')` (§5.3).

**Голосовое:**
```js
openChat('bob');
setTimeout(function(){
  var i = document.querySelector('#input');
  i.value = ''; i.dispatchEvent(new Event('input', { bubbles: true }));
  document.querySelector('#sendBtn').click();          // пустое поле + не бот → startVoice()
}, 1200);
// отправка: document.querySelector('#recSend').click(); отмена: #recCancel
```
`#sendBtn.click()` при непустом поле отправит текст — поэтому очистка. Для бота этот путь не работает (тост).

**Кружок:**
```js
openChat('bob');
setTimeout(function(){ document.querySelector('#circleBtn').click(); }, 1200);
// старт/стоп: document.querySelector('#circleGo').click(); отмена: #circleCancel
```

**Стикер (панель):**
```js
openChat('bob');
setTimeout(function(){ document.querySelector('#stickerBtn').click(); }, 1200);
// затем: document.querySelector('#stickers button')?.click()
```
`#stickerBtn` скрыт, но `.click()` открывает `#stickers` (обработчик навешен в `app.js:758`).

**Команды бота:**
```js
// надёжно: дождаться, что собеседник распознан как бот
(async function(){
  var u=(f,ms=12000)=>new Promise(r=>{var t=Date.now();(function p(){f()?r(1):Date.now()-t>ms?r(0):setTimeout(p,100)})()});
  await u(()=>typeof openChat==='function'&&typeof chats!=='undefined'&&chats.size>0);
  openChat('mybot'); await u(()=>current&&current.key==='mybot'&&current.bot);
  document.querySelector('#cmdBtn')?.click();
})()
```
(Если `current.bot` так и не появился — открыть через `openBots()` и карточку бота `[data-bopen]`.)

**Набор голосом:**
```js
openChat('bob'); setTimeout(function(){ document.querySelector('#dictateBtn').click(); }, 1200);
// или без распознавания: sandiDictation('текст')
```

### 5.3. Почему `setTimeout(1200)` — хрупко, и как надёжно

`openChat` асинхронный: при первом открытии может понадобиться `loadChats()`, а `current` выставляется только после поиска в `chats`; `channelInfo`, `msgs`, `current.bot` приходят позже. 1.2–1.7 с обычно хватает при живом ngrok, но на медленной сети рендер/соединение могут отставать. Используйте `until` из §2.3: дождаться `current.key === …`, для бота — `current.bot`, для звонка — `hub.state === 'Connected'`.

Текущий `ChatScreenView.openWebInChat` (`ChatScreenView.swift:431–437`) использует `setTimeout 1600` — для большинства случаев ок; для `cmd` (бот) и звонка лучше заменить на ожидание (см. ниже).

---

## 6. Звонки

### 6.1. Открыть вкладку «Звонки»

- `setTab('calls')` или `document.querySelector('#tabbar [data-tab="calls"]').click()`.
- `setTab` скрывает `#side`/`#chat` (`hidden-tab`), показывает `#callsPage`, вызывает `loadCalls()` (`app.js:2760–2770`).
- `loadCalls()` (`app.js:2781–2804`): `GET /calls`, список `.call-item[data-user]`, клик → `setTab('chats'); openChat(user)`; обновление `#callsRefresh`.
- Вкладка доступна только при залогиненном вебе (как и весь `#main`).

### 6.2. Начать аудио/видеозвонок из чата

- Открыть ЛС с человеком (не «Избранное», не бот, не группа, не канал), дождаться `current` и `hub` Connected:
  ```js
  (async () => {
    const until = (fn, ms = 12000) => new Promise(r => { const t = Date.now(); (function p(){ fn() ? r(1) : Date.now() - t > ms ? r(0) : setTimeout(p, 100); })(); });
    await until(() => typeof openChat === 'function' && typeof chats !== 'undefined' && chats.size > 0);
    if (!chats.has('bob')) chats.set('bob', { key:'bob', type:'user', username:'bob', title:'bob', preview:'', lastAt:null, temp:true });
    openChat('bob');
    await until(() => current && current.key === 'bob');
    await until(() => typeof hub !== 'undefined' && hub && hub.state === 'Connected');
    startCall(false); // или startCall(true) — видео
  })();
  ```
- `startCall(video)` (`extra.js:53–69`): проверки — `current.type === 'user'`, `!current.saved`, `!call`, `hub.state === 'Connected'`; иначе тост. Создаёт `call`, `callSession(true)` (мост!), показывает экран звонка, для видео `startCamera()`, `hub.invoke('CallStart', username, video)` — возвращает id; при ошибке — `endCallLocal`.
- Кнопки `#audioCallBtn`/`#videoCallBtn` скрываются для не-людей (`renderHead`, `app.js:473–475`), но `.click()` работает; обработчики — `extra.js:253–254`.
- «Позвонить» из нативного профиля/чата: то же самое; для нативного `PeerProfileView` — открыть чат с `username` (временная запись в `chats`, если нужно), дождаться `current` + `hub`, `startCall(false|true)`.
- Принимать входящий: `onCallIncoming` (`extra.js:71–77`) по `hub.on('callIncoming')` (`app.js:929`); экран `#call` с `#cAcceptA`, `#cAcceptV`, `#cDecline`; в активном — `#cMute`, `#cCam`, `#cFlip`, `#cEnd` (`extra.js:255–266`).
- Входящие приходят **только пока страница жива и SignalR подключён**; фоновых/пуш-уведомлений в WebScreen нет. В старой оболочке при `document.hidden` вызывался `native.notify` (`extra.js:76`) — теперь моста нет.
- Звук: `callAudioCtx()` создаётся по нажатию; на iPhone нужен `AudioSession` `playAndRecord`/`voiceChat` через `native.callSession` (старая оболочка: `Audio.call`, `Sandi-shell:40–58, 540–544`). В текущем `WebScreen` **`AVAudioSession` не настраивается вообще** (поиск по `ios/native` — 0 совпадений) → высокий риск «немого» звонка/тихого микрофона, как описано в старой оболочке.
- Камера/микрофон: `Info.plist` содержит `NSMicrophoneUsageDescription`, `NSCameraUsageDescription` (`ios/Info.plist:61–64`); `WebScreen` выдаёт `grant` для host сервера (`WebScreen.swift:398+`). Для видео — `getUserMedia({video,audio})`; при отказе — тост.
- Длительность: таймер в `beginMedia`; входящий без ответа 45 с → пропущенный (`extra.js:94`).

---

## 7. Настройки: все разделы и как открыть конкретный

`openSettings(opts)` (`app.js:2689–2754`): `opts.page !== false` → полноэкранный лист (`#sheetWrap.page-mode`, кнопка `#setBack`), иначе нижний лист. **Параметров/якорей для раздела нет** — только `page`. Открыть нужный раздел: `openSettings({page:true})`, дождаться `#sNotif`, кликнуть по нужному id.

| Раздел / пункт | Селектор | JS (после `openSettings()`) | Что делает |
|---|---|---|---|
| Уведомления о сообщениях | `#sNotif` (checkbox) | `#sNotif.click()` | `store "notif"` + `native.setNotifications` + веб-push (если не native) |
| Вибрация | `#sVib` | `#sVib.click()` | только при `!IOS`: в вебе iOS-строка скрыта по `IOS`; в WebScreen `IOS=false` → **строка показывается** |
| Проверить уведомление | `#nTest` | `#nTest.click()` | `native.testNotify()` либо Notification/ServiceWorker; без моста может не сработать |
| Профиль и подарки | `#sProfile` | `#sProfile.click()` | `closeSheet(); openProfile()` |
| Заблокированные | `#sBlocked` | `#sBlocked.click()` | `showBlockedList()` (лист) |
| Размер текста 14/16/18/20 | `[data-fs="18"]` | `document.querySelector('#sheet [data-fs="18"]').click()` | `store "fs"`, `applyFont()`, перерисовка настроек |
| Звук уведомлений | `#sSound` | toggle | `store "sound"`; `#sTest` — пример |
| Язык RU/EN | `#sLang button[data-v="en"]` / `"ru"` | клик | `store "lang"`; EN — `Lang.apply()` (без перезагрузки), RU — `location.reload()` (`more.js:327–331`) |
| Тема тёмная/светлая | `#sTheme button[data-v="light"]` | клик | `saveLook({...look(), theme:'light'})`; `html.light` |
| Первый цвет логотипа | `#sC1 button[data-c="#..."]` | клик | `look.c1`; 40 цветов `LOGO_COLORS` (`more.js:73`) |
| Второй цвет логотипа | `#sC2 button[data-c="#..."]` | клик | `look.c2` |
| Плотность стекла | `#sGlass` (range 0.3–2) | `el.value='1.4'; el.dispatchEvent(new Event('input',{bubbles:true}))` | `look.glass` |
| Плавные анимации | `#sAnim` | toggle | `look.anim`; `html.noanim` |
| **Снег** | `#sSnow` | toggle | `store "snow"`; `applySnow()`; см. §8 |
| Обои: 4 пресета | `#sWall button[data-w="0..3"]` | клик | `setWall({kind:'preset', value:<градиент>})`; пресеты — `WALL_PRESETS` (`more.js:256–261`) |
| Обои: своё фото | `#sWallPick` → `#sWallFile` | `#sWallPick.click()` | **нужен file picker**; `pickWallpaper(file)` → localStorage `wall` (dataURL, до 1600 px) |
| Без обоев | `#sWallClear` | клик | `setWall(null)` |
| Сбросить оформление | `#sReset` | клик | очищает `look`, `wall`, `snow`; перерисовка |
| Ввести промокод | `#sPromo` | `#sPromo.click()` | `openPromo()` (`app.js:2726`) |
| Очистить кэш | `#sCache` | `#sCache.click()` | `clearAppCache()`: чистит CacheStorage/localStorage (кроме token, look, wall, lang, fs, email, notif, vib, sound, pushAsked, theme), `sessionStorage`, затем **`location.reload()` через 900 мс** (`app.js:2839–2850`) |
| Сайт Sandi | `#sSite` | клик | `native.openUrl` либо `window.open` → в WebScreen откроется в том же WebView (риск) |
| Диагностика звонка | `#sDiag` | toggle | `store "diag"`; также `?diag=1` (`extra.js:14`) |
| О приложении | текст | — | «Sandi для iPhone и iPad · сервер <host>» (`app.js:2717`); версия/сервер не редактируются |

Отдельные окна, доступные и напрямую:
- `showBlockedList()` — «Заблокированные»;
- `openPromo()` — промокод;
- `openProfile()` — профиль;
- `openSettings({page:false})` — те же настройки нижним листом.

**Промокоды в вебе:** `openPromo()` — лист «Промокод», пояснение «Код пополняет баланс scoins. Каждый код — один раз на человека.», поле `#pCode` (`placeholder="SANDI100"`), кнопка «Активировать» (`#pOk`), сообщение `#pMsg`: успех — `+N scoins. Теперь на балансе M`, ошибка — текст сервера. `POST /coins/promo {code}`. В нативном приложении уже есть `AppModel.redeemPromo(_:)` (`AppModel.swift:157–170`) с тем же запросом, но **отдельного UI промокода в нативных экранах пока нет** (на момент проверки `redeemPromo` нигде не вызывается; в `ProfileView` есть строка «Настройки и все функции» → `SettingsView`). Логично оставить промокод нативным (поле + вызов `redeemPromo`) или открывать `openPromo()` в вебе.

---

## 8. Снег: как в вебе и что рисовать нативно

Код: `more.js:5–68`, `:310`, `:337`.

- Включён по умолчанию: `snowOn() { return store.get("snow") !== "0"; }` (`more.js:8`); ключ localStorage `snow`; выключатель — Настройки → Оформление → «❄ Снег на фоне и сообщениях» (`#sSnow`, `more.js:310, 337`); «Сбросить оформление» ставит `snow=null` (снова включён).
- Где рисуется: canvas `#snowCanvas` добавляется в `#chat` (`applySnow`, `more.js:58–68`); анимация идёт **только когда открыт чат** — `if (document.body.classList.contains("in-chat") && !document.hidden && c.clientWidth > 0)` (`:27`). На списке чатов/в звонках/настройках снега нет. Снежинки поверх фона и пузырей (z-index: canvas внутри `#chat`, сообщения выше).
- Параметры (для нативной копии):
  - количество: `n = clamp(26, 70, round(w*h/16000))` (`:16`); для iPhone 390×844 → 26; iPad 820×1180 → 60;
  - радиус: 1.1–3.2 pt (`rnd(1.1, 3.2)`);
  - скорость падения: 18–55 pt/с; снос по X: −12…+12 pt/с; покачивание: `sin(t/900 * sp + ph) * 14` pt/с; `sp` 0.6–1.8; `ph` 0…2π;
  - прозрачность: база 0.35–0.85, мерцание `a * (0.65 + 0.35*sin(t/700*sp + ph))`;
  - тёмная тема: белые круги `rgba(255,255,255,α)`; светлая: синий ореол `rgba(92,122,196,α*0.55)` + белый блик `rgba(255,255,255,α*0.85)` радиусом 0.55r со смещением (−0.25r, −0.25r);
  - dt ≤ 0.05 с; DPR = min(2, devicePixelRatio); перерождение при `y > h+6` (сверху, случайный x), заворачивание по X; canvas очищается каждый кадр.
- Нативно сейчас: `ShellView.swift:8, 14–19` — `@AppStorage("sandi.snow")` (по умолчанию `true`) и `SnowOverlay()` **на корне, за контентом** (виден на всех нативных экранах, включая список). На момент проверки `SnowOverlay` — заглушка `Color.clear` в `_WaitStubs.swift` (реальная реализация в процессе) — проверить, что к сборке появится настоящая (§11).
- Рекомендация: рисовать как в вебе — белые точки r 1.1–3.2, α 0.35–0.85, 18–55 pt/с + синусоидальный снос, 26–70 штук; слой **позади контента**, но поверх фона; для паритета с вебом достаточно чата и списка чатов. Синхронизировать тумблер: если пользователь выключил снег в вебе (`localStorage.snow='0'`), нативный `sandi.snow` об этом не узнает; можно при открытии/закрытии WebScreen читать `localStorage.getItem('snow')` или управлять обоими из нативных настроек (`window.localStorage.setItem('snow', ...); applySnow()` через `triggerJS`).
- `prefers-reduced-motion`/`noanim`: веб-снег не отключается настройкой «Плавные анимации» (canvas); нативно стоит уважать `accessibilityReduceMotion`.

---

## 9. Профиль другого пользователя / канала / группы в вебе

**Отдельного экрана профиля другого пользователя в вебе 2.5.1 нет.** Есть `openInfo()` — «Информация» о текущем чате (`app.js:1078–1138`), открывается по `#whoBtn` (аватар/имя в шапке чата, `app.js:1059`) или из меню чата «Информация». Клик по нику/аватару **внутри сообщения** профиль не открывает: клик по пузырю открывает меню сообщения (`app.js:569–602`); клик по человеку в поиске/«Кто онлайн» открывает чат, а не профиль. `openProfile()` — только **свой** профиль. «Пожаловаться» есть только в `openInfo`.

### 9.1. Пользователь (`current.type === 'user'`, не saved)

`openInfo()` показывает:
- аватар, `@username`, бейдж, статус (онлайн/последний визит; у бота — описание), мини-модели подарков «у ника» (`#infoGifts`, `displayGiftIds`/`displayGifts`; до 3);
- для бота — список команд (`botCmdsHtml`);
- кнопки: «Найти в переписке» (`#ciSearch` → `searchInChat`), «Заблокировать/Разблокировать» (`#ciBlock` → `toggleBlock`), «Пожаловаться» (`#ciReport` → `promptSheet`, `POST /reports {username, reason}`, минимум 3 символа), «Удалить переписку» (`#ciDelete` → `deleteChatWith`);
- после загрузки подтягивает свежие подарки: `GET /users/{username}` → `#infoGifts`, `renderHead`, `renderList` (`app.js:1128–1136`).

Действия из чата/меню (для PeerProfileView):
- **Написать** — `openChat('bob')` (или временная запись + `openChat`, §2.3).
- **Позвонить** — `startCall(false/true)` после открытия чата и `hub Connected`; кнопки `#audioCallBtn`/`#videoCallBtn`; у бота/группы/канала недоступно.
- **Подарить** — `openGifts('bob')`; «витрина» подарков пользователя — `#infoGifts` в `openInfo`; полной коллекции чужого пользователя в вебе нет.
- **Заблокировать** — `toggleBlock('bob', true)`; из `openInfo` `#ciBlock`.
- **Пожаловаться** — `openInfo()` → дождаться `#ciReport` → клик; затем `#pv` + `#pOk` (или свой `promptSheet` с тем же запросом `POST /reports`).
- **Найти в переписке** — `searchInChat(current)`; **удалить переписку** — `deleteChatWith('bob')`; **переслать** — `forwardMessage(m)`.
- **Команды бота** — `#cmdBtn` (после `current.bot`) / `openInfo` → чипы команд.

JS-пример открыть «профиль» пользователя в вебе:
```js
(async () => {
  const until = (fn, ms = 12000) => new Promise(r => { const t = Date.now(); (function p(){ fn() ? r(1) : Date.now() - t > ms ? r(0) : setTimeout(p, 100); })(); });
  await until(() => typeof openChat === 'function' && typeof chats !== 'undefined' && chats.size > 0);
  if (!chats.has('bob')) chats.set('bob', { key:'bob', type:'user', username:'bob', title:'bob', preview:'', lastAt:null, temp:true });
  openChat('bob');
  await until(() => current && current.key === 'bob');
  await until(() => typeof openInfo === 'function');
  openInfo();
  await until(() => document.querySelector('#ciReport'));
})();
```

### 9.2. Группа (`#g<id>`)

`openInfo()`: аватар, название, число участников; владелец — переименование (`#gRename`/`#gRenameBtn`), удаление участника (`[data-remove]`), добавление (`#addMember`/`#addMemberBtn`); список участников с онлайном; у владельца — пометка «создатель». Выход — из меню чата (confirm). Аватара/описания у группы в вебе нет.

### 9.3. Канал (`#c<id>`)

`openInfo()`: аватар, название, описание (`about`), подписчики, `@username` или «частный канал»; приглашение `+invite` + `#copyInv`; тумблер уведомлений `#muteSw` (если есть роль); `#chManage` «Управление каналом» (owner/admin). Управление: аватар (эмодзи/градиент/фото), название, описание, публичный/частный, ссылка, комментарии, подписи, админы, передача, удаление, приглашение, добавление/удаление подписчиков (`more.js:351–422`).

JS открыть инфо канала/группы (если чата ещё нет в `chats`):
```js
(async () => {
  const until = (fn, ms = 12000) => new Promise(r => { const t = Date.now(); (function p(){ fn() ? r(1) : Date.now() - t > ms ? r(0) : setTimeout(p, 100); })(); });
  await until(() => typeof openChat === 'function' && typeof chats !== 'undefined' && chats.size > 0);
  const id = 1, key = '#c' + id; // группа: '#g' + id
  if (!chats.has(key)) chats.set(key, { key, type:'channel', id, title:'', avatar:'', username:null, subscribers:0, role:null, preview:'', lastAt:null, temp:true });
  openChat(key);
  await until(() => current && current.key === key);
  openInfo();
  await until(() => document.querySelector('#chManage') || document.querySelector('#copyInv') || document.querySelector('#sheet h3'));
})();
```
(Для канала `openChat` сам подгрузит `/channels/{id}` и роль; для группы `openInfo` сам сходит в `/groups/{id}`.)

**Для нативного `PeerProfileView`:** заголовок/аватар/подарки/онлайн лучше брать из API (`GET /users/{username}`; структура `UserProfile` уже есть в `API.swift:400`), а действия, которых нет в API, — через веб-команды выше. В вебе нет «витрины» как отдельного экрана для чужого пользователя — только мини-модели у ника в `openInfo`/шапке чата.

---

## 10. Сводная таблица «функция → где в вебе → JS → куда в натив»

Нативные точки указаны по текущему дереву (оно меняется; см. §11): `ChatListView` (вкладка «Чаты», меню «+»), `ChatScreenView` (чат), `GiftsView`, `BotsView`, `ProfileView`, а также `SettingsView`/`PeerProfileView` (на момент проверки — заглушки в `_WaitStubs.swift`; реальные экраны пишутся параллельно).

| Функция | Веб (кнопка/функция) | JS-команда | Нативный пункт |
|---|---|---|---|
| Поиск людей/каналов | `#search`, `#results` | `#search.focus()`; value + `input` | «+» → «Новый чат (поиск людей)» (уже `ChatListView.swift:116`) |
| Новая группа | `newGroup()` | `newGroup()` | «+» → «Новая группа» (уже) |
| Новый канал | `newChannel()` | `newChannel()` | «+» → «Новый канал» (уже) |
| Мои боты / создание | `openBots()` | `openBots()` | «+» → «Боты» / `BotsView` |
| ИИ-помощник | `#aiBtn` | `#aiBtn.click()`; `runAssistant(q)` | «+» → «ИИ-помощник»; меню чата |
| Уведомления (лист) | `#notifBtn` | `#notifBtn.click()` | «+» → «Уведомления»; колокольчик в шапке |
| Кто онлайн / контакты | `#storiesBtn` | `#storiesBtn.click()` | «+» → «Истории и контакты»; кнопка в шапке |
| Истории: лента/просмотр | `#stories`, `openStory` | `openStory(storyFeed,0)`; клик `.story[data-user]` | «+» → «Добавить историю» / лента; `ChatListView` |
| История: добавить | `addStory()` | `addStory()` | «+» → «Добавить историю» (уже) |
| Звонки: история | `[data-tab="calls"]`, `loadCalls` | `setTab('calls')` | «+» → «Звонки»; вкладка/кнопка |
| Звонок из чата/профиля | `#audioCallBtn`, `#videoCallBtn` | `openChat(u)` → `startCall(false/true)` | `ChatScreenView` (уже `callWeb`, `ChatScreenView.swift:453–458`); `PeerProfileView` |
| Вложения (фото/видео/файл) | `#fileBtn`/`#fileInput` | `#fileBtn.click()` | `ChatScreenView` → «Вложения» (уже; нужен picker/натив) |
| Голосовое | `#sendBtn`/`startVoice` | `#sendBtn.click()` при пустом поле | «Вложения» → «Голосовое» (уже) |
| Кружок | `#circleBtn`/`openCircle` | `#circleBtn.click()` | «Вложения» → «Кружок» (уже) |
| Набор голосом | `#dictateBtn` | `#dictateBtn.click()` | «Вложения» → «Набор голосом» (уже) |
| Стикеры | `#stickerBtn`/`#stickers` | `#stickerBtn.click()` | «Вложения» → «Стикер» (уже; см. §5) |
| Команды бота | `#cmdBtn`/`toggleCmdMenu` | ждать `current.bot` → `#cmdBtn.click()` | «Вложения» → «Команды бота» (уже; добавить ожидание) |
| Подарить | `openGifts(user)` | `openGifts('bob')` | `GiftsView` (нативно) / меню чата |
| Профиль (свой) | `#meBtn`/`openProfile` | `openProfile()` | вкладка «Профиль» (нативно) |
| Профиль другого | `#whoBtn`/`openInfo` | `openInfo()` после `openChat` | `PeerProfileView` (пока заглушка; вызовы из `ChatListView.swift:93–94`, `ChatScreenView.swift:54–55`) |
| Кто онлайн/инфо | `openInfo` | `openInfo()` | `PeerProfileView` / меню чата |
| Настройки | `[data-tab="settings"]` | `openSettings({page:true})` | `SettingsView` (пока заглушка; вызовы из `ProfileView.swift:114`, `ChatScreenView.swift:215`) |
| Снег | `#sSnow` | `#sSnow.click()`; `applySnow()` | нативный `SnowOverlay` + тумблер в настройках |
| Тема/акцент/стекло/анимации | `#sTheme`, `#sC1`, `#sC2`, `#sGlass`, `#sAnim` | клики/`saveLook` | `SettingsView` (веб-команды или нативно) |
| Язык RU/EN | `#sLang` | `#sLang button[data-v="en"].click()` | `SettingsView` |
| Обои | `#sWall`, `#sWallPick`, `#sWallClear` | клики/`setWall` | `SettingsView` (своё фото — только с picker) |
| Промокод | `openPromo` | `openPromo()` | нативно `AppModel.redeemPromo` + экран/поле |
| Блокировки | `showBlockedList` | `showBlockedList()`; `toggleBlock(u,on)` | `SettingsView` → «Заблокированные» |
| Промокод/кэш/сайт | `#sPromo`/`#sCache`/`#sSite` | `#sPromo.click()` и т.д. | `SettingsView` |
| Удалить аккаунт | `#pDelete` | `openProfile()` → `#pDelete` → `#pv`=`УДАЛИТЬ` → `#pOk` | `SettingsView`/`ProfileView` (только свой профиль; предупредить о необратимости) |
| Выйти | `#pOut` | `#pOut.click()` | `ProfileView` (нативно; синхронизировать токен) |
| Аватар | `#pAvatar`/`avatarEditor` | `avatarEditor()` | `ProfileView`/`SettingsView` |
| Юзернейм/пароль | `#pName`/`#pPass` | клики | `ProfileView`/`SettingsView` |
| Пересылка | `forwardMessage` | `openMsgSheet(m)` → «Переслать» | `ChatScreenView` → долгое нажатие |
| Изменить/удалить пост, закрепить, реакции, комментарии | `messageActions`/`openComments` | `openMsgSheet(m)`, `openComments(m.post.id)`, `react(...)` | `ChatScreenView` (меню сообщения; сейчас текстовые/подарки нативно) |
| Управление каналом | `channelManage` | `channelManage(current)` | `PeerProfileView`/`ChatScreenView` меню |
| Поиск в переписке | `searchInChat` | `searchInChat(current)` | `ChatScreenView` меню / `PeerProfileView` |
| Очистка кэша | `#sCache` | `#sCache.click()` | `SettingsView` |
| Полная версия (как старая IPA) | вся веб-оболочка | `openWeb(...)` / `fullMode` | `ChatListView` «+», `ProfileView` (уже есть) |

---

## 11. Что важно знать и риски

Проверено по коду на 26.12.2026 ~17:25. Часть пунктов — то, что уже меняется параллельно.

1. **Нет моста `window.SandiIOS` в `WebScreen`.** В `WebScreen.swift` отсутствуют `WKScriptMessageHandler`, `userContentController`, `add(self,name:)`; `WebScreen.swift:118` только UA. В старой оболочке мост был (`Sandi-shell:373–393, 514–557`). Из-за этого в вебе `native === null` и не работают: `notify`, `testNotify`, `vibrate`, `openUrl`, `callSession`, `keepScreenOn`, `setSession`, `takeOpenChat`, `setNotifications`, `recordStart/recordStop`, `dictate`. `sandiVisible` нативная сторона не вызывает; `sandiOpenChat` вызывается только из `ChatScreenView` (и с гонкой по `me`, см. §11.4–11.5), а `takeOpenChat`/`__sandiOpen` не заполняются; `sandiDictation` определён в вебе, но ветка `native.dictate` недоступна. Практические последствия:
   - звонки: нет `AVAudioSession` `playAndRecord/voiceChat` → риск «немого» звонка (старая оболочка лечила это через `Audio.call`); `keepScreenOn` не работает;
   - голосовые/кружки: `recordStart/recordStop` не доходят; на iPhone запись может идти с дефолтной аудиосессией (в старой оболочке обработчик был, но в `bridgeJS` методы не экспортировались — вероятно, там тоже была проблема; для звонков `callSession` был);
   - системные уведомления/«Проверить уведомление»/тест в настройках: `#nTest`/`#sTest` идут по ветке браузера (`Notification`/SW) — в WKWebView могут не сработать; `#sNotif` при включении вызовет `enablePush()` → тост «недоступны»;
   - «Очистить кэш»/выход/удаление аккаунта не очищают нативный токен (`setSession`), т.к. его нет; после удаления аккаунта/выхода WebScreen при следующем открытии снова подставит старый токен из Keychain;
   - внешние ссылки: `openExternal`/`openUrl` идут через `window.open`; `createWebViewWith` (`WebScreen.swift:324–339`) грузит http(s) **в этот же WebView**, а не в Safari. Старая оболочка открывала чужие домены в Safari (`decidePolicyFor`, `Sandi-shell:562–573`). Итог: «Политика», «Правила», «Сайт Sandi», новости ИИ, `floxy...` уводят WebView; кнопка «Назад» в нативном header делает `model.pop()`/`fullMode=false`, а не `goBack()` — можно застрять (спасает только свайп-жест WKWebView или закрытие/повторное открытие).
   - Рекомендация: вернуть мост (`WKUserContentController` + `WKScriptMessageHandler` + `WKUserScript` `window.SandiIOS` по образцу 2.1.6), `AVAudioSession` (`Audio.call`/`Audio.record`), `decidePolicyFor` (внешние — `UIApplication.open`, отмена), `runOpenPanelWith`, `sandiOpenChat`/`takeOpenChat` и `sandiVisible` (foreground/background).

2. **Выбор файлов не работает: нет `runOpenPanelWith`.** В `WebScreen` нет `webView(_:runOpenPanelWith:initiatedByFrame:completionHandler:)`; в старой оболочке 2.1.6 его тоже не было (проверено: 0 совпадений). Значит, «паритет со старой IPA» сам по себе этого не даёт, но для «всех функций» нужно: `UIDocumentPickerViewController`/`PHPickerViewController` + `completionHandler([url])`. Без этого мертвы: вложения (`#fileBtn`), фото аватара (`#avFile`), фото/видео истории (`#stFile`), обои (`#sWallFile`), фото канала (`pickPhoto`), фото бота? (нет, у бота эмодзи). Нативный обход — загрузка через API (`/media`, `/me/avatar`, `/stories`), см. §5.

3. **UA без «iPhone» → `IOS=false`.** `WebScreen.swift:118` ставит `SandiIOS/2.6.1`; `app.js:11` определяет iOS только по UA/`MacIntel`. Следствия: не добавляется `html.ios` (`app.css:212–219`: шрифт, `font-size:16px` у полей, привязка `.view/.sheet-wrap` к `visualViewport`, запрет выделения), `IOS`-ветки не работают: в настройках показывается «Вибрация» (`app.js:2698`), не показываются iOS-подсказки про уведомления (`:2730–2736`), при неудаче диктовки — «набор недоступен» вместо подсказки про микрофон клавиатуры (`extra.js:351–352`), тексты ошибок микрофона — про Android. Старая оболочка ставила `SandiIOS/2.1.6 (iPhone; iOS …)` — `IOS=true`. Рекомендация: вернуть суффикс с устройством/ОС в UA (или хотя бы «iPhone») — это дешёвый и важный фикс.

4. **Тайминг и одноразовость `triggerJS` (и гонка `sandiOpenChat`).** `WebScreen.swift:245–258`: выполняется один раз, через 1.1 с после `didFinish`, только если токен уже был (т.е. после перезагрузки, вызванной инъекцией). Если веб грузится дольше (ngrok/сеть), `/me` или `/chats` не успели — команда может сработать в пустоту. В `ChatScreenView.openWebInChat` (`:431–437`) и `callWeb` (`:453–458`) используется `window.sandiOpenChat(k)` (проверяет `me`), а затем `setTimeout 1600–1700`; если `me` ещё `null`, `sandiOpenChat` молча ничего не делает, а fallback `openChat` не срабатывает (см. §11.5). Для `#cmdBtn` (бот) и звонка 1.6–1.7 с может быть рано: `current.bot` и `hub Connected` появляются позже. Рекомендация: в этих JS-командах сначала `until(() => me && chats && chats.size)`, затем `openChat(key)` напрямую, затем `until(() => current && current.key === key)`, для бота — `current.bot`, для звонка — `hub.state === 'Connected'` (§2.3, §6.2). Для повторного запуска после reload веба (язык RU, очистка кэша) `triggerJS` не повторится — если нужно, добавьте перезапуск из веба/натива.

5. **`openChat` и незнакомые чаты.** `openChat('bob')`, `openChat('#g1')`, `openChat('#c1')` работают, только если ключ есть в `chats` (или канал/группа догрузятся по id — см. §9). Для нового пользователя добавьте временную запись в `chats` или идите через поиск. `window.sandiOpenChat` (`app.js:963`) — обёртка `if (me) openChat(key)`. **Осторожно:** `ChatScreenView.openWebInChat`/`callWeb` (`ChatScreenView.swift:435, 456`) вызывают именно `window.sandiOpenChat` и не имеют fallback на `openChat`, если он есть. `sandiOpenChat` определён сразу при загрузке скрипта, а `me` появляется только после `GET /me` в `startMain` (`app.js:277`). Если `triggerJS` (1.1 с) сработает раньше, чем пришёл `/me` (на медленном ngrok реально), вызов молча ничего не сделает, и через 1.6–1.7 с клик по кнопке уйдёт в пустоту. Надёжнее в JS: дождаться `me` и звать `openChat(key)` напрямую (или `sandiOpenChat` после `until(() => me)`), см. §2.3. `window.__sandiOpen`/`takeOpenChat` сейчас никто не заполняет.

6. **Аудиосессия и разрешения.** В `ios/native` нет `AVAudioSession` (0 совпадений). `Info.plist` разрешения есть (`:61–64`), `WebScreen` выдаёт `grant` для домена сервера (`:398+`). Для WebRTC-звонков/записи на iPhone нужна категория `.playAndRecord` (+ `.voiceChat` для звонка, как в старой оболочке `Audio.call`), иначе звук/микрофон могут быть «немыми». Также `startCall`/`openCircle`/`startVoice`, запущенные из `evaluateJavaScript` (без жеста пользователя), могут упереться в autoplay/жест-политику iOS; надёжнее, чтобы пользователь сам нажал кнопку в вебе, либо проверять на устройстве. Для звонков из нативного профиля/чата: открыть чат, дождаться `hub Connected`, затем `startCall`; при неудаче — тост «Нет связи с сервером».

7. **Входящие звонки и уведомления в фоне.** Веб получает `callIncoming`/сообщения только через SignalR, пока страница жива. При свёрнутом приложении/закрытом WebScreen входящий звонок и сообщения не придут (в старой оболочке были локальные уведомления, фоновый `/alerts/wait`, `KeepAlive` и `native.notify` при `document.hidden`). В нативном приложении сейчас тоже нет фоновых уведомлений (см. `docs/IOS-NATIVE-2.6.0.md:146`). Для паритета — портировать фоновый слой старой оболочки или APNs/Web Push (последний в WKWebView не работает как в Safari).

8. **Звонки/истории/ИИ-новости/внешние ссылки** — см. п.1: без политики навигации внешние ссылки ломают WebView. Для новостей ИИ (`openUrl` → `window.open`) и «Сайта Sandi» это особенно заметно. Рекомендуется: в `decidePolicyFor` для чужих доменов — `UIApplication.shared.open`, `decisionHandler(.cancel)`; для `target="_blank"` — тоже внешний браузер (как в 2.1.6).

9. **Стикеры/кружок/диктовка скрыты в разметке.** `#stickerBtn` (`index.html:117`) и `#circleBtn`/`#dictateBtn` (`:118–119`) имеют `hidden`; `circleBtn`/`dictateBtn` дополнительно скрываются в `updateSendIcon` (`app.js:723–724`), `stickerBtn` не показывается нигде. Но `.click()` по ним работает: `#stickerBtn` открывает/закрывает `#stickers` (`app.js:758–763`), `#circleBtn` вызывает `openCircle` (`extra.js:334`), `#dictateBtn` — распознавание/подсказку (`:347`). В вебе кружок и диктовка доступны из меню `⋮` (`app.js:1071–1072`), стикеры — только программно/из JS. Для нативного UI: «Стикер» в «Вложениях» — `#stickerBtn.click()` (панель откроется; далее пользователь выбирает эмодзи), либо нативная отправка стикера через `send(emoji,'sticker')`.

10. **Промокод/настройки/снег — где хранятся.** Всё оформление и настройки веба — в `localStorage` WKWebView (`websiteDataStore = .default()`): `token`, `look` (тема/цвета/стекло/анимации), `wall`, `snow`, `lang`, `fs`, `sound`, `notif`, `vib`, `diag`, `pushAsked`. Нативные настройки (`sandi.snow`, `sandi.fullmode`) — отдельно. Они не синхронизируются: выключили снег в вебе — нативный останется включённым, и наоборот. `lang=en` меняет только веб; нативный UI остаётся русским (и наоборот — нативный RU не меняет `localStorage.lang`, если он был `en`). Нужна явная синхронизация (читать/писать `localStorage` в `triggerJS` при открытии/закрытии WebScreen) или переносить соответствующие настройки в натив.

11. **Настройки: нет deep-link.** `openSettings` понимает только `{page:false}`; чтобы открыть раздел, нужно после открытия листа кликнуть по id (`#sSnow`, `#sTheme`, `#sBlocked`…) — см. §7. `setTab('settings')` не открывает настройки напрямую (он вызывает `setTab('chats'); openSettings({page:true})`). Для «Заблокированных» и промокода есть прямые функции `showBlockedList()`/`openPromo()`.

12. **Подтверждения и диалоги.** `deleteChatWith`, выход из группы/канала, удаление аккаунта, удаление бота/канала, передача канала, сброс ссылки используют `confirm()`; `openProfile`/`openPromo` — поля ввода; WebScreen реализует `alert/confirm/prompt` нативно (`WebScreen.swift:341–396`), так что пользователь увидит `UIAlertController`. Но из `triggerJS` это блокирует выполнение до ответа; для автоматических действий лучше прямые API-вызовы или клики по уже открытым формам (например, удаление аккаунта — `#pv` + `#pOk`).

13. **`clearAppCache()` делает `location.reload()`** (`app.js:2849`), а `lang=ru` тоже reload (`more.js:329`). После этого `triggerJS` не повторится, `injected` в `WebScreen` уже `true` (токен в localStorage остался в keep-списке) — веб поднимется сам, но цепочка команд прервётся. Учитывайте при «Очистить кэш»/смене языка.

14. **ngrok.** Сервер — бесплатный ngrok (`Core.swift:9`, `app.js:5`); в запросах ставится `ngrok-skip-browser-warning` (`app.js:45`, `WebScreen.swift:193`), UA `SandiIOS/...`. При смене URL ngrok нужно править `Core.swift` и `webapp` (SANDI_SERVER) — иначе WebScreen откроет старый адрес/ошибку. Токен подставляется в `localStorage` только для `/app/` (`WebScreen.swift:236–237`); `pushAsked=1` ставится при инъекции (`:240`), поэтому веб-запрос push не всплывёт.

15. **Нативная часть в процессе правок (на 17:30).** Уже есть: `WebTarget.js`/`triggerJS`, `isRoot`/`fullMode` («полная версия» в `ShellView.swift:8–9, 43–45`), пункты меню `ChatListView.swift:116–128`, звонок/вложения в `ChatScreenView.swift:431–458`, `openWebFeature` в `ChatListView`/`ChatScreenView`, ссылки на `SettingsView`/`PeerProfileView` (`ChatListView.swift:89–95`, `ChatScreenView.swift:54–58`, `ProfileView.swift:114`), `SnowOverlay()` в `ShellView.swift:15–19`. **Реальных `SettingsView.swift`, `PeerProfileView.swift` и `SnowOverlay` на момент проверки ещё нет — в дереве лежит `_WaitStubs.swift` с заглушками** (проверить, что к сборке появятся настоящие). `runOpenPanelWith`, `SandiIOS`-мост, `AVAudioSession`, политика внешних ссылок в `WebScreen` по-прежнему отсутствуют. `ChatScreenView.attachAction("cmd")` и `callWeb` стоит перевести на ожидания (§5–§6); `attachAction("voice")` = `#sendBtn.click()` корректен только при пустом `#input`; `"sticker"` = `#stickerBtn.click()` работает, хотя кнопка скрыта.

### Что лучше сделать нативно, а что оставить вебом

- **Нативно (дешевле и надёжнее):** снег (уже), промокод (`redeemPromo` уже есть), профиль/шапка PeerProfile (данные из API), выбор файлов (`runOpenPanelWith` + нативная загрузка `/media`), аудиосессия/мост `SandiIOS`, внешние ссылки, уведомления/фон, настройки-переключатели (снег/тема/язык — с синхронизацией), «Полная версия» как вход.
- **Оставить вебом:** WebRTC-звонки (пока), истории, 3D-подарки, редактор/создание ботов, управление каналом, реакции/комментарии/пересылка/поиск по сообщениям, вложения (до нативной реализации), чат-команды ботов, промо-обмены, AI-помощник.
- **Главные «дыры» паритета сейчас:** выбор файлов, аудиосессия/мост, UA/IOS, внешние ссылки, фоновые уведомления, `#cmdBtn`/звонки по таймауту, синхронизация настроек.

---

## 12. Приложение: быстрые команды (шпаргалка)

```js
// навигация
openChat('bob'); openChat('#g1'); openChat('#c1'); openChat(me.username); closeChat();
openSettings({ page: true }); closeSheet(); setTab('calls'); setTab('chats'); closeChat();
openProfile(); openBots(); newGroup(); newChannel(); openPromo(); openGifts('bob');

// шапка / листы
document.querySelector('#meBtn').click();      // профиль
document.querySelector('#menuBtn').click();    // меню
document.querySelector('#storiesBtn').click(); // «Кто онлайн» (контакты)
document.querySelector('#notifBtn').click();   // уведомления
document.querySelector('#aiBtn').click();      // ИИ-помощник
document.querySelector('#fab').click();        // создать (поиск/группа/канал/избранное)

// чат
openInfo(); searchInChat(current);
startCall(false); startCall(true);
openMsgSheet(msgs.find(m => m.kind === 'text'));  // меню сообщения
openComments(msgs.filter(m => m.post).at(-1)?.post?.id);

// композер (после открытия чата и current)
document.querySelector('#fileBtn').click();     // файл (нужен picker)
document.querySelector('#stickerBtn').click();  // панель стикеров (скрытая кнопка)
document.querySelector('#sendBtn').click();     // пусто → голосовое; текст → отправить
document.querySelector('#circleBtn').click();   // кружок (скрытая кнопка)
document.querySelector('#dictateBtn').click();  // набор голосом (скрытая кнопка)
document.querySelector('#cmdBtn').click();      // команды бота (после current.bot)

// истории
addStory(); openStory(storyFeed, 0); loadStories(); renderStories();

// настройки/оформление
openSettings(); document.querySelector('#sSnow').click();
saveLook({ ...look(), theme: 'light' });
document.querySelector('#sLang button[data-v="en"]').click();
openSettings(); document.querySelector('#sBlocked').click(); // заблокированные
```

Проверка готовности веба: `typeof openChat === 'function' && chats.size > 0 && me`; чат открыт: `current && current.key === '<key>'`; бот: `current.bot`; связь для звонка: `hub && hub.state === 'Connected'`.
