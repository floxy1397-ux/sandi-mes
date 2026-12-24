/* Sandi 2.4 — данные подарков: редкость, тиражи, фоны (backdrops).
   Классический скрипт: доступен как window.SANDI_GIFTS (веб, Android/iOS WebView, harness).
   ВАЖНО: этот же список продублирован на сервере (Program.cs) и в Windows (Gifts.cs). Меняя — правьте все три. */
(function (g) {
  "use strict";

  // Редкость подарка — по цене (как на сервере).
  var RARITIES = [
    { name: "Обычный",     from: "#6B7280", to: "#9CA3AF", min: 0,     max: 49,    supply: 5000, glow: "rgba(148,163,184,.55)", weights: [55, 27, 12, 5, 1] },
    { name: "Редкий",      from: "#2563EB", to: "#38BDF8", min: 50,    max: 149,   supply: 2000, glow: "rgba(56,189,248,.6)",  weights: [38, 33, 19, 8, 2] },
    { name: "Эпический",   from: "#7C3AED", to: "#EC4899", min: 150,   max: 399,   supply: 1000, glow: "rgba(236,72,153,.6)",  weights: [22, 32, 29, 14, 3] },
    { name: "Легендарный", from: "#F59E0B", to: "#EF4444", min: 400,   max: 799,   supply: 500,  glow: "rgba(245,158,11,.65)", weights: [10, 25, 33, 24, 8] },
    { name: "Heirloom",    from: "#22B14C", to: "#3F48CC", min: 800,   max: 9999,  supply: 200,  glow: "rgba(34,177,76,.6)",   weights: [4, 14, 30, 34, 18] },
    { name: "Мифический",  from: "#4A00E0", to: "#FFD400", min: 10000, max: 1e9,   supply: 100,  glow: "rgba(255,212,0,.7)",   weights: [0, 5, 20, 40, 35] }
  ];

  // Фоны (backdrops). rarity — редкость фона; bonus — надбавка к стоимости подарка (доля цены).
  // pattern — ключ узора для CSS (веб) / WPF (Windows).
  var BACKDROPS = [
    { id: "classic",  name: "Классика",  rarity: "Обычный",     from: "#3F48CC", to: "#22B14C", pattern: "glow",    bonus: 0 },
    { id: "midnight", name: "Полночь",   rarity: "Обычный",     from: "#0F172A", to: "#334155", pattern: "stars",   bonus: 0 },
    { id: "dawn",     name: "Рассвет",   rarity: "Обычный",     from: "#F97316", to: "#F43F5E", pattern: "glow",    bonus: 0 },
    { id: "mint",     name: "Мята",      rarity: "Обычный",     from: "#10B981", to: "#A7F3D0", pattern: "dots",    bonus: 0 },
    { id: "ocean",    name: "Океан",     rarity: "Редкий",      from: "#0EA5E9", to: "#1D4ED8", pattern: "waves",   bonus: 0.10 },
    { id: "sunset",   name: "Закат",     rarity: "Редкий",      from: "#F59E0B", to: "#7C3AED", pattern: "glow",    bonus: 0.10 },
    { id: "forest",   name: "Лес",       rarity: "Редкий",      from: "#16A34A", to: "#064E3B", pattern: "leaves",  bonus: 0.10 },
    { id: "neon",     name: "Неон",      rarity: "Редкий",      from: "#EC4899", to: "#06B6D4", pattern: "grid",    bonus: 0.10 },
    { id: "aurora",   name: "Аврора",    rarity: "Эпический",   from: "#22D3EE", to: "#A855F7", pattern: "aurora",  bonus: 0.25 },
    { id: "sakura",   name: "Сакура",    rarity: "Эпический",   from: "#F9A8D4", to: "#FB7185", pattern: "petals",  bonus: 0.25 },
    { id: "golden",   name: "Золото",    rarity: "Эпический",   from: "#FDE68A", to: "#D97706", pattern: "rays",    bonus: 0.25 },
    { id: "frost",    name: "Лёд",       rarity: "Эпический",   from: "#BAE6FD", to: "#3B82F6", pattern: "shards",  bonus: 0.25 },
    { id: "crimson",  name: "Багрянец",  rarity: "Легендарный", from: "#7F1D1D", to: "#EF4444", pattern: "embers",  bonus: 0.60 },
    { id: "emerald",  name: "Изумруд",   rarity: "Легендарный", from: "#065F46", to: "#34D399", pattern: "sparkle", bonus: 0.60 },
    { id: "cosmic",   name: "Космос",    rarity: "Легендарный", from: "#1E1B4B", to: "#7C3AED", pattern: "galaxy",  bonus: 0.60 },
    { id: "mythic",   name: "Миф",       rarity: "Мифический",  from: "#4A00E0", to: "#FFD400", pattern: "mythic",  bonus: 1.50 }
  ];

  var BACKDROP_RARITY = [
    { name: "Обычный",     from: "#9CA3AF", to: "#CBD5E1", bonus: 0 },
    { name: "Редкий",      from: "#38BDF8", to: "#2563EB", bonus: 0.10 },
    { name: "Эпический",   from: "#EC4899", to: "#7C3AED", bonus: 0.25 },
    { name: "Легендарный", from: "#EF4444", to: "#F59E0B", bonus: 0.60 },
    { name: "Мифический",  from: "#FFD400", to: "#4A00E0", bonus: 1.50 }
  ];

  var BACKDROP_ORDER = ["Обычный", "Редкий", "Эпический", "Легендарный", "Мифический"];

  // Бонус фона по его id (0..1.5) — для расчёта стоимости/продажи.
  function backdropBonus(id) {
    for (var i = 0; i < BACKDROPS.length; i++) if (BACKDROPS[i].id === id) return BACKDROPS[i].bonus;
    return 0;
  }
  function backdropById(id) {
    for (var i = 0; i < BACKDROPS.length; i++) if (BACKDROPS[i].id === id) return BACKDROPS[i];
    return BACKDROPS[0];
  }
  function rarityByPrice(price) {
    price = +price || 0;
    for (var i = 0; i < RARITIES.length; i++) if (price >= RARITIES[i].min && price <= RARITIES[i].max) return RARITIES[i];
    return RARITIES[0];
  }
  function rarityByName(name) {
    for (var i = 0; i < RARITIES.length; i++) if (RARITIES[i].name === name) return RARITIES[i];
    return null;
  }
  // Стоимость подарка с учётом фона; продажа — минус комиссия (по умолчанию 20%).
  function giftValue(price, backdropId, commission) {
    var bonus = backdropBonus(backdropId);
    return Math.round(price * (1 + bonus));
  }
  function giftSellPrice(price, backdropId, commission) {
    var c = commission == null ? 20 : commission;
    return Math.round(giftValue(price, backdropId) * (100 - c) / 100);
  }

  g.SANDI_GIFTS = {
    RARITIES: RARITIES,
    BACKDROPS: BACKDROPS,
    BACKDROP_RARITY: BACKDROP_RARITY,
    BACKDROP_ORDER: BACKDROP_ORDER,
    backdropBonus: backdropBonus,
    backdropById: backdropById,
    rarityByPrice: rarityByPrice,
    rarityByName: rarityByName,
    giftValue: giftValue,
    giftSellPrice: giftSellPrice
  };
})(typeof window !== "undefined" ? window : globalThis);
