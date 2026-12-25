/* Sandi 2.5 — данные подарков: редкость, тиражи, фоны (backdrops), стили (skins) и ценность.
   Классический скрипт: доступен как window.SANDI_GIFTS (веб, Android/iOS WebView, harness).
   ВАЖНО: этот же список продублирован на сервере (Program.cs) и в Windows (Gifts.cs). Меняя — правьте все три. */
(function (g) {
  "use strict";

  // Редкость подарка — по цене (как на сервере).
  var RARITIES = [
    { name: "Обычный",     from: "#6B7280", to: "#9CA3AF", min: 0,     max: 49,    supply: 5000, glow: "rgba(148,163,184,.55)", weights: [55, 27, 12, 5, 1] },
    { name: "Редкий",      from: "#2563EB", to: "#38BDF8", min: 50,    max: 149,   supply: 2000, glow: "rgba(56,189,248,.6)",  weights: [38, 33, 19, 8, 2] },
    { name: "Эпический",   from: "#7C3AED", to: "#EC4899", min: 150,   max: 399,   supply: 1000, glow: "rgba(236,72,153,.6)", weights: [22, 32, 29, 14, 3] },
    { name: "Легендарный", from: "#F59E0B", to: "#EF4444", min: 400,   max: 799,   supply: 500,  glow: "rgba(245,158,11,.65)", weights: [10, 25, 33, 24, 8] },
    { name: "Heirloom",    from: "#22B14C", to: "#3F48CC", min: 800,   max: 9999,  supply: 200,  glow: "rgba(34,177,76,.6)",   weights: [4, 14, 30, 34, 18] },
    { name: "Мифический",  from: "#4A00E0", to: "#FFD400", min: 10000, max: 1e9,   supply: 100,  glow: "rgba(255,212,0,.7)",   weights: [0, 5, 20, 40, 35] }
  ];

  // Фоны (20). rarity — редкость фона; bonus — надбавка к цене подарка (доля цены);
  // pattern — ключ узора для CSS (веб) / WPF (Windows).
  var BACKDROPS = [
    { id: "classic",   name: "Классика",  rarity: "Обычный",     from: "#3F48CC", to: "#22B14C", pattern: "glow",    bonus: 0 },
    { id: "midnight",  name: "Полночь",   rarity: "Обычный",     from: "#0F172A", to: "#334155", pattern: "stars",   bonus: 0 },
    { id: "dawn",      name: "Рассвет",   rarity: "Обычный",     from: "#F97316", to: "#F43F5E", pattern: "glow",    bonus: 0 },
    { id: "mint",      name: "Мята",      rarity: "Обычный",     from: "#10B981", to: "#A7F3D0", pattern: "dots",    bonus: 0 },
    { id: "ocean",     name: "Океан",     rarity: "Редкий",      from: "#0EA5E9", to: "#1D4ED8", pattern: "waves",   bonus: 0.10 },
    { id: "sunset",    name: "Закат",     rarity: "Редкий",      from: "#F59E0B", to: "#7C3AED", pattern: "glow",    bonus: 0.10 },
    { id: "forest",    name: "Лес",       rarity: "Редкий",      from: "#16A34A", to: "#064E3B", pattern: "leaves",  bonus: 0.10 },
    { id: "neon",      name: "Неон",      rarity: "Редкий",      from: "#EC4899", to: "#06B6D4", pattern: "grid",    bonus: 0.10 },
    { id: "storm",     name: "Гроза",     rarity: "Редкий",      from: "#4F46E5", to: "#0EA5E9", pattern: "waves",   bonus: 0.10 },
    { id: "aurora",    name: "Аврора",    rarity: "Эпический",   from: "#22D3EE", to: "#A855F7", pattern: "aurora",  bonus: 0.25 },
    { id: "sakura",    name: "Сакура",    rarity: "Эпический",   from: "#F9A8D4", to: "#FB7185", pattern: "petals",  bonus: 0.25 },
    { id: "golden",    name: "Золото",    rarity: "Эпический",   from: "#FDE68A", to: "#D97706", pattern: "rays",    bonus: 0.25 },
    { id: "frost",     name: "Лёд",       rarity: "Эпический",   from: "#BAE6FD", to: "#3B82F6", pattern: "shards",  bonus: 0.25 },
    { id: "candy",     name: "Карамель",  rarity: "Эпический",   from: "#FB7185", to: "#FDE047", pattern: "dots",    bonus: 0.25 },
    { id: "crimson",   name: "Багрянец",  rarity: "Легендарный", from: "#7F1D1D", to: "#EF4444", pattern: "embers",  bonus: 0.60 },
    { id: "emerald",   name: "Изумруд",   rarity: "Легендарный", from: "#065F46", to: "#34D399", pattern: "sparkle", bonus: 0.60 },
    { id: "cosmic",    name: "Космос",    rarity: "Легендарный", from: "#1E1B4B", to: "#7C3AED", pattern: "galaxy",  bonus: 0.60 },
    { id: "abyss",     name: "Бездна",    rarity: "Легендарный", from: "#020617", to: "#0EA5E9", pattern: "stars",   bonus: 0.60 },
    { id: "mythic",    name: "Миф",       rarity: "Мифический",  from: "#4A00E0", to: "#FFD400", pattern: "mythic",  bonus: 1.50 },
    { id: "celestial", name: "Небеса",    rarity: "Мифический",  from: "#FDE68A", to: "#A78BFA", pattern: "rays",    bonus: 1.50 }
  ];

  var BACKDROP_RARITY = [
    { name: "Обычный",     from: "#9CA3AF", to: "#CBD5E1", bonus: 0 },
    { name: "Редкий",      from: "#38BDF8", to: "#2563EB", bonus: 0.10 },
    { name: "Эпический",   from: "#EC4899", to: "#7C3AED", bonus: 0.25 },
    { name: "Легендарный", from: "#EF4444", to: "#F59E0B", bonus: 0.60 },
    { name: "Мифический",  from: "#FFD400", to: "#4A00E0", bonus: 1.50 }
  ];

  var BACKDROP_ORDER = ["Обычный", "Редкий", "Эпический", "Легендарный", "Мифический"];

  // ---------- Стили (скины) 2.5 ----------
  // style — визуальный пресет для 3D (gifts-kit.applySkin): tint/tintAmt, metal, rough, clear, emit, env,
  // iridescence, tex (процедурная текстура), bump. bonus — надбавка к ценности (множитель (1+bonus)).
  var SKINS = [
    { id: "classic",   name: "Классика",  rarity: "Обычный",     bonus: 0,    from: "#94A3B8", to: "#E2E8F0", pattern: "glow",    glow: "rgba(148,163,184,.5)",  style: {} },
    { id: "gold",      name: "Золото",    rarity: "Редкий",      bonus: 0.10, from: "#FDE68A", to: "#D97706", pattern: "rays",    glow: "rgba(253,230,138,.65)", style: { preset: "gold",      tint: "#f6c453", tintAmt: 0.82, metal: 0.95, rough: 0.18, clear: 0.95, env: 1.35, tex: "brushed", bump: 0.35 } },
    { id: "neon",      name: "Неон",      rarity: "Редкий",      bonus: 0.10, from: "#22D3EE", to: "#F472B6", pattern: "grid",    glow: "rgba(34,211,238,.65)",  style: { preset: "neon",      tint: "#22d3ee", tintAmt: 0.78, metal: 0.35, rough: 0.16, clear: 1.0,  emit: 0.85, emitColor: "#22d3ee", env: 1.25, tex: "hex", bump: 0.25 } },
    { id: "ice",       name: "Лёд",       rarity: "Редкий",      bonus: 0.10, from: "#BAE6FD", to: "#60A5FA", pattern: "shards",  glow: "rgba(186,230,253,.6)",  style: { preset: "ice",       tint: "#bfe9ff", tintAmt: 0.78, metal: 0.25, rough: 0.06, clear: 1.0,  env: 1.65, tex: "frost", bump: 0.28, iridescence: 0.35 } },
    { id: "candy",     name: "Карамель",  rarity: "Редкий",      bonus: 0.10, from: "#FDA4AF", to: "#FDE047", pattern: "dots",    glow: "rgba(253,164,175,.6)",  style: { preset: "candy",     tint: "#ffb4d1", tintAmt: 0.72, metal: 0.18, rough: 0.12, clear: 1.0,  env: 1.25, tex: "dots", bump: 0.2 } },
    { id: "chrome",    name: "Хром",      rarity: "Эпический",   bonus: 0.25, from: "#E2E8F0", to: "#64748B", pattern: "rays",    glow: "rgba(226,232,240,.65)", style: { preset: "chrome",    tint: "#dfe7f2", tintAmt: 0.85, metal: 1.0,  rough: 0.05, clear: 1.0,  env: 1.85, tex: "brushed", bump: 0.3 } },
    { id: "sakura",    name: "Сакура",    rarity: "Эпический",   bonus: 0.25, from: "#FBCFE8", to: "#FB7185", pattern: "petals",  glow: "rgba(251,113,133,.6)",  style: { preset: "sakura",    tint: "#ffc2dc", tintAmt: 0.78, metal: 0.2,  rough: 0.2,  clear: 1.0,  env: 1.3,  tex: "fabric", bump: 0.18, iridescence: 0.25 } },
    { id: "obsidian",  name: "Обсидиан",  rarity: "Эпический",   bonus: 0.25, from: "#1E293B", to: "#7C3AED", pattern: "stars",   glow: "rgba(124,58,237,.6)",   style: { preset: "obsidian",  tint: "#1b1630", tintAmt: 0.88, metal: 0.7,  rough: 0.08, clear: 1.0,  env: 1.5,  emit: 0.28, emitColor: "#7c3aed", tex: "stars", bump: 0.22 } },
    { id: "toxic",     name: "Токсик",    rarity: "Эпический",   bonus: 0.25, from: "#A3E635", to: "#16A34A", pattern: "grid",    glow: "rgba(163,230,53,.65)",  style: { preset: "toxic",     tint: "#9dff3c", tintAmt: 0.76, metal: 0.3,  rough: 0.18, clear: 0.95, env: 1.35, emit: 0.65, emitColor: "#7dff2a", tex: "hex", bump: 0.28 } },
    { id: "cosmic",    name: "Космос",    rarity: "Легендарный", bonus: 0.50, from: "#312E81", to: "#7C3AED", pattern: "galaxy",  glow: "rgba(124,58,237,.65)",  style: { preset: "cosmic",    tint: "#4c2fd6", tintAmt: 0.8,  metal: 0.55, rough: 0.12, clear: 1.0,  env: 1.55, emit: 0.4,  emitColor: "#8b5cf6", tex: "stars", bump: 0.3 } },
    { id: "flame",     name: "Пламя",     rarity: "Легендарный", bonus: 0.50, from: "#F97316", to: "#EF4444", pattern: "embers",  glow: "rgba(249,115,22,.7)",   style: { preset: "flame",     tint: "#ff8a3c", tintAmt: 0.8,  metal: 0.35, rough: 0.22, clear: 0.95, env: 1.35, emit: 0.75, emitColor: "#ff6a1a", tex: "grain", bump: 0.35 } },
    { id: "rainbow",   name: "Радуга",    rarity: "Легендарный", bonus: 0.50, from: "#F472B6", to: "#38BDF8", pattern: "aurora",  glow: "rgba(244,114,182,.65)", style: { preset: "rainbow",   tint: "#ff7ad9", tintAmt: 0.65, metal: 0.85, rough: 0.12, clear: 1.0,  env: 1.7,  iridescence: 1.0, tex: "holo", bump: 0.2 } },
    { id: "aurora",    name: "Сияние",    rarity: "Легендарный", bonus: 0.50, from: "#2DD4BF", to: "#A855F7", pattern: "aurora",  glow: "rgba(45,212,191,.65)",  style: { preset: "aurora",    tint: "#3fe6cf", tintAmt: 0.74, metal: 0.45, rough: 0.12, clear: 1.0,  env: 1.6,  emit: 0.45, emitColor: "#38e8d0", iridescence: 0.65, tex: "holo", bump: 0.22 } },
    { id: "celestial", name: "Небесный",  rarity: "Мифический",  bonus: 1.00, from: "#FEF3C7", to: "#FDE047", pattern: "sparkle", glow: "rgba(254,243,199,.7)",  style: { preset: "celestial", tint: "#ffe9a8", tintAmt: 0.84, metal: 0.9,  rough: 0.14, clear: 1.0,  env: 1.8,  emit: 0.6,  emitColor: "#fff1b8", iridescence: 0.55, tex: "sparkle", bump: 0.26 } }
  ];

  var SKIN_RARITIES = [
    { name: "Обычный",     from: "#94A3B8", to: "#E2E8F0", bonus: 0 },
    { name: "Редкий",      from: "#38BDF8", to: "#2563EB", bonus: 0.10 },
    { name: "Эпический",   from: "#EC4899", to: "#7C3AED", bonus: 0.25 },
    { name: "Легендарный", from: "#EF4444", to: "#F59E0B", bonus: 0.50 },
    { name: "Мифический",  from: "#FFD400", to: "#4A00E0", bonus: 1.00 }
  ];

  // Веса случайного стиля по редкости подарка (бакеты: Обычный/Редкий/Эпический/Легендарный/Мифический).
  var SKIN_WEIGHTS = {
    "Обычный":     [70, 22, 6, 2, 0],
    "Редкий":      [55, 27, 12, 5, 1],
    "Эпический":   [42, 27, 18, 10, 3],
    "Легендарный": [30, 26, 22, 16, 6],
    "Heirloom":    [20, 24, 25, 21, 10],
    "Мифический":  [8, 16, 24, 30, 22]
  };

  function findById(list, id, def) {
    if (id && typeof id === "object") return id;
    for (var i = 0; i < list.length; i++) if (list[i].id === id) return list[i];
    return def;
  }
  function backdropById(id) { return findById(BACKDROPS, id, BACKDROPS[0]); }
  function skinById(id) { return findById(SKINS, id, SKINS[0]); }
  function backdropBonus(id) { return +backdropById(id).bonus || 0; }
  function skinBonus(id) { return +skinById(id).bonus || 0; }
  function rarityByPrice(price) {
    price = +price || 0;
    for (var i = 0; i < RARITIES.length; i++) if (price >= RARITIES[i].min && price <= RARITIES[i].max) return RARITIES[i];
    return RARITIES[0];
  }
  function rarityByName(name) {
    for (var i = 0; i < RARITIES.length; i++) if (RARITIES[i].name === name) return RARITIES[i];
    return null;
  }
  // Ценность подарка с учётом фона и стиля: round(price * (1+фон) * (1+стиль)).
  // Обратная совместимость: если третьим аргументом передано число (старая комиссия) — считаем без стиля.
  function giftValue(price, backdropId, skinId) {
    var bd = backdropBonus(backdropId);
    var sk = (typeof skinId === "number") ? 0 : skinBonus(skinId);
    return Math.round((+price || 0) * (1 + bd) * (1 + sk));
  }
  function giftSellPrice(price, backdropId, skinId, commission) {
    var c = commission == null ? 20 : +commission;
    return Math.round(giftValue(price, backdropId, skinId) * (100 - c) / 100);
  }
  function giftValueBreakdown(price, backdropId, skinId, commission) {
    price = +price || 0;
    var bd = backdropById(backdropId), sk = skinById(skinId);
    var value = Math.round(price * (1 + bd.bonus) * (1 + sk.bonus));
    var c = commission == null ? 20 : +commission;
    return {
      base: price, value: value,
      sell: Math.round(value * (100 - c) / 100),
      backdrop: { id: bd.id, name: bd.name, rarity: bd.rarity, bonus: bd.bonus, added: Math.round(price * bd.bonus) },
      skin: { id: sk.id, name: sk.name, rarity: sk.rarity, bonus: sk.bonus, added: Math.round(price * (1 + bd.bonus) * sk.bonus) }
    };
  }
  // Таблицы «ценность каждого фона/стиля» для одного подарка.
  function backdropValues(price) {
    return BACKDROPS.map(function (b) { return { id: b.id, name: b.name, rarity: b.rarity, from: b.from, to: b.to, pattern: b.pattern, bonus: b.bonus, value: Math.round((+price || 0) * (1 + b.bonus)) }; });
  }
  function skinValues(price, backdropId) {
    var bd = backdropId == null ? 0 : backdropBonus(backdropId);
    return SKINS.map(function (s) { return { id: s.id, name: s.name, rarity: s.rarity, from: s.from, to: s.to, pattern: s.pattern, bonus: s.bonus, value: Math.round((+price || 0) * (1 + bd) * (1 + s.bonus)) }; });
  }

  g.SANDI_GIFTS = {
    RARITIES: RARITIES,
    BACKDROPS: BACKDROPS,
    BACKDROP_RARITY: BACKDROP_RARITY,
    BACKDROP_ORDER: BACKDROP_ORDER,
    SKINS: SKINS,
    SKIN_RARITIES: SKIN_RARITIES,
    SKIN_WEIGHTS: SKIN_WEIGHTS,
    backdropBonus: backdropBonus,
    backdropById: backdropById,
    skinBonus: skinBonus,
    skinById: skinById,
    rarityByPrice: rarityByPrice,
    rarityByName: rarityByName,
    giftValue: giftValue,
    giftSellPrice: giftSellPrice,
    giftValueBreakdown: giftValueBreakdown,
    backdropValues: backdropValues,
    skinValues: skinValues
  };
})(typeof window !== "undefined" ? window : globalThis);
