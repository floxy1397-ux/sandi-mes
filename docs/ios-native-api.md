# Sandi API для нативного iOS-клиента (SwiftUI)

**Статус:** контракт сверен с исходником `SandiServer/Program.cs` (4293 строки) и проверен на живом сервере `http://127.0.0.1:5032` под обычным пользователем `iosqa` (uid 10, 6000 scoins) 26.12.2026 ~15:22–15:25 MSK. Токен в документ не включён. Всё, что не проверено запросом, помечено как «по коду» или «не проверено».

**Главные расхождения с исходным ТЗ (важно для Swift-моделей):**

| Ожидалось в ТЗ | Фактически на сервере |
|---|---|
| `GET /me` → id, coins, infinite, badges | `GET /me` → только `email, username, hasPassword, avatar, displayGifts, displayGiftIds` (Program.cs:363). Числового `id` нет ни в `/me`, ни в `/users/{username}`. Баланс — в `GET /coins` (`coins`, `infinite`), бейджи — в `GET /badges`. |
| `GET /messages/{username}?after=&limit=` | Есть только `?before=<id>`; лимит жёстко 50, порядок — по возрастанию. `after`/`limit` нет. |
| `messageNew`, `typing`, отдельные gift-события | Событие нового личного сообщения называется **`message`**; `typing` на сервере **нет**; подарок — обычное сообщение с `kind:"gift"`; смена оформления — `messageUpdated`. |
| `displayGifts`/`displayGiftIds` как массивы | В `/me`, `/users/{username}`, `/chats`, `presence` — это **строки**: `displayGifts:"🍰🍴"`, `displayGiftIds:"cake,fork"` (CSV). Массив `gifts` возвращает только `POST /me/display-gifts`. |
| `{error: "..."}` | Тело ошибки — **JSON-строка**: `"Пользователь не найден"` (Content-Type `application/json`), не объект. У 401 и части 404/500 тело **пустое**. |
| `ts`/`createdAt` у сообщений | У сообщений поле **`sentAt`** (ISO 8601 UTC). `createdAt` — только у подарков/ботов. |

---

## 1. Общее

### Адреса
- Локально: `http://127.0.0.1:5032`
- Прод (ngrok из `webapp/app.js`, `SANDI_SERVER`): `https://entail-corned-sympathy.ngrok-free.dev` — `GET /ping` проверен, 200.
- Проверка «это Sandi»: `GET /ping` → `200 text/plain` тело `sandi`, без авторизации. Удобно для выбора адреса/диагностики.
- Webapp ходит на тот же API (`/app` раздаётся тем же сервером); CORS для нативного клиента не нужен — в CORS-политике только netlify/github.io/pages.dev, запросы без `Origin` проходят.

### Авторизация
- Заголовок: `Authorization: Bearer <token>` на **всех** запросах, кроме `/ping`, `/auth/*`, `/media/{id}` (там тоже нужен Bearer, см. §8) и `/hub` (там допустим `?access_token=`).
- Токен: 64 hex-символа (32 случайных байта), срок жизни **30 дней** (`Db.SessionLifetime`, Program.cs:3712), без refresh-эндпоинта. Хранить в Keychain. `expiresAt` приходит при login/verify (ISO-строка).
- Нет/просрочен токен → `401` **с пустым телом** (`Results.Unauthorized()`). Web считает любой 401 сигналом «войдите снова». Не путать с 403.
- `Content-Type: application/json` для JSON-тел; для загрузки файлов — сырые байты (см. §8).

### Ошибки
Формат: тело — JSON-строка с русским текстом; `Content-Type: application/json; charset=utf-8`.
```json
"Пользователь не найден"
```
Исключения: `401` — пустое тело; часть `404` (`/media/...`) и `500` — пустое тело; `403` от `Results.Forbid()` — пустое. `429` от встроенного rate limiter — пустое тело; кастомные 429 (`/auth/*`, AI-план) — JSON-строка.

| Код | Когда | Пример/примечание |
|---|---|---|
| 400 | валидация, пустой/длинный текст, неизвестный `kind`, неизвестный фон/стиль/подарок, «Оформление не изменилось» | JSON-строка |
| 401 | нет/неверный/просроченный токен | **пустое тело** |
| 402 | не хватает scoins (`/gifts/send`, `/gifts/restyle`) | `"Не хватает scoins: нужно 100000"` |
| 403 | блокировка, запрет админа канала, удаление чужого «у всех» | JSON-строка |
| 404 | нет пользователя/чата/группы/канала/подарка/сообщения; `/media` недоступен | для сущностей — JSON-строка (`"Пользователь не найден"`), для `/media` — **пусто** |
| 409 | имя занято; тираж подарка закончился | JSON-строка |
| 413 | файл больше лимита | `"Файл слишком большой"` |
| 429 | лимиты (см. ниже) | JSON-строка или пусто |
| 500 | **отсутствует обязательное поле** (`email`/`to`/`username`) → NRE в обработчике (`POST /auth/login {}`, `POST /messages {}`) | пустое тело! Проверено |
| 502 | не удалось отправить письмо с кодом | только `/auth/request-code` |
| 503 | ИИ не настроен (нет `DEEPSEEK_KEY`); ngrok offline | `/bots/ai/*` |

Практика для Swift: декодируй ошибку как `String`; если тело пустое — подставляй текст по коду. **500 бывает не только при сбое:** если не передать поля, которые обработчик разыменовывает без проверки (`email` в `/auth/login`, `/auth/request-code`, `/auth/verify`; `to` в `/messages`; `username` в `/me/username` и `/groups/{id}/members|remove`, `/channels/{id}/members|admin|transfer|remove`), получишь `500` с пустым телом, а не 400. При этом отсутствие `title` у группы/канала, `text` у сообщения, `password` у логина даёт обычный 400/404. Всегда передавай обязательные поля.

### Время и формат JSON
- System.Text.Json web defaults: **camelCase**, `null` сериализуется, enum'ов нет — только строки.
- Даты: ISO 8601 UTC, **7 знаков дробной части**: `"2026-12-26T12:22:41.1360516Z"`. Поля: `sentAt`, `lastAt`, `lastSeen`, `createdAt`, `expiresAt`, `editedAt`. Unix-ms только в `/alerts/wait` (`last`, `items[].id`).
- Swift: `JSONDecoder` без `convertFromSnakeCase` (ключи уже camelCase). Для дат проверь парсер: `ISO8601DateFormatter` с `.withFractionalSeconds` может не принять 7 знаков — надёжно обрезать дробную часть до 3 знаков (`…41.136Z`) или использовать `DateFormatter` с `SSSSSSS`.

### Лимиты и ngrok
- Глобально: **120 запросов/мин на IP** (все API; `/app`, `/img/`, `/media/`, `/ping` не считаются). `/auth/*` — отдельно **10/мин на IP**. Несколько устройств за одним NAT делят лимит. 429 → backoff.
- `/auth/request-code`: не чаще 1 раза в 60 с на почту, 5 кодов/час на IP, 100/сутки на сервер.
- `/auth/login`: 5 неверных попыток на почту → блок 15 минут (`429`, Program.cs:3754).
- `POST /messages`: текст 1–4000 символов; sticker 1–16; пустой после trim → 400.
- Группа: до 50 участников, название 1–60; канал: название 1–80, описание ≤255, ссылка 5–32; username 3–20 (`^[a-zA-Z][a-zA-Z0-9_]{2,19}$`); пароль 8–128, буквы+цифры.
- `/media`: avatar 2 МБ, voice 20 МБ, circle 25 МБ, photo 20 МБ, video 60 МБ, file 100 МБ.
- `/gifts`: тиражи 5000/2000/1000/500/200/100; `/channels/{id}/view` ≤100 id; `/me/display-gifts` ≤3.
- ngrok: web ставит `ngrok-skip-browser-warning: 1` на **все** запросы, media и SignalR-заголовки. Нативному клиенту тоже рекомендуется ставить этот заголовок на HTTP (и, если возможно, на WS-handshake), чтобы не получить HTML-заглушку ngrok вместо JSON. Признак проблемы: `Content-Type: text/html`, ответ не JSON, заголовок `Ngrok-Error-Code` (web трактует его как «сервер не в сети», 503). ngrok free-план ограничивает соединения/трафик и может рвать WebSocket — обязательны reconnect и повторная синхронизация. Прод-URL проверен только `GET /ping` (200).

---

## 2. Вход/регистрация

### Регистрация по коду
1. `POST /auth/request-code` — тело `{"email":"user@example.com"}`.
   - Успех: `200` с **пустым телом**.
   - `400 "Неверная почта"` (regex, email нормализуется: trim + lower; `bot@sandi.local` запрещён).
   - `429` JSON-строка: `"Код на эту почту уже отправлен. Новый можно запросить через минуту."` или лимит IP/суток.
   - Код — 6 цифр, живёт 10 минут, 5 попыток, одноразовый, хранится в памяти (рестарт сервера — коды теряются). Если SMTP не настроен, код пишется в `sandi-server.log` (для локальной отладки), на проде уходит письмом. **Успешная отправка письма не проверялась** (чтобы не слать почту); ошибка SMTP → `502 "Не удалось отправить письмо с кодом. Попробуйте позже."`.
2. `POST /auth/verify` — `{"email":"...","code":"123456"}`.
   - Успех `200` (поля — из кода; значения условные, `expiresAt` = +30 дней):
     ```json
     {"token":"<64 hex>","hasUsername":false,"expiresAt":"2027-01-25T12:00:00.0000000Z","hasPassword":false}
     ```
   - `400 "Код недействителен"` (нет/истёк/5 попыток) или `400 "Неверный код"` (увеличивает счётчик попыток).
   - Новый пользователь создаётся с `username = null`, без пароля; автоматически подписывается на официальный канал; если это почта разработчика — получает `verified=1` и роль admin в официальном канале. (Успешный verify не проверялся живым вызовом.)
3. Если `hasUsername=false`: `POST /me/username` — `{"username":"nickname"}` → `200` пусто; `400 "3-20 символов: латиница, цифры, _; первая буква"`; `409 "Имя занято"`. (Не проверялось.)
4. Если `hasPassword=false`: `POST /me/password` — `{"password":"..."}` → `200` пусто; `400` с текстом про 8–128 и буквы+цифры; закрывает остальные сессии. (Не проверялось.)
5. `GET /me` — см. ниже.

> Пока `username` не выбран, отправка сообщений и создание групп/каналов возвращают `400 "Сначала выберите юзернейм"`.

### Вход по почте/паролю
`POST /auth/login` — `{"email":"...","password":"..."}`; `email` обязателен (без него 500), `password` при отсутствии трактуется как `""` → 400.
- Успех: `200 {"token":"<64 hex>","hasUsername":true,"expiresAt":"...","hasPassword":true}`.
- `400 "Для этой почты ещё не задан пароль. Нажмите «Забыли пароль?» — пришлём код, и вы зададите пароль."` — реальный ответ для `iosqa` (у тестового аккаунта пароля нет).
- `400 "Неверная почта или пароль"` — нет пользователя/неверный пароль.
- `429 "Слишком много неверных попыток. Подождите 15 минут или нажмите «Забыли пароль?»."` — после 5 ошибок.
- Забыли пароль: `/auth/request-code` → `/auth/verify` → `/me/password`.
- Успешный вход и verify по живому серверу **не проверялись** (нет пароля у `iosqa`, не слали письмо); формат ответа взят из кода (Program.cs:301–340) и совпадает с полями `hasPassword/hasUsername/expiresAt`.

