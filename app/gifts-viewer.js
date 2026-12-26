/* Sandi 2.4 — 3D-просмотр подарка (модальное окно): живая модель Three.js, авто-вращение,
   вращение мышью/пальцем, фон-градиент с узором, информация и кнопки действий по контексту.
   ES-модуль; грузится только по требованию из gifts.js (three.js тоже приходит только здесь). */
import * as THREE from "./three.module.min.js";
import * as Kit from "./gifts-kit.js";
import { getRecipe } from "./gifts-models.js";

const DEG = Math.PI / 180;
const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const fmtNum = (n) => String(+n || 0).replace(/\B(?=(\d{3})+(?!\d))/g, "\u00A0");
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const pct = (b) => { const n = Math.round((+b || 0) * 100); return n <= 0 ? "0%" : "+" + n + "%"; };
const sg = () => (typeof window !== "undefined" && window.SANDI_GIFTS) || {};

let overlay = null;
let stage = null;
let modelRoot = null;
let raf = 0;
let abortCtl = null;
let closingTimer = 0;
let prevFocus = null;
let current = null;
let activeSkin = "classic"; // стиль, примеренный в открытом 3D-просмотре (клик по списку стилей)

function el(id) { return overlay ? overlay.querySelector(id) : null; }

function actionButtons(actions) {
  if (!actions || !actions.length) actions = [{ id: "close", label: "Закрыть", kind: "ghost", close: true }];
  return actions.map((a, i) => {
    const kind = a.kind === "primary" ? "primary" : a.kind === "danger" ? "danger" : "ghost";
    return `<button type="button" class="gv-btn gv-btn--${kind}" data-gact="${esc(a.id)}" data-i="${i}">${esc(a.label || "ОК")}</button>`;
  }).join("");
}

function factsHtml(g, ctx) {
  const out = [];
  if (g.supply != null) out.push(`<span>Тираж: <b>${fmtNum(g.supply)}</b></span>`);
  if (g.left != null && ctx !== "mine" && ctx !== "result") out.push(`<span>Осталось: <b>${fmtNum(g.left)}</b></span>`);
  if (g.issued != null && (ctx === "mine" || ctx === "result")) out.push(`<span>Выпущено: <b>${fmtNum(g.issued)}</b></span>`);
  if (g.issued != null && ctx === "chat") out.push(`<span>Выпущено: <b>${fmtNum(g.issued)}</b></span>`);
  if (!out.length) return "";
  return `<div class="gview-facts">${out.join("")}</div>`;
}

