// Sandi (телефон и веб): то, что есть в программе для ПК, — английский язык, оформление (тема, цвета, стекло, анимации),
// звук уведомлений, управление каналом (для владельца и админов), поиск в переписке.
"use strict";

// ======================= СНЕГ =======================
// Снежинки падают поверх фона и пузырей сообщений. По умолчанию включён; выключается в настройках.
let snowRaf = 0, snowFlakes = [], snowW = 0, snowH = 0, snowLast = 0;
function snowOn() { return store.get("snow") !== "0"; }
function snowStop() {
  if (snowRaf) { cancelAnimationFrame(snowRaf); snowRaf = 0; }
  const c = document.getElementById("snowCanvas");
  if (c) c.remove();
  snowFlakes = []; snowW = 0; snowH = 0;
}
function snowInit(w, h) {
  const n = Math.max(26, Math.min(70, Math.round(w * h / 16000)));
  const rnd = (a, b) => a + Math.random() * (b - a);
  snowFlakes = Array.from({ length: n }, () => ({
    x: rnd(0, w), y: rnd(0, h), r: rnd(1.1, 3.2), vy: rnd(18, 55), vx: rnd(-12, 12), ph: rnd(0, Math.PI * 2), sp: rnd(0.6, 1.8), a: rnd(0.35, 0.85),
  }));
}
function snowLoop(ts) {
  snowRaf = 0;
  if (!snowOn()) { snowStop(); return; }
  const c = document.getElementById("snowCanvas");
  if (!c) return;
  if (document.body.classList.contains("in-chat") && !document.hidden && c.clientWidth > 0) {
    const dpr = Math.min(2, window.devicePixelRatio || 1);
    const w = c.clientWidth, h = c.clientHeight;
    if (snowW !== w || snowH !== h) {
      snowW = w; snowH = h; c.width = Math.round(w * dpr); c.height = Math.round(h * dpr);
      snowInit(w, h); snowLast = 0;
    }
    const ctx = c.getContext("2d");
    ctx.setTransform(dpr, 0, 0, dpr, 0, 0);
    ctx.clearRect(0, 0, w, h);
    const dt = Math.min(0.05, (ts - (snowLast || ts)) / 1000); snowLast = ts;
    const light = document.documentElement.classList.contains("light");
    for (const f of snowFlakes) {
      f.y += f.vy * dt;
      f.x += Math.sin(ts / 900 * f.sp + f.ph) * 14 * dt + f.vx * dt;
      if (f.y > h + 6) { f.y = -6; f.x = Math.random() * w; }
      if (f.x < -8) f.x = w + 8; else if (f.x > w + 8) f.x = -8;
      const al = f.a * (0.65 + 0.35 * Math.sin(ts / 700 * f.sp + f.ph));
      if (light) {
        ctx.fillStyle = "rgba(92,122,196," + (al * 0.55).toFixed(3) + ")";
        ctx.beginPath(); ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2); ctx.fill();
        ctx.fillStyle = "rgba(255,255,255," + (al * 0.85).toFixed(3) + ")";
        ctx.beginPath(); ctx.arc(f.x - f.r * 0.25, f.y - f.r * 0.25, f.r * 0.55, 0, Math.PI * 2); ctx.fill();
      } else {
        ctx.fillStyle = "rgba(255,255,255," + al.toFixed(3) + ")";
        ctx.beginPath(); ctx.arc(f.x, f.y, f.r, 0, Math.PI * 2); ctx.fill();
      }
    }
  } else { snowLast = 0; }
  snowRaf = requestAnimationFrame(snowLoop);
}
function applySnow() {
  const chat = document.getElementById("chat");
  if (!chat) return;
  if (!snowOn()) { snowStop(); return; }
  if (!document.getElementById("snowCanvas")) {
    const c = document.createElement("canvas");
    c.id = "snowCanvas";
    chat.appendChild(c);
  }
  if (!snowRaf) snowRaf = requestAnimationFrame(snowLoop);
}


