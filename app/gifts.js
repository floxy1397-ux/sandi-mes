/* Sandi 2.4 — 3D-подарки: таблицы/хелперы, парсер сообщения-подарка, HTML 3D-карточек,
   мини-модели «у ника» и запуск 3D-просмотра (gifts-viewer.js грузится только по требованию).
   Классический скрипт: window.GiftsUI. Данные — из window.SANDI_GIFTS (gifts-data.js). */
(function (g) {
  "use strict";

  var SG = g.SANDI_GIFTS || {};
  var VERSION = "2.5.1";

  /* ---------------- таблицы ---------------- */
  var RARITY_ORDER = ["Обычный", "Редкий", "Эпический", "Легендарный", "Heirloom", "Мифический"];
  var RARITY_KEY = { "Обычный": "common", "Редкий": "rare", "Эпический": "epic", "Легендарный": "legend", "Heirloom": "heirloom", "Мифический": "mythic" };
  var DEFAULT_RARITY = { name: "Обычный", from: "#6B7280", to: "#9CA3AF", glow: "rgba(148,163,184,.55)", supply: 5000 };
  var FALLBACK_BACKDROP = { id: "classic", name: "Классика", rarity: "Обычный", from: "#3F48CC", to: "#22B14C", pattern: "glow", bonus: 0 };
  var FALLBACK_BACKDROP_RARITY = {
    "Обычный": { name: "Обычный", from: "#9CA3AF", to: "#CBD5E1", bonus: 0 },
    "Редкий": { name: "Редкий", from: "#38BDF8", to: "#2563EB", bonus: 0.10 },
    "Эпический": { name: "Эпический", from: "#EC4899", to: "#7C3AED", bonus: 0.25 },
    "Легендарный": { name: "Легендарный", from: "#EF4444", to: "#F59E0B", bonus: 0.60 },
    "Мифический": { name: "Мифический", from: "#FFD400", to: "#4A00E0", bonus: 1.50 }
  };
  var FALLBACK_SKIN = { id: "classic", name: "Классика", rarity: "Обычный", from: "#94A3B8", to: "#E2E8F0", pattern: "glow", bonus: 0, glow: "rgba(148,163,184,.5)" };
  var FALLBACK_SKIN_RARITY = {
    "Обычный": { name: "Обычный", from: "#94A3B8", to: "#E2E8F0", bonus: 0 },
    "Редкий": { name: "Редкий", from: "#38BDF8", to: "#2563EB", bonus: 0.10 },
    "Эпический": { name: "Эпический", from: "#EC4899", to: "#7C3AED", bonus: 0.25 },
    "Легендарный": { name: "Легендарный", from: "#EF4444", to: "#F59E0B", bonus: 0.50 },
    "Мифический": { name: "Мифический", from: "#FFD400", to: "#4A00E0", bonus: 1.00 }
  };
  // «Витрина»: у подарка в каталоге ещё нет фона — показываем карточку в цветах редкости.
  var SHOWCASE = {
    "Обычный": { from: "#3F48CC", to: "#22B14C", pattern: "glow" },
    "Редкий": { from: "#0EA5E9", to: "#1D4ED8", pattern: "waves" },
    "Эпический": { from: "#22D3EE", to: "#A855F7", pattern: "aurora" },
    "Легендарный": { from: "#1E1B4B", to: "#7C3AED", pattern: "galaxy" },
    "Heirloom": { from: "#065F46", to: "#34D399", pattern: "sparkle" },
    "Мифический": { from: "#4A00E0", to: "#FFD400", pattern: "mythic" }
  };

  function rarities() {
    var list = SG.RARITIES;
    if (Array.isArray(list) && list.length) return list;
    return [DEFAULT_RARITY];
  }
  function rarityByName(name) {
    var list = rarities();
    for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i];
    return null;
  }
  function rarityOf(price) {
    price = +price || 0;
    var list = rarities();
    for (var i = 0; i < list.length; i++) if (price >= list[i].min && price <= list[i].max) return list[i];
    // запасной путь, если SANDI_GIFTS не загрузился
    if (price >= 10000) return { name: "Мифический", from: "#4A00E0", to: "#FFD400", glow: "rgba(255,212,0,.7)" };
    if (price >= 800) return { name: "Heirloom", from: "#22B14C", to: "#3F48CC", glow: "rgba(34,177,76,.6)" };
    if (price >= 400) return { name: "Легендарный", from: "#F59E0B", to: "#EF4444", glow: "rgba(245,158,11,.65)" };
    if (price >= 150) return { name: "Эпический", from: "#7C3AED", to: "#EC4899", glow: "rgba(236,72,153,.6)" };
    if (price >= 50) return { name: "Редкий", from: "#2563EB", to: "#38BDF8", glow: "rgba(56,189,248,.6)" };
    return { name: "Обычный", from: "#6B7280", to: "#9CA3AF", glow: "rgba(148,163,184,.55)" };
  }
  function rarityKey(name) { return RARITY_KEY[name] || "common"; }
  function backdrop(id) {
    if (id && typeof id === "object") {
      return {
        id: id.id || "classic", name: id.name || "Классика", rarity: id.rarity || "Обычный",
        from: id.from || FALLBACK_BACKDROP.from, to: id.to || FALLBACK_BACKDROP.to,
        pattern: id.pattern || "glow", bonus: +id.bonus || 0
      };
    }
    if (typeof SG.backdropById === "function") {
      var b = SG.backdropById(id || "classic");
      if (b) return b;
    }
    return FALLBACK_BACKDROP;
  }
  function backdropRarity(name) {
    var list = SG.BACKDROP_RARITY;
    if (Array.isArray(list)) for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i];
    return FALLBACK_BACKDROP_RARITY[name] || FALLBACK_BACKDROP_RARITY["Обычный"];
  }
  function showcaseBackdrop(rarityName) {
    var r = rarityByName(rarityName) || rarityOf(0);
    var sh = SHOWCASE[r.name] || SHOWCASE["Обычный"];
    return { id: "showcase", name: "Витрина", rarity: r.name, from: sh.from, to: sh.to, pattern: sh.pattern, bonus: 0 };
  }
  // Стили (скины) 2.5.
  function skins() {
    var list = SG.SKINS;
    return Array.isArray(list) && list.length ? list : [FALLBACK_SKIN];
  }
  function skin(id) {
    if (id && typeof id === "object") {
      return {
        id: id.id || "classic", name: id.name || "Классика", rarity: id.rarity || "Обычный",
        from: id.from || FALLBACK_SKIN.from, to: id.to || FALLBACK_SKIN.to,
        pattern: id.pattern || "glow", bonus: +id.bonus || 0, glow: id.glow || FALLBACK_SKIN.glow
      };
    }
    if (typeof SG.skinById === "function") {
      var s = SG.skinById(id || "classic");
      if (s) return s;
    }
    if (id && id !== "classic") {
      var list = skins();
      for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i];
    }
    return FALLBACK_SKIN;
  }
  function skinRarity(name) {
    var list = SG.SKIN_RARITIES;
    if (Array.isArray(list)) for (var i = 0; i < list.length; i++) if (list[i].name === name) return list[i];
    return FALLBACK_SKIN_RARITY[name] || FALLBACK_SKIN_RARITY["Обычный"];
  }
  function valueOf(price, backdropId, skinId) {
    var bd = backdrop(backdropId), sk = skin(skinId);
    return Math.round((+price || 0) * (1 + (bd.bonus || 0)) * (1 + (sk.bonus || 0)));
  }
  // Продажа: стоимость с учётом фона и стиля минус комиссия (по умолчанию 20%).
  function sellPrice(value, commission) {
    var c = commission == null ? 20 : +commission;
    return Math.round((+value || 0) * (100 - c) / 100);
  }
  function fmtNum(n) {
    n = +n || 0;
    return String(n).replace(/\B(?=(\d{3})+(?!\d))/g, "\u00A0");
  }
  function esc(s) {
    return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; });
  }
  function attr(s) { return esc(s); }

  // Модели, которых ещё нет (404): запоминаем, чтобы не дёргать их повторно и сразу показать эмодзи.
  var failedModels = Object.create(null);
  var failedMinis = Object.create(null);

  /* ---------------- каталог (кэш из /coins) ---------------- */
  var catalog = {};        // id → { id, emoji, title, price, rarity, ... }
  var catalogByTitle = {};
  function setCatalog(list) {
    catalog = {}; catalogByTitle = {};
    (list || []).forEach(function (it) {
      if (!it) return;
      var id = String(it.id || it.gift || it.giftId || "");
      if (!id) return;
      catalog[id] = it;
      if (it.title) catalogByTitle[String(it.title)] = it;
    });
  }
  function giftById(id) { return catalog[id] || null; }
  function catalogList() { return Object.keys(catalog).map(function (k) { return catalog[k]; }); }

  /* ---------------- парсер сообщения-подарка ---------------- */
  // Новый формат: emoji|title|price|giftId|num|backdropId|model|rarity|backdropName (9 частей; допускаем ≥7).
  // Старый формат: emoji|title|price (3 части) → legacy-карточка.
  function parseGiftText(text) {
    var p = String(text == null ? "" : text).split("|");
    var price = +(p[2] || 0);
    var emoji = p[0] || "🎁";
    var title = p[1] || "Подарок";
    if (p.length >= 7) {
      var giftId = String(p[3] || p[6] || "").trim();
      var model = String(p[6] || p[3] || giftId).trim();
      var num = Math.max(0, Math.floor(+(p[4] || 0) || 0));
      var bd = backdrop(p[5] || "classic");
      var rarName = String(p[7] || "").trim() || rarityOf(price).name;
      var bdName = String(p[8] || "").trim() || bd.name;
      // 2.5: 10-я и 11-я части — стиль; старые 9-частные сообщения → «Классика».
      var sk = p.length >= 10 ? skin(p[9] || "classic") : FALLBACK_SKIN;
      var skName = p.length >= 11 && p[10] ? String(p[10]).trim() : sk.name;
      return {
        legacy: false, emoji: emoji, title: title, price: price,
        giftId: giftId, model: model || giftId, num: num,
        backdropId: bd.id, backdropName: bdName,
        skinId: sk.id, skinName: skName,
        rarity: rarName, value: valueOf(price, bd.id, sk.id)
      };
    }
    // legacy: по возможности определяем подарок по названию (для мини-модели/фона), но карточка — старая.
    var known = catalogByTitle[title] || null;
    return {
      legacy: true, emoji: emoji, title: title, price: price,
      giftId: known ? String(known.id) : "", model: known ? String(known.id) : "",
      num: 0, backdropId: "classic", backdropName: "Классика",
      skinId: "classic", skinName: "Классика",
      rarity: known && known.rarity ? known.rarity : rarityOf(price).name,
      value: price
    };
  }

  /* ---------------- нормализация подарка/экземпляра ---------------- */
  function normalizeGift(src) {
    src = src || {};
    var price = +src.price || 0;
    var rar = rarityByName(src.rarity) || rarityOf(price);
    var rarName = rar.name || "Обычный";
    var bdRaw = src.backdrop != null ? src.backdrop : (src.backdropId != null ? src.backdropId : "classic");
    var bd;
    if (bdRaw === "showcase") {
      bd = showcaseBackdrop(rarName);
    } else {
      var base = backdrop(bdRaw);
      bd = {
        id: base.id || "classic",
        name: src.backdropName || base.name || "Классика",
        rarity: src.backdropRarity || base.rarity || "Обычный",
        from: src.backdropFrom || base.from || FALLBACK_BACKDROP.from,
        to: src.backdropTo || base.to || FALLBACK_BACKDROP.to,
        pattern: base.pattern || "glow",
        bonus: base.bonus || 0
      };
    }
    var br = backdropRarity(bd.rarity);
    // Стиль (2.5). Старые экземпляры/сообщения без стиля → «Классика» (бонус 0).
    var skRaw = src.skin != null ? src.skin : (src.skinId != null ? src.skinId : "classic");
    var skBase = skin(skRaw);
    var sk = {
      id: skBase.id || "classic",
      name: src.skinName || skBase.name || "Классика",
      rarity: skBase.rarity || "Обычный",
      from: skBase.from || FALLBACK_SKIN.from,
      to: skBase.to || FALLBACK_SKIN.to,
      pattern: skBase.pattern || "glow",
      bonus: +skBase.bonus || 0,
      glow: skBase.glow || FALLBACK_SKIN.glow,
      style: skBase.style || {}
    };
    var sr = skinRarity(sk.rarity);
    var giftId = String(src.giftId || src.gift || src.model || src.id || "").trim();
    var itemId = src.itemId != null ? src.itemId : (src.gift != null && src.id != null ? src.id : null);
    var value = src.value != null ? +src.value : valueOf(price, bd.id, sk.id);
    var supply = src.supply != null ? +src.supply : null;
    var issued = src.issued != null ? +src.issued : null;
    var left = src.left != null ? +src.left : (supply != null && issued != null ? Math.max(0, supply - issued) : null);
    return {
      giftId: giftId, itemId: itemId, emoji: src.emoji || "🎁", title: src.title || "Подарок",
      price: price, rarity: rarName,
      rfrom: rar.from || DEFAULT_RARITY.from, rto: rar.to || DEFAULT_RARITY.to,
      rglow: rar.glow || DEFAULT_RARITY.glow,
      num: Math.max(0, Math.floor(+(src.num || 0) || 0)),
      backdrop: bd.id, backdropName: bd.name, backdropRarityText: bd.rarity,
      bfrom: bd.from, bto: bd.to, pattern: bd.pattern,
      backdropRarityFrom: br.from, backdropRarityTo: br.to,
      skin: sk.id, skinName: sk.name, skinRarityText: sk.rarity,
      sfrom: sk.from, sto: sk.to, sglow: sk.glow, skinBonus: sk.bonus, skinDef: sk,
      skinRarityFrom: sr.from, skinRarityTo: sr.to,
      value: value, model: String(src.model || giftId || ""),
      supply: supply, issued: issued, left: left,
      sellPrice: src.sellPrice != null ? +src.sellPrice : null,
      from: src.from || "", pinned: !!src.pinned, createdAt: src.createdAt || ""
    };
  }

  function stockText(g) {
    if (g.left != null) return g.left <= 0 ? "Тираж закончился" : "Осталось " + fmtNum(g.left) + " из " + fmtNum(g.supply);
    if (g.supply != null) return "Тираж " + fmtNum(g.supply);
    return "";
  }

  /* ---------------- HTML: 3D-карточка ---------------- */
  // opts: mode: chat | catalog | mine; size: chat | tile | mine; stockText; selected; extraClass; msgId; valueText
  function cardHtml(src, opts) {
    opts = opts || {};
    var g = normalizeGift(src);
    var mode = opts.mode || "chat";
    var size = opts.size || (mode === "chat" ? "chat" : mode === "mine" ? "mine" : "tile");
    var r = rarityByName(g.rarity) || rarityOf(g.price);
    var bd;
    if (mode === "catalog") bd = showcaseBackdrop(g.rarity);
    else bd = { name: g.backdropName, rarity: g.backdropRarityText, from: g.bfrom, to: g.bto, pattern: g.pattern };
    var showBackdrop = mode !== "catalog";
    var showNum = mode !== "catalog" && opts.showNum !== false;
    var numChip = "";
    if (showNum) {
      numChip = g.num > 0
        ? '<span class="gchip gchip-num" title="Номер экземпляра">#' + g.num + '</span>'
        : '<span class="gchip gchip-num off" title="Номер не присвоен">#—</span>';
    }
    var rarChip = '<span class="gchip gchip-rar" style="--rfrom:' + attr(r.from) + ';--rto:' + attr(r.to) + '"><i></i>' + esc(g.rarity) + '</span>';
    var bdChip = showBackdrop
      ? '<span class="gchip gchip-bd" style="--bfrom:' + attr(bd.from) + ';--bto:' + attr(bd.to) + '" title="Фон: ' + attr(bd.name) + ' · ' + attr(bd.rarity) + ' · +' + Math.round((backdrop(bd.id).bonus || 0) * 100) + '% к ценности"><i></i>' + esc(bd.name) + '</span>'
      : "";
    var hasSkin = g.skin && g.skin !== "classic" && mode !== "catalog";
    var skinChip = hasSkin
      ? '<span class="gchip gchip-skin" style="--sfrom:' + attr(g.sfrom) + ';--sto:' + attr(g.sto) + '" title="Стиль: ' + attr(g.skinName) + ' · ' + attr(g.skinRarityText) + ' · +' + Math.round((g.skinBonus || 0) * 100) + '% к ценности"><i></i>' + esc(g.skinName) + '</span>'
      : "";
    var foot = "";
    if (mode === "catalog") {
      foot = '<span class="gcard-foot"><span class="gprice" title="Базовая цена; фон и стиль увеличивают ценность">от ' + fmtNum(g.price) + ' scoins</span>' +
        (opts.stockText !== false ? '<span class="gstock' + (g.left != null && g.left <= 0 ? " out" : (g.left != null && g.left <= 10 ? " low" : "")) + '">' + esc(opts.stockText != null ? opts.stockText : stockText(g)) + '</span>' : "") + '</span>';
    } else if (mode === "mine") {
      foot = '<span class="gcard-foot"><span class="gprice" title="Ценность с учётом фона и стиля">' + fmtNum(g.value) + ' scoins</span>' +
        '<span class="gstock">фон ' + esc(g.backdropRarityText) + ' · ' + esc(g.skinName) + '</span></span>';
    } else if (mode === "chat" && size === "chat") {
      foot = '<span class="gcard-foot"><span class="gprice" title="Ценность с учётом фона и стиля">' + fmtNum(g.value) + ' scoins</span>' +
        '<span class="gstock">' + (hasSkin ? "стиль " + esc(g.skinName) : "фон " + esc(g.backdropRarityText)) + '</span></span>';
    }
    var model = g.model || g.giftId;
    var knownBad = !!(model && failedModels[model]);
    var cls = ["gcard", "gcard--" + size, "pat-" + (bd.pattern || "glow"), "rar-" + rarityKey(g.rarity)];
    if (hasSkin) cls.push("has-skin", "skin-" + String(g.skin).replace(/[^a-z0-9_-]/gi, ""));
    if (knownBad) cls.push("imgerr");
    if (opts.extraClass) cls.push(opts.extraClass);
    var dataAttrs = ' data-gift="' + attr(g.giftId) + '" data-gift-model="' + attr(g.model || g.giftId) + '" data-num="' + g.num + '" data-backdrop="' + attr(g.backdrop) + '" data-skin="' + attr(g.skin) + '"';
    if (opts.msgId != null) dataAttrs += ' data-msg="' + attr(opts.msgId) + '"';
    var style = "--gfrom:" + attr(bd.from) + ";--gto:" + attr(bd.to) + ";--rfrom:" + attr(r.from) + ";--rto:" + attr(r.to) + ";--rglow:" + attr(r.glow || DEFAULT_RARITY.glow) +
      ";--sfrom:" + attr(g.sfrom || FALLBACK_SKIN.from) + ";--sto:" + attr(g.sto || FALLBACK_SKIN.to) + ";--sglow:" + attr(g.sglow || FALLBACK_SKIN.glow);
    // в чате и коллекции грузим сразу (это видимые карточки), в длинной витрине — лениво
    var img = (model && !knownBad) ? '<img class="gcard-img" src="gifts/' + attr(model) + '.png" alt="" data-model="' + attr(model) + '" loading="' + (mode === "catalog" ? "lazy" : "eager") + '" decoding="async" draggable="false" onerror="GiftsUI.imgFail(this)">' : "";
    return '<button type="button" class="' + cls.join(" ") + '" style="' + style + '"' + dataAttrs + ' aria-label="' + attr(g.title + (g.num > 0 ? " #" + g.num : "")) + '">' +
      '<span class="gcard-bg" aria-hidden="true"></span>' +
      '<span class="gcard-art">' +
        '<span class="gcard-glow" aria-hidden="true"></span>' +
        img +
        '<span class="gcard-emoji" aria-hidden="true">' + esc(g.emoji) + '</span>' +
        '<span class="gcard-shine" aria-hidden="true"></span>' +
      '</span>' +
      '<span class="gcard-info">' +
        '<span class="gcard-top"><span class="gcard-name">' + esc(g.title) + '</span>' + numChip + '</span>' +
        '<span class="gcard-chips">' + rarChip + bdChip + skinChip + '</span>' +
        foot +
      '</span>' +
    '</button>';
  }

  // Карточка витрины: тап по карточке — подарить, маленькая кнопка «3D» — посмотреть.
  function catalogCardHtml(src, opts) {
    opts = opts || {};
    var g = normalizeGift(src);
    var sold = g.left != null && g.left <= 0;
    return '<div class="gitem gitem--catalog' + (sold ? " soldout" : "") + '" data-gift="' + attr(g.giftId) + '" id="gcard-' + attr(g.giftId) + '">' +
      cardHtml(src, { mode: "catalog", size: "tile", stockText: stockText(g) }) +
      '<button type="button" class="gcard-3d" data-view3d="' + attr(g.giftId) + '" aria-label="3D-просмотр: ' + attr(g.title) + '">3D</button>' +
    '</div>';
  }

  // Карточка «Моих подарков»: 3D, «У ника», «Продать» + выбор для обмена.
  function mineCardHtml(src, opts) {
    opts = opts || {};
    var g = normalizeGift(src);
    var canEx = g.rarity !== "Мифический";
    var pinned = !!opts.pinned;
    var sel = !!opts.selected;
    return '<div class="gitem gitem--mine' + (sel ? " sel" : "") + (canEx ? "" : " noex") + '" data-item="' + attr(g.itemId) + '" data-gift="' + attr(g.giftId) + '" data-rarity="' + attr(g.rarity) + '">' +
      (canEx ? '<button type="button" class="gsel" data-select="' + attr(g.itemId) + '" aria-label="Выбрать для обмена" title="Выбрать для обмена"></button>' : "") +
      cardHtml(src, { mode: "mine", size: "mine" }) +
      '<div class="gitem-actions">' +
        '<button type="button" class="gact" data-g3d="' + attr(g.itemId) + '">3D</button>' +
        '<button type="button" class="gact gact-style" data-restyle="' + attr(g.itemId) + '" title="Сменить фон и стиль">🎨 Стиль</button>' +
        '<button type="button" class="gact' + (pinned ? " on" : "") + '" data-pin-gift="' + attr(g.giftId) + '" title="Показать подарок рядом с ником (до 3)">' + (pinned ? "✓ У ника" : "У ника") + '</button>' +
        '<button type="button" class="gact danger" data-sell="' + attr(g.itemId) + '">Продать</button>' +
      '</div>' +
    '</div>';
  }

  /* ---------------- HTML: сообщение-подарок и legacy ---------------- */
  function legacyCardHtml(p) {
    var r = rarityOf(p.price);
    return '<div class="gift-card legacy" style="--g1:' + attr(r.from) + ';--g2:' + attr(r.to) + '">' +
      '<span class="g-emoji">' + esc(p.emoji) + '</span>' +
      '<span class="g-title">' + esc(p.title) + '</span>' +
      '<span class="g-rar">' + esc(r.name) + ' · ' + fmtNum(p.price) + '</span>' +
    '</div>';
  }
  function messageCardHtml(text, meta) {
    meta = meta || {};
    var p = parseGiftText(text);
    if (p.legacy) return legacyCardHtml(p);
    return cardHtml({
      giftId: p.giftId, model: p.model, emoji: p.emoji, title: p.title, price: p.price,
      num: p.num, backdrop: p.backdropId, backdropName: p.backdropName, rarity: p.rarity,
      skin: p.skinId, skinName: p.skinName, value: p.value
    }, { mode: "chat", size: "chat", msgId: meta.msgId != null ? meta.msgId : null, showNum: true });
  }

  /* ---------------- мини-модели «у ника» ---------------- */
  // opts.items — displayGiftItems с сервера: [{ gift, skin, backdrop }] (оформление закреплённых «у ника»).
  // Каждой мини-модели добавляем data-skin/data-backdrop — 2D-скин применяет gifts-skin.js (GiftSkin).
  // opts.showcase — owner (строка «ник») или { owner } → мини-подарки кликабельны и открывают
  // меню-витрину «у ника» (GiftShowcase в gifts-showcase.js; клик ловит app.js). Без opts.showcase
  // разметка остаётся прежней (некликабельной) — для мест, где витрина не нужна.
  function miniHtml(ids, emojis, opts) {
    opts = opts || {};
    var list = String(ids || "").split(",").map(function (s) { return s.trim(); }).filter(Boolean).slice(0, 3);
    var cls = "pgifts" + (opts.lg ? " pgifts--lg" : "");
    if (!list.length) {
      if (emojis) return '<span class="' + cls + '" title="Подарки">' + esc(emojis) + '</span>';
      return "";
    }
    var clickable = !!opts.showcase;
    var owner = "";
    if (clickable) {
      if (typeof opts.showcase === "object") owner = String(opts.showcase.owner || "");
      else if (typeof opts.showcase === "string") owner = opts.showcase;
    }
    var ownerAttr = owner ? ' data-showcase-owner="' + attr(owner) + '"' : "";
    function miniWrap(inner, id, title) {
      if (!clickable) return inner;
      return '<span class="gmini-btn" role="button" tabindex="0" data-showcase-gift="' + attr(id) + '"' + ownerAttr +
        ' aria-label="Открыть витрину: ' + attr(title) + '" title="' + attr(title) + '">' + inner + '</span>';
    }
    var meta = {};
    if (Array.isArray(opts.items)) {
      opts.items.forEach(function (x) {
        if (!x) return;
        var gid = String(x.gift || x.giftId || x.id || "").trim().toLowerCase();
        if (gid) meta[gid] = { skin: x.skin || x.skinId || "classic", backdrop: x.backdrop || x.backdropId || "classic" };
      });
    } else if (opts.items && typeof opts.items === "object") {
      meta = opts.items;
    }
    var out = list.map(function (id) {
      var it = catalog[id];
      var em = it ? (it.emoji || "🎁") : "🎁";
      var title = it ? it.title : id;
      if (failedMinis[id]) return miniWrap('<span class="gmini-emoji" title="' + attr(title) + '">' + esc(em) + '</span>', id, title);
      var mi = meta[id] || meta[String(id).toLowerCase()] || {};
      var sk = String(mi.skin || mi.skinId || "classic").trim().toLowerCase() || "classic";
      var bd = String(mi.backdrop || mi.backdropId || "classic").trim().toLowerCase() || "classic";
      return miniWrap('<img class="gmini" src="gifts/' + attr(id) + '.png" alt="' + attr(em) + '" title="' + attr(title) + '" data-emoji="' + attr(em) + '" data-mini-id="' + attr(id) + '" data-skin="' + attr(sk) + '" data-backdrop="' + attr(bd) + '" draggable="false" onerror="GiftsUI.miniFail(this)">', id, title);
    }).join("");
    return '<span class="' + cls + ' pgifts-3d' + (clickable ? " pgifts--click" : "") + '" title="Подарки">' + out + '</span>';
  }
  function miniFail(img) {
    if (!img || !img.parentNode) return;
    var id = img.getAttribute("data-mini-id");
    if (id) failedMinis[id] = 1;
    var em = img.getAttribute("data-emoji") || "🎁";
    var s = document.createElement("span");
    s.className = "gmini-emoji";
    s.title = img.title || "";
    s.textContent = em;
    img.parentNode.replaceChild(s, img);
  }
  function imgFail(img) {
    if (!img) return;
    var model = img.getAttribute("data-model");
    if (model) failedModels[model] = 1;
    img.classList.add("imgerr");
    var card = img.closest ? img.closest(".gcard") : null;
    if (card) card.classList.add("imgerr");
  }

  /* ---------------- 3D-просмотр (ленивая загрузка модуля) ---------------- */
  var viewerMod = null;   // Promise модуля
  var viewerLoaded = null; // сам модуль
  function loadViewer() {
    if (viewerMod) return viewerMod;
    viewerMod = import("./gifts-viewer.js?v=35").then(function (m) {
      viewerLoaded = m;
      return m;
    }).catch(function (e) {
      viewerMod = null; viewerLoaded = null;
      throw e;
    });
    return viewerMod;
  }
  // src — подарок/экземпляр; opts: { context: "chat"|"catalog"|"mine"|"result", actions: [{id,label,kind,close}], onAction(id, gift) }
  function openViewer(src, opts) {
    opts = opts || {};
    var gift = normalizeGift(src);
    var payload = {
      gift: gift,
      context: opts.context || "chat",
      actions: opts.actions || [],
      onAction: typeof opts.onAction === "function" ? opts.onAction : null
    };
    return loadViewer().then(function (m) { return m.openGiftViewer(payload); });
  }
  function closeViewer() {
    if (viewerLoaded && typeof viewerLoaded.closeGiftViewer === "function") viewerLoaded.closeGiftViewer();
  }
  function isViewerOpen() {
    return !!(viewerLoaded && typeof viewerLoaded.isGiftViewerOpen === "function" && viewerLoaded.isGiftViewerOpen());
  }

  g.GiftsUI = {
    version: VERSION,
    RARITY_ORDER: RARITY_ORDER,
    rarities: rarities,
    rarityOf: rarityOf,
    rarityByName: rarityByName,
    rarityKey: rarityKey,
    backdrop: backdrop,
    backdropRarity: backdropRarity,
    showcaseBackdrop: showcaseBackdrop,
    skins: skins,
    skin: skin,
    skinById: skin,
    skinRarity: skinRarity,
    valueOf: valueOf,
    backdropValues: (typeof SG.backdropValues === "function" ? SG.backdropValues : null),
    skinValues: (typeof SG.skinValues === "function" ? SG.skinValues : null),
    valueBreakdown: (typeof SG.giftValueBreakdown === "function" ? SG.giftValueBreakdown : null),
    sellPrice: sellPrice,
    fmtNum: fmtNum,
    esc: esc,
    setCatalog: setCatalog,
    giftById: giftById,
    catalogList: catalogList,
    parseGiftText: parseGiftText,
    normalizeGift: normalizeGift,
    stockText: stockText,
    cardHtml: cardHtml,
    catalogCardHtml: catalogCardHtml,
    mineCardHtml: mineCardHtml,
    legacyCardHtml: legacyCardHtml,
    messageCardHtml: messageCardHtml,
    miniHtml: miniHtml,
    miniFail: miniFail,
    imgFail: imgFail,
    openViewer: openViewer,
    closeViewer: closeViewer,
    isViewerOpen: isViewerOpen
  };
})(typeof window !== "undefined" ? window : globalThis);