function valueTablesHtml(g, ctx) {
  const S = sg();
  const bds = S.BACKDROPS || [];
  const sks = S.SKINS || [];
  if (!bds.length || !sks.length) return "";
  const price = +g.price || 0;
  const curBd = g.backdrop && g.backdrop !== "showcase" ? g.backdrop : "classic";
  const curSk = g.skin || "classic";
  const bdBonus = (id) => { const x = bds.find((b) => b.id === id); return x ? +x.bonus || 0 : 0; };
  const skBonus = (id) => { const x = sks.find((s) => s.id === id); return x ? +x.bonus || 0 : 0; };
  const cb = bdBonus(curBd), cs = skBonus(curSk);
  const bdRows = bds.map((b) => {
    const val = Math.round(price * (1 + (+b.bonus || 0)) * (1 + cs));
    const on = b.id === curBd && g.backdrop !== "showcase";
    return `<span class="gv-vopt${on ? " on" : ""}"><i class="gv-dot" style="--c1:${esc(b.from)};--c2:${esc(b.to)}"></i><b>${esc(b.name)}</b><em>${pct(b.bonus)}</em><span>${fmtNum(val)}</span></span>`;
  }).join("");
  // Стили кликабельны: примеряют все 14 скинов (включая «Классику») на любом подарке в 3D
  // и в 2D-фолбэке. Разметка — кнопки data-vskin; обработчик в openGiftViewer/applyViewerSkin.
  const skRows = sks.map((s) => {
    const val = Math.round(price * (1 + cb) * (1 + (+s.bonus || 0)));
    const on = s.id === curSk;
    return `<button type="button" class="gv-vopt gv-vopt--sk${on ? " on" : ""}" data-vskin="${esc(s.id)}" aria-pressed="${on ? "true" : "false"}" title="Примерить стиль «${esc(s.name)}»"><i class="gv-dot" style="--c1:${esc(s.from)};--c2:${esc(s.to)}"></i><b>${esc(s.name)}</b><em>${pct(s.bonus)}</em><span>${fmtNum(val)}</span></button>`;
  }).join("");
  const openAttr = ctx === "catalog" || ctx === "preview" ? " open" : "";
  const curBdTxt = g.backdrop === "showcase" ? "витрина" : esc(g.backdropName || "—");
  return `<details class="gview-values"${openAttr}>
    <summary>Ценность фонов и стилей <small>цена × (1 + фон) × (1 + стиль)</small></summary>
    <div class="gv-vnote">Ценность = <b>${fmtNum(price)}</b> × (1 + бонус фона) × (1 + бонус стиля). Сейчас: фон ${curBdTxt} (${pct(cb)})${g.backdrop === "showcase" ? "" : " и стиль «" + esc(g.skinName || "Классика") + "» (" + pct(cs) + ")"}${g.value != null && ctx !== "catalog" ? " → <b>" + fmtNum(g.value) + "</b> scoins" : ""}.</div>
    <div class="gv-vhead"><b>Фоны</b><em>${bds.length} шт. · ценность с текущим стилем${cs ? " «" + esc(g.skinName) + "»" : ""}</em></div>
    <div class="gv-vgrid">${bdRows}</div>
    <div class="gv-vhead"><b>Стили</b><em>${sks.length} шт. · ценность с текущим фоном${cb ? " «" + esc(g.backdropName) + "»" : ""}</em></div>
    <div class="gv-vgrid gv-vgrid--skins">${skRows}</div>
  </details>`;
}

function valueFactsHtml(g, ctx) {
  if (ctx === "catalog" || ctx === "preview") return "";
  if (g.value == null) return "";
  const S = sg();
  const bd = (S.BACKDROPS || []).find((b) => b.id === g.backdrop);
  const sk = (S.SKINS || []).find((s) => s.id === g.skin);
  const base = +g.price || 0;
  const bdBonus = bd ? +bd.bonus || 0 : 0;
  const skBonus = sk ? +sk.bonus || 0 : 0;
  const addBd = Math.round(base * bdBonus * (1 + skBonus));
  const addSk = Math.round(base * (1 + bdBonus) * skBonus);
  return `<div class="gview-value"><span>Ценность</span><b>${fmtNum(g.value)} scoins</b><em>цена ${fmtNum(base)}${addBd ? " + фон " + fmtNum(addBd) : ""}${addSk ? " + стиль " + fmtNum(addSk) : ""}</em></div>`;
}