// ======================= ОФОРМЛЕНИЕ =======================
const LOOK_DEFAULT = { theme: "dark", c1: "#3F48CC", c2: "#22B14C", glass: 1, anim: true };
const LOGO_COLORS = ["#3F48CC", "#2563EB", "#1D4ED8", "#0EA5E9", "#06B6D4", "#14B8A6", "#22B14C", "#10B981", "#16A34A", "#84CC16", "#65A30D", "#A3E635", "#FACC15", "#F59E0B", "#F97316", "#FB923C", "#EF4444", "#DC2626", "#F43F5E", "#DB2777", "#EC4899", "#F472B6", "#A855F7", "#9333EA", "#7C3AED", "#6366F1", "#4F46E5", "#818CF8", "#64748B", "#475569", "#0F766E", "#0D9488", "#B45309", "#7E22CE", "#BE123C", "#1E40AF", "#FF0000", "#8B0000", "#FFFFFF", "#000000"];
function look() {
  let l = {}; try { l = JSON.parse(store.get("look") || "{}"); } catch {}
  return { ...LOOK_DEFAULT, ...l };
}
function saveLook(l) { store.set("look", JSON.stringify(l)); applyLook(); }
function hexA(hex, a) { const n = parseInt(hex.slice(1), 16); return `rgba(${n >> 16},${(n >> 8) & 255},${n & 255},${a})`; }
function lighten(hex, k) { const n = parseInt(hex.slice(1), 16); const f = (x) => Math.round(x + (255 - x) * k); return `rgb(${f(n >> 16)},${f((n >> 8) & 255)},${f(n & 255)})`; }
// Яркость и контраст: белый/чёрный акценты не должны делать текст нечитаемым.
function relLum(hex) {
  const n = parseInt(hex.slice(1), 16);
  const f = (x) => { x /= 255; return x <= 0.03928 ? x / 12.92 : Math.pow((x + 0.055) / 1.055, 2.4); };
  return 0.2126 * f(n >> 16) + 0.7152 * f((n >> 8) & 255) + 0.0722 * f(n & 255);
}
function mixHex(hex, other, k) {
  const n = parseInt(hex.slice(1), 16), o = parseInt(other.slice(1), 16);
  const m = (a, b) => Math.round(a + (b - a) * k);
  return "#" + [m(n >> 16, o >> 16), m((n >> 8) & 255, (o >> 8) & 255), m(n & 255, o & 255)].map(x => x.toString(16).padStart(2, "0")).join("");
}
function ensureLum(hex, minL, maxL) {
  let c = hex, l = relLum(c), i = 0;
  while (l < minL && i < 24) { c = mixHex(c, "#FFFFFF", 0.12); l = relLum(c); i++; }
  i = 0;
  while (l > maxL && i < 24) { c = mixHex(c, "#000000", 0.12); l = relLum(c); i++; }
  return c;
}
function accentColors(c1, c2) {
  const l1 = relLum(c1), l2 = relLum(c2);
  const extreme = Math.abs(l1 - l2) > 0.55;
  const darkText = extreme ? (l1 + l2) > 0.8 : Math.min(l1, l2) >= 0.30;
  let g1 = c1, g2 = c2;
  if (darkText) { g1 = ensureLum(c1, 0.22, 1); g2 = ensureLum(c2, 0.22, 1); }
  else { g1 = ensureLum(c1, 0, 0.45); g2 = ensureLum(c2, 0, 0.45); }
  return {
    g1, g2,
    onAccent: darkText ? "#101630" : "#ffffff",
    onGreen: relLum(c2) > 0.45 ? "#101630" : "#ffffff",
    onBlue: relLum(c1) > 0.45 ? "#101630" : "#ffffff",
    shadow: extreme ? (darkText ? "0 1px 0 rgba(255,255,255,.5)" : "0 1px 2px rgba(0,0,0,.55)") : "none",
  };
}
function applyLook() {
  const l = look(), r = document.documentElement.style;
  const ac = accentColors(l.c1, l.c2);
  r.setProperty("--blue", l.c1); r.setProperty("--green", l.c2);
  r.setProperty("--blueL", lighten(l.c1, 0.45)); r.setProperty("--greenL", lighten(l.c2, 0.35));
  r.setProperty("--grad", `linear-gradient(110deg,${ac.g1},${ac.g2})`);
  r.setProperty("--onaccent", ac.onAccent); r.setProperty("--on-green", ac.onGreen); r.setProperty("--on-blue", ac.onBlue);
  r.setProperty("--accent-shadow", ac.shadow);
  const g = Math.max(0.3, Math.min(2, +l.glass || 1));
  const light = l.theme === "light";
  r.setProperty("--panel", light ? `rgba(20,30,70,${0.05 * g})` : `rgba(255,255,255,${0.05 * g})`);
  r.setProperty("--panel2", light ? `rgba(20,30,70,${0.09 * g})` : `rgba(255,255,255,${0.09 * g})`);
  document.documentElement.classList.toggle("light", light);
  document.documentElement.classList.toggle("noanim", !l.anim);
  const glow = document.querySelectorAll(".glow i");
  if (glow[0]) glow[0].style.background = l.c1;
  if (glow[1]) glow[1].style.background = l.c2;
  document.querySelector('meta[name="theme-color"]')?.setAttribute("content", light ? "#EEF1FA" : "#0E1226");
  applyWall();
    applySnow();
}
(function lookCss() {
  const s = document.createElement("style");
  s.textContent = `
  html.noanim *,html.noanim *::before,html.noanim *::after{animation:none!important;transition:none!important}
  html.light{--bg:#EEF1FA;--line:rgba(20,30,70,.12);--text:#141A33;--muted:#5A6386;--theirs:rgba(20,30,70,.08)}
  html.light body{background:#EEF1FA}
  html.light .glow i:first-child{opacity:.18}html.light .glow i:last-child{opacity:.14}
  html.light .chat-head,html.light .pinned{background:rgba(255,255,255,.75)}
  html.light .composer,html.light .recbar,html.light .subbar,html.light .stickers{background:rgba(255,255,255,.85)}
  html.light .sheet{background:#fff}
  html.light .sheet::before{background:rgba(20,30,70,.2)}
  html.light .search input,html.light .composer textarea,html.light label input,html.light .field{background:#fff}
  html.light .day{background:rgba(20,30,70,.08)}
  html.light .b.post{background:#ffffff;border-color:rgba(20,30,70,.16);color:#141A33}
html.light .pinned{background:#fff}
  html.light .b a{color:#1d4ed8}html.light .b.me a{color:var(--onaccent)}
  /* светлая тема: панели, которые были жёстко тёмными, тоже светлеют — иначе текст не читается */
  html.light .menu,html.light .toast{background:#fff;color:var(--text);border-color:rgba(20,30,70,.12);box-shadow:0 14px 34px -12px rgba(20,30,70,.35)}
  html.light .toast .tx span{color:var(--muted)}
  html.light .menu button:active{background:rgba(20,30,70,.08)}
  html.light .sheet{color:var(--text)}
  html.light .story .ring.seen,html.light .story .ring.empty{background:rgba(20,30,70,.16)}
  html.light .story .plus{background:rgba(20,30,70,.08)}
  html.light .tabs button{color:var(--text)}
  html.light .b.me{color:var(--onaccent)}
  html.light .switch input{background:#c3c9dc}
  html.light .auth-card{background:rgba(255,255,255,.8)}
  html.light .item:active,html.light .item.sel{background:${hexA("#3F48CC", .14)}}
  @media (min-width:760px){html.light #side{background:rgba(255,255,255,.45)}}
  .swatches{display:flex;flex-wrap:wrap;gap:8px;margin:8px 0 4px}
  .swatches button{width:30px;height:30px;border-radius:50%;border:2px solid rgba(128,128,128,.35)}
  .swatches button.on{border-color:var(--text);box-shadow:0 0 0 2px var(--bg) inset}
  .range{width:100%;accent-color:var(--green);margin:8px 0}
  .mem{display:flex;align-items:center;gap:10px;padding:8px 0;border-bottom:1px solid var(--line)}
  .mem .who{flex:1;min-width:0}.mem .who small{color:var(--muted)}
  .mem .ghost{padding:6px 10px;font-size:13px}
  .sheet textarea.field{resize:vertical;min-height:70px;font:inherit}
  .seg{display:flex;gap:8px;margin:8px 0}.seg button{flex:1;padding:10px;border-radius:12px;border:1px solid var(--line);background:var(--panel)}
  .seg button.on{background:var(--grad);color:var(--onaccent);text-shadow:var(--accent-shadow);border-color:transparent}
  .lbl{display:block;color:var(--muted);font-size:13px;margin:14px 2px 0}`;
  document.head.appendChild(s);
})();
applyLook();
applySnow();

