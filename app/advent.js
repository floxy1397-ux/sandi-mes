/* Sandi web/Android — адвент-календарь (28 декабря — 1 января).
   Классический скрипт: window.SandiAdvent. Без ES-модулей.
   Кнопка «🎄 Адвент-календарь» на экране чатов → шит с 5 дверями (28, 29, 30, 31 дек + 1 янв).
   Всё начисляет сервер: GET /advent и POST /advent/open {day}; Bearer-токен, как у api("/chats").
   Клиент только показывает ответы сервера (призы/коины/ошибки), ничего не считает сам. */
(function (g) {
  "use strict";

  var VERSION = "1.0.0";
  var SERVER = g.SANDI_SERVER || "https://entail-corned-sympathy.ngrok-free.dev";
  var EXTERNAL = /\.(netlify\.app|github\.io|pages\.dev)$/.test(location.hostname);
  var API = g.SANDI_API || (EXTERNAL ? SERVER : location.origin);
  var MONTHS = ["янв", "фев", "мар", "апр", "мая", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"];
  var DOOR_TOTAL = 5;
  var THROTTLE_MS = 4000;      // не чаще одного фонового GET /advent в 4 секунды
  var REFRESH_EVERY_MS = 60000; // как у историй: раз в минуту, пока Sandi открыт
  var SYNC_EVERY_MS = 4000;     // лёгкая проверка «вошёл/вышел» без сети

  var state = {
    active: false,
    loaded: false,
    loading: false,
    today: "",
    doors: [],
    unopened: 0,
    balance: null,
    infinite: false,
    balanceLoading: false,
    open: false,
    busy: {},        // day → true, пока POST этой двери в полёте
    result: null,    // { day, label, reward } последнего открытого приза
    error: "",       // ошибка открытия двери (показывается в шите и тостом)
    loadErr: "",     // ошибка фонового GET /advent (в UI не шумим, просто пробуем позже)
    seq: 0,          // защита от устаревших ответов GET /advent
    lastFetch: 0,
    pending: null,
    mounted: false
  };

  var lastToken = null;
  var inited = false;
  var histPushed = false;
  var histInChat = false;
  var prevFocus = null;
  var sheetObserver = null;
  var authObserver = null;
  var syncTimer = 0;
  var pollTimer = 0;
  var syncT = 0;
  var resultFocusT = 0;

  /* ======================= утилиты ======================= */
  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }
  function attr(s) { return esc(s); }
  function fmt(n) {
    n = +n;
    if (!isFinite(n)) n = 0;
    n = Math.round(n);
    try { return n.toLocaleString("ru-RU"); } catch (e) { return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, " "); }
  }
  function getToken() {
    try { return localStorage.getItem("token") || ""; } catch (e) { return ""; }
  }
  function makeErr(status, message) {
    var e = new Error(message || "Ошибка");
    e.status = status || 0;
    return e;
  }
  function toast(title, text, opts) {
    if (typeof g.toast === "function") {
      try { g.toast(title, text || "", opts || {}); return; } catch (e) {}
    }
    if (g.console && console.warn) console.warn("[advent] " + title + (text ? ": " + text : ""));
  }
  function mainEl() { return document.getElementById("main"); }
  function isLoggedInUi() {
    var m = mainEl();
    return !!getToken() && !!m && !m.classList.contains("hidden");
  }

  /* ======================= запросы к серверу ======================= */
  function errorMessage(data, status) {
    var msg = "";
    if (typeof data === "string") msg = data.trim();
    else if (data && typeof data === "object") {
      var v = data.error != null ? data.error : (data.message != null ? data.message : data.msg);
      if (typeof v === "string") msg = v.trim();
      else if (v != null) msg = String(v);
    }
    if (msg && msg.charAt(0) === "{") {
      try { var j = JSON.parse(msg); if (j && typeof j.error === "string") msg = j.error.trim(); } catch (e) {}
    }
    if (!msg) {
      if (status === 400) msg = "Некорректный запрос";
      else if (status === 401) msg = "Войдите снова";
      else if (status === 403) msg = "Нет доступа";
      else if (status === 404) msg = "Сервер не нашёл адвент-календарь";
      else if (status === 409) msg = "Эта дверь уже открыта";
      else if (status === 410) msg = "Адвент-календарь уже закрыт";
      else if (status === 429) msg = "Слишком много попыток. Подождите немного.";
      else if (status >= 500) msg = "Сервер Sandi сейчас недоступен. Попробуйте позже.";
      else msg = "Ошибка сервера (" + status + ")";
    }
    return msg.length > 300 ? msg.slice(0, 300) + "…" : msg;
  }

  function request(path, opts) {
    opts = opts || {};
    var headers = { "ngrok-skip-browser-warning": "1" };
    var tk = getToken();
    if (tk) headers.Authorization = "Bearer " + tk;
    var body = opts.body;
    if (body !== undefined) { headers["Content-Type"] = "application/json"; body = JSON.stringify(body); }
    var init = { method: opts.method || (body !== undefined ? "POST" : "GET"), headers: headers };
    if (body !== undefined) init.body = body;
    return fetch(API + path, init).catch(function () {
      throw makeErr(0, "Нет связи с сервером Sandi. Проверьте интернет.");
    }).then(function (r) {
      if (r.headers && r.headers.get("Ngrok-Error-Code")) throw makeErr(503, "Сервер Sandi сейчас не в сети. Попробуйте позже.");
      return r.text().then(function (text) {
        var data = null;
        try { data = text ? JSON.parse(text) : null; } catch (e) { data = text; }
        if (!r.ok) {
          var err = makeErr(r.status, errorMessage(data, r.status));
          err.data = data;
          throw err;
        }
        return data;
      });
    });
  }

  /* ======================= данные / состояние ======================= */
  function dayLabel(day) {
    var m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(day || ""));
    if (!m) return String(day || "");
    return (+m[3]) + " " + (MONTHS[+m[2] - 1] || "");
  }
  function labelOfDay(day) {
    for (var i = 0; i < state.doors.length; i++) if (state.doors[i].day === day) return state.doors[i].label || dayLabel(day);
    return state.result && state.result.day === day && state.result.label ? state.result.label : dayLabel(day);
  }
  function findDoor(day) {
    for (var i = 0; i < state.doors.length; i++) if (state.doors[i].day === day) return state.doors[i];
    return null;
  }
  function countAvailable() {
    var n = 0;
    for (var i = 0; i < state.doors.length; i++) if (state.doors[i].state === "available") n++;
    return n;
  }
  function normalizeDoor(d) {
    if (!d || !d.day) return null;
    var st = d.state === "opened" || d.state === "locked" ? d.state : "available";
    return { day: String(d.day), label: d.label != null ? String(d.label) : dayLabel(d.day), state: st, reward: d.reward || null };
  }
  function resetState() {
    state.seq++;
    state.loading = false;
    state.pending = null;
    state.loaded = false;
    state.active = false;
    state.today = "";
    state.doors = [];
    state.unopened = 0;
    state.balance = null;
    state.infinite = false;
    state.balanceLoading = false;
    state.busy = {};
    state.error = "";
    state.loadErr = "";
    state.result = null;
    state.lastFetch = 0;
  }

  function applyData(raw) {
    var d = raw || {};
    var active = !!d.active;
    var doors = [];
    if (active && Array.isArray(d.doors)) {
      for (var i = 0; i < d.doors.length; i++) { var nd = normalizeDoor(d.doors[i]); if (nd) doors.push(nd); }
    }
    state.active = active;
    state.loaded = true;
    state.today = d.today != null ? String(d.today) : "";
    state.doors = doors;
    var available = countAvailable();
    if (active) {
      var u = (typeof d.unopened === "number" && isFinite(d.unopened)) ? Math.floor(d.unopened) : available;
      state.unopened = Math.max(0, u);
    } else {
      state.unopened = 0;
    }
    renderButton();
    if (state.open) paint({ keepScroll: true });
  }

  function refresh(force) {
    var tk = getToken();
    if (!tk) return Promise.resolve(false);
    if (!force && state.loading) return state.pending || Promise.resolve(false);
    if (!force && state.lastFetch && Date.now() - state.lastFetch < THROTTLE_MS) return Promise.resolve(true);
    state.loading = true;
    var seq = ++state.seq;
    var p = request("/advent").then(function (raw) {
      if (seq !== state.seq || getToken() !== tk) return false;
      state.loading = false;
      state.lastFetch = Date.now();
      state.loadErr = "";
      applyData(raw);
      return true;
    }).catch(function (err) {
      if (seq !== state.seq) return false;
      state.loading = false;
      state.lastFetch = Date.now();
      if (getToken() !== tk) return false;
      if (err && err.status === 401) { onUnauthorized(); return false; }
      // Ошибку фонового GET не показываем поверх уже открытого шита: сервер всё равно
      // проверит дверь при POST. Если данных ещё нет — кнопка остаётся скрытой, повторим позже.
      state.loadErr = (err && err.message) || "Не удалось загрузить адвент-календарь";
      return false;
    });
    state.pending = p;
    return p;
  }

  function loadBalance() {
    if (state.balanceLoading) return;
    var tk = getToken();
    if (!tk) return;
    state.balanceLoading = true;
    request("/coins").then(function (c) {
      state.balanceLoading = false;
      if (getToken() !== tk) return;
      if (!c || typeof c.coins !== "number") return;
      state.balance = c.coins;
      state.infinite = !!c.infinite;
      syncCoinsUi();
      if (state.open) paint({ keepScroll: true });
    }).catch(function (err) {
      state.balanceLoading = false;
      if (err && err.status === 401 && getToken() === tk) onUnauthorized();
    });
  }

  function syncCoinsUi() {
    var p = document.getElementById("pCoins");
    if (p && state.balance != null) {
      p.innerHTML = "🎁 <span>Подарки · " + (state.infinite ? "⭐ ∞ звёзд · ∞" : esc(fmt(state.balance)) + " scoins") + "</span>";
    }
  }

  function onUnauthorized() {
    resetState();
    lastToken = "";
    renderButton();
    if (state.open) closeModal();
    try { if (typeof g.sessionExpired === "function") g.sessionExpired(); } catch (e) {}
  }

  /* ======================= кнопка на экране чатов ======================= */
  function ensureUi() {
    if (state.mounted) return true;
    var side = document.getElementById("side");
    if (!side) return false;
    var bar = document.getElementById("adventBar");
    if (!bar) {
      bar = document.createElement("div");
      bar.id = "adventBar";
      bar.className = "advent-bar hidden";
      bar.innerHTML =
        '<button type="button" class="advent-pill" id="adventPill" aria-label="🎄 Адвент-календарь" aria-haspopup="dialog">' +
          '<span class="advent-pill-ico" aria-hidden="true">🎄</span>' +
          '<span class="advent-pill-tx"><b>Адвент-календарь</b><small id="adventPillSub">До Нового года</small></span>' +
          '<span class="advent-pill-badge hidden" id="adventPillBadge"></span>' +
          '<span class="advent-pill-go" aria-hidden="true">›</span>' +
        '</button>';
      var list = side.querySelector("#list");
      if (list && list.parentNode === side) side.insertBefore(bar, list); else side.appendChild(bar);
      var pill = document.getElementById("adventPill");
      if (pill) pill.addEventListener("click", function (e) { e.preventDefault(); openModal(); });
    }
    state.mounted = true;
    return true;
  }

  function renderButton() {
    ensureUi();
    var bar = document.getElementById("adventBar");
    if (!bar) return;
    var show = !!state.active && isLoggedInUi();
    bar.classList.toggle("hidden", !show);
    if (!show) return;
    var sub = document.getElementById("adventPillSub");
    var badge = document.getElementById("adventPillBadge");
    var left = Math.max(0, Math.floor(+state.unopened || 0));
    var opened = 0;
    for (var i = 0; i < state.doors.length; i++) if (state.doors[i].state === "opened") opened++;
    var allDone = state.doors.length > 0 && opened >= state.doors.length;
    if (sub) sub.textContent = left > 0 ? ("До Нового года · осталось " + left) : (allDone ? "Все двери открыты 🎉" : "Доступные двери открыты ✨");
    if (badge) {
      if (left > 0) { badge.textContent = String(left); badge.classList.remove("hidden"); }
      else { badge.textContent = ""; badge.classList.add("hidden"); }
    }
    bar.classList.toggle("is-done", allDone);
  }

  /* ======================= разметка шита ======================= */
  function errorHtml() {
    if (!state.error) return "";
    return '<div class="adv-error" role="alert"><span class="adv-error-ico" aria-hidden="true">⚠️</span>' +
      '<span class="adv-error-tx">' + esc(state.error) + '</span>' +
      '<button type="button" class="adv-mini-x" data-adv-dismiss-error aria-label="Скрыть сообщение">✕</button></div>';
  }

  function resultHtml() {
    var r = state.result;
    if (!r) return "";
    var reward = r.reward || {};
    var isGift = reward.kind === "gift" && reward.gift;
    var isCoins = reward.kind === "coins";
    var main, note;
    if (isGift) {
      var gift = reward.gift;
      main = '<div class="adv-res-emoji" aria-hidden="true">' + esc(gift.emoji || "🎁") + '</div>' +
        '<div class="adv-res-info"><b class="adv-res-name">' + esc(gift.title || "Подарок") +
          (gift.num > 0 ? ' <span class="adv-res-num">#' + esc(gift.num) + '</span>' : "") + '</b>' +
          '<div class="adv-res-chips">' +
            (gift.rarity ? '<span class="adv-res-rar">' + esc(gift.rarity) + '</span>' : "") +
            (gift.value != null ? '<span class="adv-res-val">' + esc(fmt(gift.value)) + ' scoins</span>' : "") +
          '</div></div>';
      note = "Подарок уже в «Моих подарках» (≤400 scoins)";
    } else if (isCoins) {
      main = '<div class="adv-res-emoji" aria-hidden="true">🪙</div>' +
        '<div class="adv-res-info"><b class="adv-res-name adv-res-coins">+' + esc(fmt(reward.coins || 0)) + ' scoins</b>' +
          '<div class="adv-res-chips"><span class="adv-res-rar adv-res-rar--coins">Коины</span></div></div>';
      note = "Коины уже на балансе";
    } else {
      main = '<div class="adv-res-emoji" aria-hidden="true">🎁</div>' +
        '<div class="adv-res-info"><b class="adv-res-name">Дверь открыта</b></div>';
      note = "Приз уже у тебя";
    }
    var bal = state.balance != null ? (state.infinite ? "⭐ ∞" : esc(fmt(state.balance)) + " scoins") : "";
    return '<section class="adv-result' + (isGift ? " adv-result--gift" : " adv-result--coins") + '" role="status" aria-live="polite" tabindex="-1">' +
      '<button type="button" class="adv-mini-x adv-res-x" data-adv-dismiss aria-label="Скрыть результат">✕</button>' +
      '<div class="adv-res-kicker">✨ Тебе выпало:</div>' +
      '<div class="adv-res-main">' + main + '</div>' +
      '<p class="adv-res-note">' + esc(note) + '</p>' +
      '<div class="adv-res-foot"><span>Дверь ' + esc(r.label || dayLabel(r.day)) + ' открыта</span>' +
        (bal ? '<span class="adv-res-bal">Баланс: <b>' + bal + '</b></span>' : "") + '</div>' +
      '</section>';
  }

  function doorHtml(d) {
    var st = d.state === "opened" || d.state === "locked" ? d.state : "available";
    var isToday = !!state.today && d.day === state.today;
    var busy = !!state.busy[d.day];
    var reward = d.reward || null;
    var label = d.label || dayLabel(d.day);
    var dayNum = "—", month = "";
    var parts = String(label).trim().split(/\s+/);
    if (parts[0]) { dayNum = parts[0]; month = parts.slice(1).join(" "); }
    var iconHtml = "🎁";
    var stateHtml = '<span class="adv-door-open-tx">Открыть</span>';
    var aria = "Открыть дверь " + label;
    if (st === "opened") {
      if (reward && reward.kind === "coins") {
        iconHtml = "🪙";
        stateHtml = '<span class="adv-door-prize">+' + esc(fmt(reward.coins || 0)) + ' scoins</span>';
        aria = "Дверь " + label + " открыта: +" + fmt(reward.coins || 0) + " scoins";
      } else if (reward && reward.kind === "gift" && reward.gift) {
        iconHtml = esc(reward.gift.emoji || "🎁");
        stateHtml = '<span class="adv-door-prize">' + esc(reward.gift.title || "Подарок") + '</span>';
        aria = "Дверь " + label + " открыта: " + (reward.gift.title || "Подарок") +
          (reward.gift.rarity ? ", " + reward.gift.rarity : "");
      } else {
        stateHtml = '<span class="adv-door-prize">Открыто</span>';
        aria = "Дверь " + label + " открыта";
      }
    } else if (st === "locked") {
      iconHtml = "🔒";
      stateHtml = '<span class="adv-door-soon">скоро</span>';
      aria = "Дверь " + label + ": скоро";
    } else if (busy) {
      iconHtml = '<span class="adv-spin" aria-hidden="true"></span>';
      stateHtml = '<span class="adv-door-open-tx">Открываем…</span>';
      aria = "Открываем дверь " + label + "…";
    }
    var disabled = (st !== "available" || busy) ? " disabled" : "";
    return '<button type="button" class="adv-door adv-door--' + st + (isToday ? " is-today" : "") + (busy ? " is-busy" : "") + '"' +
      ' data-adv-day="' + attr(d.day) + '" data-adv-state="' + attr(st) + '"' + (isToday ? ' data-adv-today="1" aria-current="date"' : "") + disabled +
      ' aria-label="' + attr(aria) + '">' +
      '<span class="adv-door-head"><span class="adv-date"><b>' + esc(dayNum) + '</b><small>' + esc(month) + '</small></span></span>' +
      '<span class="adv-door-ico' + (st === "opened" ? " is-prize" : "") + '" aria-hidden="true">' + iconHtml + '</span>' +
      '<span class="adv-door-state">' + stateHtml + '</span>' +
      (isToday ? '<em class="adv-today">Сегодня</em>' : "") +
      '</button>';
  }

  function modalHtml() {
    var active = !!state.active;
    var opened = 0, available = 0;
    var todayDoor = null;
    for (var i = 0; i < state.doors.length; i++) {
      var d = state.doors[i];
      if (d.state === "opened") opened++;
      else if (d.state === "available") available++;
      if (state.today && d.day === state.today) todayDoor = d;
    }
    var allDone = state.doors.length > 0 && opened >= state.doors.length;
    var chips = [];
    if (active) {
      chips.push('<span class="adv-chip">Открыто <b>' + opened + '</b> из ' + DOOR_TOTAL + '</span>');
      if (available > 0) chips.push('<span class="adv-chip adv-chip--hot">Осталось открыть <b>' + available + '</b></span>');
      else if (allDone) chips.push('<span class="adv-chip adv-chip--done">Все двери открыты 🎉</span>');
      else chips.push('<span class="adv-chip adv-chip--done">Доступные двери открыты ✨</span>');
      if (todayDoor && todayDoor.label) chips.push('<span class="adv-chip">Сегодня · <b>' + esc(todayDoor.label) + '</b></span>');
    }
    if (state.balance != null || state.infinite) {
      chips.push('<span class="adv-chip adv-chip--bal">Баланс: <b>' + (state.infinite ? "⭐ ∞" : esc(fmt(state.balance || 0)) + " scoins") + '</b></span>');
    }

    var body;
    if (!active) {
      body = errorHtml() +
        '<div class="adv-closed"><div class="adv-closed-ico" aria-hidden="true">❄️</div>' +
          '<b>Окно адвент-календаря закрыто</b>' +
          '<p>Он работает с 28 декабря по 1 января включительно. Увидимся в следующем декабре!</p>' +
        '</div>' +
        '<button type="button" class="adv-close" data-adv-close>Закрыть</button>';
    } else {
      var doorsHtml = "";
      for (var k = 0; k < state.doors.length; k++) doorsHtml += doorHtml(state.doors[k]);
      if (!doorsHtml) doorsHtml = '<p class="adv-loading">Загружаем двери…</p>';
      body = errorHtml() + resultHtml() +
        '<div class="adv-doors" role="list">' + doorsHtml + '</div>' +
        '<p class="adv-note">Каждая дверь открывается один раз. Пропущенные дни можно открыть до 1 января включительно. Внутри — подарок ценностью до 400 scoins или коины 20–100.</p>' +
        '<button type="button" class="adv-close" data-adv-close>Закрыть</button>';
    }

    return '<div class="adv" id="advRoot" role="dialog" aria-modal="true" aria-labelledby="advTitle" aria-describedby="advSub">' +
      '<div class="adv-head">' +
        '<span class="adv-emblem" aria-hidden="true">🎄</span>' +
        '<div class="adv-head-t">' +
          '<h3 id="advTitle">Адвент-календарь</h3>' +
          '<p id="advSub"><b>До Нового года</b><span>Открывай двери 28–31 декабря и 1 января</span></p>' +
        '</div>' +
        '<button type="button" class="adv-x" data-adv-close aria-label="Закрыть адвент-календарь">✕</button>' +
      '</div>' +
      (chips.length ? '<div class="adv-meta">' + chips.join("") + '</div>' : "") +
      body +
      '</div>';
  }

  function paint(opts) {
    var sheet = document.getElementById("sheet");
    if (!sheet || !state.open) return;
    var keep = !!(opts && opts.keepScroll);
    var top = keep ? sheet.scrollTop : 0;
    sheet.innerHTML = modalHtml();
    try { sheet.scrollTop = top; } catch (e) {}
  }

  function focusResult() {
    clearTimeout(resultFocusT);
    resultFocusT = setTimeout(function () {
      if (!state.open) return;
      var el = document.querySelector("#advRoot .adv-result");
      if (el) { try { el.focus({ preventScroll: true }); } catch (e) {} }
    }, 40);
  }

  /* ======================= история / «Назад» ======================= */
  function pushHistory() {
    histInChat = document.body.classList.contains("in-chat");
    histPushed = false;
    try {
      if (!(history.state && history.state.sandiAdvent)) {
        history.pushState({ sandiAdvent: true }, "");
        histPushed = true;
      }
    } catch (e) { histPushed = false; }
  }
  // Закрытие по «Назад» обрабатывает app.js (popstate → closeSheet). Здесь только убираем
  // нашу запись истории, если шит закрыли кнопкой/фоном/Esc (иначе «Назад» тратился бы впустую).
  function releaseHistory(replaced) {
    if (!histPushed) return;
    histPushed = false;
    if (replaced || histInChat) return;
    var st = null;
    try { st = history.state; } catch (e) {}
    if (st && st.sandiAdvent) { try { history.back(); } catch (e) {} }
  }

  /* ======================= открытие / закрытие шита ======================= */
  function watchSheet() {
    unwatchSheet();
    var sheet = document.getElementById("sheet");
    if (!sheet || typeof MutationObserver === "undefined") return;
    sheetObserver = new MutationObserver(function () {
      if (!state.open) return;
      var root = document.getElementById("advRoot");
      var s = document.getElementById("sheet");
      if (root && s && s.contains(root)) return; // это наша же перерисовка (paint)
      // #sheet очистили (closeSheet/«Назад»/фон/свайп) или заменили другим шитом
      handleSheetGone(!!(s && s.firstChild));
    });
    sheetObserver.observe(sheet, { childList: true });
  }
  function unwatchSheet() {
    if (sheetObserver) { try { sheetObserver.disconnect(); } catch (e) {} sheetObserver = null; }
  }

  function handleSheetGone(replaced) {
    if (!state.open) return;
    state.open = false;
    unwatchSheet();
    removeDocListeners();
    clearTimeout(resultFocusT);
    var sheet = document.getElementById("sheet");
    var wrap = document.getElementById("sheetWrap");
    if (sheet) { sheet.classList.remove("adv-sheet"); }
    if (wrap) { wrap.classList.remove("adv-wrap"); }
    state.error = "";
    state.result = null;
    releaseHistory(!!replaced);
    renderButton();
    if (!replaced && prevFocus && prevFocus.isConnected && prevFocus.focus) {
      try { prevFocus.focus({ preventScroll: true }); } catch (e) {}
    }
    prevFocus = null;
  }

  function closeModal() {
    if (!state.open) return;
    var closed = false;
    if (typeof g.closeSheet === "function") {
      try { closed = !!g.closeSheet(); } catch (e) {}
    }
    if (!closed) handleSheetGone(false);
    // если closeSheet() вернул true — handleSheetGone вызовет наблюдатель за #sheet
  }

  function openModal() {
    if (state.open) return;
    if (!getToken()) return;
    if (!state.active) { refresh(true); return; }
    if (typeof g.openSheet !== "function") return;
    prevFocus = document.activeElement;
    state.open = true;
    state.error = "";
    state.result = null;
    var html = modalHtml();
    var sheet = document.getElementById("sheet");
    var wrap = document.getElementById("sheetWrap");
    try { g.openSheet(html); } catch (e) {
      state.open = false;
      prevFocus = null;
      return;
    }
    if (sheet) {
      sheet.classList.add("adv-sheet");
      try { sheet.scrollTop = 0; } catch (e) {}
    }
    if (wrap) wrap.classList.add("adv-wrap");
    watchSheet();
    addDocListeners();
    pushHistory();
    var fx = document.querySelector("#advRoot .adv-x");
    if (fx) { try { fx.focus({ preventScroll: true }); } catch (e) {} }
    loadBalance();
    refresh(true);
  }

  /* ======================= события внутри шита ======================= */
  function onDocClick(e) {
    if (!state.open || !e.target || !e.target.closest) return;
    if (e.target.closest("[data-adv-close]")) {
      e.preventDefault(); e.stopPropagation(); closeModal(); return;
    }
    if (e.target.closest("[data-adv-dismiss]")) {
      e.preventDefault(); e.stopPropagation(); dismissResult(); return;
    }
    if (e.target.closest("[data-adv-dismiss-error]")) {
      e.preventDefault(); e.stopPropagation(); state.error = ""; paint({ keepScroll: true }); return;
    }
    if (e.target.closest("[data-adv-retry]")) {
      e.preventDefault(); e.stopPropagation(); state.error = ""; paint({ keepScroll: true }); refresh(true); return;
    }
    var door = e.target.closest("[data-adv-day]");
    if (door) {
      // Занятую/будущую дверь не открываем даже если кто-то снял disabled.
      tryOpen(door.getAttribute("data-adv-day") || "");
    }
  }

  function onDocKey(e) {
    if (!state.open) return;
    if (e.key === "Escape" || e.key === "Esc") {
      if (g.GiftsUI && typeof g.GiftsUI.isViewerOpen === "function" && g.GiftsUI.isViewerOpen()) return;
      e.preventDefault(); e.stopPropagation();
      closeModal();
    }
  }

  function addDocListeners() {
    document.addEventListener("click", onDocClick, true);
    document.addEventListener("keydown", onDocKey, true);
  }
  function removeDocListeners() {
    document.removeEventListener("click", onDocClick, true);
    document.removeEventListener("keydown", onDocKey, true);
  }

  function dismissResult() {
    if (!state.open) return;
    state.result = null;
    paint();
    var d = document.querySelector('#advRoot [data-adv-state="available"]:not([disabled])');
    if (d) { try { d.focus({ preventScroll: true }); } catch (e) {} }
  }

  /* ======================= открытие двери ======================= */
  function tryOpen(day) {
    day = String(day || "");
    if (!state.open || !state.active) return;
    if (!day || state.busy[day]) return;
    var door = findDoor(day);
    if (!door || door.state !== "available") return; // уже открыта / ещё закрыта — нельзя
    var tk = getToken();
    if (!tk) { onUnauthorized(); return; }
    state.busy[day] = true;
    state.error = "";
    paint({ keepScroll: true });
    request("/advent/open", { method: "POST", body: { day: day } }).then(function (raw) {
      if (getToken() !== tk) { delete state.busy[day]; return; }
      delete state.busy[day];
      if (!raw || raw.ok !== true) {
        handleOpenError(day, makeErr(500, (raw && (raw.error || raw.message)) || "Не удалось открыть дверь"));
        return;
      }
      handleOpenSuccess(day, raw);
    }).catch(function (err) {
      delete state.busy[day];
      if (getToken() !== tk) return;
      handleOpenError(day, err);
    });
  }

  function rewardText(reward) {
    if (!reward) return "Приз уже у тебя";
    if (reward.kind === "coins") return "+" + fmt(reward.coins || 0) + " scoins";
    if (reward.kind === "gift" && reward.gift) {
      return "«" + (reward.gift.title || "Подарок") + "»" + (reward.gift.rarity ? " · " + reward.gift.rarity : "");
    }
    return "Приз уже у тебя";
  }

  function handleOpenSuccess(day, raw) {
    var reward = raw && raw.reward ? raw.reward : null;
    var door = findDoor(day);
    if (door) { door.state = "opened"; door.reward = reward; }
    state.unopened = countAvailable();
    if (raw && typeof raw.coins === "number") {
      state.balance = raw.coins;
      state.infinite = !!raw.infinite;
      syncCoinsUi();
    }
    state.error = "";
    state.result = { day: day, label: labelOfDay(day), reward: reward };
    if (state.open) {
      paint();
      focusResult();
    } else {
      // шит закрыли, пока запрос был в полёте, — приз всё равно начислен сервером
      toast("Дверь " + labelOfDay(day) + " открыта", rewardText(reward), { ms: 4500 });
    }
    renderButton();
    refresh(true); // сверяем двери и баланс с сервером (локально уже обновили)
  }

  function handleOpenError(day, err) {
    var status = err && err.status;
    var msg = (err && err.message) || "Не удалось открыть дверь";
    if (status === 401) { onUnauthorized(); return; }
    state.error = msg;
    state.result = null; // старый «Тебе выпало» поверх ошибки только путал бы
    if (state.open) paint(); // показываем ошибку сверху
    toast("Не получилось открыть дверь", msg, { err: true, ms: 5000 });
    // 409 — уже открыта (например, с другого устройства), 410 — окно закрылось,
    // 400 — дверь ещё закрыта/неверный день: подтягиваем актуальное состояние с сервера.
    if (status === 409 || status === 410 || status === 400) refresh(true);
  }

  /* ======================= авторизация / фоновое обновление ======================= */
  function scheduleSync() {
    clearTimeout(syncT);
    syncT = setTimeout(syncAuth, 70);
  }

  function syncAuth() {
    ensureUi();
    var tk = getToken();
    if (!tk) {
      if (lastToken !== "" || state.active || state.loaded || state.open) {
        lastToken = "";
        resetState();
        if (state.open) closeModal();
      }
      renderButton();
      return;
    }
    if (!isLoggedInUi()) {
      // Экран входа / выход: кнопку не показываем, открытый шит закрываем.
      if (state.open) closeModal();
      renderButton();
      return;
    }
    if (tk !== lastToken) {
      lastToken = tk;
      resetState();
      renderButton();
      refresh(true);
      return;
    }
    if (!state.loaded) {
      if (!state.loading && Date.now() - state.lastFetch > 15000) refresh(true);
      renderButton();
      return;
    }
    renderButton();
  }

  function maybeRefresh() {
    if (document.visibilityState === "hidden" || document.hidden) return;
    if (!getToken() || !isLoggedInUi()) return;
    refresh(false);
  }

  /* ======================= запуск ======================= */
  function init() {
    if (inited) return;
    inited = true;
    ensureUi();
    var main = mainEl();
    if (main && typeof MutationObserver !== "undefined") {
      authObserver = new MutationObserver(function () { scheduleSync(); });
      try { authObserver.observe(main, { attributes: true, attributeFilter: ["class"] }); } catch (e) {}
    }
    document.addEventListener("visibilitychange", function () {
      if (document.visibilityState === "hidden") return;
      syncAuth();
      maybeRefresh();
    });
    g.addEventListener("focus", function () { syncAuth(); maybeRefresh(); });
    syncTimer = g.setInterval(function () { if (!document.hidden) syncAuth(); }, SYNC_EVERY_MS);
    pollTimer = g.setInterval(function () { if (!document.hidden) maybeRefresh(); }, REFRESH_EVERY_MS);
    syncAuth();
  }

  g.SandiAdvent = {
    version: VERSION,
    open: openModal,
    close: closeModal,
    refresh: function () { return refresh(true); },
    isOpen: function () { return !!state.open; },
    isActive: function () { return !!state.active; },
    getState: function () {
      return {
        active: state.active, loaded: state.loaded, today: state.today, unopened: state.unopened,
        balance: state.balance, infinite: state.infinite,
        doors: state.doors.map(function (d) { return { day: d.day, label: d.label, state: d.state, reward: d.reward }; })
      };
    }
  };

  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init);
  else init();
})(window);