function buildHtml(opts) {
  const g = opts.gift;
  const ctx = opts.context || "chat";
  const isCatalog = ctx === "catalog";
  const showNum = (ctx !== "catalog" && ctx !== "preview") || g.num > 0;
  const numChip = showNum
    ? (g.num > 0 ? `<span class="gview-num">#${g.num}</span>` : `<span class="gview-num off">#—</span>`)
    : "";
  const priceValue = isCatalog ? g.price : g.value;
  const priceLabel = isCatalog ? "Цена от" : "Ценность";
  const rar = `<span class="gv-chip gv-rar" style="--rfrom:${esc(g.rfrom)};--rto:${esc(g.rto)}"><i></i>${esc(g.rarity)}</span>`;
  const bd = `<span class="gv-chip gv-bd"><i class="gv-dot" style="--c1:${esc(g.bfrom)};--c2:${esc(g.bto)}"></i>${esc(g.backdropName)}</span>`;
  const skChip = !isCatalog
    ? `<span class="gv-chip gv-skin" style="--sfrom:${esc(g.sfrom)};--sto:${esc(g.sto)}"><i class="gv-dot" style="--c1:${esc(g.sfrom)};--c2:${esc(g.sto)}"></i>${esc(g.skinName || "Классика")}</span>`
    : "";
  const val = `<span class="gv-chip gv-val" title="${priceLabel}${isCatalog ? "" : " с учётом фона и стиля"}">${isCatalog ? "от " : ""}${fmtNum(priceValue)} scoins</span>`;
  return `
  <div class="gview-scrim" data-gview-close></div>
  <div class="gview-card pat-${esc(g.pattern || "glow")}" style="--gfrom:${esc(g.bfrom)};--gto:${esc(g.bto)};--rfrom:${esc(g.rfrom)};--rto:${esc(g.rto)};--rglow:${esc(g.rglow)};--sfrom:${esc(g.sfrom || g.rfrom)};--sto:${esc(g.sto || g.rto)}" data-gift="${esc(g.giftId)}" role="document">
    <div class="gview-bg" aria-hidden="true"></div>
    <button type="button" class="gview-x" data-gview-close aria-label="Закрыть 3D-просмотр">✕</button>
    <span class="gview-tag" aria-hidden="true">3D</span>
    <div class="gview-stage" id="gviewStage">
      <span class="gview-glow" aria-hidden="true"></span>
      <span class="gview-floor" aria-hidden="true"></span>
      <canvas id="gviewCanvas" aria-label="3D-модель подарка «${esc(g.title)}»"></canvas>
      <div class="gview-fallback" id="gviewFallback" hidden>
        <span class="gview-fb-emoji">${esc(g.emoji)}</span>
        <img class="gview-fb-img" src="gifts/${esc(g.model || g.giftId)}.png" alt="" draggable="false" data-gift-id="${esc(g.model || g.giftId)}" data-gift-skin="${esc(g.skin || "classic")}" data-gift-backdrop="${esc(g.backdrop || "classic")}">
        <small>3D-модель недоступна на этом устройстве</small>
      </div>
      <div class="gview-loading" id="gviewLoading"><i class="gview-spin"></i><span>Собираем 3D…</span></div>
    </div>
    <div class="gview-hint" id="gviewHint"><i></i>Потяните, чтобы повернуть</div>
    <div class="gview-info">
      <div class="gview-title-row">
        <h2>${esc(g.title)}</h2>
        ${numChip}
      </div>
      <div class="gview-chips">${rar}${bd}${skChip}${val}</div>
      ${valueFactsHtml(g, ctx)}
      ${factsHtml(g, ctx)}
      ${valueTablesHtml(g, ctx)}
      <div class="gview-actions">${actionButtons(opts.actions)}</div>
    </div>
  </div>`;
}

function showFallback(reason) {
  const fb = el("#gviewFallback");
  if (fb) fb.hidden = false;
  const canvas = el("#gviewCanvas");
  if (canvas) canvas.style.display = "none";
  const loading = el("#gviewLoading");
  if (loading) loading.hidden = true;
  const hint = el("#gviewHint");
  if (hint) hint.hidden = true;
  overlay?.classList.add("no3d");
  const img = el(".gview-fb-img");
  const emoji = el(".gview-fb-emoji");
  if (img) {
    // если PNG модели есть — показываем её вместо эмодзи; если нет — остаётся эмодзи
    const reveal = () => { if (img.naturalWidth > 0) { img.style.display = "block"; if (emoji) emoji.style.display = "none"; } };
    img.addEventListener("load", reveal, { once: true });
    img.addEventListener("error", () => { img.style.display = "none"; if (emoji) emoji.style.display = ""; }, { once: true });
    if (!img.getAttribute("src") || /gifts\/\.png$/.test(img.getAttribute("src"))) img.style.display = "none";
    // картинка могла уже загрузиться (base/скин из кэша GiftSkin) до показа фолбэка — тогда load не придёт
    if (img.complete) reveal();
  }
  if (reason) console.warn("[gifts-viewer] 3D fallback:", reason);
}