// ======================= ЗВУК УВЕДОМЛЕНИЙ =======================
let soundCtx = null;
function playPing() {
  if (store.get("sound") === "0") return;
  try {
    soundCtx = soundCtx || new (window.AudioContext || window.webkitAudioContext)();
    const t = soundCtx.currentTime;
    [[880, 0], [1320, 0.12]].forEach(([f, d]) => {
      const o = soundCtx.createOscillator(), g = soundCtx.createGain();
      o.type = "sine"; o.frequency.value = f; o.connect(g); g.connect(soundCtx.destination);
      g.gain.setValueAtTime(0.0001, t + d); g.gain.exponentialRampToValueAtTime(0.18, t + d + 0.02);
      g.gain.exponentialRampToValueAtTime(0.0001, t + d + 0.25); o.start(t + d); o.stop(t + d + 0.3);
    });
  } catch {}
}
// новое уведомление во вкладке «Уведомления» — короткий звук (системные уведомления звенят сами)
const _addNotification = addNotification;
addNotification = function (...a) { _addNotification.apply(this, a); if (!document.hidden) playPing(); };

// ======================= АНГЛИЙСКИЙ ЯЗЫК =======================
// Переводим надписи прямо на экране по словарю (lang-en.js, тот же, что у программы для ПК).
// Текст сообщений, постов, имён и комментариев не трогаем.
const Lang = {
  on: () => store.get("lang") === "en",
  exact: null, re: null,
  init() {
    const d = window.SANDI_EN || {};
    this.exact = new Map(Object.entries(d));
    const keys = Object.keys(d).filter(k => k.length >= 4 && /[А-Яа-яЁё]/.test(k)).sort((a, b) => b.length - a.length);
    const escRe = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
    this.re = keys.length ? new RegExp("(^|[^А-Яа-яЁё])(" + keys.map(escRe).join("|") + ")(?![А-Яа-яЁё])", "g") : null;
  },
  tr(s) {
    if (!s || !/[А-Яа-яЁё]/.test(s)) return s;
    if (!this.exact) this.init();
    const t = s.trim();
    if (this.exact.has(t)) return s.replace(t, this.exact.get(t));
    if (!this.re) return s;
    return s.replace(this.re, (_, pre, k) => pre + this.exact.get(k));
  },
  skip(el) { return !!el?.closest?.(".b:not(.day) > :not(.meta), .b > .from, .item .p, .item .t, .comment p, .comment b, #chatTitle, .pinned span, [data-notr], textarea, script, style"); },
  // текст сообщения лежит прямо в .b (без обёртки) — его тоже не трогаем
  skipText(node) { const p = node.parentElement; return !p || this.skip(p) || (p.classList.contains("b") && !p.classList.contains("day")); },
  node(n) {
    if (n.nodeType === 3) { if (!this.skipText(n)) { const v = this.tr(n.nodeValue); if (v !== n.nodeValue) n.nodeValue = v; } return; }
    if (n.nodeType !== 1) return;
    if (n.tagName === "TEXTAREA") { const v = n.getAttribute("placeholder"); if (v) n.setAttribute("placeholder", this.tr(v)); return; }
    if (this.skip(n)) return;
    for (const a of ["placeholder", "title", "aria-label"]) if (n.hasAttribute?.(a)) { const v = n.getAttribute(a), t = this.tr(v); if (t !== v) n.setAttribute(a, t); }
    if (n.tagName === "INPUT" && (n.type === "button" || n.type === "submit")) n.value = this.tr(n.value);
    for (const c of n.childNodes) this.node(c);
  },
  observer: null,
  apply() {
    document.documentElement.lang = this.on() ? "en" : "ru";
    if (!this.on()) { this.observer?.disconnect(); this.observer = null; return; }
    this.node(document.body);
    document.title = this.tr(document.title);
    if (this.observer) return;
    this.observer = new MutationObserver((list) => {
      for (const m of list) {
        if (m.type === "characterData") this.node(m.target);
        else if (m.type === "attributes") this.node(m.target);
        else m.addedNodes.forEach(n => this.node(n));
      }
    });
    this.observer.observe(document.body, { childList: true, subtree: true, characterData: true, attributes: true, attributeFilter: ["placeholder", "title", "aria-label"] });
  },
};
// окна confirm/alert тоже по-английски
const _confirm = window.confirm.bind(window), _alert = window.alert.bind(window);
window.confirm = (m) => _confirm(Lang.on() ? Lang.tr(String(m)) : m);
window.alert = (m) => _alert(Lang.on() ? Lang.tr(String(m)) : m);
Lang.apply();