### `GET /me` (реальный ответ)
```json
{"email":"iosqa@sandi.local","username":"iosqa","hasPassword":false,"avatar":null,"displayGifts":"","displayGiftIds":""}
```
| Поле | Тип | Примечание |
|---|---|---|
| `email` | string | |
| `username` | string? | `null`, пока не выбран |
| `hasPassword` | bool | |
| `avatar` | string? | `null` / `""` → аватар по умолчанию (буква+градиент, рисует клиент); `"emoji:😀:#RRGGBB:#RRGGBB"`; `"img:<32hex>"` (см. §8) |
| `displayGifts` | string | эмодзи витрины, `""` если пусто; **не массив** |
| `displayGiftIds` | string | CSV id подарков, `""` если пусто |

**Нет** `id`, `coins`, `infinite`, `badges`. Баланс/бесконечность: `GET /coins` → `coins`, `infinite`. Бейджи: `GET /badges` + сопоставление username. Свой числовой id сервер не отдаёт; он и не нужен — все DTO используют usernames.

### Выход
`POST /auth/logout` с Bearer → `200` пусто; удаляет **текущую** сессию (другие устройства остаются). Даже без/с неверным токеном возвращает 200. **Не проверялся** (инвалидировал бы тестовый токен); после выхода токен даёт 401.

### Смена username / пароля
- `POST /me/username {"username":"..."}` — правила выше, `409 "Имя занято"`, `200` пусто. Username меняется во всех историях (сообщения ссылаются на user id). Не проверялось.
- `POST /me/password {"password":"..."}` — старый пароль не требуется (достаточно валидной сессии); остальные сессии закрываются. Не проверялось.

---

## 3. Чаты / список

Список чатов на клиенте собирается из **трёх** запросов (так делает web, app.js:297–325):
```
GET /chats     → ChatItem[]   (только личные, где есть хотя бы одно сообщение)
GET /groups    → GroupItem[]  (мои группы)
GET /channels  → ChannelItem[] (каналы, на которые я подписан)
```
Ключи чатов в web: `"<username>"` для личных, `"#g<id>"`, `"#c<id>"`; username начинается с буквы, `#` безопасен.
Пустых личных чатов и «новых» чатов без сообщений в `/chats` нет — начать диалог = найти пользователя (поиск) и отправить `POST /messages`; после этого он появится в `/chats`.

### `GET /chats` — `ChatItem[]`
Порядок: по id последнего сообщения DESC. Скрытые через `/chats/{username}/delete` исключаются. Сообщения самому себе создают чат с самим собой (в web он превращается в «Избранное»). Реальный ответ после сообщений/подарков себе:
```json
[{
  "username":"iosqa",
  "lastText":"💗|Сердечко|10|heart|3|classic|heart|Обычный|Классика|classic|Классика",
  "lastKind":"gift",
  "lastAt":"2026-12-26T12:23:10.6091368Z",
  "unread":0,
  "online":false,
  "lastSeen":"2026-12-26T12:22:42.7766910Z",
  "lastFromMe":true,
  "avatar":null,
  "displayGifts":"",
  "displayGiftIds":"",
  "blocked":false,
  "blockedBy":false,
  "isBot":false
}]
```
| Поле | Тип | Null? | Смысл |
|---|---|---|---|
| `username` | string | — | ключ личного чата; для бота — username бота |
| `lastText` | string | — | **сырой** `text` последнего сообщения: для `gift` — pipe-строка, для media — `"<id>|<name>"`/`"<id>|<сек>"`; форматировать на клиенте |
| `lastKind` | string | — | `text`/`sticker`/`voice`/`circle`/`photo`/`video`/`file`/`gift` |
| `lastAt` | ISO string | — | `sentAt` последнего сообщения |
| `unread` | int | — | число непрочитанных **входящих**; свои/self всегда 0 |
| `online` | bool | — | снимок presence на момент запроса |
| `lastSeen` | ISO string? | да | `null`, если онлайн/ещё не был; обновляется при отключении WS |
| `lastFromMe` | bool | — | последнее сообщение отправлено мной (для префикса «Вы: ») |
| `avatar` | string? | да | формат аватара собеседника |
| `displayGifts` | string | — | эмодзи витрины собеседника (`""`) |
| `displayGiftIds` | string | — | CSV id подарков собеседника (`""`) |
| `blocked` | bool | — | я заблокировал собеседника |
| `blockedBy` | bool | — | собеседник заблокировал меня |
| `isBot` | bool | — | аккаунт-бот (в `/users/{username}` этого поля нет!) |

### `GET /groups` — `GroupItem[]`
```json
[{"id":1,"title":"iosqa QA temp","members":1,"lastText":null,"lastKind":null,"lastFrom":null,"lastAt":"2026-12-26T12:23:10.7855079Z","unread":0}]
```
`lastText`, `lastKind`, `lastFrom` — nullable (пустая группа: все `null`); `lastAt` = время последнего сообщения или создания. `unread` = сообщения от других с id > моего `last_read`. Сортировка на сервере — по `lastAt` DESC. Аватара у группы нет: web генерирует `emoji:👥:<градиент по id>`.

### `GET /channels` — `ChannelItem[]`
```json
[{"id":2,"title":"iosqa QA temp","avatar":null,"username":null,"subscribers":1,"lastText":null,"lastKind":null,"lastAt":"2026-12-26T12:23:10.9603412Z","unread":0,"role":"owner","muted":false}]
```
`username` — ссылка публичного канала (у приватного `null`), `avatar` nullable, `lastText`/`lastKind` nullable. `role`: `"owner"|"admin"|"sub"`; `muted` — уведомления канала выключены. `unread` = посты после `last_read`, автор которых не я. Сортировка по `lastAt` DESC.

### Как строить список (как web)
1. Параллельно `/chats`, `/groups`, `/channels`; при 401 — на логин; остальные ошибки этих трёх можно игнорировать (пустой список).
2. **«Избранное»** (чат с самим собой): web всегда добавляет чат с ключом = мой username, заголовком `"Избранное"`, аватаром `emoji:🔖:#3F48CC:#22B14C`, превью `"Заметки и сохранённые сообщения"`, `unread=0`. Если `/chats` уже вернул self-чат, web берёт его `lastText/lastAt`, но заголовок/аватар/`saved` переопределяет. Для нативного клиента: `username == me.username` (case-insensitive) → «Избранное»; можно рисовать `🔖`.
3. Сортировка: по `lastAt` DESC; «Избранное» без сообщений — первой строкой (`saved && !lastAt`). Для групп/каналов `lastAt` всегда есть.
4. Превью: `preview(lastKind,lastText)` — см. §4 «Превью». Для групп добавляй `"Вы: "` / `"<from>: "`; для каналов — `"📢 "`.
5. Бейджи: `/badges` → `developers`, `managers`, `owner`, `channels`; для личных — если username в developers/managers/owner (owner — 👑), для каналов — если id в `channels` (✓). `isBot` — тег «бот». Официальный канал `channels:[1]`.
6. `unread` на клиенте: после открытия чата — `POST .../read` и локально 0; при входящем сообщении, если чат не открыт/приложение неактивно — увеличивать; общий бейдж приложения — сумма `unread` без `muted`-каналов (как web).
7. Онлайн: `online` в списке — снимок. Реальное время — событие `presence` (только партнёрам по переписке; при первом подключении без переписки событий нет; если есть self-чат, приходит и собственный `presence`). После возврата из фона/реконнекта перезапроси `/chats` и `/users/{username}` для видимых чатов.

### Что нужно нативному списку
`id/key` (username / `#g{id}` / `#c{id}`), `title` (username / title группы / title канала; self → «Избранное»), `subtitle` (превью по `lastKind/lastText`), `time` (`lastAt`), `unread`, `avatar` (личный — `avatar`; группа — 👥; канал — `avatar`), `isGroup/isChannel/isBot/self`, `online/presence`, `blocked/blockedBy`, `muted`, `role` (для канала).

---

## 4. Личные сообщения

### DTO `Msg`
```json
{"id":76,"from":"iosqa","to":"iosqa","text":"qa third message","kind":"text","sentAt":"2026-12-26T12:22:41.1687057Z","read":true}
```
| Поле | Тип | Примечание |
|---|---|---|
| `id` | Int64 | сквозной id таблицы `messages`; уникален только среди личных сообщений (у групп/каналов свои таблицы и свои id!) |
| `from`, `to` | string | username; `to` = username получателя, не id |
| `text` | string | для media/gift — служебная строка (см. ниже) |
| `kind` | string | `text`, `sticker`, `voice`, `circle`, `photo`, `video`, `file`, `gift` |
| `sentAt` | ISO | |
| `read` | bool | для self-чата всегда `true`; у исходящего — `false`, пока получатель не вызвал read |

**Нет** отдельных полей `media`, `gift`, `edited`, `ts`, `createdAt`. Всё в `text`+`kind`.

### История
`GET /messages/{username}` (Bearer). Только личные; username — case-insensitive, можно с `@`.
- `?before=<id>` — строго `id < before`; без параметра — последние 50. Лимит всегда 50, **нет** `after`/`limit`/`offset`. Ответ — массив по возрастанию id (старые → новые).
- `404 "Пользователь не найден"`; не-участник не бывает (чат только между мной и username).
- Скрытые «у себя» сообщения исключаются; удалённые «у всех» отсутствуют.
- Реальный пример (сокращённо):
```json
[
 {"id":76,"from":"iosqa","to":"iosqa","text":"qa third message","kind":"text","sentAt":"2026-12-26T12:22:41.1687057Z","read":true},
 {"id":77,"from":"iosqa","to":"iosqa","text":"qa at-prefix","kind":"text","sentAt":"2026-12-26T12:22:41.1831726Z","read":true},
 {"id":78,"from":"iosqa","to":"iosqa","text":"😀","kind":"sticker","sentAt":"2026-12-26T12:22:41.2144865Z","read":true}
]
```

### Отправка
`POST /messages` — `{"to":"iosqa","text":"привет","kind":"text"}`.
- `to` обязателен (иначе 500); можно `@iosqa`; trim; регистронезависимо; ошибки: `404 "Пользователь не найден"`, `400 "Сначала выберите юзернейм"`, `403` при блокировке (`"Пользователь ограничил переписку"` / `"Вы заблокировали этого человека — сначала разблокируйте"`).
- `kind` по умолчанию `"text"`; `text` trim; текст 1–4000; sticker 1–16; `kind` вне списка → `400 "Неизвестный тип сообщения"`.
- Ответ `200` — созданный `Msg` (тот же объект уходит в SignalR `message`). Для self-чата `read:true`, и сервер не шлёт alert/push.
- `POST /messages` с `{"to":"iosqa","text":"   "}` → `400 "Сообщение пустое или слишком длинное"`; с 4001 символом — то же.
- Если получатель — ИИ-бот (`ai=true`) и `kind:"text"`, бот ответит отдельным сообщением после отправки (не в HTTP-ответе).

### Прочитано
`POST /messages/{username}/read` (тело не нужно) → `200` пусто. Помечает **все входящие** от этого пользователя прочитанными; шлёт событие `read` с моим username в группу собеседника. Для self-чата — 200, событие `read` приходит самому (проверено). Вызывать при открытии чата и при новом входящем, пока чат открыт и приложение активно.

### Удаление
`DELETE /messages/{id}?all=true` (автор — удалить у всех) или `DELETE /messages/{id}` (скрыть только у себя).
- `all=true`: только автор, иначе `403 "Удалить у всех может только автор сообщения"`; запись удаляется из БД; событие `messageDeleted [id, true]` обоим.
- без `all` (или `all=false`): `hidden_messages` для меня; событие `messageDeleted [id, false]` только моим устройствам; у собеседника остаётся.
- Не участник/нет сообщения → `404 "Сообщение не найдено"`; повторное `all=true` → `404`.
- `200` пусто. Проверено для self-чата.