// Примерка стиля в открытом просмотре: applySkin идемпотентен (classic = возврат к базе),
// поэтому один и тот же подарок можно перекрашивать во все 14 скинов без пересборки сцены.
function applyViewerSkin(skinId) {
  const gift = current && current.gift;
  if (!gift || !overlay) return;
  skinId = String(skinId || "classic").trim().toLowerCase() || "classic";
  activeSkin = skinId;
  const S = sg();
  const def = skinId === "classic" ? null : ((S.SKINS || []).find((s) => s.id === skinId) || { id: skinId });
  if (modelRoot && typeof Kit.applySkin === "function") {
    try { Kit.applySkin(modelRoot, def); } catch (e) { console.warn("[gifts-viewer] applySkin:", e); }
  }
  // 2D-фолбэк (если WebGL/3D недоступны): перекрашиваем PNG через GiftSkin
  const fb = el(".gview-fb-img");
  if (fb) {
    if (fb.getAttribute("data-gift-skin") !== skinId) {
      fb.setAttribute("data-gift-skin", skinId);
      try { if (window.GiftSkin) window.GiftSkin.enhance(overlay, true); } catch (e) { }
    }
  }
  // подсветка выбранного стиля и чип в шапке
  overlay.querySelectorAll("[data-vskin]").forEach((b) => {
    const on = b.getAttribute("data-vskin") === skinId;
    b.classList.toggle("on", on);
    b.setAttribute("aria-pressed", on ? "true" : "false");
  });
  const chip = el(".gv-skin");
  if (chip) {
    const sd = (S.SKINS || []).find((s) => s.id === skinId);
    chip.style.setProperty("--sfrom", (sd && sd.from) || "#94A3B8");
    chip.style.setProperty("--sto", (sd && sd.to) || "#E2E8F0");
    chip.innerHTML = `<i class="gv-dot" style="--c1:${esc((sd && sd.from) || "#94A3B8")};--c2:${esc((sd && sd.to) || "#E2E8F0")}"></i>${esc((sd && sd.name) || "Классика")}`;
  }
}