// ======================= ОБОИ ЧАТА =======================
const WALL_PRESETS = [
  ["Ночное небо", "linear-gradient(160deg,#0b1230,#123a2c)"],
  ["Закат", "linear-gradient(160deg,#2a1040,#5a1f2c)"],
  ["Океан", "linear-gradient(160deg,#04263f,#0a5257)"],
  ["Светлые", "linear-gradient(160deg,#eef2fa,#dfe9f5)"],
];
function wallValue() { try { return JSON.parse(store.get("wall") || "null"); } catch { return null; } }
function applyWall() {
  const r = document.documentElement.style;
  const w = wallValue();
  const light = document.documentElement.classList.contains("light");
  if (!w) { r.removeProperty("--wall"); r.removeProperty("--wall-shade"); return; }
  // Для готовых градиентов затемнение мягче (они подобраны под тему),
  // для своих фото — сильнее, чтобы текст читался на любом снимке.
  const preset = w.kind === "preset";
  const alpha = light ? (preset ? .16 : .66) : (preset ? .2 : .58);
  const shade = light ? `rgba(255,255,255,${alpha})` : `rgba(11,15,32,${alpha})`;
  r.setProperty("--wall", preset ? w.value : `url("${w.value}")`);
  r.setProperty("--wall-shade", `linear-gradient(${shade},${shade})`);
}
function setWall(w) { store.set("wall", w ? JSON.stringify(w) : null); applyWall(); }
// своё фото: уменьшаем и сохраняем в браузере (на каждом устройстве свои обои)
function pickWallpaper(file, done) {
  const img = new Image();
  img.onload = () => {
    const max = 1600, k = Math.min(1, max / Math.max(img.width, img.height));
    const c = document.createElement("canvas");
    c.width = Math.max(1, Math.round(img.width * k));
    c.height = Math.max(1, Math.round(img.height * k));
    c.getContext("2d").drawImage(img, 0, 0, c.width, c.height);
    const data = c.toDataURL("image/jpeg", 0.82);
    try { setWall({ kind: "image", value: data }); } catch { return toast("Фото слишком большое", "Выберите картинку поменьше", { err: true }); }
    toast("Обои установлены", "");
    done?.();
  };
  img.onerror = () => toast("Не удалось открыть картинку", "", { err: true });
  img.src = URL.createObjectURL(file);
}