### Превью (как web, app.js:226–235)
| kind | Текст превью |
|---|---|
| `text` | `text` (до 140 символов + `…`) |
| `sticker` | сам эмодзи |
| `voice` | `🎤 Голосовое сообщение` |
| `circle` | `⭕ Видеосообщение` |
| `photo` | `📷 Фото` |
| `video` | `🎬 Видео` |
| `file` | `📎 Файл: <name>` (имя после `|`) |
| `gift` | `🎁 <title>` или `🎁 <title> #<num>` (разбор pipe-строки, §6) |

Для media-сообщений `text` = `"<mediaId>|<имя>"` (photo/video/file) или `"<mediaId>|<секунды>"` (voice/circle); для `gift` — pipe-строка (см. §6). Подробности загрузки — §8.

### Как получать новые сообщения

#### Вариант A (рекомендуется): SignalR `/hub` через `URLSessionWebSocketTask`
Сервер: ASP.NET Core SignalR, протокол **JSON**, `/hub` (Program.cs:3555). Есть также SSE/LongPolling (см. `/hub/negotiate`), но WebSocket проверен.

**Подключение (проверено без negotiate):**
```
ws://127.0.0.1:5032/hub?access_token=<token>
wss://entail-corned-sympathy.ngrok-free.dev/hub?access_token=<token>
```
`access_token` в query — рабочий способ (Program.cs:4157–4165); заголовок `Authorization` тоже принимается хабом. `URLSessionWebSocketTask` можно создать с `URLRequest` и нужными заголовками; для минимального клиента достаточно query. (Токен в URL может попасть в логи — по возможности используй заголовок.)

**Negotiate (опционально):** `POST /hub/negotiate?negotiateVersion=1` с Bearer →
```json
{"negotiateVersion":1,"connectionId":"Dori5OvRjxYABD2Y_vhaCA","connectionToken":"ZGbtNKYy0YkHhIckYYEJaA","availableTransports":[{"transport":"WebSockets","transferFormats":["Text","Binary"]},{"transport":"ServerSentEvents","transferFormats":["Text"]},{"transport":"LongPolling","transferFormats":["Text","Binary"]}]}
```
Тогда WS-URL: `ws://host/hub?id=<connectionToken>&access_token=<token>`. Проверено: и прямой WS без negotiate, и negotiate работают.

**Формат кадров SignalR JSON:**
- Каждое сообщение — JSON + разделитель `0x1E` (ASCII RS). Один WS-фрейм может содержать несколько записей и/или часть записи — буферизуй и режь по `0x1E`.
- Первым клиент шлёт handshake: `{"protocol":"json","version":1}\x1e`; сервер отвечает `{}\x1e`.
- Вызов сервер→клиент: `{"type":1,"target":"message","arguments":[{...}]}\x1e`.
- Ping: `{"type":6}\x1e` (в обе стороны; клиент должен периодически слать ping, интервал ~15 с; сервер ждёт клиента ~30 с).
- Вызов клиент→сервер (например, `SetVisible`): `{"type":1,"invocationId":"1","target":"SetVisible","arguments":[true]}\x1e`; на ответ приходит `{"type":3,"invocationId":"1",...}`.
- При обрыве: reconnect с backoff; после реконнекта **перечитай** `/chats`, историю открытого чата (последние 50), `/groups`, `/channels` — сервер не досылает пропущенные события.

**Реально перехваченные кадры** (подключение, отправка self-сообщения, read):
```
{}\x1e
{"type":1,"target":"presence","arguments":[{"username":"iosqa","online":true,"lastSeen":null,"avatar":null,"displayGifts":"","displayGiftIds":""}]}\x1e
{"type":1,"target":"message","arguments":[{"id":79,"from":"iosqa","to":"iosqa","text":"qa via ws","kind":"text","sentAt":"2026-12-26T12:22:41.7350281Z","read":true}]}\x1e
{"type":1,"target":"read","arguments":["iosqa"]}\x1e
```

**События сервера (из кода Program.cs + проверка):**

| Событие | Аргументы | Когда | Проверено |
|---|---|---|---|
| `message` | `[Msg]` | новое личное сообщение (включая подарки/ботов/self); обоим участникам и их устройствам | да (self) |
| `messageUpdated` | `[Msg]` | подарок сменил фон/стиль (`/gifts/restyle` обновил сообщение) | по коду |
| `messageDeleted` | `[id: Int64, all: Bool]` | удаление личного сообщения (`all=true` — обоим, иначе только моим устройствам) | по коду |
| `read` | `[username: String]` | собеседник прочитал мои сообщения (`POST /messages/{me}/read` → в группу собеседника) | да |
| `presence` | `[Profile]` | партнёр по переписке подключился/отключился; поля как у `/users/{username}` | да |
| `groupMessage` | `[GroupMsg]` | новое сообщение группы (всем участникам) | по коду |
| `groupMessageDeleted` | `[groupId: Int64, messageId: Int64, all: Bool]` | удаление в группе | по коду |
| `groupChanged` | `[groupId: Int64]` | группа создана/изменены участники/название/выход | по коду |
| `channelPost` | `[ChannelPost]` | новый пост (только подписчикам!) | по коду |
| `channelPostUpdated` | `[ChannelPost]` | пост изменён/реакция/комментарий | по коду |
| `channelPostDeleted` | `[channelId: Int64, postId: Int64]` | пост удалён | по коду |
| `channelChanged` | `[channelId: Int64]` | канал создан/вступил/вышел/изменён/удалён | по коду |
| `callIncoming` | `[id: String, from: String, video: Bool]` | входящий звонок | по коду |
| `callAccepted` | `[id: String]` | звонок принят | по коду |
| `callEnded` | `[id: String, reason: String]` | звонок завершён (`ended`, `declined`, `busy`, `no-answer`, `offline`, `answered-elsewhere`, …) | по коду |
| `callAudio` | `[Byte[]]` | аудио-кадр звонка | по коду |
| `callVideo` | `[Byte[]]` | видео-кадр звонка | по коду |

**Чего нет:** события `messageNew`, `typing`, отдельного `gift`, `messageRead` — нет. Отметка «прочитано» — событие `read` с username; `typing`-индикаторов сервер не поддерживает. Редактирования личных сообщений нет.

**Клиент→сервер (invoke):**
- `SetVisible(bool)` — сообщить, смотрит ли пользователь в приложение (влияет только на Web Push/уведомления, не на доставку). В web вызывается при visibilitychange. Для нативного MVP не обязателен.
- Звонки (опционально): `CallStart(to: String, video: Bool)` → `String` (id звонка или `"error:..."`), `CallAccept(id)`, `CallEnd(id, reason)`, `CallAudio(id, Byte[])`, `CallVideo(id, Byte[])`.

**Важные нюансы:**
- `message` приходит и отправителю (на все его устройства) — дедуплицируй по `id` с ответом `POST /messages`.
- `presence` рассылается только партнёрам по переписке (по таблице `messages`; self-чат делает партнёром самого себя — потому в перехвате и пришёл `presence` с `iosqa`), поэтому у нового пользователя без чатов событий presence нет; при старте приложения и после реконнекта обновляй `online` через `/chats`/`/users/{username}`.
- `channelPost` получают **только подписчики**; если читаешь публичный канал без подписки (как гость), realtime-событий не будет — обновляй по `/channels/{id}/posts` (например, при открытии/по таймеру).
- `messageUpdated` приходит обоим участникам; `read` — только собеседнику (не на другие устройства читателя).
- Для `URLSessionWebSocketTask`: учитывай, что приложение в фоне соединение рвёт; после foreground — реконнект + перечитывание. Токен в query; заголовок `ngrok-skip-browser-warning` для WS, если возможно.

#### Вариант B (fallback): polling
- **История без `after`:** периодически (3–10 с, только когда приложение активно и чат открыт) вызывай `GET /messages/{username}`; бери сообщения с `id > lastSeenId`; обновляй `/chats` для списка. Для групп/каналов — `GET /groups/{id}/messages`, `GET /channels/{id}/posts`; сравнивай `id` (внимание: id разных таблиц не сравнимы между типами; ключ = тип+id).
- **`GET /alerts/wait?after=<last>`** — long-poll очереди уведомлений (её использует iOS-приложение; Program.cs:793, 3949–4022). Требует Bearer. Ответ:
  ```json
  {"last":1798227296068,"items":[]}
  ```
  `after=0` → немедленно отдаёт текущий `last` и пустой `items`. Если `after` равен последнему известному — висит до 25 с и возвращает `{last, items:[...]}` при появлении новых. `items[]`: `{"id": Int64, "key": String, "title": String, "text": String, "seen": false}` (до 50 за раз; `seen` всегда false).
  Ключи: `key = "<username>"` для личного (title `"@<from>"`), `"#g<id>"` для группы (title — название), `"#c<id>"` для канала (title — название); `text` — превью (не полный объект сообщения; для media — «📷 Фото» и т.п.). Свои сообщения и self-чат alert не создают. На каждый вызов — новый `after=last`; после получения — обнови `/chats` и историю. Это **не** замена истории: содержимое/медиа/подарки надо брать из REST.
  При отмене запроса сервер вернёт `{"last":0,"items":[]}` (Program.cs:807) — не считай это сбросом.
- В фоне iOS long-poll ненадёжен; для фоновых уведомлений сервер не предоставляет APNs-эндпоинта (см. §9). `/alerts/wait` полезен на переднем плане/при возврате.

---

## 5. Группы и каналы (минимум для чтения)

### Группы
Все эндпоинты требуют членства, иначе `404 "Группа не найдена"`. Группа — до 50 участников; создатель — owner; создание `POST /groups {"title":"...","members":["user1","user2"]}` → `{"id":1}` (не проверялось создание с другими участниками; с пустым списком проверено).

| Запрос | Ответ |
|---|---|
| `GET /groups` | `GroupItem[]` (см. §3) |
| `GET /groups/{id}` | `GroupInfo`: `{"id":1,"title":"iosqa QA temp","owner":"iosqa","members":[{"username":"iosqa","avatar":null,"online":false}]}` |
| `GET /groups/{id}/messages?before=<id>` | `GroupMsg[]` (50, по возрастанию; `before` исключительно) |
| `POST /groups/{id}/messages` | тело `{"text":"...","kind":"text"}` → `GroupMsg`; текст/лимиты как в личке; обновляет мой `last_read`; рассылает `groupMessage`; AI-боты в группе отвечают только на `/команды` и @упоминания |
| `POST /groups/{id}/read` | `200` пусто; `last_read` = максимальный id сообщения |
| `DELETE /groups/{id}/messages/{mid}?all=true` | `all=true`: автор или владелец; иначе скрыть у себя; события `groupMessageDeleted` |
| `POST /groups/{id}/leave` | `200`; если ушёл последний — группа удаляется; owner переходит к следующему |
| `POST /groups/{id}/title {"title":"..."}` | 200; 1–60 символов |
| `POST /groups/{id}/members {"username":"..."}` | 200; любой участник; ≤50 |
| `POST /groups/{id}/remove {"username":"..."}` | только owner; 403 иначе |

`GroupMsg`: `{"id":1,"groupId":1,"from":"iosqa","text":"qa group message","kind":"text","sentAt":"2026-12-26T12:23:10.8445642Z"}`. Полей `to/read` нет. Реальные примеры (создание/список/отправка/история/удаление/выход) — в §10; после выхода единственного участника `GET /groups/{id}` → `404 "Группа не найдена"`.

Нативный чат группы: история — `/groups/{id}/messages`; отправка — `POST /groups/{id}/messages` (любой участник); realtime — `groupMessage`/`groupMessageDeleted`/`groupChanged`; ключ `#g{id}`; аватар генерировать (👥); `lastFrom`/`lastText`/`lastKind`.

