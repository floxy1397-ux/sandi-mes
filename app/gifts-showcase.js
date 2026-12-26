/* Sandi 2.6 — меню закреплённых подарков «у ника» (как в Telegram).
   Классический скрипт: window.GiftShowcase. Открывается по клику на мини-подарок
   в профиле / информации / шапке / списке чатов (см. app.js и data-showcase-gift в gifts.js).
   Крупный подарок витрины со скином и фоном, свайп/стрелки между закреплёнными (до 5),
   точки-индикаторы, «3D-просмотр» (существующий gifts-viewer.js с тем же скином/фоном) и «Закрыть».
   Оверлей лежит поверх шита профиля/информации: закрытие возвращает к нему. */
(function (g) {
  "use strict";

  var MAX_SHOWCASE = 5;
  var state = null;
  var closeTimer = 0;

  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) {
      return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c];
    });
  }
  function attr(s) { return esc(s); }
  function token(v, dflt) {
    var s = String(v == null ? "" : v).trim().toLowerCase().replace(/[^a-z0-9_-]/g, "");
    return s || dflt;
  }
  function emojiChars(s) {
    s = String(s == null ? "" : s).trim();
    if (!s) return [];
    try { return Array.from(s); } catch (e) { return s.split(""); }
  }

  /* ---------------- данные: displayGiftIds + displayGifts + displayGiftItems ---------------- */
  // src: { ids, emojis, items } — как в /me, /users/{name}, /chats. items: [{gift, skin, backdrop}].
  // Возвращает массив записей витрины; пустой массив = закреплённых подарков нет.
  function entries(src) {
    src = src || {};
    var ids = Array.isArray(src.ids) ? src.ids.slice() : String(src.ids == null ? "" : src.ids).split(",");
    ids = ids.map(function (x) { return String(x == null ? "" : x).trim(); }).filter(Boolean).slice(0, MAX_SHOWCASE);
    if (!ids.length) return [];
    var emojis = emojiChars(src.emojis);
    var meta = Object.create(null);
    (Array.isArray(src.items) ? src.items : []).forEach(function (x) {
      if (!x) return;
      var gid = String(x.gift != null ? x.gift : (x.giftId != null ? x.giftId : (x.id || ""))).trim().toLowerCase();
      if (gid) meta[gid] = x;
    });
    var U = g.GiftsUI;
    return ids.map(function (id, i) {
      var m = meta[String(id).toLowerCase()] || {};
      var cat = (U && U.giftById ? U.giftById(id) : null) || {};
      var price = +(m.price != null ? m.price : cat.price) || 0;
      var emoji = m.emoji || cat.emoji || emojis[i] || "🎁";
      var title = m.title || cat.title || emoji || id;
      var rarity = m.rarity || cat.rarity || (U && U.rarityOf ? U.rarityOf(price).name : "Обычный");
      var skin = token(m.skin != null ? m.skin : (m.skinId != null ? m.skinId : "classic"), "classic");
      var backdrop = token(m.backdrop != null ? m.backdrop : (m.backdropId != null ? m.backdropId : "classic"), "classic");
      var num = Math.max(0, Math.floor(+(m.num != null ? m.num : (cat.num != null ? cat.num : 0)) || 0));
      var model = String(m.model || cat.model || id);
      var raw = {
        giftId: id, model: model, emoji: emoji, title: title, price: price, rarity: rarity,
        backdrop: backdrop, skin: skin, num: num,
        supply: m.supply != null ? m.supply : cat.supply,
        issued: m.issued != null ? m.issued : cat.issued,
        left: m.left != null ? m.left : cat.left,
        itemId: m.itemId != null ? m.itemId : null,
        value: m.value != null ? m.value : null,
        sellPrice: m.sellPrice != null ? m.sellPrice : null,
        from: m.from || "", createdAt: m.createdAt || ""
      };
      // normalizeGift сам подставит цвета/названия фона и скина, ценность и модель.
      var gift = U && U.normalizeGift ? U.normalizeGift(raw) : raw;
      return {
        id: id + "#" + i, giftId: id, model: gift.model || model,
        title: gift.title || title, emoji: gift.emoji || emoji,
        rarity: gift.rarity || rarity, price: price, num: gift.num || 0,
        skin: gift.skin || "classic", backdrop: gift.backdrop || "classic",
        skinName: gift.skinName || "Классика", backdropName: gift.backdropName || "Классика",
        backdropRarityText: gift.backdropRarityText || "", gift: gift
      };
    });
  }

  /* ---------------- разметка ---------------- */
  function pageStyle(entry) {
    var x = entry.gift || {};
    return "--gfrom:" + attr(x.bfrom || "#3F48CC") + ";--gto:" + attr(x.bto || "#22B14C") +
      ";--rfrom:" + attr(x.rfrom || "#6B7280") + ";--rto:" + attr(x.rto || "#9CA3AF") +
      ";--rglow:" + attr(x.rglow || "rgba(148,163,184,.55)") +
      ";--sfrom:" + attr(x.sfrom || "#94A3B8") + ";--sto:" + attr(x.sto || "#E2E8F0") +
      ";--sglow:" + attr(x.sglow || "rgba(148,163,184,.5)");
  }

  function pageHtml(entry, i, total) {
    var x = entry.gift || {};
    var pat = token(x.pattern, "glow");
    var num = entry.num > 0
      ? '<span class="gshow-num" title="Номер экземпляра">#' + entry.num + '</span>'
      : "";
    var rar = '<span class="gv-chip gv-rar" style="--rfrom:' + attr(x.rfrom) + ';--rto:' + attr(x.rto) + '"><i></i>' + esc(entry.rarity) + '</span>';
    var bd = '<span class="gv-chip gv-bd" title="Фон: ' + attr(entry.backdropName) + '"><i class="gv-dot" style="--c1:' + attr(x.bfrom) + ';--c2:' + attr(x.bto) + '"></i>' + esc(entry.backdropName) + '</span>';
    var sk = '<span class="gv-chip gv-skin" style="--sfrom:' + attr(x.sfrom) + ';--sto:' + attr(x.sto) + '" title="Скин: ' + attr(entry.skinName) + '"><i class="gv-dot" style="--c1:' + attr(x.sfrom) + ';--c2:' + attr(x.sto) + '"></i>' + esc(entry.skinName || "Классика") + '</span>';
    return '<div class="gshow-page pat-' + attr(pat) + '" data-gshow-page="' + i + '" style="' + pageStyle(entry) + '" role="group" aria-roledescription="слайд" aria-label="' + attr((i + 1) + " из " + total + ": " + entry.title) + '">' +
      '<div class="gshow-hero">' +
        '<span class="gshow-aura" aria-hidden="true"></span>' +
        '<span class="gshow-ring" aria-hidden="true"></span>' +
        '<img class="gshow-art-img" alt="" draggable="false" decoding="async" data-gshow-art="' + i + '">' +
        '<span class="gshow-emoji" aria-hidden="true">' + esc(entry.emoji) + '</span>' +
        '<span class="gshow-shine" aria-hidden="true"></span>' +
      '</div>' +
      '<div class="gshow-info">' +
        '<div class="gshow-title-row"><h4>' + esc(entry.title) + '</h4>' + num + '</div>' +
        '<div class="gshow-chips">' + rar + bd + sk + '</div>' +
        '<p class="gshow-sub">Скин: <b>' + esc(entry.skinName || "Классика") + '</b> · Фон: <b>' + esc(entry.backdropName || "Классика") + '</b></p>' +
      '</div>' +
    '</div>';
  }

  function buildHtml(list, index, owner) {
    var n = list.length;
    var ownerTxt = owner ? "@" + esc(owner) : "Закреплённые подарки";
    var pages = list.map(function (e, i) { return pageHtml(e, i, n); }).join("");
    var dots = list.map(function (e, i) {
      var on = i === index;
      return '<button type="button" class="gshow-dot' + (on ? " on" : "") + '" data-gshow-dot="' + i + '" aria-label="' + attr("Показать подарок " + (i + 1) + ": " + e.title) + '"' + (on ? ' aria-current="true"' : "") + '></button>';
    }).join("");
    var arrows = n > 1
      ? '<button type="button" class="gshow-arrow gshow-arrow--prev" data-gshow-prev aria-label="Предыдущий подарок"' + (index <= 0 ? " disabled" : "") + '>‹</button>' +
        '<button type="button" class="gshow-arrow gshow-arrow--next" data-gshow-next aria-label="Следующий подарок"' + (index >= n - 1 ? " disabled" : "") + '>›</button>'
      : "";
    var hint = n > 1
      ? "Листайте вбок или стрелками — здесь все закреплённые подарки."
      : "«3D-просмотр» покажет подарок со всех сторон.";
    return '<div class="gshow-scrim" data-gshow-close></div>' +
      '<div class="gshow-card" role="document">' +
        '<div class="gshow-head">' +
          '<div class="gshow-head-t"><h3>Подарки у ника</h3><small>' + ownerTxt + '</small></div>' +
          '<span class="gshow-count" id="gshowCount">' + (index + 1) + ' / ' + n + '</span>' +
          '<button type="button" class="gshow-x" data-gshow-close aria-label="Закрыть витрину">✕</button>' +
        '</div>' +
        '<div class="gshow-stage" id="gshowStage">' +
          '<div class="gshow-track" id="gshowTrack" style="transform:translateX(-' + (index * 100) + '%)">' + pages + '</div>' +
          arrows +
        '</div>' +
        '<div class="gshow-dots">' + dots + '</div>' +
        '<div class="gshow-actions">' +
          '<button type="button" class="gshow-3d" data-gshow-3d><span class="gshow-3d-ico" aria-hidden="true">◆</span>3D-просмотр</button>' +
          '<button type="button" class="gshow-close" data-gshow-close>Закрыть</button>' +
        '</div>' +
        '<p class="gshow-hint">' + hint + '</p>' +
      '</div>';
  }

  /* ---------------- картинка подарка: PNG + 2D-скин через GiftSkin ---------------- */
  function paintArt(entry, img, page) {
    var base = "gifts/" + encodeURIComponent(entry.model || entry.giftId) + ".png";
    img.addEventListener("error", function () { page.classList.add("imgerr"); });
    img.addEventListener("load", function () { page.classList.remove("imgerr"); });
    img.src = base;
    var GS = g.GiftSkin;
    if (!GS || typeof GS.imageAsync !== "function" || entry.skin === "classic") return;
    // Крупный размер 448: скин рисуется в том же качестве, что и для 3D-фолбэка.
    try {
      GS.imageAsync(entry.giftId, entry.skin, entry.backdrop || "classic", 448).then(function (url) {
        if (!url || !img.isConnected || !state) return;
        if (img.getAttribute("src") !== url) img.src = url;
        if (img.complete && img.naturalWidth > 0) page.classList.remove("imgerr");
      }).catch(function () {});
    } catch (e) { /* остаётся базовый PNG */ }
  }

  /* ---------------- позиция карусели ---------------- */
  function sync(st, animate) {
    if (!st || !st.el) return;
    var i = st.index, n = st.entries.length;
    if (st.track) {
      st.track.style.transition = animate ? "" : "none";
      st.track.style.transform = "translateX(-" + (i * 100) + "%)";
    }
    if (st.count) st.count.textContent = (i + 1) + " / " + n;
    st.el.querySelectorAll("[data-gshow-page]").forEach(function (p, idx) {
      p.classList.toggle("on", idx === i);
      p.setAttribute("aria-hidden", idx === i ? "false" : "true");
    });
    st.el.querySelectorAll("[data-gshow-dot]").forEach(function (d, idx) {
      var on = idx === i;
      d.classList.toggle("on", on);
      if (on) d.setAttribute("aria-current", "true"); else d.removeAttribute("aria-current");
    });
    var prev = st.el.querySelector("[data-gshow-prev]"); if (prev) prev.disabled = i <= 0;
    var next = st.el.querySelector("[data-gshow-next]"); if (next) next.disabled = i >= n - 1;
  }

  function go(i) {
    var st = state; if (!st) return;
    var n = st.entries.length;
    i = Math.max(0, Math.min(n - 1, i));
    if (i === st.index) { sync(st, true); return; }
    st.index = i;
    sync(st, true);
  }

  /* ---------------- 3D-просмотр ---------------- */
  function open3d(st) {
    var entry = st && st.entries[st.index];
    if (!entry) return;
    function fail(err) {
      var msg = (err && err.message) || "Попробуйте ещё раз";
      try {
        if (typeof g.toast === "function") g.toast("Не удалось открыть 3D-просмотр", msg, { err: true });
        else if (g.console && console.warn) console.warn("[gift-showcase] 3D:", err);
      } catch (e) {}
    }
    try {
      if (st.on3d) { Promise.resolve(st.on3d(entry)).catch(fail); return; }
      if (!g.GiftsUI || typeof g.GiftsUI.openViewer !== "function") throw new Error("3D-просмотр недоступен");
      // gift уже нормализован (скин/фон/номер/ценность): 3D откроется в том же оформлении.
      Promise.resolve(g.GiftsUI.openViewer(entry.gift, {
        context: "chat",
        actions: [{ id: "close", label: "Закрыть", kind: "ghost", close: true }]
      })).catch(fail);
    } catch (e) { fail(e); }
  }

  /* ---------------- события оверлея ---------------- */
  function onOverlayClick(e, st) {
    var t = e.target;
    if (!t || !t.closest) return;
    if (t.closest("[data-gshow-close]")) { close(); return; }
    if (t.closest("[data-gshow-prev]")) { go(st.index - 1); return; }
    if (t.closest("[data-gshow-next]")) { go(st.index + 1); return; }
    var dot = t.closest("[data-gshow-dot]");
    if (dot) { go(+dot.getAttribute("data-gshow-dot")); return; }
    if (t.closest("[data-gshow-3d]")) { open3d(st); return; }
  }

  function bindSwipe(st) {
    var stage = st.stage;
    if (!stage) return;
    function down(e) {
      if (st.pointerId != null) return;
      if (e.pointerType === "mouse" && e.button !== 0) return;
      if (e.target && e.target.closest && e.target.closest("button")) return;
      if (st.entries.length < 2) return;
      st.pointerId = e.pointerId;
      st.startX = e.clientX; st.startY = e.clientY;
      st.dx = 0; st.dy = 0; st.dragging = false;
      try { stage.setPointerCapture(e.pointerId); } catch (e2) {}
    }
    function move(e) {
      if (st.pointerId !== e.pointerId) return;
      var dx = e.clientX - st.startX, dy = e.clientY - st.startY;
      st.dx = dx; st.dy = dy;
      if (!st.dragging) {
        if (Math.abs(dx) > Math.abs(dy) + 4 && Math.abs(dx) > 8) {
          st.dragging = true;
          if (st.track) st.track.style.transition = "none";
        } else {
          return; // вертикаль — не мешаем (карточка может прокручиваться)
        }
      }
      if (e.cancelable) e.preventDefault();
      var edge = (st.index <= 0 && dx > 0) || (st.index >= st.entries.length - 1 && dx < 0);
      var d = edge ? dx * 0.32 : dx;
      if (st.track) st.track.style.transform = "translateX(calc(" + (-st.index * 100) + "% + " + d + "px))";
    }
    function up(e) {
      if (st.pointerId !== e.pointerId) return;
      var wasDrag = st.dragging, dx = st.dx;
      st.pointerId = null; st.dragging = false; st.dx = 0; st.dy = 0;
      try { stage.releasePointerCapture(e.pointerId); } catch (e2) {}
      if (st.track) st.track.style.transition = "";
      if (wasDrag && Math.abs(dx) > 44) {
        if (dx < 0) go(st.index + 1); else go(st.index - 1);
      } else if (wasDrag) {
        sync(st, true);
      }
    }
    stage.addEventListener("pointerdown", down);
    stage.addEventListener("pointermove", move, { passive: false });
    stage.addEventListener("pointerup", up);
    stage.addEventListener("pointercancel", up);
    st.pointerHandlers = { down: down, move: move, up: up };
  }

  function onKey(e, st) {
    if (!state || state !== st) return;
    if (e.key === "Escape") {
      // Сначала пусть закроется 3D-просмотр (он лежит поверх витрины).
      if (g.GiftsUI && g.GiftsUI.isViewerOpen && g.GiftsUI.isViewerOpen()) return;
      e.preventDefault();
      close();
      return;
    }
    if (e.key === "ArrowLeft") { e.preventDefault(); go(st.index - 1); return; }
    if (e.key === "ArrowRight") { e.preventDefault(); go(st.index + 1); return; }
    if (e.key === "Tab") {
      var f = Array.prototype.slice.call(st.el.querySelectorAll('button:not([disabled]), [href], [tabindex]:not([tabindex="-1"])'))
        .filter(function (x) { return x.offsetParent !== null; });
      if (!f.length) return;
      var first = f[0], last = f[f.length - 1], active = document.activeElement;
      if (e.shiftKey && (active === first || !st.el.contains(active))) { e.preventDefault(); last.focus(); }
      else if (!e.shiftKey && (active === last || !st.el.contains(active))) { e.preventDefault(); first.focus(); }
    }
  }

  /* ---------------- открыть / закрыть ---------------- */
  function open(opts) {
    opts = opts || {};
    var list = Array.isArray(opts.entries) ? opts.entries.filter(Boolean) : [];
    if (!list.length) return false; // нет закреплённых — ничего не открываем
    var n = list.length;
    var idx = Math.max(0, Math.min(n - 1, Math.floor(+(opts.index || 0)) || 0));
    if (state) close(true);
    clearTimeout(closeTimer);
    var old = document.getElementById("gshow");
    if (old) { try { old.remove(); } catch (e) {} }
    var prevFocus = document.activeElement;
    var node = document.createElement("div");
    node.className = "gshow";
    node.id = "gshow";
    node.tabIndex = -1;
    node.setAttribute("role", "dialog");
    node.setAttribute("aria-modal", "true");
    node.setAttribute("aria-label", "Подарки у ника" + (opts.owner ? ": @" + opts.owner : ""));
    node.innerHTML = buildHtml(list, idx, opts.owner || "");
    document.body.appendChild(node);
    document.documentElement.classList.add("gshow-open");
    var st = {
      entries: list, index: idx, owner: opts.owner || "", el: node,
      track: node.querySelector("#gshowTrack"), stage: node.querySelector("#gshowStage"),
      count: node.querySelector("#gshowCount"), prevFocus: prevFocus,
      on3d: typeof opts.on3d === "function" ? opts.on3d : null,
      onClose: typeof opts.onClose === "function" ? opts.onClose : null,
      pointerId: null, startX: 0, startY: 0, dx: 0, dy: 0, dragging: false,
      keyHandler: null, clickHandler: null, pointerHandlers: null
    };
    state = st;
    list.forEach(function (entry, i) {
      var page = node.querySelector('[data-gshow-page="' + i + '"]');
      var img = node.querySelector('[data-gshow-art="' + i + '"]');
      if (page && img) paintArt(entry, img, page);
    });
    st.clickHandler = function (e) { onOverlayClick(e, st); };
    node.addEventListener("click", st.clickHandler);
    bindSwipe(st);
    st.keyHandler = function (e) { onKey(e, st); };
    document.addEventListener("keydown", st.keyHandler);
    sync(st, false);
    try { var x = node.querySelector(".gshow-x") || node; x.focus({ preventScroll: true }); } catch (e) {}
    return true;
  }

  function close(immediate) {
    var st = state;
    if (!st) return false;
    state = null;
    clearTimeout(closeTimer);
    var node = st.el;
    try { if (st.keyHandler) document.removeEventListener("keydown", st.keyHandler); } catch (e) {}
    try { if (st.clickHandler) node.removeEventListener("click", st.clickHandler); } catch (e) {}
    try {
      if (st.pointerHandlers && st.stage) {
        st.stage.removeEventListener("pointerdown", st.pointerHandlers.down);
        st.stage.removeEventListener("pointermove", st.pointerHandlers.move);
        st.stage.removeEventListener("pointerup", st.pointerHandlers.up);
        st.stage.removeEventListener("pointercancel", st.pointerHandlers.up);
      }
    } catch (e) {}
    document.documentElement.classList.remove("gshow-open");
    try { if (st.prevFocus && st.prevFocus.isConnected && st.prevFocus.focus) st.prevFocus.focus({ preventScroll: true }); } catch (e) {}
    if (typeof st.onClose === "function") { try { st.onClose(); } catch (e) {} }
    if (immediate || !node) {
      try { if (node) node.remove(); } catch (e) {}
      return true;
    }
    node.classList.add("closing");
    closeTimer = setTimeout(function () { try { node.remove(); } catch (e) {} }, 170);
    return true;
  }

  // Кнопка «Назад» (popstate в app.js): сначала закрываем 3D-просмотр, затем витрину.
  // true = событие обработано, шит профиля/информации под витриной остаётся открытым.
  function handleBack() {
    if (!state) return false;
    if (g.GiftsUI && g.GiftsUI.isViewerOpen && g.GiftsUI.isViewerOpen()) {
      try { g.GiftsUI.closeViewer(); } catch (e) {}
      return true;
    }
    close();
    return true;
  }

  g.GiftShowcase = {
    version: "1.0.0",
    entries: entries,
    open: open,
    close: close,
    handleBack: handleBack,
    isOpen: function () { return !!state; },
    index: function () { return state ? state.index : -1; }
  };
})(typeof window !== "undefined" ? window : globalThis);