// ======================= НАСТРОЙКИ: дополнительные пункты =======================
function moreSettingsHtml() {
  const l = look();
  const sw = (id, cur) => `<div class="swatches" id="${id}">${LOGO_COLORS.map(c => `<button data-c="${c}" class="${c.toLowerCase() === cur.toLowerCase() ? "on" : ""}" style="background:${c}" aria-label="${c}"></button>`).join("")}</div>`;
  return `
    <label class="switch"><span>🔊 Звук уведомлений</span><input type="checkbox" id="sSound" ${store.get("sound") === "0" ? "" : "checked"}></label>
    <button class="rowbtn" id="sTest">🔔 <span>Показать пример уведомления</span></button>
    <span class="lbl">Язык</span>
    <div class="seg" id="sLang"><button data-v="ru" class="${Lang.on() ? "" : "on"}">Русский</button><button data-v="en" class="${Lang.on() ? "on" : ""}">English</button></div>
    <span class="lbl">Тема</span>
    <div class="seg" id="sTheme"><button data-v="dark" class="${l.theme === "dark" ? "on" : ""}">Тёмная</button><button data-v="light" class="${l.theme === "light" ? "on" : ""}">Светлая</button></div>
    <span class="lbl">Первый цвет логотипа (верх)</span>${sw("sC1", l.c1)}
    <span class="lbl">Второй цвет логотипа (низ)</span>${sw("sC2", l.c2)}
    <span class="lbl">Плотность стекла</span><input type="range" class="range" id="sGlass" min="0.3" max="2" step="0.1" value="${l.glass}">
    <label class="switch"><span>✨ Плавные анимации</span><input type="checkbox" id="sAnim" ${l.anim ? "checked" : ""}></label>
      <label class="switch"><span>❄ Снег на фоне и сообщениях</span><input type="checkbox" id="sSnow" ${store.get("snow") === "0" ? "" : "checked"}></label>
    <span class="lbl">Обои чата</span>
    <div class="seg" id="sWall">${WALL_PRESETS.map(([n, g], i) => `<button data-w="${i}" class="${wallValue()?.kind === "preset" && wallValue()?.value === g ? "on" : ""}">${n}</button>`).join("")}</div>
    <button class="rowbtn" id="sWallPick">🖼 <span>Своё фото</span></button>
    <button class="rowbtn" id="sWallClear">✕ <span>Без обоев</span></button>
    <input type="file" id="sWallFile" accept="image/*" style="display:none">
    <button class="rowbtn" id="sReset">↺ <span>Сбросить оформление</span></button>`;
}
function bindMoreSettings(reopen) {
  const l = look();
  $("#sSound").onchange = (e) => { store.set("sound", e.target.checked ? "1" : "0"); if (e.target.checked) playPing(); };
  $("#sTest").onclick = () => {
    playPing(); vibrate(60);
    if (native?.testNotify) { native.testNotify(); toast("Проверка отправлена", "Системное уведомление появится сверху"); return; }
    toast("Sandi", "Так будут выглядеть уведомления о новых сообщениях.");
    if (native?.notify) native.notify("Sandi", Lang.on() ? Lang.tr("Так будут выглядеть уведомления о новых сообщениях.") : "Так будут выглядеть уведомления о новых сообщениях.", "");
  };
  $("#sLang").querySelectorAll("button").forEach(b => b.onclick = () => {
    store.set("lang", b.dataset.v);
    if (b.dataset.v === "en") Lang.apply(); else { store.set("lang", "ru"); location.reload(); return; } // обратно на русский — перезагрузка
    reopen();
  });
  $("#sTheme").querySelectorAll("button").forEach(b => b.onclick = () => { saveLook({ ...look(), theme: b.dataset.v }); reopen(); });
  $("#sC1").querySelectorAll("button").forEach(b => b.onclick = () => { saveLook({ ...look(), c1: b.dataset.c }); reopen(); });
  $("#sC2").querySelectorAll("button").forEach(b => b.onclick = () => { saveLook({ ...look(), c2: b.dataset.c }); reopen(); });
  $("#sGlass").oninput = (e) => saveLook({ ...look(), glass: +e.target.value });
  $("#sAnim").onchange = (e) => saveLook({ ...look(), anim: e.target.checked });
  $("#sSnow").onchange = (e) => { store.set("snow", e.target.checked ? "1" : "0"); applySnow(); };
  $("#sWall").querySelectorAll("button").forEach(b => b.onclick = () => {
    const preset = WALL_PRESETS[+b.dataset.w];
    setWall(preset ? { kind: "preset", value: preset[1] } : null);
    reopen();
  });
  $("#sWallPick").onclick = () => $("#sWallFile").click();
  $("#sWallFile").onchange = (e) => { const f = e.target.files?.[0]; if (f) pickWallpaper(f, reopen); e.target.value = ""; };
  $("#sWallClear").onclick = () => { setWall(null); toast("Обои убраны", ""); reopen(); };
  $("#sReset").onclick = () => { store.set("look", null); store.set("wall", null); store.set("snow", null); applyLook(); applySnow(); toast("Оформление сброшено", ""); reopen(); };
  void l;
}