### Каналы
- `GET /channels` — только мои подписки.
- `GET /channels/{id}` — `ChannelInfo`; читать можно **подписчику или любому авторизованному для публичного канала** (`username != null`). Иначе `404 "Канал не найден"`.
- `GET /channels/{id}/posts?before=<id>` — `ChannelPost[]` (50, по возрастанию). Публичный канал читается без подписки (проверено на официальном канале 1 `@sandi`).
- `POST /channels/{id}/read` — `200`, `last_read` = max id поста.
- `POST /channels/{id}/view` — `{"ids":[45,46]}` (≤100) — отметить просмотры; `200`. Автор автоматически «просмотрел» свой пост при создании; `GET` просмотры не увеличивает.
- `POST /channels/{id}/posts` — **только owner/admin**; тело `{"text":"...","kind":"text"}` → `ChannelPost`; иначе `403 "Публиковать посты могут только админы канала"`. Для не-админа отправка в канал невозможна.
- `POST /channels/{id}/posts/{post}/react` — `{"emoji":"👍"}`; только подписчик; допустимые: `👍 ❤️ 🔥 😂 😮 😢 🎉 👎`; повтор той же реакции снимает; пустая строка снимает; возвращает обновлённый `ChannelPost`, шлёт `channelPostUpdated`. Не подписан → `403 "Подпишитесь на канал, чтобы ставить реакции"`.
- Комментарии: `GET /channels/{id}/posts/{post}/comments` → `ChannelComment[]` (до 200, по возрастанию); `POST .../comments {"text":"..."}` (1–2000; нужна подписка; `comments=true`) → `200` пусто. Комментарии в MVP можно не делать.
- Подписка/поиск: `GET /channels/search?q=` (публичные; `ChannelFound[]`), `GET /channels/invite/{code}` (до вступления), `POST /channels/{id}/join` (публичный), `POST /channels/invite/{code}/join`, `POST /channels/{id}/leave`, `POST /channels/{id}/mute {"muted":bool}`. Не проверялись (кроме search/info/posts).
- `GET /channels/{id}/members` — только админам (403 иначе); не нужно для MVP.

`ChannelInfo` (реальный, приватный канал; для публичного `invite:null`, `role:null` у не-подписчика):
```json
{"id":2,"title":"iosqa QA temp","about":"qa temp channel","username":null,"invite":"p0a8tooZTNRH","avatar":null,"comments":true,"signatures":false,"pinned":null,"owner":"iosqa","subscribers":1,"role":"owner","muted":false}
```
`ChannelPost` (реальный):
```json
{"id":46,"channelId":2,"author":null,"text":"qa channel post","kind":"text","sentAt":"2026-12-26T12:23:11.0018898Z","editedAt":null,"views":1,"comments":0,"reactions":[],"myReaction":null,"mine":true}
```
| Поле | Тип | Null? | Примечание |
|---|---|---|---|
| `id` | Int64 | — | id поста (своя таблица) |
| `channelId` | Int64 | — | |
| `author` | string? | да | username автора, **только если `signatures=true`**; иначе `null` (даже у своего поста; тогда `mine=true` → показывай «Вы») |
| `text`, `kind` | string | — | формат как у сообщений (media/gift — pipe-строки) |
| `sentAt` | ISO | — | |
| `editedAt` | ISO? | да | |
| `views` | int | — | уникальные просмотры |
| `comments` | int | — | число комментариев |
| `reactions` | `[{emoji,count}]` | — | по убыванию count |
| `myReaction` | string? | да | моя реакция или `null` |
| `mine` | bool | — | автор — я |

`ChannelInfo`: `comments`/`signatures` bool, `pinned` — `ChannelPost|null`, `invite` — только админам (`null` иначе; у публичного тоже `null` для не-админа), `role` — `"owner"|"admin"|"sub"|null`, `muted` bool, `owner` — username, `subscribers` int.

Официальный канал (id из `/badges.channels`): `GET /channels/1` → `{"id":1,"title":"Новости Sandi","about":"...","username":"sandi","invite":null,"avatar":"emoji:📢:#3F48CC:#22B14C","comments":true,"signatures":false,"pinned":{...},"owner":"...","subscribers":8,"role":null,"muted":false}`; `GET /channels/1/posts` → массив постов (`author:null`, `mine:false`), первый id=1. Поиск `GET /channels/search?q=sandi` → `[{"id":1,"title":"Новости Sandi","username":"sandi","avatar":"emoji:📢:#3F48CC:#22B14C","subscribers":8,"about":"..."}]`.

**Итог:** канал в нативном чате читать можно: список из `/channels`, шапка из `/channels/{id}`, лента из `/channels/{id}/posts`; realtime — только если подписан; отправка — только админам (для обычного пользователя композер скрыть/заменить на «только чтение»). Для публичного канала без подписки — read-only, без realtime, реакции/комментарии недоступны до `join`.

---

## 6. Подарки

### `GET /coins` (каталог + баланс)
46 КБ, 208 подарков, 20 фонов, 14 стилей, 5 редкостей фона. Реальный ответ (сокращён):
```json
{
 "coins":6000,
 "infinite":false,
 "commission":20,
 "gifts":[
  {"id":"heart","emoji":"💗","title":"Сердечко","price":10,"rarity":"Обычный","colorFrom":"#6B7280","colorTo":"#9CA3AF","model":"heart","supply":5000,"issued":2,"left":4998},
  {"id":"cake","emoji":"🍰","title":"Тортик","price":70,"rarity":"Редкий","colorFrom":"#2563EB","colorTo":"#38BDF8","model":"cake","supply":2000,"issued":0,"left":2000},
  {"id":"legend","emoji":"🌠","title":"Легенда Sandi","price":100000,"rarity":"Мифический","colorFrom":"#4A00E0","colorTo":"#FFD400","model":"legend","supply":100,"issued":23,"left":77}
 ],
 "backdrops":[
  {"id":"classic","name":"Классика","rarity":"Обычный","from":"#3F48CC","to":"#22B14C","pattern":"glow","bonus":0},
  {"id":"ocean","name":"Океан","rarity":"Редкий","from":"#0EA5E9","to":"#1D4ED8","pattern":"waves","bonus":0.1},
  {"id":"mythic","name":"Миф","rarity":"Мифический","from":"#4A00E0","to":"#FFD400","pattern":"mythic","bonus":1.5}
 ],
 "backdropRarity":[
  {"name":"Обычный","from":"#9CA3AF","to":"#CBD5E1","bonus":0},
  {"name":"Редкий","from":"#38BDF8","to":"#2563EB","bonus":0.1},
  {"name":"Эпический","from":"#EC4899","to":"#7C3AED","bonus":0.25},
  {"name":"Легендарный","from":"#EF4444","to":"#F59E0B","bonus":0.6},
  {"name":"Мифический","from":"#FFD400","to":"#4A00E0","bonus":1.5}
 ],
 "skins":[
  {"id":"classic","name":"Классика","rarity":"Обычный","from":"#94A3B8","to":"#E2E8F0","pattern":"glow","bonus":0},
  {"id":"gold","name":"Золото","rarity":"Редкий","from":"#FDE68A","to":"#D97706","pattern":"rays","bonus":0.1},
  {"id":"celestial","name":"Небесный","rarity":"Мифический","from":"#FEF3C7","to":"#FDE047","pattern":"sparkle","bonus":1}
 ]
}
```
| Поле | Тип | Примечание |
|---|---|---|
| `coins` | int | баланс scoins (может быть 0; у `infinite` не тратится) |
| `infinite` | bool | «владыка мира» (verified-аккаунт разработчика); у `iosqa` false |
| `commission` | int | процент комиссии при продаже (по умолчанию 20; `SANDI_GIFT_COMMISSION`) — **не хардкодь 20** |
| `gifts[]` | объект | `id` (строка, = `model`, имя PNG), `emoji`, `title`, `price` (базовая цена), `rarity`, `colorFrom`, `colorTo`, `model`, `supply`, `issued` (всего выпущено, включая проданные/обменянные), `left = max(0, supply-issued)` |
| `backdrops[]` | объект | `id`, `name`, `rarity`, `from`, `to`, `pattern`, `bonus` (0 / 0.10 / 0.25 / 0.60 / 1.50) |
| `backdropRarity[]` | объект | `name`, `from`, `to`, `bonus` (5 редкостей фона; **без Heirloom**) |
| `skins[]` | объект | `id`, `name`, `rarity`, `from`, `to`, `pattern`, `bonus` (0 / 0.10 / 0.25 / 0.50 / 1.00) |

Редкость подарка — **по базовой цене** (Program.cs:1605): `Обычный` 0–49 (тираж 5000), `Редкий` 50–149 (2000), `Эпический` 150–399 (1000), `Легендарный` 400–799 (500), `Heirloom` 800–9999 (200), `Мифический` 10000+ (100). Обрати внимание: **`Heirloom` — латиницей** (ключ в `byRarity` тоже). `gifts[].colorFrom/colorTo` — цвет редкости подарка; `backdropRarity`/`skins` — свои цвета.

### Ценность, продажа, комиссия
```
value     = round(price * (1 + backdrop.bonus) * (1 + skin.bonus))   // MidpointRounding.AwayFromZero
sellPrice = round(value * (100 - commission) / 100)                   // AwayFromZero
```
- `sellPrice` — сколько получишь при продаже сейчас; `commission` в `/gifts/sell` — **сумма удержания** (`value - payout`), не процент.
- Примеры (реальные): цена 5, classic/classic → value 5, sellPrice 4; 5 + ocean (0.10) → value 6, sellPrice 5; 70 + ocean + neon (0.1×0.1) → value 85, sellPrice 68.
- `infinite=true`: монеты не списываются, но тираж/номер расходуются. Нюанс: у `send` в ответе `cost` — **номинальная** стоимость (не 0), `coins` не меняется; у `restyle` `cost` = 0. Продажа начисляет payout как обычно (по коду). Не проверялось.

### `POST /gifts/send`
Тело: `{"to":"iosqa","gift":"carnation","backdrop":"classic","skin":"classic"}`; `to` — username (можно `@`), `gift` — точное id из каталога (регистр не меняется); `backdrop`/`skin` — id из `/coins` (сервер приводит их к lower). Неизвестные → 400.
- **Legacy-режим:** если **оба** `backdrop` и `skin` отсутствуют/null → сервер сам выбирает случайные фон и стиль по весам редкости, стоимость = базовая `price`. Если передан хотя бы один — «явный» режим: отсутствующий/пустой = `"classic"`, стоимость = `value` (с бонусами).
- Ответ `200`:
```json
{
 "message":{"id":80,"from":"iosqa","to":"iosqa","text":"🌺|Гвоздика|5|carnation|1|classic|carnation|Обычный|Классика|classic|Классика","kind":"gift","sentAt":"2026-12-26T12:23:10.1911772Z","read":true},
 "coins":5995,
 "infinite":false,
 "item":{"id":56,"gift":"carnation","emoji":"🌺","title":"Гвоздика","price":5,"sellPrice":4,"num":1,"backdrop":"classic","backdropName":"Классика","backdropRarity":"Обычный","backdropFrom":"#3F48CC","backdropTo":"#22B14C","value":5,"model":"carnation","rarity":"Обычный","colorFrom":"#6B7280","colorTo":"#9CA3AF","createdAt":"2026-12-26T12:23:10.1503327Z","from":"iosqa","pinned":false,"skin":"classic","skinName":"Классика"},
 "itemId":56,
 "cost":5
}
```
- Legacy-пример (реальный): `{"to":"iosqa","gift":"fork"}` → `cost:6`, `coins:5989`, item с `backdrop:"sunset"`, `skin:"gold"`, `value:7`; текст сообщения `🍴|Вилка|6|fork|1|sunset|fork|Обычный|Закат|gold|Золото`.
- Ошибки: `400 "Такого подарка нет"`, `400 "Неизвестный фон"`, `400 "Неизвестный стиль"`, `404 "Пользователь не найден"`, `402 "Не хватает scoins: нужно <cost>"`, `409 "Тираж подарка закончился"`. Проверены все, кроме 409 и infinite.
- Себе дарить можно: подарок в инвентарь, сообщение — в «Избранное»; alert не шлётся.
- `item.pinned` = подарок уже стоит в витрине получателя (по gift id).