function start3d(gift) {
  const canvas = el("#gviewCanvas");
  const stageEl = el("#gviewStage");
  activeSkin = String(gift.skin || "classic").trim().toLowerCase() || "classic";
  if (!canvas || !stageEl) throw new Error("no canvas");
  const recipe = getRecipe(gift.giftId || gift.model);
  if (!recipe) throw new Error("no recipe for " + (gift.giftId || gift.model));
  const w = Math.max(180, Math.round(stageEl.clientWidth || 320));
  const h = Math.max(180, Math.round(stageEl.clientHeight || w));
  stage = Kit.createStage(canvas, w);
  const dpr = Math.min(window.devicePixelRatio || 1, 2);
  stage.renderer.setPixelRatio(dpr);
  stage.renderer.setSize(w, h, false);
  stage.camera.aspect = w / h;
  stage.camera.updateProjectionMatrix();
  const raw = Kit.buildRawGroup(recipe);
  // 2.5: скин (стиль) — перекрашиваем материалы до вписывания в кадр
  let skinDef = gift.skinDef;
  if (!skinDef && gift.skin && gift.skin !== "classic") {
    const S = sg();
    skinDef = (S.SKINS || []).find((s) => s.id === gift.skin) || null;
  }
  if (skinDef && gift.skin && gift.skin !== "classic" && typeof Kit.applySkin === "function") {
    try { Kit.applySkin(raw, skinDef); } catch (e) { console.warn("[gifts-viewer] applySkin:", e); }
  }
  const outer = Kit.fitGroup(raw, 2.35);
  const yaw = new THREE.Group();
  yaw.add(outer);
  const startYaw = (recipe.yaw != null ? recipe.yaw : -24) * DEG;
  yaw.rotation.y = startYaw;
  stage.scene.add(yaw);
  modelRoot = yaw;

  let rotY = startYaw, rotX = 0, targetTilt = 0;
  let dragging = false, pointerId = null, lastX = 0, lastY = 0, lastInteract = 0;
  let prev = performance.now();
  const AUTO = 0.52; // рад/с — лёгкое авто-вращение
  const hint = el("#gviewHint");
  const hideHint = () => { if (hint) hint.classList.add("gone"); };

  const onDown = (e) => {
    if (e.button != null && e.button !== 0 && e.pointerType === "mouse") return;
    if (pointerId != null) return;
    pointerId = e.pointerId;
    dragging = true;
    lastX = e.clientX; lastY = e.clientY;
    lastInteract = performance.now();
    hideHint();
    canvas.classList.add("grabbing");
    try { canvas.setPointerCapture(e.pointerId); } catch {}
    e.preventDefault();
  };
  const onMove = (e) => {
    if (!dragging || e.pointerId !== pointerId) return;
    const dx = e.clientX - lastX, dy = e.clientY - lastY;
    lastX = e.clientX; lastY = e.clientY;
    rotY += dx * 0.011;
    targetTilt = clamp(targetTilt + dy * 0.0055, -0.55, 0.6);
    lastInteract = performance.now();
    e.preventDefault();
  };
  const onUp = (e) => {
    if (e.pointerId !== pointerId) return;
    dragging = false; pointerId = null; lastInteract = performance.now();
    canvas.classList.remove("grabbing");
    try { canvas.releasePointerCapture(e.pointerId); } catch {}
  };
  canvas.addEventListener("pointerdown", onDown);
  canvas.addEventListener("pointermove", onMove);
  canvas.addEventListener("pointerup", onUp);
  canvas.addEventListener("pointercancel", onUp);
  canvas.addEventListener("lostpointercapture", onUp);
  // перетаскивание не должно выделять текст/скроллить страницу
  canvas.addEventListener("dragstart", (e) => e.preventDefault());

  const tick = (now) => {
    raf = requestAnimationFrame(tick);
    const dt = Math.min(0.05, Math.max(0, (now - prev) / 1000));
    prev = now;
    if (!dragging && now - lastInteract > 900) rotY += AUTO * dt; // авто-вращение после паузы
    rotX += (targetTilt - rotX) * 0.12;
    yaw.rotation.y = rotY;
    yaw.rotation.x = rotX;
    outer.position.y = Math.sin(now / 1100) * 0.05; // лёгкое парение
    outer.rotation.z = Math.sin(now / 1700) * 0.035;
    stage.renderer.render(stage.scene, stage.camera);
  };
  raf = requestAnimationFrame(tick);

  // размер сцены при повороте экрана / изменении окна
  const onResize = () => {
    if (!stage || !overlay) return;
    const nw = Math.max(180, Math.round(stageEl.clientWidth || 320));
    const nh = Math.max(180, Math.round(stageEl.clientHeight || nw));
    stage.renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
    stage.renderer.setSize(nw, nh, false);
    stage.camera.aspect = nw / nh;
    stage.camera.updateProjectionMatrix();
  };
  window.addEventListener("resize", onResize, { signal: abortCtl.signal });

  // первый кадр уже нарисован — прячем загрузку
  stage.renderer.render(stage.scene, stage.camera);
  const loading = el("#gviewLoading");
  if (loading) loading.hidden = true;
  overlay.classList.add("ready");
}