// ======================= УПРАВЛЕНИЕ КАНАЛОМ =======================
async function channelManage(c) {
  let i;
  try { i = await api(`/channels/${c.id}`); } catch (e) { return errToast(e); }
  const owner = i.role === "owner";
  let pub = !!i.username;
  const m = /^emoji:(.+):(#[0-9A-Fa-f]{6}):(#[0-9A-Fa-f]{6})$/.exec(i.avatar || "");
  let emoji = m ? m[1] : "📢", grad = m ? [m[2], m[3]] : GRADS[0], avatar = i.avatar;
  let members = [];
  try { members = await api(`/channels/${c.id}/members`); } catch {}
  const roleName = (r) => r === "owner" ? "владелец" : r === "admin" ? "админ" : "";
  const draw = () => {
    openSheet(`<h3>Управление каналом</h3>
      <div class="center" id="mAv">${avatarHtml(avatar, i.title, 84)}</div>
      <div class="emoji-grid">${["📢", "📰", "🎮", "🎵", "⚽", "🏫", "💡", "🔥", "🚀", "❤️", "🌈", "⭐"].map(e => `<button data-e="${e}" class="${avatar === `emoji:${e}:${grad[0]}:${grad[1]}` ? "on" : ""}">${e}</button>`).join("")}</div>
      <div class="grad-row">${GRADS.map((g, k) => `<button data-g="${k}" style="background:linear-gradient(135deg,${g[0]},${g[1]})"></button>`).join("")}</div>
      <button class="ghost" id="mPhoto" style="margin-top:8px">Поставить фото…</button>
      <span class="lbl">Название</span><input class="field" id="mTitle" maxlength="80" value="${esc(i.title)}">
      <span class="lbl">Описание</span><textarea class="field" id="mAbout" maxlength="255">${esc(i.about || "")}</textarea>
      <span class="lbl">Тип канала</span>
      <div class="seg" id="mType"><button data-v="1" class="${pub ? "on" : ""}">Публичный</button><button data-v="0" class="${pub ? "" : "on"}">Частный</button></div>
      <div id="mLinkRow" class="${pub ? "" : "hidden"}"><input class="field" id="mLink" maxlength="32" placeholder="ссылка на канал" value="${esc(i.username || "")}" autocapitalize="off" spellcheck="false"></div>
      <label class="switch"><span>💬 Комментарии к постам</span><input type="checkbox" id="mComments" ${i.comments ? "checked" : ""}></label>
      <label class="switch"><span>✍ Подписывать посты (видно, кто из админов написал)</span><input type="checkbox" id="mSign" ${i.signatures ? "checked" : ""}></label>
      <button class="primary" id="mSave">Сохранить изменения</button><div class="msg" id="mMsg"></div>
      ${i.invite ? `<button class="rowbtn" id="mReset">🔗 <span>Сделать новую ссылку-приглашение</span></button>` : ""}
      <span class="lbl">Подписчики: ${members.length}</span>
      <div class="inline-send"><input class="field" id="mAdd" placeholder="@юзернейм" autocapitalize="off"><button class="ghost" id="mAddBtn">Добавить</button></div>
      ${members.map(x => `<div class="mem">${avatarHtml(x.avatar, x.username, 36, x.online)}<span class="who">@${esc(x.username)} <small>${roleName(x.role)}</small></span>
        ${x.role !== "owner" && x.username.toLowerCase() !== me.username.toLowerCase() ? `
          ${owner ? `<button class="ghost" data-admin="${esc(x.username)}" data-on="${x.role === "admin" ? 0 : 1}">${x.role === "admin" ? "Снять админа" : "Сделать админом"}</button>` : ""}
          ${owner ? `<button class="ghost" data-transfer="${esc(x.username)}">Передать канал</button>` : ""}
          ${owner || x.role === "sub" ? `<button class="ghost" data-kick="${esc(x.username)}">Убрать</button>` : ""}` : ""}</div>`).join("")}
      ${owner ? `<button class="rowbtn danger" id="mDelete">🗑 <span>Удалить канал</span></button>` : ""}`);
    fillImages($("#sheet"));
    const redrawAv = () => { $("#mAv").innerHTML = avatarHtml(avatar, i.title, 84); fillImages($("#mAv")); };
    $("#sheet").querySelectorAll("[data-e]").forEach(b => b.onclick = () => { emoji = b.dataset.e; avatar = `emoji:${emoji}:${grad[0]}:${grad[1]}`; redrawAv(); });
    $("#sheet").querySelectorAll("[data-g]").forEach(b => b.onclick = () => { grad = GRADS[+b.dataset.g]; avatar = `emoji:${emoji}:${grad[0]}:${grad[1]}`; redrawAv(); });
    $("#mPhoto").onclick = () => pickPhoto(async (blob) => { const up = await api("/media?kind=avatar", { method: "POST", body: blob }); avatar = "img:" + up.id; redrawAv(); });
    $("#mType").querySelectorAll("button").forEach(b => b.onclick = () => { pub = b.dataset.v === "1"; $("#mType").querySelectorAll("button").forEach(x => x.classList.toggle("on", x === b)); $("#mLinkRow").classList.toggle("hidden", !pub); });
    $("#mSave").onclick = async () => {
      try {
        await post(`/channels/${c.id}/edit`, { title: $("#mTitle").value.trim(), about: $("#mAbout").value.trim(), isPublic: pub,
          username: pub ? $("#mLink").value.trim().replace(/^@/, "") : null, avatar, comments: $("#mComments").checked, signatures: $("#mSign").checked });
        toast("Изменения сохранены", ""); closeSheet(); reloadChatsSoon();
        try { channelInfo = await api(`/channels/${c.id}`); c.title = channelInfo.title; c.avatar = channelInfo.avatar; renderHead(); } catch {}
      } catch (e) { $("#mMsg").textContent = e.message; }
    };
    $("#mReset")?.addEventListener("click", async () => {
      if (!confirm("Старая ссылка перестанет работать. Продолжить?")) return;
      try { await post(`/channels/${c.id}/invite/reset`); i = await api(`/channels/${c.id}`); toast("Новая ссылка готова", "+" + (i.invite || "")); } catch (e) { errToast(e); }
    });
    $("#mAddBtn").onclick = async () => {
      try { await post(`/channels/${c.id}/members`, { username: $("#mAdd").value.trim().replace(/^@/, "") }); toast("Подписчик добавлен", ""); channelManage(c); } catch (e) { errToast(e); }
    };
    $("#sheet").querySelectorAll("[data-admin]").forEach(b => b.onclick = async () => {
      try { await post(`/channels/${c.id}/admin`, { username: b.dataset.admin, admin: b.dataset.on === "1" }); channelManage(c); } catch (e) { errToast(e); }
    });
    $("#sheet").querySelectorAll("[data-transfer]").forEach(b => b.onclick = async () => {
      if (!confirm("Передать канал @" + b.dataset.transfer + "?")) return;
      try { await post(`/channels/${c.id}/transfer`, { username: b.dataset.transfer }); toast("Канал передан", "@" + b.dataset.transfer); closeSheet(); reloadChatsSoon(); } catch (e) { errToast(e); }
    });
    $("#sheet").querySelectorAll("[data-kick]").forEach(b => b.onclick = async () => {
      if (!confirm("Убрать @" + b.dataset.kick + " из канала?")) return;
      try { await post(`/channels/${c.id}/remove`, { username: b.dataset.kick }); channelManage(c); } catch (e) { errToast(e); }
    });
    $("#mDelete")?.addEventListener("click", async () => {
      if (!confirm("Удалить канал навсегда? Все посты пропадут.")) return;
      try { await post(`/channels/${c.id}/delete`); toast("Канал удалён", ""); closeSheet(); closeChat(); reloadChatsSoon(); } catch (e) { errToast(e); }
    });
  };
  draw();
}
// выбор фото с телефона: квадрат 256×256 JPEG (как у аватарок в программе для ПК)
function pickPhoto(onBlob) {
  const inp = document.createElement("input");
  inp.type = "file"; inp.accept = "image/*";
  inp.onchange = async () => {
    const f = inp.files?.[0]; if (!f) return;
    try {
      const img = await new Promise((res, rej) => { const im = new Image(); im.onload = () => res(im); im.onerror = rej; im.src = URL.createObjectURL(f); });
      const s = Math.min(img.width, img.height), cv = document.createElement("canvas");
      cv.width = cv.height = 256;
      cv.getContext("2d").drawImage(img, (img.width - s) / 2, (img.height - s) / 2, s, s, 0, 0, 256, 256);
      await onBlob(await new Promise(r => cv.toBlob(r, "image/jpeg", 0.88)));
    } catch (e) { errToast(e?.message ? e : new Error("Не удалось загрузить фото")); }
  };
  inp.click();
}

// ======================= ПОИСК В ПЕРЕПИСКЕ =======================
function searchInChat(c) {
  promptSheet("Что найти?", "Слово или фраза из сообщения", "", async (q) => {
    if (!q) return;
    const found = await api("/messages/search?q=" + encodeURIComponent(q));
    const mine = (found || []).filter(m => {
      const who = (m.chat || m.with || m.peer || m.from || "").toString().toLowerCase();
      const to = (m.to || "").toString().toLowerCase();
      const u = c.username.toLowerCase();
      return who === u || to === u || (m.from || "").toLowerCase() === u;
    });
    setTimeout(() => openSheet(`<h3>Найти в переписке</h3><p class="note">«${esc(q)}» · @${esc(c.username)}</p>
      ${mine.length ? mine.slice(0, 50).map(m => `<div class="comment"><div><b>@${esc(m.from || "")}</b> <small class="note">${timeOf(m.sentAt)}</small><p>${linkify(m.text || "")}</p></div></div>`).join("")
        : `<p class="note">Ничего не нашлось</p>`}`), 50);
  });
}