### `GiftItemDto` (используется в send/restyle/exchange/mine)
| Поле | Тип | Null? | Примечание |
|---|---|---|---|
| `id` | Int64 | — | id экземпляра подарка (для restyle/sell/exchange) |
| `gift` | string | — | id подарка из каталога (напр. `carnation`) |
| `emoji`, `title` | string | — | |
| `price` | int | — | базовая цена каталога |
| `sellPrice` | int | — | сколько дадут при продаже (после комиссии) |
| `num` | int | — | номер экземпляра в тираже подарка (1…supply) |
| `backdrop` | string | — | id фона (`classic`…) |
| `backdropName`, `backdropRarity` | string | — | |
| `backdropFrom`, `backdropTo` | string | — | hex-цвета фона |
| `value` | int | — | ценность с бонусами |
| `model` | string | — | имя PNG (`<model>.png`), = `gift` |
| `rarity` | string | — | редкость подарка (`Обычный`…`Heirloom`, `Мифический`) |
| `colorFrom`, `colorTo` | string | — | цвета редкости подарка |
| `createdAt` | ISO | — | момент получения |
| `from` | string? | да | username отправителя (при обмене — я; может быть `null`) |
| `pinned` | bool | — | стоит ли в витрине владельца (по `gift`) |
| `skin` | string | — | id стиля |
| `skinName` | string | — | |

### `GET /gifts/mine`
Реальный ответ (сокращённо, 3 предмета):
```json
{
 "commission":20,
 "items":[
  {"id":62,"gift":"cake","emoji":"🍰","title":"Тортик","price":70,"sellPrice":68,"num":1,"backdrop":"ocean","backdropName":"Океан","backdropRarity":"Редкий","backdropFrom":"#0EA5E9","backdropTo":"#1D4ED8","value":85,"model":"cake","rarity":"Редкий","colorFrom":"#2563EB","colorTo":"#38BDF8","createdAt":"2026-12-26T12:23:10.6366940Z","from":"iosqa","pinned":false,"skin":"neon","skinName":"Неон"},
  {"id":57,"gift":"fork","emoji":"🍴","title":"Вилка","price":6,"sellPrice":6,"num":1,"backdrop":"sunset","backdropName":"Закат","backdropRarity":"Редкий","backdropFrom":"#F59E0B","backdropTo":"#7C3AED","value":7,"model":"fork","rarity":"Обычный","colorFrom":"#6B7280","colorTo":"#9CA3AF","createdAt":"2026-12-26T12:23:10.2181210Z","from":"iosqa","pinned":false,"skin":"gold","skinName":"Золото"},
  {"id":56,"gift":"carnation","emoji":"🌺","title":"Гвоздика","price":5,"sellPrice":5,"num":1,"backdrop":"ocean","backdropName":"Океан","backdropRarity":"Редкий","backdropFrom":"#0EA5E9","backdropTo":"#1D4ED8","value":6,"model":"carnation","rarity":"Обычный","colorFrom":"#6B7280","colorTo":"#9CA3AF","createdAt":"2026-12-26T12:23:10.1503327Z","from":"iosqa","pinned":false,"skin":"classic","skinName":"Классика"}
 ],
 "collection":{"count":3,"unique":3,"value":98,"byRarity":{"Обычный":2,"Редкий":1,"Эпический":0,"Легендарный":0,"Heirloom":0,"Мифический":0}}
}
```
- Только непроданные/необменянные, порядок `id DESC`. **`coins` здесь нет** — бери из `/coins` или из ответов мутаций. `collection.value` = сумма `item.value`; `unique` = число разных `gift`; `byRarity` всегда содержит все 6 ключей (включая `"Heirloom"`). `pinned` — по витрине.

### `POST /gifts/restyle`
Тело: `{"itemId":56,"backdrop":"ocean","skin":"classic"}`; отсутствующий/пустой параметр = оставить текущий (нельзя сбросить в classic пустой строкой — передай `"classic"`).
- Стоимость: `cost = max(0, newValue - oldValue) + 10` (для `infinite` — 0). Если оформление не изменилось → `400 "Оформление не изменилось"`.
- Ответ `200`: `{item, coins, cost, value, message}`; реальный пример: `cost:11`, `coins:5978`, `value:6`, `message` — обновлённый `Msg` (id 80, новый text с `ocean`); `item.sellPrice` пересчитан (5).
- `message` может быть `null`, если у подарка нет сообщения в чате (например, получен обменом) — nullable. Сервер обновляет первое найденное gift-сообщение и шлёт `messageUpdated` обоим участникам.
- Ошибки: `400 "Это не ваш подарок"`, `400 "Подарок уже продан или обменян"`, `400 "Неизвестный фон"/"Неизвестный стиль"`, `400 "Оформление не изменилось"`, `404 "Подарок не найден"`, `402 "Не хватает scoins: нужно <cost>"`. Проверены 400/404/успех; 402 — по коду.

### `POST /gifts/sell`
Тело `{"itemId":62}`. Ответ `200`: `{"coins":5977,"payout":6,"commission":1,"value":7}` (реальный: daisy 7 → payout 6); `commission` здесь — сумма удержания. Подарок помечается проданным (`sold_at`), исчезает из `/gifts/mine`; сообщение в чате остаётся; витрина пересчитывается (если продан последний экземпляр этого gift id — убирается). Повторно/чужой/нет → `404 "Подарок не найден или уже продан"`. Проверено.

### `POST /gifts/exchange`
Тело `{"itemIds":[id1,id2,id3]}`. Нужно **ровно 3 разных** своих непроданных подарка **одной редкости**; «Мифический» обменивать нельзя. Результат — случайный подарок **следующей** редкости (из тех, у кого остался тираж), со случайными фоном и стилем; старые помечаются проданными **без выплаты**; новые монеты не начисляются. Ответ `200`: `{"item":{...},"coins":5950}`. Реальный пример: plate(8)+bell(9)+heart(10) (Обычный) → `cake` (Редкий, price 70, value 85, sellPrice 68, backdrop ocean, skin neon, num 1); `from:"iosqa"`. Ошибки: `400 "Для обмена нужно выбрать ровно 3 разных подарка"`, `"Подарок не найден"`, `"Можно обменять только свои подарки"`, `"Подарок уже продан или обменян"`, `"Обменять можно только 3 подарка одной редкости"`, `"Подарки редкости «Мифический» обменивать нельзя"`; `409 "Тираж подарка закончился"`. Проверены успех и неверное число id.

### Витрина `POST /me/display-gifts`
Тело `{"gifts":["cake","fork"]}` — **id подарков** (не экземпляров), до 3, distinct; порядок сохраняется; не принадлежащие мне молча отбрасываются; пустой массив очищает. `200`:
```json
{"displayGifts":"🍰🍴","displayGiftIds":"cake,fork","gifts":["cake","fork"]}
```
`displayGifts` — склеенные эмодзи; `displayGiftIds` — CSV. Если ничего не подошло → `{"displayGifts":"","displayGiftIds":"","gifts":[]}` (200). Отображается в `/me`, `/users/{username}`, `/chats`, `presence`, профиле; `pinned` в `/gifts/mine` — true для gift id из витрины. Проверено: установка, очистка, несуществующий `star` → пустой результат.

### Сообщение-подарок: формат `text`
2.5 (11 частей): `emoji|title|price|giftId|num|backdropId|model|rarity|backdropName|skinId|skinName`
```
🌺|Гвоздика|5|carnation|1|ocean|carnation|Обычный|Океан|classic|Классика
```
2.4 (9 частей, без стиля → skin=classic): `emoji|title|price|giftId|num|backdropId|model|rarity|backdropName`. Legacy (3 части): `emoji|title|price`.
Парсер для Swift (как в `gifts.js:153–189`): `parts = text.split("|")`; если `count >= 7`: `giftId = parts[3] || parts[6]`, `model = parts[6] || parts[3] || giftId`, `num = Int(parts[4])`, `backdropId = parts[5]`, `rarity = parts[7]`, `backdropName = parts[8]`, `skinId = count>=10 ? parts[9] : "classic"`, `skinName = count>=11 ? parts[10] : ...`; иначе legacy (эмодзи/название/цена; `num=0`, `classic`, `value=price`). Для рендера карточки достаточно `emoji/title/num/backdropId/skinId/rarity` + PNG по `model`; значение можно посчитать по формуле или взять из `/gifts/mine`, если это мой подарок.
- В `/chats` `lastText` для подарка — **сырая** pipe-строка, `lastFromMe` и т.д.; не показывай её как текст.
- При restyle сервер обновляет `text` сообщения; после этого история/`lastText` содержат новое оформление, а открытый чат получает `messageUpdated`.

### PNG подарков
- В web: `webapp/gifts/<model>.png` — 208 файлов, имя = `model` = `gift.id` (напр. `carnation.png`, `cake.png`, `legend.png`). В нативном клиенте — **локальные ассеты из бандла** (не сеть), например `gift_<model>`; fallback — эмодзи, если файла нет. `displayGiftIds` → `gifts/<id>.png` для мини-иконок у ника; `displayGifts` — fallback-эмодзи.
- Фоны/стили картинками не отдаются: рисуй градиент `from→to` + `pattern` (`glow`, `stars`, `dots`, `waves`, `leaves`, `grid`, `aurora`, `petals`, `rays`, `shards`, `embers`, `sparkle`, `galaxy`, `mythic`) по данным `/coins`.

---

## 7. Боты, поиск, профиль

### `GET /bots` — мои боты (`BotFullDto[]`)
Реальный ответ (токен маскирован):
```json
[{"id":2,"username":"iosqa_qa_bot","title":"QA Bot","emoji":"🤖","description":"temp bot","commands":[{"cmd":"start","desc":"Запустить бота"},{"cmd":"help","desc":"Список команд"}],"welcome":"","prompt":"","ai":false,"token":"<48 hex>","createdAt":"2026-12-26T12:23:11.1743781Z"}]
```
`BotFullDto`: `id` (id записи бота, **не** user id), `username`, `title`, `emoji`, `description`, `commands:[{cmd,desc}]`, `welcome`, `prompt`, `ai`, `token`, `createdAt`. Токен и prompt видны только владельцу; не показывай в UI без нужды. Пустой список — `[]`.

### `POST /bots` (создание)
Тело (все поля необязательны, кроме username): `{"username":"iosqa_qa_bot","title":"QA Bot","emoji":"🤖","description":"temp bot","commands":[],"prompt":"","welcome":"","ai":false}`. `ai` по умолчанию **true**; пустые `commands` заменяются на `start`/`help`. Возвращает `BotFullDto` (как выше, с `token`). Создаётся аккаунт-бот (`is_bot=1`, аватар `emoji:🤖:#3F48CC:#22B14C`): сразу виден в `/users/search`, а в `/chats` появляется только после переписки (тогда `isBot:true`; до этого бота можно открыть по username из поиска). Лимит — 10 ботов на владельца. Ошибки: `400` (имя/лимит/поля), `409 "Это имя уже занято"` / `"Это имя занято каналом"`. Проверено создание, список, удаление.