export function openGiftViewer(opts) {
  return new Promise((resolve) => {
    if (!opts || !opts.gift) return resolve(null);
    if (overlay) closeGiftViewer(true);
    clearTimeout(closingTimer);
    current = opts;
    prevFocus = document.activeElement;
    abortCtl = new AbortController();
    activeSkin = String(opts.gift.skin || "classic").trim().toLowerCase() || "classic";

    const node = document.createElement("div");
    node.className = "gview";
    node.id = "gview";
    node.setAttribute("role", "dialog");
    node.setAttribute("aria-modal", "true");
    node.setAttribute("aria-label", "3D-просмотр подарка «" + opts.gift.title + "»");
    node.innerHTML = buildHtml(opts);
    document.body.appendChild(node);
    overlay = node;
    document.documentElement.classList.add("gview-open");

    // закрытие: крестик, фон, Esc
    node.querySelectorAll("[data-gview-close]").forEach((b) => b.addEventListener("click", () => closeGiftViewer()));
    document.addEventListener("keydown", (e) => {
      if (e.key === "Escape") { e.preventDefault(); closeGiftViewer(); }
    }, { signal: abortCtl.signal });

    // примерка стилей: 14 скинов на любом подарке (клик по строке в «Ценность фонов и стилей»)
    node.querySelectorAll("[data-vskin]").forEach((b) => b.addEventListener("click", () => {
      applyViewerSkin(b.getAttribute("data-vskin"));
    }));

    // кнопки действий по контексту
    node.querySelectorAll("[data-gact]").forEach((b) => b.addEventListener("click", () => {
      const act = (opts.actions || []).find((a) => String(a.id) === b.dataset.gact);
      if (!act) { closeGiftViewer(); return; }
      if (b.dataset.busy) return;
      b.dataset.busy = "1";
      if (act.close !== false) closeGiftViewer();
      if (typeof opts.onAction === "function") {
        try { Promise.resolve(opts.onAction(act.id, opts.gift)).catch(() => {}); } catch {}
      }
    }));

    // 3D: сначала даём браузеру отрисовать окно, потом поднимаем сцену
    requestAnimationFrame(() => {
      if (overlay !== node) return;
      try {
        start3d(opts.gift);
      } catch (e) {
        showFallback(e && e.message);
      }
      try {
        const closeBtn = node.querySelector(".gview-x");
        if (closeBtn && closeBtn.focus) closeBtn.focus({ preventScroll: true });
      } catch {}
      resolve(node);
    });
  });
}

export function closeGiftViewer(immediate) {
  if (!overlay) return;
  const node = overlay;
  overlay = null;
  current = null;
  cancelAnimationFrame(raf); raf = 0;
  try { abortCtl && abortCtl.abort(); } catch {}
  abortCtl = null;
  // освобождаем GPU-ресурсы
  try {
    if (modelRoot) {
      if (stage && stage.scene) stage.scene.remove(modelRoot);
      Kit.disposeGroup(modelRoot);
      modelRoot = null;
    }
    if (stage) {
      try { stage.scene.environment?.dispose?.(); } catch {}
      try { stage.scene.clear?.(); } catch {}
      try { stage.renderer.dispose(); } catch {}
      try { stage.renderer.forceContextLoss?.(); } catch {}
      stage = null;
    }
  } catch {}
  document.documentElement.classList.remove("gview-open");
  try {
    if (prevFocus && prevFocus.isConnected && prevFocus.focus) prevFocus.focus({ preventScroll: true });
  } catch {}
  if (immediate) {
    node.remove();
    return;
  }
  node.classList.add("closing");
  closingTimer = window.setTimeout(() => { try { node.remove(); } catch {} }, 170);
}

export function isGiftViewerOpen() { return !!overlay; }

// для отладки/автотестов (не является публичным API)
if (typeof window !== "undefined") {
  window.__giftViewerOpen = isGiftViewerOpen;
  window.__giftViewerClose = closeGiftViewer;
}