### Публичный бот
- `GET /bots/user/{username}` → `BotPublicDto`:
  `{"id":2,"username":"iosqa_qa_bot","title":"QA Bot","emoji":"🤖","description":"temp bot","commands":[{"cmd":"start","desc":"Запустить бота"},{"cmd":"help","desc":"Список команд"}],"welcome":"","isBot":true}`; если это не бот → `404 "Бот не найден"`. Проверено (бот и обычный `iosqa`).
- `/users/{username}` **не содержит** `isBot`; чтобы понять, бот ли собеседник: `ChatItem.isBot` из `/chats` или `GET /bots/user/{username}` (200/404). В web так и делается (`lookupBot`).
- Бот как собеседник: обычный username; отправка `POST /messages` → если `ai=true` и текст, бот отвечает через DeepSeek отдельным сообщением (может занять время; не в HTTP-ответе). Если `ai=false` — бот молчит, пока владелец не отправит от его имени через `/bot/send`.
- `POST /bot/send` (токен **бота**, не пользователя): `Authorization: Bearer <bot token>`, тело `{"to":"iosqa","text":"..."}` → `Msg`; `/bot/me` (токен бота) → `{"id":2,"username":"iosqa_qa_bot","title":"QA Bot","owner":"iosqa"}`. Проверено `/bot/me`; `/bot/send` — по коду.
- Управление: `PUT /bots/{id}` (частичное обновление; возвращает `BotFullDto`), `POST /bots/{id}/token` → `{"token":"..."}` (старый токен умирает), `DELETE /bots/{id}` → `200` пусто (удаляет бота, его аккаунт и личные сообщения). Не проверялись, кроме DELETE.

### AI-боты (не обязательны для MVP)
- `POST /bots/ai/plan` — `{"idea":"...","username":null,"title":null,"emoji":null,"current":null}` (idea 5–1500) → `BotPlanDto {title, username, emoji, description, commands, welcome, prompt}`; до 6 планов/мин.
- `POST /bots/ai/create` — `{"idea":"...","username":null,"title":null,"emoji":null}` → `BotFullDto` (`ai:true`); использует DeepSeek.
- Без `DEEPSEEK_KEY` оба → `503 "ИИ не настроен: нет ключа DeepSeek"`. **Не проверялись** (зависит от ключа/внешнего API).

### Поиск и профиль
- `GET /users/search?q=<2+>` — Bearer; `q` trim/`@`; если <2 символов или не `[a-zA-Z0-9_]+` → `[]` (кириллица не ищется!); префиксный поиск `LIKE q%`, лимит 20, возвращает **только username-ы**: `["iosqa"]`, с ботом `["iosqa","iosqa_qa_bot"]`. Включает себя и ботов. 401 без токена. Проверено.
- `GET /users/{username}` — `Profile`: `{"username":"iosqa","online":false,"lastSeen":"2026-12-26T12:22:42.7766910Z","avatar":null,"displayGifts":"","displayGiftIds":""}`. `lastSeen` null, если онлайн/ещё не отключался; `avatar` nullable; `displayGifts/displayGiftIds` — строки; **нет** `id`, `email`, `coins`, `isBot`, `badges`, `hasPassword`. На несуществующего — `404 "Пользователь не найден"`. Регистронезависимо. Проверено.
- `GET /badges` — `{"developers":["MarkLevin"],"managers":["Abso1ut29"],"channels":[1],"owner":"MarkLevin"}` (реальный). `owner` может быть `null`; `channels` — id официальных каналов; `developers`/`managers` — username. Сопоставляй с username чата/сообщения и id канала. Проверено.
- `GET /me` — §2. `POST /me/username`, `/me/password` — §2 (не проверялись).
- Дополнительно (не входят в минимум): `POST /users/{username}/block {"on":true|false}`, `GET /blocked`, `POST /chats/{username}/delete` (скрыть переписку у себя; без тела; 200), `POST /reports`, `GET /messages/search?q=` (только личные `kind=text`, ≥2 символов, до 30; проверено), `/calls`, `/stories`, `/push/*`. Блокировки/жалобы/истории/звонки в этом документе не покрыты.

---

## 8. Медиа и аватары

### Загрузка `POST /media?kind=<kind>`
- Тело — **сырые байты** файла (не multipart!). Заголовки: `X-File-Name` (URL-encoded имя, ≤200; для file), `X-File-Type` (MIME, regex `type/subtype`, иначе `application/octet-stream`). `Content-Type` можно любой/по файлу.
- `kind`: `avatar` (≤2 МБ), `voice` (≤20 МБ, WAV), `circle` (≤25 МБ, MP4, ≥800 байт), `photo` (≤20 МБ), `video` (≤60 МБ), `file` (≤100 МБ); иное → `400 "Неизвестный тип файла"`. Пустой файл → `400 "Пустой файл"`; слишком большой → `413 "Файл слишком большой"`; voice/circle <800 байт → `400` про пустую запись.
- Ответ: `{"id":"9f9e9dfe45f5249208dfd9b25d5f3ebf","name":"qa.png","size":68}` — `id` 32 hex. Реальный тест: avatar PNG 68 байт.
- Требует Bearer.

### Скачивание `GET /media/{id}`
- **Требует Bearer** (`401` с пустым телом без него — проверено). `id` — ровно 32 lowercase hex, иначе `404` пусто.
- Доступ: `kind=avatar` — **любому авторизованному**; иначе владельцу; участникам личной переписки, где встречается `"<id>|..."`; участникам группы; зрителям истории; подписчикам канала (или всем для публичного канала). Нет доступа/нет файла → `404` **пусто** (не 403).
- `Content-Type`: сохранённый `X-File-Type`, либо fallback по kind (`voice→audio/wav`, `circle/video→video/mp4`, `photo/avatar→image/jpeg`, иначе octet-stream). В тесте PNG вернулся как `image/png`.
- `Content-Disposition` с именем — только для `kind=file`; для картинок/аудио имя не отдаётся.
- Кэшируй по id (NSCache/диск); для `AsyncImage` нужен свой загрузчик с Authorization (URLSession) — публичных URL без токена нет.

### Отправка медиа-сообщения
1. Загрузи файл: `POST /media?kind=photo` (или video/file/voice/circle) → `id`.
2. Отправь сообщение с `text`:
   - `photo`/`video`/`file`: `"<id>|<имя>"` (имя можно опустить: `"<id>"`; `|` в имени web заменяет на `_`; до 200 символов), `kind` = соответствующий.
   - `voice`/`circle`: `"<id>|<секунды>"` (1–4 цифры), `kind` = `voice`/`circle`.
   - `POST /messages {"to":"...","text":"<id>|<name>","kind":"photo"}`, аналогично `POST /groups/{id}/messages`, `POST /channels/{id}/posts` (для админов).
   - Сервер проверяет, что медиа загружено **этим же** пользователем и имеет нужный `kind`; иначе `400 "Файл сообщения не найден"`/`"Файл сообщения не найден"` (для voice/circle — `"Файл сообщения не найден"`). В `text` media-сообщения — только id+имя/секунды; при рендере качай `/media/{id}`.

### Аватар
- Форматы `avatar` (строка/null):
  - `null` или `""` — аватар по умолчанию: web рисует первую букву имени на градиенте (хеш имени → один из 8 градиентов). Сервер картинку не хранит; нативный клиент может рисовать сам (рекомендуется детерминированный градиент по username; для «Избранного» web использует `emoji:🔖:#3F48CC:#22B14C`).
  - `"emoji:<эмодзи>:#RRGGBB:#RRGGBB"` — эмодзи на градиенте (эмодзи 1–16 символов; hex 6). Пример: `emoji:🤖:#3F48CC:#22B14C`, `emoji:📢:#3F48CC:#22B14C`.
  - `"img:<32hex>"` — фото из `/media/{id}` (kind=avatar).
- Загрузка фото: `POST /media?kind=avatar` (сырые байты, `X-File-Type: image/jpeg`/`image/png`, ≤2 МБ) → `{"id":"..."}`; затем `POST /me/avatar {"avatar":"img:<id>"}` → `200` пусто. `GET /media/{id}` с Bearer. Сброс: `POST /me/avatar {"avatar":""}` → `200`, в `/me` `avatar:null`. Неверный формат → `400 "Неверный формат аватарки"`; чужой/несуществующий media → `400 "Фото аватарки не найдено"`. Всё проверено (img + сброс; emoji-формат — по коду).
- У канала `avatar` может быть `emoji:...` или `img:...` (та же схема; загрузка через `/media?kind=avatar`, затем `POST /channels`/`/edit` с `avatar`), либо `null`.
- Аватар в списке чатов: `ChatItem.avatar`; в профиле: `Profile.avatar`; в сообщениях аватара нет — для групповых/канальных сообщений бери из `/groups/{id}`/`/channels/{id}/members` (последнее только админам) или не показывай; в личке — `/users/{username}`/`/chats`.
- Подарки у ника — `displayGiftIds` (PNG из бандла), fallback `displayGifts` (эмодзи).

---

## 9. Чек-лист для нативного клиента

### Минимальный набор запросов
**Запуск / вход**
1. (опц.) `GET /ping` → выбрать адрес; прочитать токен из Keychain.
2. `GET /me` → 200: профиль; 401 → экран входа.
3. Вход: `POST /auth/login` (email+password) **или** `POST /auth/request-code` → `POST /auth/verify`; сохранить `token`, `expiresAt`; при `hasUsername=false` → `POST /me/username`; при `hasPassword=false` → предложить `POST /me/password`.
4. `GET /badges`; `GET /coins` (кэш каталога/баланса); (опц.) `GET /users/search` для поиска.
5. `GET /chats`, `GET /groups`, `GET /channels` (параллельно) → собрать список, добавить «Избранное» (`me.username`), отсортировать по `lastAt`.
6. Открыть WS `/hub?access_token=…` (handshake, события); при ошибке — polling-фолбэк.

**Личный чат**
7. `GET /messages/{username}` (последние 50) + `GET /users/{username}` (онлайн/аватар/витрина) + (опц.) `GET /bots/user/{username}` (бот?); `POST /messages/{username}/read`.
8. Отправка: `POST /messages {"to":username,"text":...,"kind":"text"}` → добавить `Msg` (дедуп по `id`).
9. Новое: WS `message` (если чат открыт — добавить и `read`; иначе — обновить список/бейдж); `read` → отметить мои исходящие прочитанными; `messageDeleted` → убрать; `messageUpdated` → заменить по id; `presence` → обновить online/lastSeen.
10. Медиа: `POST /media?kind=…` → `POST /messages` с `"<id>|<name>"`/`"<id>|<сек>"`; показ — `GET /media/{id}` с Bearer.
11. Удаление: `DELETE /messages/{id}?all=true` (своё, у всех) / `DELETE /messages/{id}` (у себя).

**Подарки**
12. `GET /coins` → каталог/баланс; `GET /gifts/mine` → инвентарь и коллекция.
13. `POST /gifts/send {to,gift,backdrop,skin}` → обновить баланс (`coins`), добавить `message`/`item`; `GET /gifts/mine`.
14. `POST /gifts/restyle {itemId,backdrop,skin}` → `item`, `coins`, `message`; обновить сообщение (или ждать `messageUpdated`).
15. `POST /gifts/sell {itemId}`; `POST /gifts/exchange {itemIds:[3]}`; `POST /me/display-gifts {gifts:[giftId]}`.

**Профиль**
16. `GET /me`; `GET /badges`; `GET /users/{username}`; `GET /gifts/mine`; `GET /coins`; `POST /me/display-gifts`; (опц.) `POST /me/username`, `/me/password`, `/me/avatar`, `POST /auth/logout`.

**Группы/каналы**
17. `GET /groups` → `GET /groups/{id}` + `GET /groups/{id}/messages`; `POST /groups/{id}/messages`; `POST /groups/{id}/read`; WS `groupMessage`/`groupMessageDeleted`/`groupChanged`.
18. `GET /channels` → `GET /channels/{id}` + `GET /channels/{id}/posts`; `POST /channels/{id}/read`; `POST /channels/{id}/view`; `POST .../react`; WS `channelPost`/`channelPostUpdated`/`channelPostDeleted`/`channelChanged` (только подписчикам); композер — только при `role` `owner`/`admin`.

### Предупреждения
- **`/me` не содержит баланс/id** — не привязывай к нему Codable-модель из ТЗ; баланс — `/coins`, «бесконечность» — `infinite` оттуда же.
- **401 — пустое тело**; **500 — часто отсутствует обязательное поле** (`email`, `to`, `username`). Не отправляй `{}` в `/auth/login`, `/messages`, `/me/username` и т.п.; проверяй тело ошибки как `String`. Отсутствие `title` у группы/канала или `text` у сообщения — это 400, а не 500.
- **`/chats` возвращает только личные с сообщениями**; группы/каналы — отдельными запросами; self-чат — только если есть сообщения (иначе добавь «Избранное» сам).
- **`lastText` сырой** для `gift`/media — форматируй по `kind`/`text`; не показывай pipe-строки.
- **`displayGifts`/`displayGiftIds` — строки**, не массивы; `byRarity` — словарь с ключом `"Heirloom"` (латиница).
- **Нет `after`/`limit` у истории**; пагинация только `before` (50). Дедупликация по `(тип, id)`; id личных/групповых/канальных сообщений из разных таблиц.
- **Нет `typing`** и события `messageNew`; `message`/`read`/`presence`; подарок — `kind:"gift"`; restyle — `messageUpdated`.
- **realtime канала — только подписчикам**; публичный канал без подписки читается, но обновления — вручную. Группы — только участникам.
- **`author:null` в канале** при `signatures:false`; свой пост узнавай по `mine:true` (не по author).
- **Аватар — не URL**: `img:<id>` → `GET /media/{id}` с Bearer; `emoji:`/`null` рисует клиент. `GET /media` без токена → 401; недоступный media → 404 пусто.
- **Даты — ISO с 7 знаками**; проверь парсер; для `lastAt`/`sentAt` не путай с Unix-ms (ms — только `/alerts/wait`).
- **`read`/`unread`:** self-чат всегда read/unread 0; групповой unread — по `last_read`; канальный — по `last_read` и `author != me`; `muted` скрывает бейдж, но не сообщения. После `read` локально обнуляй; WS `read` приходит собеседнику.
- **reconnect:** SignalR не досылает пропущенное; после реконнекта/foreground — перечитать `/chats`, историю, `/groups`, `/channels`, `/users`; presence-снимок устаревает.
- **нет APNs-эндпоинта:** сервер умеет только Web Push (Safari/PWA) + очередь `/alerts/wait`; для нативных push-уведомлений нужен отдельный механизм (или local notifications по `/alerts/wait` на переднем плане). Не обещай APNs на этом API.
- **ngrok:** ставь `ngrok-skip-browser-warning: 1`; обрабатывай HTML/`Ngrok-Error-Code`/503; free-план может рвать WS/ограничивать; держи таймауты и backoff. Прод-URL может быть недоступен из РФ (в коде есть резервный Cloudflare-туннель и справочник адресов, в этот контракт не входят).
- **Лимиты:** 120 req/min/IP; 10/min на `/auth/*`; кэшируй `/coins` (46 КБ) и `/badges`; не полли историю чаще 3–5 с; 429 — backoff. `POST /media` — сырые байты, не multipart; имя/тип — в `X-File-*`.
- **Длина текста:** 4000; sticker 16; имя файла до 200 (замени `|` на `_`); голос/кружок — секунды; группа ≤50; витрина ≤3.
- **`POST /messages` и `POST /gifts/send` возвращают объект** — используй его для optimistic UI; WS-эхо дедуплицируй по `id`; restyle может вернуть `message:null`.
- **`infinite`:** не считай, что у всех списываются монеты; проверяй `infinite`, `coins` и `cost` из ответа (у `send` при `infinite` `cost` — номинал, но не списывается; у `restyle` — 0).
- **Монеты:** `/gifts/mine` и `/me` их не содержат; после sell/send/restyle/exchange бери `coins` из ответа или зови `/coins`; `/coins` — единственный источник `commission`/каталога/тиражей.

---

## 10. Проверено на живом сервере

Сервер `http://127.0.0.1:5032`, пользователь `iosqa`, все запросы с Bearer, кроме отмеченных. Дата/время в ответах — 26.12.2026 UTC.

| Запрос | Статус | Что вернул (кратко) |
|---|---|---|
| `GET /ping` (без токена) | 200 | `sandi` (`text/plain`) |
| `GET /me` без токена | 401 | пусто |
| `GET /chats`, `GET /messages/iosqa`, `POST /messages` без токена | 401 | пусто |
| `POST /auth/login` `iosqa@sandi.local` | 400 | «Для этой почты ещё не задан пароль…» |
| `POST /auth/login` неизвестная почта | 400 | «Неверная почта или пароль» |
| `POST /auth/login {}` | **500** | пусто (нет обязательного `email`) |
| `POST /auth/verify` плохой код | 400 | «Код недействителен» |
| `POST /auth/request-code {"email":"nope"}` | 400 | «Неверная почта» |
| `GET /me` | 200 | `email, username, hasPassword:false, avatar:null, displayGifts:"", displayGiftIds:""` |
| `GET /chats` (до сообщений) | 200 | `[]` |
| `GET /groups`, `/channels`, `/bots` (до) | 200 | `[]` |
| `GET /badges` | 200 | `developers:["MarkLevin"], managers:["Abso1ut29"], channels:[1], owner:"MarkLevin"` |
| `GET /users/search?q=ios` | 200 | `["iosqa"]`; `q=i` → `[]` (короче 2) |
| `GET /users/iosqa` | 200 | Profile; `online:false`; после WS `lastSeen` заполнен; `online:true` при открытом WS |
| `GET /users/nosuchuser_xyz` | 404 | «Пользователь не найден» |
| `GET /coins` | 200 | 6000 scoins; `infinite:false`; `commission:20`; 208 подарков, 20 фонов, 14 стилей; 46 КБ; в конце тестов `coins:5950` |
| `GET /gifts/mine` (до) | 200 | `items:[]`, `collection` с нулями |
| `GET /messages/iosqa` (до) | 200 | `[]`; неизвестный username → 404 |
| `POST /media?kind=avatar` (PNG 68 Б, X-File-*) | 200 | `{id:"9f9e…3ebf", name:"qa.png", size:68}` |
| `GET /media/{id}` с Bearer / без / неверный id / нет id | 200 / 401 / 404 / 404 | `image/png`, 68 Б / пусто / пусто / пусто |
| `POST /me/avatar` `img:<id>` / неверный формат / `""` | 200 / 400 / 200 | `/me.avatar` → `img:…` / «Неверный формат аватарки» / `null` |
| `GET /messages/iosqa` после self-сообщений | 200 | массив `Msg` по возрастанию; `read:true` |
| `POST /messages` text / `@iosqa` / sticker | 200 | `Msg` (id 74–78); self `read:true` |
| `POST /messages` пустой / 4001 символ / `kind:"bogus"` | 400 | «Сообщение пустое или слишком длинное» / то же / «Неизвестный тип сообщения» |
| `POST /messages` неизвестный пользователь | 404 | «Пользователь не найден» |
| `POST /messages {}` | **500** | пусто (нет `to`) |
| `GET /messages/iosqa?before=<id>` | 200 | более старые сообщения (`id < before`) |
| `GET /chats` после сообщений/подарков | 200 | один `ChatItem` (self); `lastKind:"gift"`, `lastText` — сырая pipe-строка; `unread:0`, `lastFromMe:true`; при WS `online:true` |
| `POST /messages/iosqa/read` | 200 | пусто; WS-событие `read ["iosqa"]` |
| `DELETE /messages/74?all=true` | 200 | пусто; повторно → 404; сообщение исчезло из истории |
| `DELETE /messages/75` (без all) | 200 | скрыто у себя; осталось в БД; повторное удаление 74 → 404 |
| `DELETE /messages/99999999` | 404 | «Сообщение не найдено» |
| `GET /alerts/wait?after=0` | 200 | `{last:1798227296068, items:[]}` (немедленно) |
| `POST /hub/negotiate?negotiateVersion=1` | 200 | `{negotiateVersion:1, connectionId, connectionToken, availableTransports:[WebSockets, ServerSentEvents, LongPolling]}` |
| WS `/hub?access_token=…` (без negotiate) | — | handshake `{}`; события `presence`, `message`, `read`; кадры — в §4 |
| `POST /gifts/send` carnation classic/classic | 200 | `coins:5995`, `cost:5`, item 56, `message` kind gift |
| `POST /gifts/send` fork (legacy, без фона/стиля) | 200 | `coins:5989`, `cost:6`; случайно `sunset`+`gold`; value 7 |
| `POST /gifts/send` daisy/plate/bell/heart | 200 | items 58–61; cost = price (7/8/9/10) |
| `POST /gifts/send` legend (100000) при 5950 | 402 | «Не хватает scoins: нужно 100000» |
| `POST /gifts/send` неизвестный gift / фон / стиль / получатель | 400/400/400/404 | «Такого подарка нет» / «Неизвестный фон» / «Неизвестный стиль» / «Пользователь не найден» |
| `POST /gifts/restyle` item 56 → ocean | 200 | `cost:11`, `coins:5978`, `value:6`, `item.sellPrice:5`, `message` обновлён (ocean) |
| `POST /gifts/restyle` то же ещё раз / неизвестный фон / стиль / item | 400/400/400/404 | «Оформление не изменилось» / «Неизвестный фон» / «Неизвестный стиль» / «Подарок не найден» |
| `POST /gifts/sell` item 58 (daisy) | 200 | `{coins:5977, payout:6, commission:1, value:7}`; повтор → 404 |
| `POST /gifts/exchange` plate+bell+heart | 200 | item 62 `cake` (Редкий, price 70, value 85, sellPrice 68, ocean/neon), `coins:5950`; 2 id → 400 |
| `GET /gifts/mine` после | 200 | 3 item (62,57,56); `collection:{count:3, unique:3, value:98, byRarity:{…}}`; **без `coins`** |
| `POST /me/display-gifts` `["cake","fork"]` / `[]` / `["star"]` | 200 | `displayGifts:"🍰🍴"`, ids `"cake,fork"` / пусто / пусто (несуществующий отфильтрован) |
| `GET /groups` / `GET /channels` / `GET /bots` (после) | 200 | группы/каналы/боты удалены → `[]` |
| `POST /groups {title:"iosqa QA temp"}` | 200 | `{id:1}` |
| `GET /groups` / `GET /groups/1` | 200 | `GroupItem` (`members:1`, `lastText:null`); `GroupInfo` с owner и members |
| `POST /groups/1/messages` / `GET .../messages` / `POST .../read` | 200 | `GroupMsg` (id 1) / `[GroupMsg]` / пусто |
| `DELETE /groups/1/messages/1?all=true` | 200 | пусто |
| `POST /groups/1/leave` | 200 | пусто; затем `GET /groups/1` → 404 |
| `POST /channels` (приватный, members:[]) | 200 | `{id:2}` |
| `GET /channels` / `GET /channels/2` | 200 | `ChannelItem` (`role:"owner"`, `username:null`, `lastText:null`); `ChannelInfo` (`invite:"p0a8…"`, `comments:true`, `signatures:false`, `pinned:null`, `role:"owner"`) |
| `POST /channels/2/posts` | 200 | `ChannelPost` (`author:null`, `mine:true`, views 1) |
| `GET /channels/2/posts` | 200 | `[ChannelPost]` |
| `POST /channels/2/read` / `/view {ids:[46]}` | 200 | пусто / пусто; views осталось 1 (автор уже учтён) |
| `POST /channels/2/posts/46/react {"emoji":"👍"}` | 200 | пост с `reactions:[{emoji:"👍",count:1}]`, `myReaction:"👍"` |
| `GET /channels/2/posts/46/comments` | 200 | `[]` |
| `POST /channels/2/delete` | 200 | пусто; `GET /channels/2` → 404 |
| `GET /channels/1` (публичный, без подписки) | 200 | «Новости Sandi», `username:"sandi"`, `invite:null`, `role:null`; `pinned` — пост |
| `GET /channels/1/posts` | 200 | массив постов (`author:null`, `mine:false`, views 4); `?before=<id первого>` → `[]` |
| `GET /channels/search?q=sandi` | 200 | `[ChannelFound id:1, title:"Новости Sandi", username:"sandi", subscribers:8]` |
| `POST /bots` (ai:false, iosqa_qa_bot) | 200 | `BotFullDto` (id 2, token, `commands` start/help, `ai:false`) |
| `GET /bots` / `GET /bots/user/iosqa_qa_bot` / `GET /bot/me` (токен бота) | 200 | `[BotFullDto]` / `BotPublicDto` (`isBot:true`) / `{id:2, username, title, owner:"iosqa"}` |
| `GET /users/search?q=iosqa` при боте | 200 | `["iosqa","iosqa_qa_bot"]` |
| `GET /bots/user/iosqa` | 404 | «Бот не найден» |
| `GET /users/iosqa_qa_bot` | 200 | Profile, `avatar:"emoji:🤖:#3F48CC:#22B14C"` |
| `DELETE /bots/2` | 200 | пусто; `GET /bots/user/iosqa_qa_bot` → 404; `GET /bots` → `[]`; поиск снова `["iosqa"]` |
| `GET /messages/search?q=qa` | 200 | массив `Msg` с «qa» в тексте |

**Не проверялось (только по коду/не трогали):**
- Успешные `POST /auth/request-code`, `/auth/verify`, `/auth/login` (у `iosqa` нет пароля; почту не отправляли), `POST /auth/logout` (инвалидировал бы токен), `/me/username`, `/me/password`, `/me/avatar` в формате `emoji:...`, `/me/delete`.
- Коды ошибок 409 (тираж/имя), 402 у restyle, 429 (лимиты), 413, 502; бесконечный аккаунт (`infinite:true`), `Heirloom`/`Мифический` подарки в send/exchange, обмен с 3 подарками не одной редкости, restyle с понижением ценности и с `infinite`.
- `/groups`: создание с участниками, add/remove/title/leave владельца, AI-боты в группах; `groupMessage`/`groupMessageDeleted`/`groupChanged` по WS.
- `/channels`: join/leave/invite/`/channels/invite/{code}`, `POST` комментариев, edit/pin/delete post, `POST /channels` с участниками, публичный канал с подпиской, `channelPost*`/`channelChanged` по WS; `POST /channels/{id}/posts` не-админом (403 — по коду).
- `/bots`: `PUT`, `/bots/{id}/token`, `/bot/send`, `/bots/ai/plan`, `/bots/ai/create` (нужен `DEEPSEEK_KEY`), AI-ответы.
- `/media`: загрузка/скачивание voice/circle/photo/video/file (кроме avatar), ограничения доступа для них; лимиты 413.
- `/gifts`: 409 (тираж), `infinite`, продажа после restyle, обмен с Мифическим, restyle с `message:null`; `GET /gifts/mine` у пустого/чужого.
- `/alerts/wait` в режиме ожидания (проверен только `after=0`); Web Push (`/push/*`), звонки, истории, блокировки, жалобы, `/chats/{username}/delete`, `/users/{username}/block`, `/blocked`, `/calls`, `/reports`.
- WS-события `messageUpdated`, `messageDeleted`, `group*`, `channel*`, `call*` (проверены только `message`, `presence`, `read` на self-чате).
- Прод-API (кроме `GET /ping`); CORS; ngrok-ограничения/обрывы; поведение при 401 во время WS.

**Побочные эффекты тестов на `iosqa`:** баланс 6000 → 5950 scoins; в инвентаре остались 3 подарка (id 56 `carnation`, 57 `fork`, 62 `cake`); в чате с собой — ~14 сообщений (id 74–87); аватар сброшен в `null`; витрина очищена; бот/группа/канал удалены; токен остался валидным. Чужие аккаунты (MarkLevin и др.) не затрагивались.

---

## Приложение A. Swift Codable — шпаргалка

Ключи уже camelCase; `JSONDecoder()` без стратегий. Все `id` — `Int64`, цены/счётчики — `Int`, `bonus` — `Double`. Необязательные поля — `Optional`; пустые ответы (`200` пусто) декодируй как `Void`/игнорируй тело.

```swift
struct AuthResponse: Decodable { let token: String; let hasUsername: Bool; let expiresAt: String; let hasPassword: Bool }
struct Me: Decodable { let email: String; let username: String?; let hasPassword: Bool; let avatar: String?; let displayGifts: String; let displayGiftIds: String }
struct Profile: Decodable { let username: String; let online: Bool; let lastSeen: String?; let avatar: String?; let displayGifts: String; let displayGiftIds: String }
struct Badges: Decodable { let developers: [String]; let managers: [String]; let channels: [Int64]; let owner: String? }

struct Msg: Decodable, Identifiable {
  let id: Int64; let from: String; let to: String; let text: String
  let kind: String; let sentAt: Date; let read: Bool
}
struct ChatItem: Decodable { // из /chats
  let username: String; let lastText: String; let lastKind: String; let lastAt: String
  let unread: Int; let online: Bool; let lastSeen: String?; let lastFromMe: Bool
  let avatar: String?; let displayGifts: String; let displayGiftIds: String
  let blocked: Bool; let blockedBy: Bool; let isBot: Bool
}
struct GroupItem: Decodable { let id: Int64; let title: String; let members: Int; let lastText: String?; let lastKind: String?; let lastFrom: String?; let lastAt: String; let unread: Int }
struct GroupInfo: Decodable { let id: Int64; let title: String; let owner: String; let members: [GroupMember] }
struct GroupMember: Decodable { let username: String; let avatar: String?; let online: Bool }
struct GroupMsg: Decodable, Identifiable { let id: Int64; let groupId: Int64; let from: String; let text: String; let kind: String; let sentAt: Date }

struct ChannelItem: Decodable { let id: Int64; let title: String; let avatar: String?; let username: String?; let subscribers: Int; let lastText: String?; let lastKind: String?; let lastAt: String; let unread: Int; let role: String?; let muted: Bool }
struct ChannelInfo: Decodable { let id: Int64; let title: String; let about: String; let username: String?; let invite: String?; let avatar: String?; let comments: Bool; let signatures: Bool; let pinned: ChannelPost?; let owner: String; let subscribers: Int; let role: String?; let muted: Bool }
struct ChannelPost: Decodable, Identifiable { let id: Int64; let channelId: Int64; let author: String?; let text: String; let kind: String; let sentAt: Date; let editedAt: Date?; let views: Int; let comments: Int; let reactions: [Reaction]; let myReaction: String?; let mine: Bool }
struct Reaction: Decodable { let emoji: String; let count: Int }

struct GiftItem: Decodable, Identifiable {
  let id: Int64; let gift: String; let emoji: String; let title: String; let price: Int
  let sellPrice: Int; let num: Int; let backdrop: String; let backdropName: String
  let backdropRarity: String; let backdropFrom: String; let backdropTo: String
  let value: Int; let model: String; let rarity: String; let colorFrom: String
  let colorTo: String; let createdAt: Date; let from: String?; let pinned: Bool
  let skin: String; let skinName: String
}
struct GiftsMine: Decodable { let commission: Int; let items: [GiftItem]; let collection: Collection }
struct Collection: Decodable { let count: Int; let unique: Int; let value: Int; let byRarity: [String: Int] }
struct CoinCatalog: Decodable { let coins: Int; let infinite: Bool; let commission: Int; let gifts: [CatalogGift]; let backdrops: [Backdrop]; let backdropRarity: [BackdropRarity]; let skins: [Skin] }
struct CatalogGift: Decodable, Identifiable { let id: String; let emoji: String; let title: String; let price: Int; let rarity: String; let colorFrom: String; let colorTo: String; let model: String; let supply: Int; let issued: Int; let left: Int }
struct Backdrop: Decodable, Identifiable { let id: String; let name: String; let rarity: String; let from: String; let to: String; let pattern: String; let bonus: Double }
struct Skin: Decodable, Identifiable { let id: String; let name: String; let rarity: String; let from: String; let to: String; let pattern: String; let bonus: Double }
// BotFullDto / BotPublicDto: id, username, title, emoji, description, commands:[{cmd,desc}], welcome, prompt?, ai?, token?, createdAt?, isBot?
```

Для `Date` задай `dateDecodingStrategy = .custom` (ISO с 7 знаками; обрезать дробную часть до 3 знаков) либо оставь строки и парсь в модели. Для `Msg` event-поля совпадают с REST. Для WS-аргументов: `message` — `Msg`, `read` — `String`, `presence` — `Profile`, `messageDeleted` — `[Int64, Bool]`, `messageUpdated` — `Msg`, `groupMessage` — `GroupMsg`, `channelPost`/`channelPostUpdated` — `ChannelPost`, `channelChanged`/`groupChanged` — `Int64`, `groupMessageDeleted` — `[Int64, Int64, Bool]`, `channelPostDeleted` — `[Int64, Int64]`. `displayGifts`/`displayGiftIds` — строки; для PNG: `"gifts/\(giftId).png"` из бандла.

## Приложение B. Источники в коде
- Общее/лимиты/JSON: `Program.cs:14–61`; даты — `DateTime.UtcNow.ToString("o")` по всему файлу; `Db.NewSession` — 3712–3728; `Presence`/`ChatHub` — 4120–4274.
- Auth: 267–361; `/me` 363–374; `/me/avatar` 377–390; `/media` 393–464; `/me/username` 466–477; `/users/search` 479–486; `/users/{username}` 488–495; `/chats` 497–516.
- Сообщения/группы: 694–833, 837–1043; боты 1045–1277; `/alerts/wait` 793–808, 3949–4023.
- Подарки: каталог 1366–1601; редкости/фоны/стили 1603–1699; формулы 1700–1754; `/coins` 1768–1795; `/gifts/*` 1799–2025; `/me/display-gifts` 2121–2133; миграция 2027–2119.
- Каналы: 2939–3021; `/badges` 3134–3143; `/channels*` 3156–3547.
- DTO: 3575–3646; боты 3583–3586; подарки 3588–3597; `ChatItem` 3642; `Msg` 3643; `GroupMsg` 3625; `ChannelPost` 3615; `ChannelInfo` 3616; `GiftItemDto` 3594–3597.
- Web-логика: `webapp/app.js` — API/ошибки 41–74, аватары/бейджи 96–127, `loadChats`/сортировка 297–356, открытие чата/read 410–448, отправка 742–780, SignalR 889–959, подарки 2040–2320, restyle 2509–2531; `webapp/gifts.js` — парсер подарка 153–189, PNG 298–310, 377–390; `webapp/gifts-data.js` — редкости/фоны/скины (зеркало серверных констант).
