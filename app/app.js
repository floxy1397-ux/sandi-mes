// Sandi для Android, iPhone/iPad и браузера: тот же сервер и те же запросы, что у программы для Windows.
"use strict";

// Сервер Sandi. Если приложение открыто с сайта Netlify (так его ставят на iPhone/iPad), запросы идут на сервер владельца.
const SANDI_SERVER = "https://entail-corned-sympathy.ngrok-free.dev";
// На внешних бесплатных хостингах (Netlify, GitHub Pages, Cloudflare Pages) интерфейс статический,
// поэтому API берём с нашего сервера. На своём сервере — тот же адрес (location.origin).
const EXTERNAL_HOST = /\.(netlify\.app|github\.io|pages\.dev)$/.test(location.hostname);
const API = window.SANDI_API || (EXTERNAL_HOST ? SANDI_SERVER : location.origin);
// iPhone и iPad (новые iPad называют себя «Mac», но у них есть сенсорный экран)
const IOS = /iPhone|iPad|iPod/.test(navigator.userAgent) || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
const STANDALONE = window.matchMedia?.("(display-mode: standalone)").matches || navigator.standalone === true;
if (IOS) document.documentElement.classList.add("ios");
// На iPhone клавиатура не уменьшает окно, а сдвигает его — подгоняем высоту под видимую часть, чтобы строка ввода была над клавиатурой.
if (IOS && window.visualViewport) {
  const vv = window.visualViewport, root = document.documentElement;
  const fit = () => {
    root.style.setProperty("--vvh", vv.height + "px");
    root.style.setProperty("--vvt", vv.offsetTop + "px");
    root.classList.toggle("kb", window.innerHeight - vv.height > 120); // клавиатура открыта
  };
  vv.addEventListener("resize", fit); vv.addEventListener("scroll", fit); fit();
}
// Оболочка приложения хранится на устройстве — открывается быстро и без интернета (в приложении для Android не нужно)
if (!window.SandiAndroid && "serviceWorker" in navigator && (location.protocol === "https:" || location.hostname === "localhost"))
  navigator.serviceWorker.register("sw.js").catch(() => {});
const STICKERS = ["😀","😂","🥰","😎","🤔","😭","😡","😴","👍","👎","👏","🙏","💪","🤝","🔥","✨","❤️","💙","💚","🎉","🎁","☕","🍕","🍰","🐱","🐶","🦊","🌈","⭐","🚀","✅","💯"];
const REACTIONS = ["👍","❤️","🔥","😂","😮","😢","🎉","👎"];
const GRADS = [["#3F48CC","#22B14C"],["#7C3AED","#EC4899"],["#F97316","#FACC15"],["#0EA5E9","#22D3EE"],["#EF4444","#F97316"],["#10B981","#84CC16"],["#1E293B","#64748B"],["#DB2777","#7C3AED"]];
const AV_EMOJI = ["😀","😎","🥳","🤖","👻","🦊","🐼","🐱","🐶","🦁","🐸","🐧","🦄","🐙","🌸","🌈","⚡","🔥","⭐","🚀","🎮","🎧","⚽","🍕"];
const SAVED_AVATAR = "emoji:🔖:#3F48CC:#22B14C";
const native = window.SandiAndroid || window.SandiIOS || null; // мост к приложению Android или iPhone: уведомления, вибрация

const $ = (s) => document.querySelector(s);
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
const store = {
  get(k) { try { return localStorage.getItem(k); } catch { return null; } },
  set(k, v) { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch {} },
};

// ---------------- запросы к серверу ----------------
let token = store.get("token");
class ApiError extends Error { constructor(status, msg) { super(msg); this.status = status; } }
async function api(path, opts = {}) {
  const headers = { "ngrok-skip-browser-warning": "1", ...(opts.headers || {}) };
  if (token) headers.Authorization = "Bearer " + token;
  let body = opts.body;
  if (body !== undefined && !(body instanceof Blob) && !(body instanceof ArrayBuffer)) { headers["Content-Type"] = "application/json"; body = JSON.stringify(body); }
  if ((body instanceof Blob || body instanceof ArrayBuffer) && !headers["Content-Type"])
    headers["Content-Type"] = (body instanceof Blob && body.type) ? body.type : "application/octet-stream";
  let r;
  try { r = await fetch(API + path, { method: opts.method || (body !== undefined ? "POST" : "GET"), headers, body }); }
  catch { throw new ApiError(0, "Нет связи с сервером Sandi. Проверьте интернет."); }
  if (r.headers.get("Ngrok-Error-Code")) throw new ApiError(503, "Сервер Sandi сейчас не в сети. Попробуйте позже.");
  if (r.status === 401 && token) { sessionExpired(); throw new ApiError(401, "Войдите снова"); }
  const text = await r.text();
  let data = null; try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  if (!r.ok) throw new ApiError(r.status, typeof data === "string" && data ? data : r.status === 429 ? "Слишком много попыток. Подождите немного." : "Ошибка сервера (" + r.status + ")");
  return data;
}
const post = (p, b = {}) => api(p, { method: "POST", body: b });
// Документы Sandi (открываются в браузере — и в вебе, и в приложениях Android/iPhone).
const PRIVACY_URL = "https://floxy1397-ux.github.io/sandi-mes/privacy.html";
const TERMS_URL = "https://floxy1397-ux.github.io/sandi-mes/terms.html";
function openExternal(url) { if (native?.openUrl) { try { native.openUrl(url); return; } catch {} } window.open(url, "_blank", "noopener"); }
const del = (p) => api(p, { method: "DELETE" });

// файлы (аватарки, голосовые, кружки) скачиваются с ключом входа и кэшируются
const mediaCache = new Map();
function mediaUrl(id) {
  if (!mediaCache.has(id)) mediaCache.set(id, fetch(API + "/media/" + id, { headers: { Authorization: "Bearer " + token, "ngrok-skip-browser-warning": "1" } })
    .then(r => r.ok ? r.blob() : Promise.reject()).then(b => URL.createObjectURL(b)).catch(() => { mediaCache.delete(id); return null; }));
  return mediaCache.get(id);
}

// ---------------- общее состояние ----------------
let me = null;             // {username, email, avatar, hasPassword}
let badges = { developers: [], managers: [], channels: [], owner: "" };
const chats = new Map();   // ключ → чат: "name" (личный), "#g1" (группа), "#c1" (канал)
let current = null;        // открытый чат
let msgs = [];             // сообщения открытого чата
let hub = null;

// ---------------- мелочи интерфейса ----------------
function toast(title, text, opts = {}) {
  const el = document.createElement("div");
  el.className = "toast" + (opts.err ? " err" : "");
  el.innerHTML = (opts.avatar !== undefined ? avatarHtml(opts.avatar, opts.name || title, 40) : "") + `<div class="tx"><b>${esc(title)}</b>${text ? `<span>${esc(text)}</span>` : ""}</div>`;
  if (opts.onClick) el.onclick = () => { opts.onClick(); el.remove(); };
  $("#toasts").appendChild(el);
  while ($("#toasts").children.length > 3) $("#toasts").firstChild.remove();
  setTimeout(() => { el.classList.add("hide"); setTimeout(() => el.remove(), 350); }, opts.ms || 4500);
}
const errToast = (e) => toast(e.message || "Ошибка", "", { err: true });
function hashOf(s) { let h = 0; for (const c of String(s)) h = (h * 31 + c.codePointAt(0)) | 0; return Math.abs(h); }
function avatarHtml(avatar, name, size, online) {
  const st = `width:${size}px;height:${size}px;font-size:${Math.round(size * .45)}px`;
  let inner, bg;
  const m = /^emoji:(.+):(#[0-9A-Fa-f]{6}):(#[0-9A-Fa-f]{6})$/.exec(avatar || "");
  const img = /^img:([0-9a-f]{32})$/.exec(avatar || "");
  if (m) { inner = esc(m[1]); bg = `linear-gradient(135deg,${m[2]},${m[3]})`; }
  else {
    const g = GRADS[hashOf(name) % GRADS.length];
    inner = esc((String(name || "?").replace(/^[@#]/, "")[0] || "?").toUpperCase());
    bg = `linear-gradient(135deg,${g[0]},${g[1]})`;
  }
  const dataImg = img ? ` data-img="${img[1]}"` : "";
  return `<span class="av-wrap"><span class="av" style="${st};background:${bg}"${dataImg}>${inner}</span>${online ? '<i class="on"></i>' : ""}</span>`;
}
// подставить фото в аватарки, у которых оно есть
function fillImages(root = document) {
  root.querySelectorAll(".av[data-img]").forEach(async el => {
    const id = el.dataset.img; el.removeAttribute("data-img");
    const url = await mediaUrl(id); if (url) el.innerHTML = `<img src="${url}" alt="">`;
  });
}
const tick = (tip, cls = "") => `<span class="tick${cls ? " " + cls : ""}" title="${esc(tip)}">✓</span>`;
// Роль рядом с ником: владелец — «Создатель · Администратор» (и бесконечные звёзды), разработчики/менеджеры — «Администратор».
function roleLabel(username) {
  const u = String(username || "").toLowerCase();
  if (badges.owner && u === String(badges.owner).toLowerCase()) return "Создатель · Администратор · ⭐ ∞ звёзд";
  if ((badges.developers || []).some(d => d.toLowerCase() === u) || (badges.managers || []).some(d => d.toLowerCase() === u)) return "Администратор";
  return "";
}
function badgeFor(c) {
  if (c.type === "channel" && badges.channels.includes(c.id)) return tick("Официальный канал");
  if (c.type === "user" && !c.saved) {
    const u = String(c.username || "").toLowerCase();
    if (badges.owner && u === String(badges.owner).toLowerCase()) return tick("Создатель · Администратор", "gold");
    if ((badges.developers || []).some(d => d.toLowerCase() === u) || (badges.managers || []).some(d => d.toLowerCase() === u)) return tick("Администратор", "gold");
  }
  return "";
}
function parseDate(s) { return s ? new Date(s) : null; }
function timeOf(s) {
  const d = parseDate(s); if (!d) return "";
  const now = new Date();
  if (d.toDateString() === now.toDateString()) return d.toLocaleTimeString("ru-RU", { hour: "2-digit", minute: "2-digit" });
  const y = new Date(now); y.setDate(now.getDate() - 1);
  if (d.toDateString() === y.toDateString()) return "вчера";
  return d.toLocaleDateString("ru-RU", { day: "2-digit", month: "2-digit" });
}
const hm = (s) => parseDate(s)?.toLocaleTimeString("ru-RU", { hour: "2-digit", minute: "2-digit" }) || "";
function dayLabel(d) {
  const now = new Date(); const y = new Date(now); y.setDate(now.getDate() - 1);
  if (d.toDateString() === now.toDateString()) return "сегодня";
  if (d.toDateString() === y.toDateString()) return "вчера";
  return d.toLocaleDateString("ru-RU", { day: "numeric", month: "long", year: d.getFullYear() === now.getFullYear() ? undefined : "numeric" });
}
function lastSeenText(online, lastSeen) {
  if (online) return "в сети";
  const d = parseDate(lastSeen); if (!d) return "не в сети";
  const min = Math.round((Date.now() - d) / 60000);
  if (min < 1) return "был(а) только что";
  if (min < 60) return `был(а) ${min} мин назад`;
  return "был(а) " + (d.toDateString() === new Date().toDateString() ? "в " + hm(lastSeen) : timeOf(lastSeen));
}
function preview(kind, text, fromMe) {
  const p = fromMe ? "Вы: " : "";
  if (kind === "voice") return p + "🎤 Голосовое сообщение";
  if (kind === "circle") return p + "⭕ Видеосообщение";
  if (kind === "photo") return p + "📷 Фото";
  if (kind === "video") return p + "🎬 Видео";
  if (kind === "file") return p + "📎 " + (text.split("|")[1] || "Файл");
  if (kind === "gift") { const gp = String(text || "").split("|"); return p + "🎁 " + (gp[1] || "Подарок") + (gp.length >= 7 && +gp[4] ? " #" + gp[4] : ""); }
  if (kind === "sticker") return p + text + " Стикер";
  return p + (text || "").replace(/\s+/g, " ");
}
function linkify(s) { return esc(s).replace(/(https?:\/\/[^\s<]+)/g, '<a href="$1" target="_blank" rel="noopener">$1</a>'); }
function vibrate(ms = 30) { try { native ? native.vibrate(ms) : navigator.vibrate?.(ms); } catch {} }

// ---------------- вход ----------------
const steps = ["loginForm", "emailForm", "codeForm", "nameForm", "passForm"];
let pendingEmail = "", resendAt = 0, flowNeedsPassword = false;
// шаги регистрации — для точек прогресса
const AUTH_STEPS = ["emailForm", "codeForm", "nameForm", "passForm"];
function showStep(id) {
  steps.forEach(s => $("#" + s)?.classList.toggle("hidden", s !== id));
  const el = $("#" + id);
  if (el) { el.style.animation = "none"; void el.offsetWidth; el.style.animation = ""; }
  const dots = $("#authDots");
  if (dots) {
    const i = AUTH_STEPS.indexOf(id);
    dots.classList.toggle("hidden", i < 0);
    dots.innerHTML = AUTH_STEPS.map((s, k) => `<i class="${k === i ? "on" : ""}"></i>`).join("");
  }
  say("");
}
// Экран-объяснение перед системным запросом доступа (как в хороших приложениях)
function permState(kind) {
  try { return navigator.permissions.query({ name: kind }).then(s => s.state).catch(() => "prompt"); }
  catch { return Promise.resolve("prompt"); }
}
async function permSheet(kind) {
  if (store.get("perm-" + kind)) return true;
  const isMic = kind === "microphone";
  const rows = isMic
    ? [["Зачем", "Записывать голосовые, кружки и звонки."], ["Когда", "Только когда вы нажимаете «записать»."], ["Куда", "Запись уходит в чат через ваш сервер Sandi."]]
    : [["Зачем", "Записывать кружки и видео‑звонки."], ["Когда", "Только при записи кружка или звонка с видео."], ["Куда", "Видео отправляется в чат через ваш сервер."]];
  return new Promise((resolve) => {
    openSheet(`<div class="perm">
      <div class="perm-ico">${isMic ? "🎙" : "📷"}</div>
      <h3>${isMic ? "Голосовые и звонки" : "Кружки и видео"}</h3>
      <p class="note">На следующем шаге iPhone/Android спросит разрешение у системы.</p>
      <div class="perm-list">${rows.map(([b, t]) => `<div><b>${b}</b><span>${t}</span></div>`).join("")}</div>
      <button class="primary" id="permYes">Разрешить</button>
      <button class="rowbtn" id="permNo" style="justify-content:center;margin-top:6px">Не сейчас</button>
    </div>`);
    $("#permYes").onclick = () => { store.set("perm-" + kind, "1"); closeSheet(); resolve(true); };
    $("#permNo").onclick = () => { closeSheet(); resolve(false); };
  });
}
async function needPerm(kind) {
  const st = await permState(kind);
  if (st === "granted") return true;
  if (st === "denied") { toast("Доступ запрещён", "Разрешите в настройках телефона", { err: true }); return false; }
  return await permSheet(kind);
}
function say(text, ok) { const m = $("#authMsg"); m.textContent = text || ""; m.classList.toggle("ok", !!ok); }
async function busy(form, fn) {
  const b = form.querySelector("button[type=submit]"); b.disabled = true;
  try { await fn(); } catch (e) { say(e.message); } finally { b.disabled = false; }
}
function showAuth() {
  $("#auth").classList.remove("hidden"); $("#main").classList.add("hidden");
  showStep("loginForm"); $("#loginEmail").value = store.get("email") || "";
}
$("#loginForm").onsubmit = (e) => { e.preventDefault(); busy(e.target, async () => {
  const email = $("#loginEmail").value.trim();
  const r = await post("/auth/login", { email, password: $("#loginPass").value });
  store.set("email", email); await afterLogin(r);
}); };
$("#registerLink").onclick = (e) => { e.preventDefault(); $("#emailTitle").textContent = "Регистрация"; $("#codeEmail").value = $("#loginEmail").value; showStep("emailForm"); };
$("#forgotLink").onclick = (e) => { e.preventDefault(); $("#emailTitle").textContent = "Восстановление пароля"; $("#codeEmail").value = $("#loginEmail").value; flowNeedsPassword = true; showStep("emailForm"); };
document.querySelectorAll(".toLogin").forEach(a => a.onclick = (e) => { e.preventDefault(); flowNeedsPassword = false; showStep("loginForm"); });
async function requestCode(email) {
  await post("/auth/request-code", { email });
  pendingEmail = email; resendAt = Date.now() + 60000; store.set("email", email);
  $("#codeTo").textContent = email; $("#codeInput").value = ""; showStep("codeForm"); say("Код отправлен", true);
  setTimeout(() => $("#codeInput").focus(), 200);
}
$("#emailForm").onsubmit = (e) => { e.preventDefault(); busy(e.target, () => requestCode($("#codeEmail").value.trim())); };
$("#resendLink").onclick = async (e) => {
  e.preventDefault();
  const left = Math.ceil((resendAt - Date.now()) / 1000);
  if (left > 0) return say(`Новый код можно запросить через ${left} с`);
  try { await requestCode(pendingEmail); } catch (er) { say(er.message); }
};
$("#codeInput").oninput = (e) => { e.target.value = e.target.value.replace(/\D/g, "").slice(0, 6); if (e.target.value.length === 6) $("#codeForm").requestSubmit(); };
$("#codeForm").onsubmit = (e) => { e.preventDefault(); busy(e.target, async () => {
  const code = $("#codeInput").value.trim();
  if (code.length !== 6) throw new Error("Введите 6 цифр из письма");
  const r = await post("/auth/verify", { email: pendingEmail, code });
  if (!r.hasPassword || flowNeedsPassword) flowNeedsPassword = true;
  await afterLogin(r);
}); };
$("#nameForm").onsubmit = (e) => { e.preventDefault(); busy(e.target, async () => {
  await post("/me/username", { username: $("#nameInput").value.trim().replace(/^@/, "") });
  if (flowNeedsPassword) return showStep("passForm");
  await startMain();
}); };
$("#passForm").onsubmit = (e) => { e.preventDefault(); busy(e.target, async () => {
  await post("/me/password", { password: $("#newPass").value });
  flowNeedsPassword = false; toast("Пароль сохранён", "Теперь можно входить по почте и паролю"); await startMain();
}); };
$("#skipPass").onclick = (e) => { e.preventDefault(); flowNeedsPassword = false; startMain(); };

async function afterLogin(r) {
  token = r.token; store.set("token", token);
  if (!r.hasUsername) return showStep("nameForm");
  if (flowNeedsPassword) return showStep("passForm");
  await startMain();
}
function sessionExpired() {
  token = null; store.set("token", null);
  native?.setSession?.("", "");
  try { hub?.stop(); } catch {} hub = null;
  showAuth(); say("Сессия закончилась — войдите снова");
}

// ---------------- главный экран ----------------
async function startMain() {
  me = await api("/me");
  me.displayGiftItems = Array.isArray(me.displayGiftItems) ? me.displayGiftItems : [];
  if (!me.username) { $("#auth").classList.remove("hidden"); return showStep("nameForm"); }
  $("#auth").classList.add("hidden"); $("#main").classList.remove("hidden");
  $("#meBtn").innerHTML = avatarHtml(me.avatar, me.username, 40); fillImages($("#meBtn"));
  api("/badges").then(b => { badges = b || badges; renderList(); }).catch(() => {});
  // каталог подарков (эмодзи для fallback мини-моделей, тираж/остатки для 3D-просмотра)
  api("/coins").then(c => { if (c && c.gifts) GiftsUI.setCatalog(c.gifts); }).catch(() => {});
  await loadChats();
    loadStories(); // панель историй появляется сразу после входа
  connectHub();
  native?.setSession?.(token, API); // приложение Android ждёт новые сообщения в фоне с этим входом
  // открыть чат, если Sandi запустили нажатием на уведомление
  const fromUrl = new URLSearchParams(location.search).get("open");
  if (fromUrl) history.replaceState(null, "", location.pathname);
  const want = native?.takeOpenChat?.() || fromUrl; if (want && chats.has(want)) openChat(want);
  setupPush();
}
navigator.serviceWorker?.addEventListener("message", (e) => { const k = e.data?.open; if (k && chats.has(k)) { closeSheet?.(); openChat(k); } });

function chatOf(key) { return chats.get(key); }
async function loadChats() {
  const [people, groups, channels] = await Promise.all([
    api("/chats").catch(e => { if (e.status === 401) throw e; return []; }),
    api("/groups").catch(() => []),
    api("/channels").catch(() => []),
  ]);
  const seen = new Set();
  const upsert = (key, data) => { seen.add(key); const old = chats.get(key) || {}; chats.set(key, Object.assign(old, data, { key })); };
  for (const c of people || []) upsert(c.username, {
    type: "user", username: c.username, title: c.username, avatar: c.avatar, online: c.online, lastSeen: c.lastSeen, gifts: c.displayGifts || "", giftIds: c.displayGiftIds || "",
    displayGiftItems: c.displayGiftItems || [],
    isBot: !!c.isBot,
    saved: c.username.toLowerCase() === me.username.toLowerCase(), lastAt: c.lastAt,
    preview: preview(c.lastKind, c.lastText, c.lastFromMe && c.username.toLowerCase() !== me.username.toLowerCase()),
    unread: current?.key === c.username && !document.hidden ? 0 : c.unread });
  for (const g of groups || []) upsert("#g" + g.id, {
    type: "group", id: g.id, title: g.title, avatar: `emoji:👥:${GRADS[g.id % GRADS.length][0]}:${GRADS[g.id % GRADS.length][1]}`, members: g.members,
    lastAt: g.lastAt, preview: g.lastText == null ? `Участников: ${g.members}` : (g.lastFrom && g.lastFrom !== me.username ? g.lastFrom + ": " : g.lastFrom === me.username ? "Вы: " : "") + preview(g.lastKind || "text", g.lastText, false),
    unread: current?.key === "#g" + g.id ? 0 : g.unread });
  for (const c of channels || []) upsert("#c" + c.id, {
    type: "channel", id: c.id, title: c.title, avatar: c.avatar, username: c.username, subscribers: c.subscribers, role: c.role, muted: c.muted,
    lastAt: c.lastAt, preview: c.lastText == null ? "Канал создан" : "📢 " + preview(c.lastKind || "text", c.lastText, false),
    unread: current?.key === "#c" + c.id ? 0 : c.unread });
  // «Избранное» есть всегда
  const savedKey = me.username;
  if (!seen.has(savedKey)) upsert(savedKey, { type: "user", username: me.username, saved: true, lastAt: null, preview: "Заметки и сохранённые сообщения", unread: 0 });
  const s = chats.get(savedKey); Object.assign(s, { title: "Избранное", avatar: SAVED_AVATAR, saved: true, online: false });
  for (const k of [...chats.keys()]) if (!seen.has(k) && k !== current?.key) chats.delete(k);
  renderList();
}
let listTimer = 0;
const reloadChatsSoon = () => { clearTimeout(listTimer); listTimer = setTimeout(() => loadChats().catch(() => {}), 350); };

function sortedChats() {
  return [...chats.values()].filter(c => c.type).sort((a, b) => {
    if (a.saved && !a.lastAt) return -1; if (b.saved && !b.lastAt) return 1;
    return (parseDate(b.lastAt) || 0) - (parseDate(a.lastAt) || 0);
  });
}
// мини-модели подарков «у ника» (PNG по displayGiftIds; fallback — эмодзи displayGifts)
function giftMini(c) {
  if (!c) return "";
  if (!c.giftIds && !c.gifts) return "";
  if (window.GiftsUI) return GiftsUI.miniHtml(c.giftIds, c.gifts, { items: c.displayGiftItems, showcase: c.username || "" });
  return c.gifts ? `<span class="pgifts" title="Подарки">${esc(c.gifts)}</span>` : "";
}
// витрина «у ника» (как в Telegram): источник закреплённых подарков по нику.
// Свой ник → me; собеседник/Избранное → запись в chats (giftIds/gifts/displayGiftItems).
function showcaseSource(owner) {
  const want = String(owner || "").replace(/^@/, "").trim();
  if (!want) return null;
  if (me && want.toLowerCase() === String(me.username || "").toLowerCase()) {
    return { owner: me.username || want, ids: me.displayGiftIds || "", emojis: me.displayGifts || "", items: me.displayGiftItems || [] };
  }
  let c = chats.get(want);
  if (!c) {
    const low = want.toLowerCase();
    for (const x of chats.values()) if (x.type === "user" && String(x.username || "").toLowerCase() === low) { c = x; break; }
  }
  if (!c) return null;
  return { owner: c.username || want, ids: c.giftIds || "", emojis: c.gifts || "", items: c.displayGiftItems || [] };
}
// Клик/Enter по мини-подарку «у ника» открывает меню-витрину (GiftShowcase в gifts-showcase.js).
// Перехватываем в capture-фазе, чтобы не сработали openChat (.item), openInfo (#whoBtn) и т.п.
// Только для «у ника»: data-showcase-gift ставит miniHtml лишь при opts.showcase (профиль/инфо/шапка/список).
function openGiftShowcase(owner, giftId) {
  if (!window.GiftShowcase || typeof GiftShowcase.open !== "function") return false;
  const src = showcaseSource(owner);
  if (!src) return false;
  const list = GiftShowcase.entries(src);
  if (!list.length) return false; // закреплённых подарков нет — ничего не открываем
  const found = list.findIndex(x => x.giftId === giftId);
  GiftShowcase.open({ entries: list, index: found >= 0 ? found : 0, owner: src.owner });
  return true;
}
document.addEventListener("click", (e) => {
  const b = e.target && e.target.closest ? e.target.closest("[data-showcase-gift]") : null;
  if (!b) return;
  e.preventDefault();
  e.stopPropagation();
  openGiftShowcase(b.getAttribute("data-showcase-owner") || "", b.getAttribute("data-showcase-gift") || "");
}, true);
document.addEventListener("keydown", (e) => {
  if (e.key !== "Enter" && e.key !== " ") return;
  const b = e.target && e.target.closest ? e.target.closest("[data-showcase-gift]") : null;
  if (!b) return;
  e.preventDefault();
  e.stopPropagation();
  openGiftShowcase(b.getAttribute("data-showcase-owner") || "", b.getAttribute("data-showcase-gift") || "");
}, true);
function itemHtml(c, extra = "") {
  const unread = c.unread ? `<span class="badge${c.muted ? " muted" : ""}">${c.unread > 99 ? "99+" : c.unread}</span>` : "";
  return `<button class="item${current?.key === c.key ? " sel" : ""}" data-key="${esc(c.key)}">
    ${avatarHtml(c.avatar, c.title, 52, c.type === "user" && !c.saved && c.online)}
    <span class="mid"><span class="t"><span class="ttl">${esc(c.title)}</span>${c.isBot ? `<span class="bot-tag">бот</span>` : ""}${badgeFor(c)}${giftMini(c)}</span><span class="p">${esc(extra || c.preview || "")}</span></span>
    <span class="r"><span class="time">${timeOf(c.lastAt)}</span>${unread}</span></button>`;
}
function renderList() {
  const list = $("#list");
  const items = sortedChats();
  list.innerHTML = items.length ? items.map(c => itemHtml(c)).join("") : `<p class="sect">Чатов пока нет — найдите друга через поиск</p>`;
  fillImages(list);
  const total = items.reduce((n, c) => n + (c.muted ? 0 : c.unread || 0), 0);
  document.title = total ? `(${total}) Sandi` : "Sandi";
}
$("#list").onclick = (e) => { const b = e.target.closest(".item"); if (b) openChat(b.dataset.key); };

// поиск людей и публичных каналов
let searchTimer = 0, searchFound = {};
$("#search").oninput = () => {
  clearTimeout(searchTimer);
  const q = $("#search").value.trim();
  if (!q) { $("#results").classList.add("hidden"); $("#list").classList.remove("hidden"); return; }
  searchTimer = setTimeout(() => runSearch(q), 250);
};
async function runSearch(q) {
  const box = $("#results");
  $("#list").classList.add("hidden"); box.classList.remove("hidden");
  if (/^\+[A-Za-z0-9]{6,}$/.test(q)) { // приглашение в частный канал
    try { const ch = await api("/channels/invite/" + encodeURIComponent(q.slice(1))); searchFound = { ["invite:" + q.slice(1)]: ch };
      box.innerHTML = `<p class="sect">Приглашение в канал</p>` + itemHtml({ key: "invite:" + q.slice(1), type: "channel", id: ch.id, title: ch.title, avatar: ch.avatar }, `${ch.subscribers} подписчиков · нажмите, чтобы вступить`);
    } catch (e) { box.innerHTML = `<p class="sect">${esc(e.message)}</p>`; }
    return fillImages(box);
  }
  const clean = q.replace(/^@/, "");
  const [users, chans] = await Promise.all([
    clean.length >= 2 ? api("/users/search?q=" + encodeURIComponent(clean)).catch(() => []) : [],
    clean.length >= 2 ? api("/channels/search?q=" + encodeURIComponent(clean)).catch(() => []) : [],
  ]);
  if ($("#search").value.trim() !== q) return;
  searchFound = {};
  let html = "";
  const local = sortedChats().filter(c => c.title.toLowerCase().includes(clean.toLowerCase()));
  if (local.length) html += `<p class="sect">Ваши чаты</p>` + local.map(c => itemHtml(c)).join("");
  const people = (users || []).filter(u => !chats.has(u) && u.toLowerCase() !== me.username.toLowerCase());
  if (people.length) html += `<p class="sect">Люди</p>` + people.map(u => itemHtml({ key: u, type: "user", username: u, title: u }, "@" + u)).join("");
  const ch = (chans || []).filter(c => !chats.has("#c" + c.id));
  ch.forEach(c => searchFound["#c" + c.id] = c);
  if (ch.length) html += `<p class="sect">Каналы</p>` + ch.map(c => itemHtml({ key: "#c" + c.id, type: "channel", id: c.id, title: c.title, avatar: c.avatar }, `@${c.username} · ${c.subscribers} подписчиков`)).join("");
  box.innerHTML = html || `<p class="sect">Ничего не нашлось</p>`;
  fillImages(box);
}
$("#results").onclick = async (e) => {
  const b = e.target.closest(".item"); if (!b) return;
  const key = b.dataset.key;
  if (key.startsWith("invite:")) {
    try { const r = await post("/channels/invite/" + encodeURIComponent(key.slice(7)) + "/join"); clearSearch(); await loadChats(); openChat("#c" + r.id); } catch (er) { errToast(er); }
    return;
  }
  if (!chats.has(key)) {
    const f = searchFound[key];
    if (key.startsWith("#c") && f) chats.set(key, { key, type: "channel", id: f.id, title: f.title, avatar: f.avatar, username: f.username, subscribers: f.subscribers, role: null, preview: "", lastAt: null, temp: true });
    else chats.set(key, { key, type: "user", username: key, title: key, preview: "", lastAt: null, temp: true });
  }
  clearSearch(); openChat(key);
};
function clearSearch() { $("#search").value = ""; $("#results").classList.add("hidden"); $("#list").classList.remove("hidden"); }

// ---------------- открытый чат ----------------
function msgsPath(c) { return c.type === "channel" ? `/channels/${c.id}/posts` : c.type === "group" ? `/groups/${c.id}/messages` : `/messages/${encodeURIComponent(c.username)}`; }
function readPath(c) { return c.type === "channel" ? `/channels/${c.id}/read` : c.type === "group" ? `/groups/${c.id}/read` : `/messages/${encodeURIComponent(c.username)}/read`; }
function normalize(c, m) {
  if (c.type === "channel") return { id: m.id, from: m.author, text: m.text, kind: m.kind, sentAt: m.sentAt, mine: false, post: m };
  if (c.type === "group") return { id: m.id, from: m.from, text: m.text, kind: m.kind, sentAt: m.sentAt, mine: m.from === me.username };
  return { id: m.id, from: m.from, text: m.text, kind: m.kind, sentAt: m.sentAt, mine: m.from.toLowerCase() === me.username.toLowerCase(), read: m.read };
}
let openSeq = 0, loadingOlder = false, noMore = false, channelInfo = null;
async function openChat(key, fromHistory) {
  let c = chats.get(key);
  if (!c) { await loadChats().catch(() => {}); c = chats.get(key); if (!c) return; }
  const seq = ++openSeq;
  current = c; msgs = []; noMore = false; channelInfo = null;
  hideCmdBar();
  removeNotifications(key);
  document.body.classList.add("in-chat");
  if (!fromHistory && !history.state?.chat) history.pushState({ chat: key }, "");
  $("#emptyChat").classList.add("hidden");
  ["#chatHead", "#msgs"].forEach(s => $(s).classList.remove("hidden"));
  $("#stickers").classList.add("hidden"); $("#pinned").classList.add("hidden");
  $("#msgsInner").innerHTML = "";
  renderHead(); renderList(); updateComposer();
  try {
    if (c.type === "channel") { channelInfo = await api(`/channels/${c.id}`); if (seq !== openSeq) return; c.role = channelInfo.role; c.muted = channelInfo.muted; renderHead(); updateComposer(); renderPinned(); }
    const list = await api(msgsPath(c));
    if (seq !== openSeq) return;
    msgs = (list || []).map(m => normalize(c, m));
    noMore = msgs.length < 50;
    renderMsgs(true);
    markRead();
    if (c.type === "user" && !c.saved) api("/users/" + encodeURIComponent(c.username)).then(p => { c.online = p.online; c.lastSeen = p.lastSeen; c.avatar = p.avatar; if (p.displayGifts != null) c.gifts = p.displayGifts; if (p.displayGiftIds != null) c.giftIds = p.displayGiftIds; if (p.displayGiftItems != null) c.displayGiftItems = p.displayGiftItems; renderHead(); renderList(); }).catch(() => {});
    // бот ли собеседник: публичная инфа (описание, команды) — один раз, с кэшем
    if (c.type === "user" && !c.saved) lookupBot(c.username).then(b => {
      if (seq !== openSeq || current !== c) return;
      c.bot = b; c.isBot = !!b;
      renderHead(); updateComposer();
    });
  } catch (e) { errToast(e); }
}
function closeChat() {
  current = null; document.body.classList.remove("in-chat");
  hideCmdBar(); updateBotUi();
  $("#emptyChat").classList.remove("hidden");
  ["#chatHead", "#msgs", "#composer", "#subbar", "#recbar", "#stickers", "#pinned"].forEach(s => $(s).classList.add("hidden"));
  renderList();
}
window.addEventListener("popstate", () => {
  // Витрина «у ника» лежит поверх шита: «Назад» закрывает её (или 3D), не трогая профиль/инфо.
  if (window.GiftShowcase && GiftShowcase.handleBack && GiftShowcase.handleBack()) { history.pushState(history.state, ""); return; }
  if (closeSheet()) { history.pushState(history.state, ""); return; }
  if (current) closeChat();
});
$("#backBtn").onclick = () => history.state?.chat ? history.back() : closeChat();

function renderHead() {
  const c = current; if (!c) return;
  const isBot = c.type === "user" && !c.saved && (!!c.isBot || !!c.bot);
  $("#chatAv").outerHTML = `<span class="av" id="chatAv"></span>`;
  $("#chatAv").outerHTML = avatarHtml(c.avatar, c.title, 42).replace('<span class="av-wrap">', '<span class="av-wrap" id="chatAv">');
  fillImages($("#chatHead"));
  $("#chatTitle").innerHTML = `<span class="ttl">${esc(c.title)}</span>` + (isBot ? ` <span class="bot-tag">бот</span>` : "") + badgeFor(c) + giftMini(c);
  const st = $("#chatStatus"); st.classList.remove("online");
  if (c.saved) st.textContent = "заметки — видите только вы";
  else if (c.type === "group") st.textContent = `${c.members || ""} участников`.trim();
  else if (c.type === "channel") st.textContent = `${channelInfo?.subscribers ?? c.subscribers ?? ""} подписчиков` + (channelInfo?.username ? " · @" + channelInfo.username : " · частный канал");
  else if (isBot) { const d = (c.bot?.description || "").trim(); st.textContent = d || "бот · отвечает в чате"; }
  else { st.textContent = lastSeenText(c.online, c.lastSeen); st.classList.toggle("online", !!c.online); }
  const person = c.type === "user" && !c.saved && !isBot;
  $("#audioCallBtn").classList.toggle("hidden", !person);
  $("#videoCallBtn").classList.toggle("hidden", !person);
}
function renderPinned() {
  const p = channelInfo?.pinned, box = $("#pinned");
  if (!p) return box.classList.add("hidden");
  box.innerHTML = `📌 <span>${esc(p.kind === "text" ? p.text : preview(p.kind, p.text))}</span>`;
  box.classList.remove("hidden");
  box.onclick = () => document.querySelector(`[data-id="${p.id}"]`)?.scrollIntoView({ behavior: "smooth", block: "center" });
}
function updateComposer() {
  const c = current;
  const canWrite = c.type !== "channel" || c.role === "owner" || c.role === "admin";
  $("#composer").classList.toggle("hidden", !canWrite);
  $("#recbar").classList.add("hidden");
  $("#subbar").classList.toggle("hidden", canWrite);
  if (!canWrite) $("#subBtn").textContent = c.role ? (c.muted ? "🔔 Включить уведомления" : "🔕 Выключить уведомления") : "Подписаться";
  updateSendIcon();
  updateBotUi();
}
$("#subBtn").onclick = async () => {
  const c = current;
  try {
    if (!c.role) { await post(`/channels/${c.id}/join`); c.role = "sub"; c.temp = false; toast("Вы подписались", c.title); reloadChatsSoon(); }
    else { await post(`/channels/${c.id}/mute`, { muted: !c.muted }); c.muted = !c.muted; }
    updateComposer();
  } catch (e) { errToast(e); }
};

function bubbleHtml(m, prev) {
  const c = current;
  let html = "";
  const d = parseDate(m.sentAt);
  if (!prev || parseDate(prev.sentAt).toDateString() !== d.toDateString()) html += `<div class="day">${dayLabel(d)}</div>`;
  const status = c.type === "user" && m.mine && !c.saved ? (m.read ? " ✓✓" : " ✓") : "";
  const meta = `<span class="meta">${m.post?.editedAt ? "изм. " : ""}${hm(m.sentAt)}${status}</span>`;
  const from = c.type === "group" && !m.mine && (!prev || prev.from !== m.from || html) ? `<div class="from">${esc(m.from)}</div>` : "";
  let body, cls = "b" + (m.mine ? " me" : "") + (m.post ? " post" : "");
  if (m.kind === "sticker") { cls += " sticker"; body = esc(m.text); }
  else if (m.kind === "voice") { const [id, sec] = m.text.split("|"); body = `<div class="voice" data-voice="${id}"><button class="play">▶</button><span class="bar"><i></i></span><span class="dur">${fmtSec(+sec)}</span></div>`; }
  else if (m.kind === "circle") { const [id] = m.text.split("|"); cls += " circle-b"; body = `<div class="circle" data-circle="${id}"><span class="play">▶</span></div>`; }
  else if (m.kind === "photo") { const [id] = m.text.split("|"); body = `<div class="media ph" data-photo="${id}"><span class="play">📷</span></div>`; }
  else if (m.kind === "video") { const [id] = m.text.split("|"); body = `<div class="media vd" data-video="${id}"><span class="play">▶</span></div>`; }
  else if (m.kind === "file") { const parts = m.text.split("|"); body = `<div class="media fl" data-file="${parts[0]}" data-name="${esc(parts[1] || "файл")}"><span class="play">📎</span><span class="fname">${esc(parts[1] || "файл")}</span></div>`; }
  else if (m.kind === "gift") { cls += " gift-b"; body = window.GiftsUI ? GiftsUI.messageCardHtml(m.text, { msgId: m.id }) : `<div class="gift-card"><span class="g-emoji">${esc((m.text || "").split("|")[0] || "🎁")}</span><span class="g-title">${esc((m.text || "").split("|")[1] || "Подарок")}</span></div>`; }
  else body = linkify(m.text);
  let foot = "";
  if (m.post) {
    const p = m.post;
    const reacts = p.reactions.map(r => `<button data-react="${esc(r.emoji)}" class="${r.emoji === p.myReaction ? "mine" : ""}">${esc(r.emoji)} ${r.count}</button>`).join("");
    foot = (reacts ? `<div class="reacts">${reacts}</div>` : "") +
      `<div class="post-foot">${channelInfo?.comments !== false ? `<button class="cm" data-comments="${p.id}">💬 ${p.comments ? p.comments + " коммент." : "Комментировать"}</button>` : "<span></span>"}<span>${p.author ? esc(p.author) + " · " : ""}👁 ${p.views} · ${p.editedAt ? "изм. " : ""}${hm(m.sentAt)}</span></div>`;
    return html + `<div class="${cls}" data-id="${m.id}">${from}${body}${foot}</div>`;
  }
  return html + `<div class="${cls}" data-id="${m.id}">${from}${body}${m.kind === "circle" ? "" : meta}${m.kind === "circle" ? `<span class="meta" style="float:none;display:block;text-align:center">${hm(m.sentAt)}${status}</span>` : ""}</div>`;
}
const fmtSec = (s) => `${Math.floor((s || 0) / 60)}:${String(Math.floor((s || 0) % 60)).padStart(2, "0")}`;
function renderMsgs(toBottom) {
  const box = $("#msgs"), inner = $("#msgsInner");
  const fromBottom = box.scrollHeight - box.scrollTop - box.clientHeight;
  inner.innerHTML = msgs.length ? msgs.map((m, i) => bubbleHtml(m, msgs[i - 1])).join("") :
    `<div class="day">${current.saved ? "Пишите сюда заметки — их видите только вы" : current.type === "channel" ? "В канале пока нет постов" : "Сообщений пока нет — напишите первым 👋"}</div>`;
  if (toBottom || fromBottom < 120) box.scrollTop = box.scrollHeight;
  if (current.type === "channel" && current.role) {
    const ids = msgs.slice(-50).map(m => m.id);
    if (ids.length) post(`/channels/${current.id}/view`, { ids }).catch(() => {});
  }
}
function appendMsg(m) {
  if (msgs.some(x => x.id === m.id)) return replaceMsg(m);
  msgs.push(m); renderMsgs(m.mine);
}
function replaceMsg(m) { const i = msgs.findIndex(x => x.id === m.id); if (i >= 0) { msgs[i] = m; renderMsgs(); } }
$("#msgs").onscroll = async () => {
  const box = $("#msgs");
  if (box.scrollTop > 60 || loadingOlder || noMore || !msgs.length || !current) return;
  loadingOlder = true;
  const c = current, h = box.scrollHeight;
  try {
    const older = (await api(msgsPath(c) + "?before=" + msgs[0].id)).map(m => normalize(c, m));
    if (c !== current) return;
    noMore = older.length < 50;
    msgs = older.concat(msgs); renderMsgs();
    box.scrollTop = box.scrollHeight - h;
  } catch {} finally { loadingOlder = false; }
};
function markRead() {
  const c = current; if (!c || document.hidden) return;
  if (c.unread) { c.unread = 0; renderList(); }
  if (c.temp && c.type === "channel" && !c.role) return;
  post(readPath(c)).catch(() => {});
}
document.addEventListener("visibilitychange", () => { if (!document.hidden) { markRead(); if (hub?.state !== "Connected") connectHub(); if (me) loadStories(); } });

// клики внутри переписки: голосовые, кружки, реакции, комментарии
$("#msgsInner").onclick = (e) => {
  const gc = e.target.closest(".gcard[data-msg]"); if (gc) { if (pressJustOpened) return; e.stopPropagation(); return openGiftMessage(gc); }
  const v = e.target.closest("[data-voice]"); if (v) return playVoice(v);
  const ci = e.target.closest("[data-circle]"); if (ci) return playCircle(ci);
  const ph = e.target.closest("[data-photo]"); if (ph) return loadPhoto(ph);
  const vd = e.target.closest("[data-video]"); if (vd) return loadVideo(vd);
  const fl = e.target.closest("[data-file]"); if (fl) return downloadFile(fl);
  const r = e.target.closest("[data-react]"); if (r) return react(+r.closest("[data-id]").dataset.id, r.dataset.react);
  const cm = e.target.closest("[data-comments]"); if (cm) return openComments(+cm.dataset.comments);
  const b = e.target.closest(".b"); if (b && !e.target.closest("a")) { if (pressJustOpened) return; return bubbleMenu(b, e); }
};
// удержание сообщения пальцем: открываем меню, а не стандартное выделение текста
let pressTimer = 0, pressPos = null, pressJustOpened = false;
$("#msgsInner").addEventListener("touchstart", (e) => {
  const b = e.target.closest(".b"); if (!b) return;
  const t0 = e.touches[0]; pressPos = { x: t0.clientX, y: t0.clientY };
  clearTimeout(pressTimer);
  pressTimer = setTimeout(() => {
    const m = msgs.find(x => x.id === +b.dataset.id); if (!m) return;
    pressJustOpened = true; vibrate(15); openMsgSheet(m);
    setTimeout(() => { pressJustOpened = false; }, 600);
  }, 420);
}, { passive: true });
$("#msgsInner").addEventListener("touchmove", (e) => {
  if (!pressPos) return;
  const t0 = e.touches[0];
  if (Math.abs(t0.clientX - pressPos.x) > 12 || Math.abs(t0.clientY - pressPos.y) > 12) { clearTimeout(pressTimer); pressPos = null; }
}, { passive: true });
["touchend", "touchcancel"].forEach(ev => $("#msgsInner").addEventListener(ev, () => { clearTimeout(pressTimer); pressPos = null; }));
$("#msgsInner").addEventListener("contextmenu", (e) => {
  const b = e.target.closest(".b"); if (!b) return;
  e.preventDefault();
  const m = msgs.find(x => x.id === +b.dataset.id); if (m) openMsgSheet(m);
});
let playing = null;
async function playVoice(el) {
  const btn = el.querySelector(".play"), bar = el.querySelector(".bar i");
  if (playing?.el === el) { playing.audio.paused ? playing.audio.play() : playing.audio.pause(); return; }
  playing?.audio.pause();
  btn.textContent = "…";
  const url = await mediaUrl(el.dataset.voice);
  if (!url) { btn.textContent = "▶"; return toast("Не удалось загрузить голосовое", "", { err: true }); }
  const audio = new Audio(url);
  playing = { el, audio };
  audio.onplay = () => btn.textContent = "❚❚";
  audio.onpause = () => btn.textContent = "▶";
  audio.ontimeupdate = () => { if (audio.duration) bar.style.width = (audio.currentTime / audio.duration * 100) + "%"; };
  audio.onended = () => { btn.textContent = "▶"; bar.style.width = "0"; playing = null; };
  // если браузер не смог проиграть (бывает с длинными файлами на телефонах) — показываем встроенный плеер
  audio.onerror = () => { playing = null; el.innerHTML = `<audio controls preload="metadata" src="${url}" style="width:100%"></audio>`; };
  audio.play().catch(() => { el.innerHTML = `<audio controls preload="metadata" src="${url}" style="width:100%"></audio>`; });
}
async function playCircle(el) {
  const v = el.querySelector("video");
  if (v) { v.paused ? v.play() : v.pause(); return; }
  el.querySelector(".play").textContent = "…";
  const url = await mediaUrl(el.dataset.circle);
  if (!url) { el.querySelector(".play").textContent = "▶"; return; }
  el.innerHTML = `<video src="${url}" playsinline autoplay></video>`;
  const vid = el.querySelector("video");
  vid.onended = () => { vid.currentTime = 0; };
}
// Фото, видео и файлы: файл лежит на сервере, показываем его при нажатии
async function loadPhoto(el) {
  if (el.querySelector("img")) return;
  const url = await mediaUrl(el.dataset.photo);
  if (!url) return toast("Не удалось загрузить фото", "", { err: true });
  el.innerHTML = `<img src="${url}" alt="">`;
}
async function loadVideo(el) {
  if (el.querySelector("video")) return;
  const url = await mediaUrl(el.dataset.video);
  if (!url) return toast("Не удалось загрузить видео", "", { err: true });
  el.innerHTML = `<video src="${url}" controls playsinline></video>`;
}
async function downloadFile(el) {
  const url = await mediaUrl(el.dataset.file);
  if (!url) return toast("Не удалось скачать файл", "", { err: true });
  const a = document.createElement("a");
  a.href = url; a.download = el.dataset.name || "файл";
  document.body.appendChild(a); a.click(); a.remove();
}
async function react(postId, emoji) {  vibrate();
  try { const p = await post(`/channels/${current.id}/posts/${postId}/react`, { emoji }); replaceMsg(normalize(current, p)); } catch (e) { errToast(e); }
}
function messageActions(m, e) {
  const items = [];
  if (m.post && current.role) items.push(["😀 Реакция", () => reactionPicker(m, e || { clientX: innerWidth / 2, clientY: innerHeight / 2 })]);
  if (m.kind === "text" || m.kind === "sticker") items.push(["📋 Копировать текст", () => { navigator.clipboard?.writeText(m.text).then(() => toast("Скопировано")).catch(() => {}); }]);
  if (!current.saved && (m.kind === "text" || m.kind === "sticker")) items.push(["🔖 В Избранное", async () => {
    const text = m.mine ? m.text : `От ${current.type === "channel" ? current.title : "@" + (m.from || current.title)}:\n${m.text}`;
    try { await post("/messages", { to: me.username, text: text.slice(0, 4000), kind: "text" }); toast("Сохранено в Избранное"); reloadChatsSoon(); } catch (er) { errToast(er); }
  }]);
  if (m.kind === "text" || m.kind === "sticker") items.push(["↪ Переслать", () => forwardMessage(m)]);
  if (m.post && m.kind === "text" && (current.role === "owner" || current.role === "admin")) items.push(["✏ Изменить", () => editPost(m)]);
  if (m.post && (current.role === "owner" || current.role === "admin")) {
    items.push(["📌 Закрепить", async () => { try { await post(`/channels/${current.id}/pin`, { postId: m.id }); channelInfo = await api(`/channels/${current.id}`); renderPinned(); } catch (er) { errToast(er); } }]);
    items.push(["🗑 Удалить пост", async () => { if (confirm("Удалить пост?")) try { await post(`/channels/${current.id}/posts/${m.id}/delete`); } catch (er) { errToast(er); } }]);
  }
  if (!m.post) {
    items.push(["🗑 Удалить у себя", () => deleteMessage(m, false)]);
    if (m.mine) items.push(["🗑 Удалить у всех", () => deleteMessage(m, true)]);
  }
  return items;
}
function bubbleMenu(b, e) {
  const m = msgs.find(x => x.id === +b.dataset.id); if (!m) return;
  const items = messageActions(m, e);
  if (items.length) showMenu(items, e.clientX, e.clientY);
}
// Долгое нажатие на телефоне: снизу окно — сверху сам текст (его можно выделить и скопировать), снизу кнопки.
function openMsgSheet(m) {
  const items = messageActions(m, null);
  const isText = m.kind === "text" || m.kind === "sticker";
  const preview = isText
    ? `<div class="pick-text">${esc(m.text)}</div>`
    : `<p class="note" style="margin:4px 0 10px">${esc(preview(m.kind, m.text, m.mine))}</p>`;
  openSheet(`<h3 style="margin:2px 0 8px">Сообщение</h3>${preview}
    <div style="margin-top:10px">${items.map((it, i) => `<button class="rowbtn" data-mi="${i}">${esc(it[0])}</button>`).join("")}</div>
    <button class="rowbtn" id="msgClose" style="justify-content:center;margin-top:4px">Закрыть</button>`);
  $("#sheet").querySelectorAll("[data-mi]").forEach(b => b.onclick = () => {
    const act = items[+b.dataset.mi][1]; closeSheet(); try { act(); } catch (er) { errToast(er); }
  });
  $("#msgClose").onclick = closeSheet;
}
// Удаление сообщения: у себя — только для меня, у всех — для собеседника (только своё).
async function deleteMessage(m, all) {
  const q = all ? "?all=true" : "";
  const path = current.type === "group" ? `/groups/${current.id}/messages/${m.id}${q}` : `/messages/${m.id}${q}`;
  try { await del(path); } catch (e) { errToast(e); return; }
  msgs = msgs.filter(x => x.id !== m.id);
  renderMsgs();
  reloadChatsSoon();
}
function reactionPicker(m, e) {
  document.querySelector(".typing-pick")?.remove();
  const pick = document.createElement("div"); pick.className = "typing-pick";
  pick.innerHTML = REACTIONS.map(r => `<button>${r}</button>`).join("");
  document.body.appendChild(pick);
  const w = pick.offsetWidth;
  pick.style.left = Math.max(8, Math.min(innerWidth - w - 8, e.clientX - w / 2)) + "px";
  pick.style.top = Math.max(8, e.clientY - 64) + "px";
  pick.onclick = (ev) => { const b = ev.target.closest("button"); if (b) { react(m.id, b.textContent); pick.remove(); } };
  setTimeout(() => document.addEventListener("click", () => pick.remove(), { once: true }), 0);
}

// ---------------- отправка ----------------
const input = $("#input");
  function updateSendIcon() {
    const has = !!input.value.trim();
    const isBot = !!(current && current.type === "user" && !current.saved && (current.isBot || current.bot));
    $("#sendBtn").textContent = has || isBot ? "➤" : "🎤";
    $("#sendBtn").classList.toggle("send-ready", has);
    // кружок и голосовой ввод не занимают место в строке — они в меню чата (⋮)
    $("#circleBtn").classList.add("hidden");
    $("#dictateBtn").classList.add("hidden");
  }
  input.oninput = () => { input.style.height = "auto"; input.style.height = Math.min(140, input.scrollHeight) + "px"; updateSendIcon(); updateCmdHint(); };
input.onkeydown = (e) => {
  // подсказки команд бота: стрелки — выбор, Enter — отправить, Esc — закрыть
  if (cmdBarMode === "hint" && cmdHintList.length) {
    if (e.key === "ArrowDown") { e.preventDefault(); cmdSel = (cmdSel + 1) % cmdHintList.length; markCmdSel(); return; }
    if (e.key === "ArrowUp") { e.preventDefault(); cmdSel = (cmdSel - 1 + cmdHintList.length) % cmdHintList.length; markCmdSel(); return; }
    if (e.key === "Enter" && !e.shiftKey) { e.preventDefault(); sendBotCommand(cmdHintList[cmdSel]?.cmd || cmdHintList[0].cmd); return; }
    if (e.key === "Escape") { e.preventDefault(); hideCmdBar(); return; }
  }
  if (e.key === "Enter" && !e.shiftKey && innerWidth >= 760) { e.preventDefault(); sendText(); }
};
$("#sendBtn").onclick = () => {
  if (input.value.trim()) sendText();
  else if (current && current.type === "user" && !current.saved && (current.isBot || current.bot)) toast("Напишите сообщение или выберите команду", "", { ms: 2200 });
  else startVoice();
};
async function send(text, kind) {
  const c = current; if (!c) return;
  let r;
  if (c.type === "channel") r = await post(`/channels/${c.id}/posts`, { text, kind });
  else if (c.type === "group") r = await post(`/groups/${c.id}/messages`, { text, kind });
  else r = await post("/messages", { to: c.username, text, kind });
  if (c === current) appendMsg(normalize(c, r));
  c.temp = false; c.lastAt = r.sentAt; c.preview = preview(kind, text, c.type === "user" && !c.saved); renderList();
  reloadChatsSoon();
}
async function sendText() {
  const text = input.value.trim(); if (!text) return;
  if (cmdBarMode) hideCmdBar();
  input.value = ""; input.oninput();
  try { await send(text, "text"); } catch (e) { input.value = text; input.oninput(); errToast(e); }
}
$("#stickerBtn").onclick = () => {
  const p = $("#stickers");
  if (!p.innerHTML) p.innerHTML = STICKERS.map(s => `<button>${s}</button>`).join("");
  p.classList.toggle("hidden");
};
$("#stickers").onclick = async (e) => { const b = e.target.closest("button"); if (!b) return; $("#stickers").classList.add("hidden"); vibrate(); try { await send(b.textContent, "sticker"); } catch (er) { errToast(er); } };

// Вложения: фото, видео и любые файлы (расширение не важно)
$("#fileBtn").onclick = () => $("#fileInput").click();
$("#fileInput").onchange = async (e) => {
  const files = [...e.target.files]; e.target.value = "";
  for (const f of files) { try { await sendFile(f); } catch (er) { errToast(er); } }
};
async function sendFile(f) {
  const kind = f.type.startsWith("image/") ? "photo" : f.type.startsWith("video/") ? "video" : "file";
  const max = kind === "photo" ? 20 : kind === "video" ? 60 : 100;
  if (f.size > max * 1024 * 1024) return toast("Файл слишком большой", `Не больше ${max} МБ`, { err: true });
  const up = await api(`/media?kind=${kind}`, {
    method: "POST", body: f,
    headers: { "X-File-Name": encodeURIComponent(f.name), "X-File-Type": f.type || "application/octet-stream" }
  });
  const name = (f.name || "файл").replace(/\|/g, "_").slice(0, 120);
  await send(`${up.id}|${name}`, kind);
}

// голосовые: запись с микрофона → WAV 16 кГц, как у программы для Windows
let rec = null;
async function startVoice() {
  if (!navigator.mediaDevices?.getUserMedia) return toast("Запись голоса недоступна на этом устройстве", "", { err: true });
  if (!(await needPerm("microphone"))) return toast("Без микрофона голосовое не записать", "");
  // в приложении iPhone звук по умолчанию «только воспроизведение» — переключаем на режим с микрофоном
  try { native?.recordStart?.(); } catch {}
  let stream;
  try { stream = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }); }
  catch {
    // некоторым телефонам не нравятся «умные» настройки — пробуем обычный микрофон
    try { stream = await navigator.mediaDevices.getUserMedia({ audio: true }); }
    catch { try { native?.recordStop?.(); } catch {} return toast("Нет доступа к микрофону", IOS ? "Настройки → Safari → Микрофон → Разрешить" : "Разрешите микрофон для Sandi в настройках Android", { err: true }); }
  }
  const ctx = new (window.AudioContext || window.webkitAudioContext)();
  try { await ctx.resume?.(); } catch {} // iPhone запускает звук только после явного разрешения
  const src = ctx.createMediaStreamSource(stream);
  const proc = ctx.createScriptProcessor(4096, 1, 1);
  const chunks = [];
  let samples = 0;
  proc.onaudioprocess = (ev) => { const d = new Float32Array(ev.inputBuffer.getChannelData(0)); chunks.push(d); samples += d.length; };
  src.connect(proc); proc.connect(ctx.destination);
  // страховка: параллельно пишем через MediaRecorder — если телефон не отдаёт звук через ScriptProcessor,
  // возьмём эту запись и превратим её в WAV
  let mr = null, mrChunks = [];
  try {
    if (window.MediaRecorder) {
      mr = new MediaRecorder(stream);
      mr.ondataavailable = (e) => { if (e.data && e.data.size) mrChunks.push(e.data); };
      mr.start(500);
    }
  } catch { mr = null; }
  const started = Date.now();
  rec = { stream, ctx, proc, chunks, started, samples: 0, mr, mrChunks, timer: setInterval(() => {
    const s = (Date.now() - started) / 1000; $("#recTime").textContent = fmtSec(s);
    // без ограничения: длинные голосовые тоже отправляются (ограничен только размер файла)
    if (rec) rec.samples = samples;
    if (s > 1.2 && samples === 0 && rec && !rec.warned) { rec.warned = true; toast("Микрофон не передаёт звук", "Проверьте разрешение на микрофон", { err: true }); }
  }, 250) };
  vibrate(40);
  $("#composer").classList.add("hidden"); $("#recbar").classList.remove("hidden"); $("#recTime").textContent = "0:00";
}
async function finishVoice(sendIt) {
  if (!rec) return;
  const r = rec; rec = null;
  clearInterval(r.timer);
  r.proc.disconnect(); r.stream.getTracks().forEach(t => t.stop());
  const rate = r.ctx.sampleRate; r.ctx.close();
  let mrDone = null;
  if (r.mr && r.mr.state !== "inactive") { mrDone = new Promise(res => { r.mr.onstop = () => res(); r.mr.stop(); }); }
  try { native?.recordStop?.(); } catch {}
  $("#recbar").classList.add("hidden"); updateComposer();
  const secs = Math.round((Date.now() - r.started) / 1000);
  if (!sendIt) return;
  if (secs < 1) return toast("Слишком короткое голосовое", "");
  if (mrDone) { try { await mrDone; } catch {} }
  const total = r.chunks.reduce((n, c) => n + c.length, 0);
  let wav = total ? toWav(r.chunks, rate, 16000) : null;
  if (!wav) {
    // основной способ не дал звука — собираем WAV из страховочной записи
    wav = await wavFromRecording(new Blob(r.mrChunks || []), 16000);
  }
  if (!wav) return toast("Микрофон не передал звук", "Разрешите микрофон и попробуйте снова", { err: true });
  try {
    const up = await api("/media?kind=voice", { method: "POST", body: wav, headers: { "Content-Type": "audio/wav" } });
    await send(`${up.id}|${Math.max(1, secs)}`, "voice");
  } catch (e) { errToast(e); }
}
$("#recCancel").onclick = () => finishVoice(false);
$("#recSend").onclick = () => finishVoice(true);
// Превращает запись MediaRecorder (webm/mp4) в WAV 16 кГц — на случай, если ScriptProcessor молчал.
async function wavFromRecording(blob, outRate) {
  if (!blob || !blob.size) return null;
  try {
    const buf = await blob.arrayBuffer();
    const AC = window.AudioContext || window.webkitAudioContext;
    const tmp = new AC();
    const decoded = await new Promise((res, rej) => { const p = tmp.decodeAudioData(buf, res, rej); if (p && p.then) p.then(res).catch(rej); });
    tmp.close?.();
    const frames = Math.max(1, Math.round(decoded.duration * outRate));
    const off = new OfflineAudioContext(1, frames, outRate);
    const src = off.createBufferSource();
    src.buffer = decoded;
    src.connect(off.destination);
    src.start(0);
    const rendered = await off.startRendering();
    const mono = rendered.getChannelData(0);
    return toWav([mono], outRate, outRate);
  } catch { return null; }
}

function toWav(chunks, inRate, outRate) {
  const len = chunks.reduce((n, c) => n + c.length, 0);
  const all = new Float32Array(len); let o = 0; for (const c of chunks) { all.set(c, o); o += c.length; }
  const ratio = inRate / outRate, outLen = Math.floor(len / ratio);
  const buf = new ArrayBuffer(44 + outLen * 2), v = new DataView(buf);
  const w = (p, s) => { for (let i = 0; i < s.length; i++) v.setUint8(p + i, s.charCodeAt(i)); };
  w(0, "RIFF"); v.setUint32(4, 36 + outLen * 2, true); w(8, "WAVE"); w(12, "fmt "); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
  v.setUint32(24, outRate, true); v.setUint32(28, outRate * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true); w(36, "data"); v.setUint32(40, outLen * 2, true);
  for (let i = 0; i < outLen; i++) {
    let s = 0, n = 0; for (let j = Math.floor(i * ratio); j < Math.min(len, Math.floor((i + 1) * ratio)); j++) { s += all[j]; n++; }
    const x = Math.max(-1, Math.min(1, n ? s / n : 0)); v.setInt16(44 + i * 2, x < 0 ? x * 0x8000 : x * 0x7FFF, true);
  }
  return new Blob([buf], { type: "audio/wav" });
}

// ---------------- реальное время (SignalR) ----------------
function setConn(state) {
  const el = $("#conn"); el.className = "conn " + (state === "on" ? "on" : state === "off" ? "off" : "");
  el.querySelector("span").textContent = state === "on" ? "онлайн" : state === "off" ? "нет связи" : "подключение…";
}
function connectHub() {
  if (hub) { if (hub.state === "Disconnected") hub.start().then(() => setConn("on")).catch(() => setConn("off")); return; }
  hub = new signalR.HubConnectionBuilder()
    .withUrl(API + "/hub", { accessTokenFactory: () => token, headers: { "ngrok-skip-browser-warning": "1" } })
    .withAutomaticReconnect([0, 2000, 5000, 10000, 20000, 30000])
    .configureLogging(signalR.LogLevel.None).build();
  hub.onreconnecting(() => setConn("wait"));
  hub.onreconnected(() => { setConn("on"); reportVisible(); reloadChatsSoon(); if (current) openChat(current.key, true); });
  hub.onclose(() => { setConn("off"); setTimeout(() => token && connectHub(), 5000); });
  hub.on("message", (m) => onIncoming(m.from.toLowerCase() === me.username.toLowerCase() ? m.to : m.from, m, "user"));
  hub.on("groupMessage", (m) => onIncoming("#g" + m.groupId, m, "group"));
  hub.on("channelPost", (p) => onIncoming("#c" + p.channelId, p, "channel"));
  hub.on("channelPostUpdated", (p) => { if (current?.key === "#c" + p.channelId) replaceMsg(normalize(current, p)); });
// 2.5: подарок сменил фон/стиль — обновляем сообщение в открытом чате (и превью в списке чатов).
hub.on("messageUpdated", (m) => {
  if (!m || !m.id) return;
  try {
    const mineName = String(me.username || "").toLowerCase();
    const other = String(m.from || "").toLowerCase() === mineName ? String(m.to || "") : String(m.from || "");
    if (current && current.type === "user" && String(current.username || "").toLowerCase() === other.toLowerCase()) replaceMsg(normalize(current, m));
  } catch {}
  reloadChatsSoon();
});
  hub.on("channelPostDeleted", (cid, pid) => { if (current?.key === "#c" + cid) { msgs = msgs.filter(m => m.id !== pid); renderMsgs(); } reloadChatsSoon(); });
  // Сообщение удалили: у себя (только мои устройства) или у всех (оба собеседника)
  hub.on("messageDeleted", (id) => { if (current?.type === "user" && msgs.some(m => m.id === id)) { msgs = msgs.filter(m => m.id !== id); renderMsgs(); reloadChatsSoon(); } });
  hub.on("groupMessageDeleted", (gid, mid) => { if (current?.key === "#g" + gid) { msgs = msgs.filter(m => m.id !== mid); renderMsgs(); reloadChatsSoon(); } });
  hub.on("channelChanged", async (cid) => { reloadChatsSoon(); if (current?.key === "#c" + cid) { try { channelInfo = await api(`/channels/${cid}`); current.role = channelInfo.role; renderHead(); renderPinned(); updateComposer(); } catch { closeChat(); } } });
  hub.on("groupChanged", () => reloadChatsSoon());
  hub.on("read", (who) => { if (current?.type === "user" && current.username.toLowerCase() === who.toLowerCase()) { msgs.forEach(m => { if (m.mine) m.read = true; }); renderMsgs(); } });
  hub.on("presence", (p) => {
    const c = [...chats.values()].find(x => x.type === "user" && x.username.toLowerCase() === p.username.toLowerCase());
    if (c && !c.saved) { c.online = p.online; c.lastSeen = p.lastSeen; c.avatar = p.avatar; renderList(); if (current === c) renderHead(); }
  });
  // звонки — в extra.js
  hub.on("callIncoming", (id, from, video) => onCallIncoming(id, from, video));
  hub.on("callAccepted", (id) => onCallAccepted(id));
  hub.on("callEnded", (id, reason) => onCallEnded(id, reason));
  hub.on("callAudio", (data) => onCallAudio(data));
  hub.on("callVideo", (data) => onCallVideo(data));
  setConn("wait");
  hub.start().then(() => { setConn("on"); reportVisible(); }).catch(() => setConn("off"));
}
// Сообщаем серверу, смотрит ли человек сейчас в Sandi. Если нет — сообщения придут уведомлением (даже когда Sandi закрыт).
let appVisible = !document.hidden;
function reportVisible() { if (hub?.state === "Connected") hub.invoke("SetVisible", appVisible && !document.hidden).catch(() => {}); }
document.addEventListener("visibilitychange", () => { appVisible = !document.hidden; reportVisible(); });
window.addEventListener("pagehide", () => { appVisible = false; reportVisible(); });
window.sandiVisible = (v) => { appVisible = !!v; reportVisible(); }; // вызывает приложение Android, когда его сворачивают и открывают
function onIncoming(key, raw, type) {
  const isOpen = current?.key === key;
  if (isOpen) { appendMsg(normalize(current, raw)); markRead(); }
  const c = chats.get(key);
  const mine = type !== "channel" && (raw.from || "").toLowerCase() === me.username.toLowerCase();
  if (c) {
    c.lastAt = raw.sentAt;
    c.preview = type === "channel" ? "📢 " + preview(raw.kind, raw.text) : type === "group" ? (mine ? "Вы: " : raw.from + ": ") + preview(raw.kind, raw.text) : preview(raw.kind, raw.text, mine && !c.saved);
    if (!mine && (!isOpen || document.hidden)) c.unread = (c.unread || 0) + 1;
    renderList();
  } else reloadChatsSoon();
  if (mine || (isOpen && !document.hidden)) return;
  if (type === "channel" && (c?.muted || raw.author === me.username)) return;
  const title = type === "user" ? "@" + raw.from : c?.title || "Sandi";
  const text = (type === "group" ? raw.from + ": " : "") + preview(raw.kind, raw.text);
  addNotification(key, title, text, raw.sentAt, c?.avatar);
  if (store.get("notif") === "0") return;
  if (document.hidden && native?.notify) native.notify(title, text, key);
  else { toast(title, text, { avatar: c?.avatar ?? null, name: c?.title || raw.from, onClick: () => openChat(key) }); fillImages($("#toasts")); vibrate(25); }
}
window.sandiOpenChat = (key) => { if (me) openChat(key); };

// ---------------- окна снизу и меню ----------------
function openSheet(html) { try { if (typeof giftDressState !== "undefined" && giftDressState) closeGiftDress(); } catch {} $("#sheet").innerHTML = html; $("#sheetWrap").classList.remove("hidden", "page-mode", "gifts-mode"); }
function closeSheet() { try { if (typeof giftDressState !== "undefined" && giftDressState) closeGiftDress(); } catch {} if ($("#sheetWrap").classList.contains("hidden")) return false; $("#sheetWrap").classList.remove("page-mode", "gifts-mode"); $("#sheetWrap").classList.add("hidden"); $("#sheet").innerHTML = ""; return true; }
$("#sheetWrap").onclick = (e) => { if (e.target.id === "sheetWrap") closeSheet(); };

// ---------- свайпы: окна и меню закрываются движением пальца, плавно ----------
(function swipeGestures() {
  const wrap = $("#sheetWrap"), sheet = $("#sheet");
  let startY = 0, dy = 0, active = false;
  const reset = () => {
    sheet.style.transition = ""; sheet.style.transform = "";
    sheet.classList.remove("dragging"); active = false; dy = 0;
  };
  wrap.addEventListener("touchstart", (e) => {
    if (!e.target.closest("#sheet")) return;
    if (sheet.scrollTop > 4) return; // сначала листаем содержимое вверх
      if (wrap.classList.contains("page-mode")) return; // полноэкранную страницу вниз не тянем
    startY = e.touches[0].clientY; dy = 0; active = true;
    sheet.classList.add("dragging");
  }, { passive: true });
  wrap.addEventListener("touchmove", (e) => {
    if (!active) return;
    dy = Math.max(0, e.touches[0].clientY - startY);
    if (dy > 0) sheet.style.transform = `translateY(${Math.min(dy, 600)}px)`;
  }, { passive: true });
  const finish = () => {
    if (!active) return;
    active = false;
    sheet.style.transition = "transform .32s cubic-bezier(.22,.61,.36,1)";
    if (dy > 110) {
      sheet.style.transform = "translateY(110%)";
      setTimeout(() => { closeSheet(); reset(); }, 240);
    } else {
      sheet.style.transform = "translateY(0)";
      setTimeout(reset, 340);
    }
    dy = 0;
  };
  wrap.addEventListener("touchend", finish);
  wrap.addEventListener("touchcancel", finish);
  // сброс при открытии нового окна
  const openSheetOrig = window.openSheet;
  void openSheetOrig;

  // меню: свайп в любую сторону прячет его
  const menu = $("#menu");
  let mStart = null;
  menu.addEventListener("touchstart", (e) => { const t = e.touches[0]; mStart = { x: t.clientX, y: t.clientY }; }, { passive: true });
  menu.addEventListener("touchmove", (e) => {
    if (!mStart) return;
    const t = e.touches[0];
    if (Math.abs(t.clientX - mStart.x) + Math.abs(t.clientY - mStart.y) > 50) { menu.classList.add("hidden"); mStart = null; }
  }, { passive: true });
  menu.addEventListener("touchend", () => { mStart = null; });

  // зритель историй: свайп вниз закрывает
  document.addEventListener("touchstart", (e) => {
    const sv = e.target.closest(".story-view");
    if (!sv) return;
    sv._y0 = e.touches[0].clientY; sv._dy = 0;
  }, { passive: true });
  document.addEventListener("touchmove", (e) => {
    const sv = document.querySelector(".story-view");
    if (!sv || sv._y0 == null) return;
    sv._dy = e.touches[0].clientY - sv._y0;
    if (sv._dy > 0) { sv.style.transition = "none"; sv.style.transform = `translateY(${Math.min(sv._dy, 700)}px)`; }
  }, { passive: true });
  document.addEventListener("touchend", () => {
    const sv = document.querySelector(".story-view");
    if (!sv || sv._y0 == null) return;
    const d = sv._dy || 0; sv._y0 = null;
    sv.style.transition = "transform .3s cubic-bezier(.22,.61,.36,1),opacity .3s";
    if (d > 100) {
      sv.style.transform = "translateY(110%)"; sv.style.opacity = "0";
      setTimeout(() => { sv.querySelector(".sv-close")?.click(); }, 220);
    } else { sv.style.transform = ""; }
  });
})();
function showMenu(items, x, y) {
  const m = $("#menu");
  m.innerHTML = items.map((it, i) => `<button data-i="${i}">${esc(it[0])}</button>`).join("");
  m.classList.remove("hidden");
  m.style.left = Math.max(8, Math.min(innerWidth - m.offsetWidth - 8, x - m.offsetWidth + 20)) + "px";
  m.style.top = Math.max(8, Math.min(innerHeight - m.offsetHeight - 8, y)) + "px";
  m.onclick = (e) => { const b = e.target.closest("button"); if (!b) return; m.classList.add("hidden"); items[+b.dataset.i][1](); };
  setTimeout(() => document.addEventListener("click", function off(ev) { if (!m.contains(ev.target)) { m.classList.add("hidden"); document.removeEventListener("click", off); } }), 0);
}
$("#menuBtn").onclick = (e) => { e.stopPropagation(); const r = e.target.getBoundingClientRect(); showMenu([
  ["👤 Профиль", openProfile], ["🤖 Мои боты", openBots], ["👥 Новая группа", newGroup], ["📢 Новый канал", newChannel], ["⚙ Настройки", () => openSettings({ page: true })],
], r.right, r.bottom); };
$("#fab").onclick = (e) => { e.stopPropagation(); const r = e.target.getBoundingClientRect(); showMenu([
  ["🔍 Найти человека", () => $("#search").focus()], ["👥 Новая группа", newGroup], ["📢 Новый канал", newChannel], ["🔖 Избранное", () => openChat(me.username)],
], r.right, r.top - 200); };
$("#meBtn").onclick = openProfile;
$("#whoBtn").onclick = openInfo;
$("#chatMenuBtn").onclick = (e) => {
  e.stopPropagation(); const c = current, r = e.target.getBoundingClientRect();
  const items = [["ℹ Информация", openInfo]];
  if (c.type === "group") items.push(["🚪 Выйти из группы", async () => { if (confirm("Выйти из группы «" + c.title + "»?")) try { await post(`/groups/${c.id}/leave`); closeChat(); reloadChatsSoon(); } catch (er) { errToast(er); } }]);
  if (c.type === "channel" && c.role && c.role !== "owner") items.push(["🚪 Отписаться", async () => { if (confirm("Отписаться от канала?")) try { await post(`/channels/${c.id}/leave`); closeChat(); reloadChatsSoon(); } catch (er) { errToast(er); } }]);
  if (c.type === "user" && !c.saved) {
    const isBot = !!(c.isBot || c.bot);
    if (isBot) items.push(["☰ Команды бота", toggleCmdMenu]);
    else { items.push(["📞 Аудиозвонок", () => startCall(false)]); items.push(["📹 Видеозвонок", () => startCall(true)]); }
    items.push(["🎁 Подарить", () => openGifts(c.username)]);
  }
      items.push(["⭕ Записать кружок", () => $("#circleBtn").click()]);
      items.push(["🗣 Набор голосом", () => $("#dictateBtn").click()]);
      items.push([c.blocked ? "✅ Разблокировать" : "🚫 Заблокировать", () => toggleBlock(c.username, !c.blocked)]);
      items.push(["🗑 Удалить переписку", () => deleteChatWith(c.username)]);
  showMenu(items, r.right, r.bottom);
};

async function openInfo() {
  const c = current; if (!c) return;
  if (c.type === "user") {
    const isBot = !!(c.bot || c.isBot) && !c.saved;
    const botCmds = isBot ? botCommandsOf(c.bot) : [];
    const about = c.saved ? "Заметки и сохранённые сообщения. Видите только вы."
      : isBot ? esc((c.bot?.description || "").trim() || "бот · отвечает в чате")
      : roleLabel(c.username) || esc(lastSeenText(c.online, c.lastSeen));
    const miniOwner = c.saved ? me.username : c.username;
    const miniNow = c.saved ? GiftsUI.miniHtml(me.displayGiftIds, me.displayGifts, { lg: true, items: me.displayGiftItems, showcase: miniOwner }) : GiftsUI.miniHtml(c.giftIds, c.gifts, { lg: true, items: c.displayGiftItems, showcase: miniOwner });
    openSheet(`<div class="center">${avatarHtml(c.avatar, c.title, 96)}<h3>${esc(c.saved ? "Избранное" : "@" + c.username)}${isBot ? ` <span class="bot-tag">бот</span>` : ""} ${badgeFor(c)}</h3>
      <p class="note">${about}</p>${miniNow ? `<div class="info-gifts" id="infoGifts">${miniNow}</div>` : `<div class="info-gifts" id="infoGifts"></div>`}</div>
        ${isBot && botCmds.length ? botCmdsHtml(c.bot) : ""}
        ${c.saved ? "" : `<button class="rowbtn" id="ciSearch">🔍 <span>Найти в переписке</span></button>`}
        ${c.saved ? "" : `<button class="rowbtn" id="ciBlock">${c.blocked ? "✅" : "🚫"} <span>${c.blocked ? "Разблокировать" : "Заблокировать"}</span></button>`}
        ${c.saved ? "" : `<button class="rowbtn" id="ciReport">🚩 <span>Пожаловаться</span></button>`}${c.saved ? "" : `<button class="rowbtn danger" id="ciDelete">🗑 <span>Удалить переписку</span></button>`}`);
    $("#ciSearch")?.addEventListener("click", () => searchInChat(c));
      $("#ciBlock")?.addEventListener("click", () => toggleBlock(c.username, !c.blocked));
      $("#ciDelete")?.addEventListener("click", () => deleteChatWith(c.username));
      $("#ciReport")?.addEventListener("click", () => promptSheet("Жалоба на @" + c.username, "Опишите, что нарушает правила Sandi: спам, оскорбления, мошенничество, запрещённый контент. Жалоба уйдёт разработчику.", "", async (v) => { if (v.trim().length < 3) throw new Error("Опишите нарушение (минимум 3 символа)"); await post("/reports", { username: c.username, reason: v.trim() }); toast("Жалоба отправлена", "Спасибо, мы проверим"); }));
  } else if (c.type === "group") {
    try {
      const g = await api(`/groups/${c.id}`);
      const iOwn = g.owner.toLowerCase() === me.username.toLowerCase();
      openSheet(`<div class="center">${avatarHtml(c.avatar, c.title, 96)}<h3>${esc(g.title)}</h3><p class="note">${g.members.length} участников</p></div>
        ${iOwn ? `<div class="inline-send"><input class="field" id="gRename" value="${esc(g.title)}" maxlength="60"><button class="ghost" id="gRenameBtn">Переименовать</button></div>` : ""}
        ${g.members.map(m => `<div class="rowbtn">${avatarHtml(m.avatar, m.username, 40, m.online)}<span style="flex:1">@${esc(m.username)}${m.username === g.owner ? " · создатель" : ""}</span>${iOwn && m.username !== me.username ? `<button class="ghost" data-remove="${esc(m.username)}">Убрать</button>` : ""}</div>`).join("")}
        <div class="inline-send"><input class="field" id="addMember" placeholder="@юзернейм" autocapitalize="off"><button class="ghost" id="addMemberBtn">Добавить</button></div>`);
      fillImages($("#sheet"));
      $("#gRenameBtn")?.addEventListener("click", async () => { try { await post(`/groups/${c.id}/title`, { title: $("#gRename").value.trim() }); c.title = $("#gRename").value.trim(); renderHead(); reloadChatsSoon(); toast("Название сохранено"); } catch (e) { errToast(e); } });
      $("#addMemberBtn").onclick = async () => { try { await post(`/groups/${c.id}/members`, { username: $("#addMember").value.trim().replace(/^@/, "") }); toast("Участник добавлен"); openInfo(); } catch (e) { errToast(e); } };
      $("#sheet").querySelectorAll("[data-remove]").forEach(b => b.onclick = async () => { try { await post(`/groups/${c.id}/remove`, { username: b.dataset.remove }); openInfo(); } catch (e) { errToast(e); } });
    } catch (e) { errToast(e); }
    return;
  } else {
    const i = channelInfo || await api(`/channels/${c.id}`).catch(() => null); if (!i) return;
    openSheet(`<div class="center">${avatarHtml(i.avatar, i.title, 96)}<h3>${esc(i.title)} ${badgeFor(c)}</h3><p class="note">${esc(i.about || "")}</p>
      <p class="note">${i.subscribers} подписчиков · ${i.username ? "@" + esc(i.username) : "частный канал"}</p></div>
      ${i.invite ? `<div class="rowbtn">🔗 <span style="flex:1">Приглашение: <b>+${esc(i.invite)}</b></span><button class="ghost" id="copyInv">Копировать</button></div>` : ""}
      ${i.role ? `<label class="switch"><span>🔔 Уведомления</span><input type="checkbox" id="muteSw" ${i.muted ? "" : "checked"}></label>` : ""}
      ${i.role === "owner" || i.role === "admin" ? `<button class="rowbtn" id="chManage">⚙ <span>Управление каналом</span></button>` : ""}`);
    fillImages($("#sheet"));
    $("#chManage")?.addEventListener("click", () => channelManage(c));
    $("#copyInv")?.addEventListener("click", () => navigator.clipboard?.writeText("+" + i.invite).then(() => toast("Скопировано")));
    $("#muteSw")?.addEventListener("change", async (e) => { try { await post(`/channels/${c.id}/mute`, { muted: !e.target.checked }); c.muted = !e.target.checked; updateComposer(); renderList(); } catch (er) { errToast(er); } });
    return;
  }
  // у ника в профиле: подтягиваем свежие мини-модели (displayGiftIds + displayGifts)
  if (c.type === "user" && !c.saved) {
    api("/users/" + encodeURIComponent(c.username)).then(p => {
      if (!p) return;
      if (p.displayGifts != null) c.gifts = p.displayGifts;
      if (p.displayGiftIds != null) c.giftIds = p.displayGiftIds;
      if (p.displayGiftItems != null) c.displayGiftItems = p.displayGiftItems;
      const box = $("#infoGifts"); if (box) box.innerHTML = GiftsUI.miniHtml(c.giftIds, c.gifts, { lg: true, items: c.displayGiftItems, showcase: c.username });
      renderHead(); renderList();
    }).catch(() => {});
  }
  fillImages($("#sheet"));
}

async function openComments(postId) {
  const c = current;
  const render = async () => {
    const list = await api(`/channels/${c.id}/posts/${postId}/comments`).catch(e => { errToast(e); return []; });
    openSheet(`<h3>Комментарии</h3>${list.length ? list.map(x => `<div class="comment">${avatarHtml(x.avatar, x.from, 34)}<div><b>@${esc(x.from)}</b> <small class="note">${timeOf(x.sentAt)}</small><p>${linkify(x.text)}</p></div></div>`).join("") : `<p class="note">Пока нет комментариев — будьте первым</p>`}
      ${c.role ? `<div class="inline-send"><input class="field" id="cmText" placeholder="Комментарий…"><button class="round" id="cmSend">➤</button></div>` : `<p class="note">Подпишитесь на канал, чтобы комментировать</p>`}`);
    fillImages($("#sheet"));
    const go = async () => { const t = $("#cmText").value.trim(); if (!t) return; try { await post(`/channels/${c.id}/posts/${postId}/comments`, { text: t }); render(); } catch (e) { errToast(e); } };
    $("#cmSend")?.addEventListener("click", go);
    $("#cmText")?.addEventListener("keydown", (e) => { if (e.key === "Enter") go(); });
  };
  render();
}

function openProfile() {
  const profMini = GiftsUI.miniHtml(me.displayGiftIds, me.displayGifts, { lg: true, items: me.displayGiftItems, showcase: me.username });
  const profRole = roleLabel(me.username);
  openSheet(`<div class="center"><span id="profAv">${avatarHtml(me.avatar, me.username, 96)}</span><h3>@${esc(me.username)} ${badgeFor({ type: "user", username: me.username })}</h3><p class="note">${esc(me.email)}</p>${profRole ? `<p class="note" style="margin:6px 0 0">${esc(profRole)}</p>` : ""}${profMini ? `<div class="info-gifts prof-gifts" id="profGifts">${profMini}</div>` : ""}</div>
    <button class="rowbtn" id="pAvatar">🎨 <span>Сменить аватарку</span></button>
    <button class="rowbtn" id="pName">✏ <span>Сменить юзернейм</span></button>
    <button class="rowbtn" id="pPass">🔒 <span>${me.hasPassword ? "Сменить пароль" : "Задать пароль"}</span></button>
    <button class="rowbtn" id="pCoins">🎁 <span>Подарки и scoins</span></button>
    <button class="rowbtn" id="pPromo">🎟 <span>Ввести промокод на scoins</span></button>
    <button class="rowbtn" id="pSaved">🔖 <span>Избранное</span></button>
    <button class="rowbtn" id="pPrivacy">🛡 <span>Политика конфиденциальности</span></button>
    <button class="rowbtn" id="pTerms">📜 <span>Правила использования</span></button>
    <button class="rowbtn danger" id="pDelete">🗑 <span>Удалить аккаунт</span></button>
    <button class="rowbtn danger" id="pOut">🚪 <span>Выйти из аккаунта</span></button>`);
  fillImages($("#sheet"));
  $("#pAvatar").onclick = avatarEditor;
  $("#pName").onclick = () => promptSheet("Новый юзернейм", "3–20 символов: латиница, цифры и _", me.username, async (v) => { await post("/me/username", { username: v.replace(/^@/, "") }); me = await api("/me"); $("#meBtn").innerHTML = avatarHtml(me.avatar, me.username, 40); fillImages($("#meBtn")); await loadChats(); toast("Юзернейм изменён", "@" + me.username); });
  $("#pPass").onclick = () => promptSheet("Пароль", "8+ символов, буквы и цифры", "", async (v) => { await post("/me/password", { password: v }); me.hasPassword = true; toast("Пароль сохранён"); }, "password");
  $("#pSaved").onclick = () => { closeSheet(); openChat(me.username); };
  $("#pCoins").onclick = () => openGifts();
  $("#pPromo").onclick = () => openPromo();
  $("#pPrivacy").onclick = () => openExternal(PRIVACY_URL);
  $("#pTerms").onclick = () => openExternal(TERMS_URL);
  $("#pDelete").onclick = () => promptSheet("Удалить аккаунт?", "Аккаунт, переписка, подарки, боты и созданные вами группы и каналы будут удалены безвозвратно. Введите УДАЛИТЬ для подтверждения.", "", async (v) => { if (v.trim().toUpperCase() !== "УДАЛИТЬ") throw new Error("Введите слово УДАЛИТЬ"); await post("/me/delete", { confirm: "УДАЛИТЬ" }); try { await pushOff(); } catch {} try { native?.setSession?.("", ""); } catch {} try { localStorage.removeItem("token"); } catch {} closeSheet(); closeChat(); chats.clear(); location.reload(); });
  api("/coins").then(c => { const el = $("#pCoins"); if (el) el.innerHTML = `🎁 <span>Подарки · ${c.infinite ? "⭐ ∞ звёзд · ∞" : c.coins} scoins</span>`; }).catch(() => {});
  $("#pOut").onclick = async () => { if (!confirm("Выйти из аккаунта?")) return; await pushOff(); try { await post("/auth/logout"); } catch {} closeSheet(); closeChat(); chats.clear(); sessionExpired(); say(""); };
}
function promptSheet(title, note, value, onOk, type = "text") {
  openSheet(`<h3>${esc(title)}</h3><p class="note">${esc(note)}</p><input class="field" id="pv" type="${type}" value="${esc(value)}" autocapitalize="off" spellcheck="false"><button class="primary" id="pOk">Сохранить</button><div class="msg" id="pMsg"></div>`);
  setTimeout(() => $("#pv").focus(), 150);
  $("#pOk").onclick = async () => { try { await onOk($("#pv").value.trim()); closeSheet(); } catch (e) { $("#pMsg").textContent = e.message; } };
}
function avatarEditor() {
  let emoji = "😀", grad = GRADS[0];
  const m = /^emoji:(.+):(#[0-9A-Fa-f]{6}):(#[0-9A-Fa-f]{6})$/.exec(me.avatar || "");
  if (m) { emoji = m[1]; grad = [m[2], m[3]]; }
  const draw = () => {
    openSheet(`<h3>Аватарка</h3><div class="center">${avatarHtml(`emoji:${emoji}:${grad[0]}:${grad[1]}`, me.username, 96)}</div>
      <div class="emoji-grid">${AV_EMOJI.map(e => `<button data-e="${e}" class="${e === emoji ? "on" : ""}">${e}</button>`).join("")}</div>
      <div class="grad-row">${GRADS.map((g, i) => `<button data-g="${i}" class="${g[0] === grad[0] && g[1] === grad[1] ? "on" : ""}" style="background:linear-gradient(135deg,${g[0]},${g[1]})"></button>`).join("")}</div>
      <button class="primary" id="avSave">Сохранить</button>
      <button class="rowbtn" id="avPhoto">📷 <span>Поставить своё фото</span></button>
      <input type="file" id="avFile" accept="image/*" class="hidden">`);
    $("#avPhoto").onclick = () => $("#avFile").click();
    $("#avFile").onchange = (e) => e.target.files[0] && uploadAvatarPhoto(e.target.files[0]);
    $("#sheet").querySelectorAll("[data-e]").forEach(b => b.onclick = () => { emoji = b.dataset.e; draw(); });
    $("#sheet").querySelectorAll("[data-g]").forEach(b => b.onclick = () => { grad = GRADS[+b.dataset.g]; draw(); });
    $("#avSave").onclick = async () => {
      try { const avatar = `emoji:${emoji}:${grad[0]}:${grad[1]}`; await post("/me/avatar", { avatar }); me.avatar = avatar; $("#meBtn").innerHTML = avatarHtml(me.avatar, me.username, 40); closeSheet(); toast("Аватарка обновлена"); } catch (e) { errToast(e); }
    };
  };
  draw();
}
function newGroup() {
  openSheet(`<h3>Новая группа</h3><label>Название<input class="field" id="gTitle" maxlength="60"></label>
    <label>Участники<input class="field" id="gMembers" placeholder="@katya @maks" autocapitalize="off" spellcheck="false"></label>
    <p class="note">Юзернеймы через пробел или запятую, до 50 человек.</p><button class="primary" id="gOk">Создать группу</button><div class="msg" id="gMsg"></div>`);
  if (current?.type === "user" && !current.saved) $("#gMembers").value = "@" + current.username;
  $("#gOk").onclick = async () => {
    const members = $("#gMembers").value.split(/[\s,;]+/).map(s => s.replace(/^@/, "").trim()).filter(Boolean);
    try { const r = await post("/groups", { title: $("#gTitle").value.trim(), members }); closeSheet(); await loadChats(); openChat("#g" + r.id); }
    catch (e) { $("#gMsg").textContent = e.message; }
  };
}
function newChannel() {
  openSheet(`<h3>Новый канал</h3><label>Название<input class="field" id="cTitle" maxlength="80"></label>
    <label>Описание<input class="field" id="cAbout" maxlength="255"></label>
    <div class="chips"><button id="cPub" class="on">🌐 Публичный</button><button id="cPriv">🔒 Частный</button></div>
    <label id="cLinkL">Ссылка (@имя)<input class="field" id="cLink" placeholder="my_channel" autocapitalize="off" spellcheck="false"></label>
    <label id="cMemL" class="hidden">Добавить подписчиков<input class="field" id="cMembers" placeholder="@katya @maks" autocapitalize="off"></label>
    <button class="primary" id="cOk">Создать канал</button><div class="msg" id="cMsg"></div>`);
  let pub = true;
  const sw = (p) => { pub = p; $("#cPub").classList.toggle("on", p); $("#cPriv").classList.toggle("on", !p); $("#cLinkL").classList.toggle("hidden", !p); $("#cMemL").classList.toggle("hidden", p); };
  $("#cPub").onclick = () => sw(true); $("#cPriv").onclick = () => sw(false);
  $("#cOk").onclick = async () => {
    try {
      const g = GRADS[Math.floor(Math.random() * GRADS.length)];
      const r = await post("/channels", { title: $("#cTitle").value.trim(), about: $("#cAbout").value.trim(), isPublic: pub, username: pub ? $("#cLink").value.trim().replace(/^@/, "") : null,
        avatar: `emoji:📢:${g[0]}:${g[1]}`, members: pub ? [] : $("#cMembers").value.split(/[\s,;]+/).map(s => s.replace(/^@/, "")).filter(Boolean) });
      closeSheet(); await loadChats(); openChat("#c" + r.id);
    } catch (e) { $("#cMsg").textContent = e.message; }
  };
}
// ======================= ИИ-БОТЫ =======================
// Бот — аккаунт с ИИ (или управляемый по токену). Интерфейс: /bots, /bots/ai/plan, /bots/ai/create,
// PUT /bots/{id}, GET /bots/user/{username}. Токен — «пароль» бота для внешних программ (POST /bot/send).
const botCache = new Map();    // @username (нижний регистр) → публичная инфа бота | null (не бот)
const botPending = new Map();  // @username → Promise, пока запрос в пути
let botsNow = [];              // последний загруженный список «Мои боты»
let cmdBarMode = null;         // "menu" | "hint" | null — панель команд над полем ввода
let cmdHintList = [];          // подсказки команд при вводе «/»
let cmdSel = 0;                // выбранная подсказка (стрелки ↑↓)

function botCommandsOf(b) {
  const arr = Array.isArray(b && b.commands) ? b.commands : [];
  return arr.map(x => typeof x === "string"
    ? { cmd: String(x).replace(/^\//, ""), desc: "" }
    : { cmd: String((x && x.cmd) || "").replace(/^\//, ""), desc: String((x && x.desc) || "") })
    .filter(x => /^[a-z0-9_]{1,20}$/i.test(x.cmd));
}
function botPublic(b) {
  return {
    id: b && b.id, username: (b && b.username) || "", title: (b && (b.title || b.username)) || "",
    emoji: (b && b.emoji) || "🤖", description: (b && b.description) || "",
    commands: botCommandsOf(b), welcome: (b && b.welcome) || "", isBot: true,
  };
}
function botAvatar(b, size = 46) {
  return avatarHtml(`emoji:${(b && b.emoji) || "🤖"}:#3F48CC:#22B14C`, (b && (b.title || b.username)) || "бот", size);
}
function rememberBot(b) {
  if (!b || !b.username) return;
  const k = String(b.username).toLowerCase();
  const pub = botPublic(b);
  botCache.set(k, pub);
  const c = chats.get(b.username);
  if (c) { c.isBot = true; c.bot = pub; c.avatar = `emoji:${pub.emoji}:#3F48CC:#22B14C`; }
}
function forgetBot(username) {
  if (!username) return;
  const k = String(username).toLowerCase();
  botCache.delete(k); botPending.delete(k);
  const c = chats.get(username);
  if (c) { c.isBot = false; c.bot = null; }
}
// Кто собеседник: бот или обычный человек. 404 — значит не бот; результат кэшируем.
function lookupBot(username, force = false) {
  const k = String(username || "").toLowerCase();
  if (!force && botCache.has(k)) return Promise.resolve(botCache.get(k));
  if (!force && botPending.has(k)) return botPending.get(k);
  const p = api("/bots/user/" + encodeURIComponent(username))
    .then(b => {
      const res = b && b.isBot !== false ? botPublic(b) : null;
      botCache.set(k, res);
      return res;
    })
    .catch(e => {
      if (e && e.status === 404) botCache.set(k, null); // обычный человек — запоминаем
      return null;
    })
    .finally(() => botPending.delete(k));
  botPending.set(k, p);
  return p;
}
// Чат с ботом может ещё не быть в /chats (например, только что создан) — добавляем его локально.
function ensureBotChat(b) {
  const info = botPublic(b);
  rememberBot(info);
  let c = chats.get(info.username);
  if (!c) {
    c = { key: info.username, type: "user", username: info.username, title: info.username, avatar: `emoji:${info.emoji}:#3F48CC:#22B14C`, preview: "", lastAt: null, temp: true, unread: 0 };
    chats.set(info.username, c);
  }
  Object.assign(c, { type: "user", username: info.username, isBot: true, bot: info, avatar: `emoji:${info.emoji}:#3F48CC:#22B14C` });
  return c;
}
function openBotChat(b) {
  if (!b || !b.username) return;
  const c = ensureBotChat(b);
  closeSheet();
  if (current && current.key === c.key) { renderHead(); updateComposer(); }
  else openChat(c.key);
}

// ---------- команды бота в чате ----------
function hideCmdBar() {
  cmdBarMode = null; cmdHintList = []; cmdSel = 0;
  const bar = $("#cmdBar");
  if (bar) { bar.classList.add("hidden"); bar.innerHTML = ""; }
}
function markCmdSel() {
  const bar = $("#cmdBar"); if (!bar) return;
  const items = [...bar.querySelectorAll(".cmd-item")];
  items.forEach((el, i) => el.classList.toggle("sel", i === cmdSel));
  items[cmdSel]?.scrollIntoView({ block: "nearest" });
}
function renderCmdBar(mode, items) {
  const bar = $("#cmdBar");
  if (!bar || !items.length) { hideCmdBar(); return; }
  if (mode !== "menu") cmdSel = 0;
  cmdBarMode = mode;
  cmdHintList = mode === "hint" ? items : [];
  const head = mode === "menu"
    ? `<div class="cmds-head"><b>Команды @${esc((current && current.username) || "")}</b><button class="cmds-x" id="cmdClose" type="button" aria-label="Закрыть">✕</button></div>`
    : `<div class="cmds-head"><b>Команды</b><span class="note">↑↓ выбрать · Enter — отправить</span></div>`;
  bar.innerHTML = head + `<div class="cmds-list">` + items.map((x, i) =>
    `<button class="cmd-item" type="button" data-i="${i}"><code>/${esc(x.cmd)}</code><span>${esc(x.desc || "")}</span></button>`).join("") + `</div>`;
  bar.classList.remove("hidden");
  bar.querySelectorAll(".cmd-item").forEach(btn => { btn.onclick = () => sendBotCommand(items[+btn.dataset.i].cmd); });
  $("#cmdClose")?.addEventListener("click", hideCmdBar);
  if (mode === "hint") markCmdSel();
}
function toggleCmdMenu() {
  if (!current || !current.bot) return;
  if (cmdBarMode === "menu") { hideCmdBar(); return; }
  const cmds = botCommandsOf(current.bot);
  if (!cmds.length) { toast("У бота пока нет команд", "Просто напишите сообщение — он ответит"); return; }
  renderCmdBar("menu", cmds);
}
function updateCmdHint() {
  if (!current || !current.bot) { if (cmdBarMode) hideCmdBar(); return; }
  if (cmdBarMode === "menu") hideCmdBar(); // начали печатать — меню убираем
  const m = /^\/([a-zA-Z0-9_]*)$/.exec(input.value);
  if (!m) { if (cmdBarMode === "hint") hideCmdBar(); return; }
  const pre = m[1].toLowerCase();
  const list = botCommandsOf(current.bot).filter(x => x.cmd.toLowerCase().startsWith(pre));
  if (list.length) renderCmdBar("hint", list); else hideCmdBar();
}
async function sendBotCommand(cmd) {
  if (!current || !cmd) return;
  hideCmdBar();
  input.value = ""; input.oninput();
  try { await send("/" + cmd, "text"); } catch (e) { errToast(e); }
}
// Кнопка «☰» и вид поля ввода зависят от того, бот ли собеседник.
function updateBotUi() {
  const c = current;
  const isBot = !!(c && c.type === "user" && !c.saved && (c.isBot || c.bot));
  $("#cmdBtn")?.classList.toggle("hidden", !isBot);
  $("#fileBtn")?.classList.toggle("hidden", isBot);
  if (!isBot) hideCmdBar();
  input.placeholder = isBot ? "Сообщение боту…" : "Сообщение";
}

// ---------- «Мои боты»: список, ИИ-создание, ручное создание, редактирование ----------
function commandsToText(cmds) {
  return botCommandsOf({ commands: cmds }).map(x => x.desc ? `/${x.cmd} — ${x.desc}` : `/${x.cmd}`).join("\n");
}
function parseCommandsText(text) {
  const out = [], seen = new Set();
  for (const raw of String(text || "").split(/\r?\n/)) {
    const line = raw.trim(); if (!line) continue;
    const m = /^\/?([a-zA-Z0-9_]{1,20})(?:\s*[-—–:]\s*|\s+|$)(.*)$/.exec(line);
    if (!m) continue;
    const cmd = m[1].toLowerCase();
    if (seen.has(cmd)) continue;
    seen.add(cmd);
    out.push({ cmd, desc: (m[2] || "").trim().slice(0, 80) });
    if (out.length >= 20) break;
  }
  return out;
}
function botCmdsHtml(b) {
  const cmds = botCommandsOf(b);
  if (!cmds.length) return `<div class="note" style="margin-top:8px">Команд пока нет — бот отвечает на обычные сообщения.</div>`;
  return `<div class="bot-cmds">${cmds.map(x => `<span class="cmd-chip"><code>/${esc(x.cmd)}</code>${x.desc ? `<span>${esc(x.desc)}</span>` : ""}</span>`).join("")}</div>`;
}
function botResultCard(b) {
  const emoji = (b && b.emoji) || "🤖";
  return `<div class="bot-head">${botAvatar(b, 46)}<div class="bot-meta">
      <div class="bot-line"><b>@${esc((b && b.username) || "")}</b> <span class="bot-tag">бот</span>${b && b.ai === false ? "" : ` <span class="bot-tag ai">ИИ</span>`}</div>
      ${b && b.title ? `<div class="bot-title">${esc(b.title)}</div>` : ""}
      ${b && b.description ? `<div class="note">${esc(b.description)}</div>` : ""}
    </div></div>
    ${botCmdsHtml(b)}
    <div class="bot-actions">
      <button class="gho acc" data-open-bot="${esc((b && b.username) || "")}">💬 Открыть чат</button>
      ${b && b.username ? `<button class="gho" data-edit-bot="${esc(b.username)}">✎ Изменить</button>` : ""}
    </div>`;
}
function botCardHtml(b) {
  const ai = !(b && b.ai === false);
  const id = esc(String(b.id));
  return `<div class="bot-card" data-bot="${id}">
    <div class="bot-head">${botAvatar(b, 46)}<div class="bot-meta">
      <div class="bot-line"><b>@${esc(b.username)}</b> <span class="bot-tag">бот</span> <span class="bot-tag${ai ? " ai" : ""}">${ai ? "ИИ" : "токен"}</span></div>
      ${b.title ? `<div class="bot-title">${esc(b.title)}</div>` : ""}
      ${b.description ? `<div class="note">${esc(b.description)}</div>` : ""}
    </div></div>
    ${botCmdsHtml(b)}
    <div class="bot-actions">
      <button class="gho acc" data-bopen="${id}">💬 Открыть чат</button>
      <button class="gho" data-bedit="${id}">✎ Изменить</button>
      <button class="gho" data-btoken="${id}" title="Старый токен перестанет работать">🔑 Новый токен</button>
      <button class="gho danger" data-bdel="${id}">🗑 Удалить</button>
    </div>
    <div class="bot-token-row">
      <button class="link-btn" data-bshow="${id}" type="button" title="Показать токен бота">Показать токен</button>
      <div class="bot-tokenbox hidden">
        <code></code>
        <button class="gho" data-bcopy="${id}" type="button">Копировать</button>
      </div>
    </div>
  </div>`;
}
function bindBotCard(b, redraw) {
  const root = document.querySelector(`.bot-card[data-bot="${b.id}"]`);
  if (!root) return;
  const q = (sel) => root.querySelector(sel);
  q("[data-bopen]")?.addEventListener("click", () => openBotChat(b));
  q("[data-bedit]")?.addEventListener("click", () => openBotForm(b, false));
  q("[data-btoken]")?.addEventListener("click", async () => {
    if (!confirm(`Выпустить новый токен для @${b.username}? Старый перестанет работать.`)) return;
    try {
      await post(`/bots/${b.id}/token`, {});
      await redraw();
      document.querySelector(`.bot-card[data-bot="${b.id}"] [data-bshow]`)?.click();
      toast("Новый токен готов", "Старый больше не работает");
    } catch (e) { errToast(e); }
  });
  q("[data-bdel]")?.addEventListener("click", async () => {
    if (!confirm(`Удалить бота @${b.username} и всю его переписку?`)) return;
    try {
      await del(`/bots/${b.id}`);
      forgetBot(b.username);
      if (current && current.key === b.username) closeChat();
      toast("Бот удалён", "@" + b.username);
      await redraw();
    } catch (e) { errToast(e); }
  });
  q("[data-bshow]")?.addEventListener("click", () => {
    const box = q(".bot-tokenbox"), btn = q("[data-bshow]");
    if (!box || !btn) return;
    const show = box.classList.contains("hidden");
    box.classList.toggle("hidden", !show);
    btn.textContent = show ? "Скрыть токен" : "Показать токен";
    if (show) { const code = box.querySelector("code"); if (code) code.textContent = b.token || ""; }
  });
  q("[data-bcopy]")?.addEventListener("click", async () => {
    const val = b.token || "";
    try { await navigator.clipboard.writeText(val); toast("Токен скопирован"); }
    catch {
      const ta = document.createElement("textarea");
      ta.value = val; ta.style.position = "fixed"; ta.style.left = "-9999px"; ta.style.opacity = "0";
      document.body.appendChild(ta); ta.select();
      try { document.execCommand("copy"); toast("Токен скопирован"); }
      catch { toast("Не удалось скопировать", "Выделите токен и скопируйте вручную", { err: true }); }
      ta.remove();
    }
  });
}

// Страница «Бот создан» (после ручного создания)
function openBotCreated(b) {
  openSheet(`<div class="sheet-head"><button class="icon" id="bcBack" aria-label="Назад">←</button><h3>Бот создан 🎉</h3></div>
    <p class="note">Бот готов. Откройте чат и напишите ему — например, /start.</p>
    <div class="bot-created">${botResultCard(b)}</div>
    <button class="gho" id="bcList" style="width:100%;margin-top:12px">← Все мои боты</button>`);
  $("#sheetWrap").classList.add("page-mode");
  $("#bcBack").onclick = openBots;
  $("#bcList").onclick = openBots;
  const box = $("#sheet");
  box.querySelectorAll("[data-open-bot]").forEach(btn => { btn.onclick = () => openBotChat(b); });
  box.querySelectorAll("[data-edit-bot]").forEach(btn => { btn.onclick = () => openBotForm(b, false); });
}

// Форма бота: ручное создание (bot = null, isNew) и редактирование.
function openBotForm(bot, isNew) {
  const b = bot || { title: "", username: "", emoji: "🤖", description: "", commands: [], welcome: "", prompt: "", ai: false };
  openSheet(`<div class="sheet-head"><button class="icon" id="bfBack" aria-label="Назад">←</button><h3>${isNew ? "Новый бот" : "Изменить бота"}</h3></div>
    ${isNew ? `<p class="note">Это ручное создание: так делают бота, которым управляет ваша программа по токену. Если нужен бот с ИИ — просто опишите его на странице «Мои боты».</p>` : `<p class="note">@${esc(b.username)} · ${b.ai === false ? "отвечает только через токен" : "отвечает ИИ"}</p>`}
    <div class="brow">
      <label>Имя (название)<input class="field" id="bfTitle" maxlength="60" value="${esc(b.title || "")}" placeholder="Помощник по учёбе"></label>
      <label>@username<input class="field" id="bfName" maxlength="20" value="${esc(b.username || "")}" placeholder="study_bot" autocapitalize="off" autocomplete="off" spellcheck="false"></label>
    </div>
    <div class="brow">
      <label>Эмодзи-аватар<input class="field" id="bfEmoji" maxlength="8" value="${esc(b.emoji || "🤖")}" placeholder="🤖"></label>
    </div>
    <label>Описание (показывается в шапке чата)<textarea class="field" id="bfDesc" rows="2" maxlength="300" placeholder="Коротко: что умеет бот">${esc(b.description || "")}</textarea></label>
    <label>Команды — по одной в строке, в виде <b>/cmd — описание</b><textarea class="field" id="bfCmds" rows="5" maxlength="2000" placeholder="/start — Запустить бота&#10;/help — Список команд&#10;/plan — Составить план">${esc(commandsToText(b.commands))}</textarea></label>
    <label>Приветствие (ответ на /start)<textarea class="field" id="bfWelcome" rows="2" maxlength="600" placeholder="Привет! Я помогу с учёбой…">${esc(b.welcome || "")}</textarea></label>
    <label>Промпт: что бот умеет и какой у него характер<textarea class="field" id="bfPrompt" rows="5" maxlength="4000" placeholder="Ты — добрый помощник по учёбе. Объясняй простыми словами, давай примеры…">${esc(b.prompt || "")}</textarea></label>
    <label class="switch"><span>🤖 Отвечает ИИ</span><input type="checkbox" id="bfAi" ${b.ai === false ? "" : "checked"}></label>
    <p class="note">Включено — бот отвечает с помощью ИИ (по промпту и командам). Выключено — бот молчит в чате и отвечает только через свою программу по токену (POST /bot/send).</p>
    <button class="primary" id="bfSave">${isNew ? "Создать бота" : "Сохранить"}</button>
    <div class="msg" id="bfMsg"></div>
    ${isNew ? "" : `<div class="bot-card" style="margin-top:16px">
      <h4>✨ Переделать с ИИ</h4>
      <p class="note" style="margin-top:0">Опишите, что изменить: «сделай бота для английского», «добавь команду /quiz», «пусть отвечает короче». ИИ заполнит поля — проверьте и нажмите «Сохранить».</p>
      <label>Что изменить<textarea class="field" id="bfIdea" rows="3" maxlength="1500" placeholder="Например: пусть бот проверяет домашку и хвалит за старания"></textarea></label>
      <button class="gho" id="bfRedo" style="width:100%">✨ Переделать с ИИ</button>
      <div class="msg" id="bfAiMsg"></div>
    </div>`}`);
  $("#sheetWrap").classList.add("page-mode");
  $("#bfBack").onclick = openBots;
  const msg = (t, ok) => { const el = $("#bfMsg"); if (!el) return; el.textContent = t || ""; el.classList.toggle("ok", !!ok); };
  const msgAi = (t, ok) => { const el = $("#bfAiMsg"); if (!el) return; el.textContent = t || ""; el.classList.toggle("ok", !!ok); };

  $("#bfSave").onclick = async () => {
    const payload = {
      title: $("#bfTitle").value.trim(),
      username: $("#bfName").value.trim().replace(/^@/, ""),
      emoji: $("#bfEmoji").value.trim() || "🤖",
      description: $("#bfDesc").value.trim(),
      commands: parseCommandsText($("#bfCmds").value),
      welcome: $("#bfWelcome").value.trim(),
      prompt: $("#bfPrompt").value.trim(),
      ai: $("#bfAi").checked,
    };
    if (!payload.title) { msg("Введите имя бота (название)."); return; }
    if (!/^[a-zA-Z][a-zA-Z0-9_]{2,19}$/.test(payload.username)) { msg("Юзернейм: 3–20 символов, латиница, цифры и _, начинается с буквы."); return; }
    const btn = $("#bfSave"), old = btn.textContent;
    btn.disabled = true; btn.textContent = isNew ? "Создаю…" : "Сохраняю…"; msg("");
    try {
      const oldName = bot ? bot.username : "";
      const r = isNew ? await post("/bots", payload) : await api(`/bots/${bot.id}`, { method: "PUT", body: payload });
      if (!r) throw new Error("Сервер не вернул данные бота");
      forgetBot(oldName); forgetBot(r.username);
      rememberBot(r);
      if (oldName && oldName.toLowerCase() !== String(r.username).toLowerCase()) {
        chats.delete(oldName);
        if (current && current.key === oldName) closeChat();
      }
      const same = current && current.key === r.username;
      if (same) {
        current.isBot = true; current.bot = botPublic(r);
        current.avatar = `emoji:${(r.emoji || "🤖")}:#3F48CC:#22B14C`;
        renderHead(); updateComposer();
      }
      reloadChatsSoon();
      toast(isNew ? "Бот создан" : "Сохранено", "@" + r.username);
      if (isNew) openBotCreated(r); else openBots();
    } catch (e) { msg(e.message || "Не удалось сохранить. Проверьте поля."); }
    finally { btn.disabled = false; btn.textContent = old; }
  };

  $("#bfRedo")?.addEventListener("click", async () => {
    const idea = $("#bfIdea").value.trim();
    if (idea.length < 5) { msgAi("Опишите, что изменить — хотя бы 5 символов."); return; }
    const btn = $("#bfRedo"), old = btn.textContent;
    btn.disabled = true; btn.textContent = "✨ Думаю…"; msgAi("");
    try {
      const currentPlan = {
        title: $("#bfTitle").value.trim(),
        username: $("#bfName").value.trim().replace(/^@/, ""),
        emoji: $("#bfEmoji").value.trim() || "🤖",
        description: $("#bfDesc").value.trim(),
        commands: parseCommandsText($("#bfCmds").value),
        welcome: $("#bfWelcome").value.trim(),
        prompt: $("#bfPrompt").value.trim(),
      };
      const plan = await post("/bots/ai/plan", { idea, current: currentPlan });
      if (!plan) throw new Error("ИИ не вернул план бота");
      $("#bfTitle").value = plan.title || currentPlan.title;
      // @username при «переделке» оставляем прежним: адрес бота меняется только вручную
      $("#bfName").value = currentPlan.username || plan.username || "";
      $("#bfEmoji").value = plan.emoji || currentPlan.emoji;
      $("#bfDesc").value = plan.description || "";
      $("#bfCmds").value = commandsToText(plan.commands);
      $("#bfWelcome").value = plan.welcome || "";
      $("#bfPrompt").value = plan.prompt || "";
      $("#bfAi").checked = true;
      msgAi("Готово! Проверьте поля и нажмите «Сохранить».", true);
      toast("ИИ заполнил поля", "Проверьте и сохраните");
    } catch (e) { msgAi(e.message || "ИИ не смог переделать бота. Попробуйте ещё раз."); }
    finally { btn.disabled = false; btn.textContent = old; }
  });
}

// Страница «Мои боты»: ИИ-создание, список ботов, токены, удаление.
function openBots() {
  openSheet(`<div class="sheet-head"><button class="icon" id="bBack" aria-label="Назад">←</button><h3>Мои боты</h3></div>
    <p class="note">Бот отвечает в чате: на команды и обычные сообщения. Опишите, что он должен делать, — ИИ придумает имя, команды и характер.</p>
    <div class="bot-card">
      <h4>✨ Создать бота с ИИ</h4>
      <label>Опиши бота: для чего он, что умеет, какие команды…
        <textarea class="field" id="bIdea" rows="4" maxlength="1500" placeholder="Например: помощник по учёбе — объясняет темы простыми словами, составляет план подготовки и помогает с домашними заданиями…"></textarea>
      </label>
      <div class="brow">
        <label>Имя (необязательно)<input class="field" id="bTitle" maxlength="60" placeholder="Помощник по учёбе"></label>
        <label>@username (необязательно)<input class="field" id="bName" maxlength="20" placeholder="study_bot" autocapitalize="off" autocomplete="off" spellcheck="false"></label>
      </div>
      <div class="brow">
        <label>Эмодзи-аватар (необязательно)<input class="field" id="bEmoji" maxlength="8" placeholder="🤖" value="🤖"></label>
      </div>
      <button class="primary" id="bAiCreate">✨ Создать бота с ИИ</button>
      <div class="msg" id="bMsg"></div>
      <div id="bResult"></div>
    </div>
    <div class="bot-head-row"><h4>Мои боты</h4><button class="gho" id="bManual">＋ Создать вручную</button></div>
    <div id="botsList"><p class="note">Загружаю…</p></div>
    <p class="note">Токен — «пароль» бота для внешних программ (POST /bot/send). Никому его не показывайте.</p>`);
  $("#sheetWrap").classList.add("page-mode");
  $("#bBack").onclick = closeSheet;
  $("#bManual").onclick = () => openBotForm(null, true);

  const drawBots = async () => {
    const box = $("#botsList"); if (!box) return;
    try {
      const list = await api("/bots");
      botsNow = Array.isArray(list) ? list : [];
      botsNow.forEach(b => { if (b && b.username) botCache.set(String(b.username).toLowerCase(), botPublic(b)); });
      if (!$("#botsList")) return; // страница уже закрыта или сменилась
      box.innerHTML = botsNow.length ? botsNow.map(botCardHtml).join("") : `<p class="note">Ботов пока нет — создайте первого выше ✨</p>`;
      botsNow.forEach(b => bindBotCard(b, drawBots));
    } catch (e) {
      box.innerHTML = `<p class="note">${esc(e.message || "Не удалось загрузить ботов")}</p>`;
    }
  };

  const showResult = (b) => {
    const box = $("#bResult"); if (!box) return;
    box.innerHTML = `<div class="bot-created">${botResultCard(b)}</div>`;
    box.querySelectorAll("[data-open-bot]").forEach(btn => { btn.onclick = () => openBotChat(b); });
    box.querySelectorAll("[data-edit-bot]").forEach(btn => { btn.onclick = () => openBotForm(b, false); });
    try { box.scrollIntoView({ block: "nearest", behavior: "smooth" }); } catch {}
  };

  $("#bAiCreate").onclick = async () => {
    const idea = $("#bIdea").value.trim();
    if (idea.length < 5) { $("#bMsg").textContent = "Опишите бота подробнее — хотя бы 5 символов."; return; }
    const btn = $("#bAiCreate"), old = btn.textContent;
    btn.disabled = true; btn.textContent = "✨ Создаю бота…";
    $("#bMsg").textContent = ""; $("#bMsg").classList.remove("ok"); $("#bResult").innerHTML = "";
    try {
      const body = { idea };
      const t = $("#bTitle").value.trim(), u = $("#bName").value.trim().replace(/^@/, ""), em = $("#bEmoji").value.trim();
      if (t) body.title = t;
      if (u) body.username = u;
      if (em) body.emoji = em;
      const b = await post("/bots/ai/create", body);
      if (!b || !b.username) throw new Error("Сервер не вернул бота");
      rememberBot(b);
      $("#bIdea").value = ""; $("#bTitle").value = ""; $("#bName").value = ""; $("#bEmoji").value = "🤖";
      showResult(b);
      toast("Бот создан", "@" + b.username + " готов к чату");
      await drawBots();
    } catch (e) {
      $("#bMsg").textContent = e.message || "Не получилось создать бота. Попробуйте ещё раз.";
    } finally { btn.disabled = false; btn.textContent = old; }
  };

  drawBots();
}

// кнопка «☰» рядом с полем ввода — меню команд бота; клик вне панели закрывает меню
$("#cmdBtn")?.addEventListener("click", toggleCmdMenu);
document.addEventListener("click", (e) => {
  if (cmdBarMode === "menu" && !e.target.closest("#cmdBar") && !e.target.closest("#cmdBtn")) hideCmdBar();
});

// ======================= ИСТОРИИ (24 часа) =======================
let storyFeed = [];
const storyAgo = (iso) => {
  const m = Math.floor((Date.now() - new Date(iso).getTime()) / 60000);
  return m < 1 ? "только что" : m < 60 ? m + " мин назад" : Math.floor(m / 60) + " ч назад";
};
  async function loadStories() {
    // сначала рисуем кружок «История +», чтобы кнопка была видна сразу, не дожидаясь сервера
    try { renderStories(); } catch {}
    try { storyFeed = await api("/stories") || []; } catch { return; }
    renderStories();
  }
function renderStories() {
  const bar = $("#stories"); if (!bar || !me) return;
  const mine = storyFeed.filter(s => s.username === me.username);
  const groups = new Map();
  for (const s of storyFeed) {
    if (s.username === me.username) continue;
    if (!groups.has(s.username)) groups.set(s.username, []);
    groups.get(s.username).push(s);
  }
  const html = [`<div class="story" data-mine="1"><div class="ring${mine.length ? " seen" : " empty"}">${mine.length ? avatarHtml(mine[0].avatar, me.username, 56) : `<span class="plus">+</span>`}</div><span>${mine.length ? "Моя" : "История"}</span></div>`];
  for (const [user, list] of groups) {
    const seen = list.every(s => s.seen);
    html.push(`<div class="story" data-user="${esc(user)}"><div class="ring${seen ? " seen" : ""}">${avatarHtml(list[0].avatar, user, 56)}</div><span>${esc(user)}</span></div>`);
  }
  bar.innerHTML = html.join("");
  bar.classList.remove("hidden");
  bar.querySelector("[data-mine]").onclick = (e) => {
    if (e.target.closest(".plus") || !mine.length) return addStory();
    openStory(mine, 0);
  };
  bar.querySelectorAll("[data-user]").forEach(el => el.onclick = () => openStory(groups.get(el.dataset.user), 0));
}
function openStory(list, start) {
  if (!list || !list.length) return;
  let i = start || 0;
  const box = document.createElement("div");
  box.className = "story-view";
  document.body.appendChild(box);
  const close = () => { box.remove(); loadStories(); };
  const draw = () => {
    const s = list[i];
    const bars = list.map((_, k) => `<i class="${k < i ? "done" : k === i ? "now" : ""}"></i>`).join("");
    let body;
    if (s.kind === "text") {
      body = `<p>${esc(s.text)}</p>`;
    } else {
      const cap = s.text ? `<p class="sv-cap">${esc(s.text)}</p>` : "";
      body = `<div class="sv-media" data-story-media="${s.mediaId}"></div>` + cap;
    }
    const foot = `<span>${storyAgo(s.createdAt)}</span>` + (s.username === me.username ? `<span>👁 ${s.views}</span>` : "");
    box.innerHTML = `<div class="sv-bars">${bars}</div>
      <div class="sv-head"><b>@${esc(s.username)}</b><button class="sv-close">✕</button></div>
      <div class="sv-body">${body}</div>
      <div class="sv-foot">${foot}</div>
      <button class="sv-prev" aria-label="Назад"></button><button class="sv-next" aria-label="Дальше"></button>`;
    box.querySelector(".sv-close").onclick = close;
    box.querySelector(".sv-prev").onclick = (e) => { e.stopPropagation(); if (i > 0) { i--; draw(); } else close(); };
    box.querySelector(".sv-next").onclick = (e) => { e.stopPropagation(); if (i < list.length - 1) { i++; draw(); } else close(); };
    if (s.kind !== "text") loadStoryMedia(box.querySelector("[data-story-media]"), s);
    if (s.username !== me.username) post(`/stories/${s.id}/view`, {}).catch(() => {});
  };
  draw();
}
async function loadStoryMedia(el, s) {
  if (!el) return;
  const url = await mediaUrl(s.mediaId);
  if (!url) return;
  el.innerHTML = s.kind === "photo" ? `<img src="${url}" alt="">` : `<video src="${url}" autoplay playsinline controls></video>`;
}
function addStory() {
    openSheet(`<div class="sheet-head"><button class="icon" id="stBack" aria-label="Назад">←</button><h3>Новая история</h3></div>
    <label>Текст<textarea class="field" id="stText" rows="3" maxlength="400" placeholder="Что у вас нового?"></textarea></label>
    <button class="gho" id="stPhotoBtn" style="width:100%">📷 Прикрепить фото или видео</button>
    <input type="file" id="stFile" accept="image/*,video/*" hidden>
    <div class="msg" id="stMsg"></div>
    <button class="primary" id="stOk">Опубликовать на 24 часа</button>`);
    $("#sheetWrap").classList.add("page-mode"); // редактор на весь экран
    $("#stBack").onclick = closeSheet;
  let mediaId = null, kind = "text";
  $("#stPhotoBtn").onclick = () => $("#stFile").click();
  $("#stFile").onchange = async (e) => {
    const f = e.target.files[0]; e.target.value = ""; if (!f) return;
    kind = f.type.startsWith("image/") ? "photo" : "video";
    try {
      $("#stMsg").textContent = "Загружаю файл…";
      const up = await api(`/media?kind=${kind}`, {
        method: "POST", body: f,
        headers: { "X-File-Name": encodeURIComponent(f.name || "story"), "X-File-Type": f.type || "application/octet-stream" }
      });
      mediaId = up.id; $("#stMsg").textContent = "Файл прикреплён";
    } catch (er) { $("#stMsg").textContent = er.message; }
  };
  $("#stOk").onclick = async () => {
    try {
      await post("/stories", { kind, text: $("#stText").value.trim(), mediaId });
      closeSheet(); await loadStories(); toast("История опубликована", "Она исчезнет через 24 часа");
    } catch (e) { $("#stMsg").textContent = e.message; }
  };
}
setInterval(() => { if (me) loadStories(); }, 60000);

// Редкость подарка по цене — та же логика, что на сервере (совместимость со старым кодом).
function giftRarity(price) {
  const r = window.GiftsUI ? GiftsUI.rarityOf(price) : null;
  if (r) return [r.name, r.from, r.to];
  if (price >= 10000) return ["Мифический", "#4A00E0", "#FFD400"];
  if (price >= 800) return ["Heirloom", "#22B14C", "#3F48CC"];
  if (price >= 400) return ["Легендарный", "#F59E0B", "#EF4444"];
  if (price >= 150) return ["Эпический", "#7C3AED", "#EC4899"];
  if (price >= 50) return ["Редкий", "#2563EB", "#38BDF8"];
  return ["Обычный", "#6B7280", "#9CA3AF"];
}
// ======================= 3D-ПОДАРКИ: ВИТРИНА, КОЛЛЕКЦИЯ, ОБМЕН =======================
const giftsState = {
  data: null,       // ответ /coins (баланс, каталог, тиражи, фоны)
  mine: null,       // ответ /gifts/mine (коллекция)
  mineError: null,
  mineLoading: false,
  mineSeq: 0,
  to: "",           // кому подарить
  tab: "catalog",   // catalog | mine
  sel: [],          // id подарков, выбранных для обмена 3→1
  exMode: false,    // режим выбора подарков для обмена
  preselect: "",    // какой подарок подсветить в витрине
  busy: false,
  seq: 0,
};

function giftsSheetOpen() {
  return !$("#sheetWrap").classList.contains("hidden") && $("#sheetWrap").classList.contains("gifts-mode") && !!$("#gPane");
}
function giftsSheet(html) { openSheet(html); $("#sheetWrap").classList.add("page-mode", "gifts-mode"); }
function giftsBalanceHtml() {
  const d = giftsState.data || {};
  if (d.infinite) return `<span class="gbal-inf">⭐ ∞</span><small>безлимит</small>`;
  return `<b>${GiftsUI.fmtNum(d.coins || 0)}</b><small>scoins</small>`;
}
function giftsRefreshBalance() { const el = $("#gBal"); if (el) el.innerHTML = giftsBalanceHtml(); }
function giftsRefreshMineCount() {
  const el = $("#gMineCount"); if (!el) return;
  const n = giftsState.mine ? (giftsState.mine.items || []).length : null;
  if (n == null) return; // коллекция ещё грузится — не сбрасываем оптимистичный счётчик после отправки
  el.textContent = String(n);
  el.classList.remove("hidden");
}
function giftsUpdateToHint() {
  const h = $("#gToHint"); if (!h) return;
  const to = String(giftsState.to || "").trim();
  if (!to) h.textContent = "тап по карточке — отправить";
  else if (me && to.toLowerCase() === String(me.username || "").toLowerCase()) h.textContent = "себе — подарок останется у вас";
  else h.textContent = "подарок придёт в чат @" + to;
}

function giftsLoadingHtml(text) {
  return `<div class="gload"><i class="gspin"></i><span>${esc(text || "Загружаем…")}</span></div>`;
}
function giftsErrorHtml(title, msg, retryAttr) {
  return `<div class="gempty"><div class="gempty-ico">🙈</div><b>${esc(title)}</b><p>${esc(msg || "")}</p><button type="button" class="primary gempty-btn" ${retryAttr || "data-gifts-retry"}>Попробовать снова</button></div>`;
}

function giftsCatalogGift(id) {
  const list = (giftsState.data && giftsState.data.gifts) || [];
  return list.find(g => g.id === id) || (window.GiftsUI ? GiftsUI.giftById(id) : null);
}
function giftsFindItem(id) {
  return ((giftsState.mine && giftsState.mine.items) || []).find(it => +it.id === +id) || null;
}
function giftsCollectionOf(items) {
  const srv = giftsState.mine && giftsState.mine.collection;
  if (srv && srv.byRarity && srv.count != null) {
    return { count: +srv.count || items.length, unique: +srv.unique || 0, value: +srv.value || 0, byRarity: srv.byRarity || {} };
  }
  const byRarity = {}, set = new Set(); let value = 0;
  for (const it of items) {
    const g = GiftsUI.normalizeGift(it);
    byRarity[g.rarity] = (byRarity[g.rarity] || 0) + 1;
    set.add(g.giftId);
    value += g.value || 0;
  }
  return { count: items.length, unique: set.size, value, byRarity };
}

function giftsCatalogHtml() {
  const d = giftsState.data;
  if (!d) return giftsLoadingHtml("Загружаем витрину…");
  const list = (d.gifts || []).slice().sort((a, b) => (+a.price || 0) - (+b.price || 0) || String(a.title || "").localeCompare(String(b.title || ""), "ru"));
  if (!list.length) return `<div class="gempty"><div class="gempty-ico">🎁</div><b>Витрина пуста</b><p>Подарки скоро появятся.</p></div>`;
  const groups = new Map();
  for (const g of list) {
    const r = g.rarity || GiftsUI.rarityOf(g.price).name;
    if (!groups.has(r)) groups.set(r, []);
    groups.get(r).push(g);
  }
  const order = GiftsUI.RARITY_ORDER.filter(r => groups.has(r));
  const jump = order.map(r => {
    const ri = GiftsUI.rarityByName(r) || {};
    return `<button type="button" class="gjump-btn" data-jump="${esc(r)}"><i style="--c1:${ri.from || "#888"};--c2:${ri.to || "#aaa"}"></i>${esc(r)}<b>${groups.get(r).length}</b></button>`;
  }).join("");
  return `<div class="gcatalog">
    <div class="gjump" aria-label="Редкости">${jump}</div>
    ${order.map(r => {
      const ri = GiftsUI.rarityByName(r) || {};
      return `<h4 class="ggroup" data-r="${esc(r)}"><i class="gdot" style="--c1:${ri.from || "#888"};--c2:${ri.to || "#aaa"}"></i><span>${esc(r)}</span><em>${groups.get(r).length}</em><span class="gline"></span></h4>
        <div class="ggrid ggrid--catalog">${groups.get(r).map(g => GiftsUI.catalogCardHtml(g)).join("")}</div>`;
    }).join("")}
    <p class="gfoot-note">Тап по карточке — выбрать фон и стиль и подарить · кнопка «3D» — рассмотреть модель, примерить все 14 стилей и посмотреть ценности всех фонов. У каждого экземпляра свой номер, фон и стиль; тираж ограничен.</p>
  </div>`;
}

function giftsExchangeBarHtml() {
  const st = giftsState;
  const items = (st.sel || []).map(id => giftsFindItem(id)).filter(Boolean);
  const rar = items[0] ? items[0].rarity : "";
  const ready = items.length === 3 && items.every(it => it.rarity === rar);
  return `<div class="gex-bar" id="gExBar">
    <div class="gex-bar-info"><b>${items.length} / 3</b><span>${items.length ? esc(rar) + (ready ? " · готово к обмену" : " · выберите ещё " + (3 - items.length)) : "Выберите 3 подарка одной редкости"}</span></div>
    <button type="button" class="gho gex-cancel" data-ex-cancel>Отмена</button>
    <button type="button" class="primary gex-go" data-ex-go ${ready ? "" : "disabled"}>Обменять 3 → 1</button>
  </div>`;
}

function giftsMineHtml() {
  const st = giftsState;
  if (!st.mine) {
    if (st.mineError) return giftsErrorHtml("Не удалось загрузить коллекцию", st.mineError, "data-mine-retry");
    return giftsLoadingHtml("Собираем коллекцию…");
  }
  const items = st.mine.items || [];
  const col = giftsCollectionOf(items);
  const pinned = String(me.displayGiftIds || "").split(",").filter(Boolean);
  const sel = new Set((st.sel || []).map(Number));
  const elig = {};
  for (const it of items) {
    const r = it.rarity || GiftsUI.rarityOf(it.price).name;
    if (r !== "Мифический") elig[r] = (elig[r] || 0) + 1;
  }
  const eligTotal = Object.keys(elig).reduce((n, k) => n + elig[k], 0);
  const comm = st.mine.commission != null ? +st.mine.commission : 20;
  const rarChips = GiftsUI.RARITY_ORDER.filter(r => col.byRarity && col.byRarity[r]).map(r => {
    const ri = GiftsUI.rarityByName(r) || {};
    return `<span class="gsum-pill"><i style="--c1:${ri.from || "#888"};--c2:${ri.to || "#aaa"}"></i>${esc(r)} <b>${col.byRarity[r]}</b></span>`;
  }).join("");
  const eligChips = GiftsUI.RARITY_ORDER.filter(r => elig[r]).map(r => {
    const ri = GiftsUI.rarityByName(r) || {};
    return `<span class="gex-pill"><i style="--c1:${ri.from || "#888"};--c2:${ri.to || "#aaa"}"></i>${esc(r)} ×${elig[r]}</span>`;
  }).join("");
  const grid = items.length
    ? `<div class="ggrid ggrid--mine">${items.map(it => GiftsUI.mineCardHtml(it, { pinned: pinned.includes(it.gift), selected: sel.has(+it.id) })).join("")}</div>`
    : `<div class="gempty"><div class="gempty-ico">🎁</div><b>Подарков пока нет</b><p>Подарите подарок себе или другу — он появится здесь с номером, фоном и стоимостью.</p><button type="button" class="primary gempty-btn" data-empty-go>Открыть витрину</button></div>`;
  return `<div class="gmine${st.exMode ? " exmode" : ""}">
    <div class="gsum">
      <div class="gsum-head"><span class="gsum-k">Коллекция</span><span class="gsum-comm">продажа: ${100 - comm}% стоимости · комиссия ${comm}%</span></div>
      <div class="gsum-nums">
        <div><b>${col.count}</b><small>всего</small></div>
        <div><b>${col.unique}</b><small>уникальных</small></div>
        <div><b>${GiftsUI.fmtNum(col.value)}</b><small>ценность, scoins</small></div>
      </div>
      ${rarChips ? `<div class="gsum-rar">${rarChips}</div>` : ""}
    </div>
    <div class="gex">
      <div class="gex-head">
        <div class="gex-title"><b>Обмен 3 → 1</b><small>3 подарка одной редкости → 1 подарок следующей редкости</small></div>
        <button type="button" class="gho gex-toggle${st.exMode ? " on" : ""}" data-ex-toggle="${st.exMode ? "0" : "1"}" ${eligTotal >= 3 || st.exMode ? "" : "disabled"}>${st.exMode ? "Отменить" : "Выбрать"}</button>
      </div>
      <p class="gex-note">Обычный → Редкий → Эпический → Легендарный → Heirloom → Мифический. Мифические не обмениваются; закреплённые «у ника» участвуют, ник пересчитается.</p>
      <div class="gex-elig"><span class="gex-elig-k">Можно обменять:</span>${eligChips || `<em>пока нечего — нужно 3 подарка одной редкости</em>`}</div>
    </div>
    ${grid}
    <p class="gfoot-note">«Стиль» — смена фона и стиля с доплатой разницы ценности (+10 scoins). «У ника» — до трёх подарков рядом с ником (в списке чатов, шапке и профиле). Продажа сразу зачисляет scoins на баланс (80% ценности).</p>
    ${st.exMode ? giftsExchangeBarHtml() : ""}
  </div>`;
}

function giftsPaneHtml() {
  if (giftsState.tab === "mine") return giftsMineHtml();
  return giftsCatalogHtml();
}

function giftsShellHtml() {
  const st = giftsState;
  const mineCount = st.mine ? (st.mine.items || []).length : null;
  const mineTab = st.tab === "mine";
  return `<div class="gpage">
    <div class="gsheet-head">
      <button type="button" class="icon gback" id="gBack" aria-label="Назад">←</button>
      <h3>Подарки <span class="g3d-tag">3D</span></h3>
      <div class="gbal" id="gBal">${giftsBalanceHtml()}</div>
    </div>
    <div class="gto-row${mineTab ? " hidden" : ""}" id="gToRow">
      <div class="gto-head"><label class="gto-label" for="gTo">Кому подарить</label><span class="gto-hint" id="gToHint">тап по карточке — отправить</span></div>
      <div class="gto-line">
        <div class="gto-field"><span>@</span><input id="gTo" placeholder="юзернейм" value="${esc(st.to || "")}" autocapitalize="off" autocomplete="off" spellcheck="false"></div>
        <button type="button" class="gho gself" id="gSelf" title="Подарить себе — подарок появится в «Избранном» и в «Моих подарках»">🎁 Себе</button>
      </div>
    </div>
    <div class="gtabs" role="tablist">
      <button type="button" role="tab" data-gtab="catalog" class="${mineTab ? "" : "on"}">🎁 Витрина</button>
      <button type="button" role="tab" data-gtab="mine" class="${mineTab ? "on" : ""}">💎 Мои подарки<i class="gtab-n${mineCount == null ? " hidden" : ""}" id="gMineCount">${mineCount == null ? "" : mineCount}</i></button>
    </div>
    <div class="gpane" id="gPane">${giftsPaneHtml()}</div>
  </div>`;
}

function giftsBindShell() {
  const sheet = $("#sheet");
  const back = $("#gBack"); if (back) back.onclick = () => closeSheet();
  const self = $("#gSelf");
  if (self) self.onclick = () => {
    giftsState.to = me.username;
    const f = $("#gTo"); if (f) { f.value = me.username; try { f.focus(); } catch {} }
    giftsUpdateToHint();
  };
  const toInput = $("#gTo");
  if (toInput) {
    toInput.oninput = () => { giftsState.to = toInput.value.trim().replace(/^@/, ""); giftsUpdateToHint(); };
    toInput.onkeydown = (e) => { if (e.key === "Enter") { e.preventDefault(); toInput.blur(); } };
  }
  sheet.querySelectorAll("[data-gtab]").forEach(b => b.onclick = () => giftsSetTab(b.dataset.gtab));
  const pane = $("#gPane"); if (pane) pane.onclick = giftsPaneClick;
  giftsUpdateToHint();
}

// Ленивые PNG в длинной витрине: грузим карточки заранее (за 420px до экрана), чтобы не тянуть все 188 сразу.
let giftsImgObs = null;
function giftsObserveImages() {
  const sheet = $("#sheet"); if (!sheet) return;
  if (giftsImgObs) { try { giftsImgObs.disconnect(); } catch {} giftsImgObs = null; }
  const imgs = Array.from(sheet.querySelectorAll('.gcard-img[loading="lazy"]'));
  if (!imgs.length) return;
  if (!("IntersectionObserver" in window)) { imgs.forEach(im => { try { im.loading = "eager"; } catch {} }); return; }
  giftsImgObs = new IntersectionObserver((entries) => {
    for (const en of entries) {
      if (!en.isIntersecting) continue;
      const im = en.target;
      try { im.loading = "eager"; } catch {}
      // некоторым WebView мало смены loading — подталкиваем загрузку, если она ещё не началась
      if (!im.complete && im.getAttribute("data-pushed") !== "1") {
        im.setAttribute("data-pushed", "1");
        const src = im.getAttribute("src");
        if (src) im.src = src;
      }
      try { giftsImgObs && giftsImgObs.unobserve(im); } catch {}
    }
  }, { root: sheet, rootMargin: "420px 0px", threshold: 0.01 });
  imgs.forEach(im => giftsImgObs.observe(im));
}
function giftsRerenderPane(opts) {
  opts = opts || {};
  const sheet = $("#sheet"), pane = $("#gPane"); if (!sheet || !pane) return;
  const sc = sheet.scrollTop;
  pane.innerHTML = giftsPaneHtml();
  sheet.scrollTop = opts.keepScroll ? sc : 0;
  giftsObserveImages();
}
function giftsSetTab(tab) {
  const st = giftsState;
  st.tab = tab === "mine" ? "mine" : "catalog";
  $("#sheet").querySelectorAll("[data-gtab]").forEach(b => b.classList.toggle("on", b.dataset.gtab === st.tab));
  const row = $("#gToRow"); if (row) row.classList.toggle("hidden", st.tab !== "catalog");
  giftsRerenderPane();
  giftsUpdateToHint();
  if (!st.mine && !st.mineLoading) giftsLoadMine();
}

async function giftsFetchMine() {
  const st = giftsState;
  const seq = ++st.mineSeq;
  st.mineLoading = true;
  try {
    const m = await api("/gifts/mine");
    if (seq !== st.mineSeq) return null;
    st.mine = m && Array.isArray(m.items) ? m : { items: [], commission: 20, collection: null };
    st.mineError = null;
    giftsRefreshMineCount();
    return st.mine;
  } catch (e) {
    if (seq !== st.mineSeq) return null;
    st.mineError = e.message || "Ошибка";
    giftsRefreshMineCount();
    return null;
  } finally {
    if (seq === st.mineSeq) st.mineLoading = false;
  }
}
async function giftsLoadMine() {
  const st = giftsState;
  if (st.mineLoading) return;
  const wasMine = st.tab === "mine";
  const m = await giftsFetchMine();
  if (!m || !giftsSheetOpen()) return;
  if (st.tab === "mine") giftsRerenderPane({ keepScroll: wasMine });
}

async function giftsSyncMe() {
  try {
    const m = await api("/me");
    if (!m) return;
    me.displayGifts = m.displayGifts || "";
    me.displayGiftIds = m.displayGiftIds || "";
    me.displayGiftItems = Array.isArray(m.displayGiftItems) ? m.displayGiftItems : [];
    const own = chats.get(me.username);
    if (own) { own.gifts = me.displayGifts; own.giftIds = me.displayGiftIds; own.displayGiftItems = me.displayGiftItems; }
    renderList();
    if (current && current.type === "user" && current.username === me.username) {
      current.gifts = me.displayGifts; current.giftIds = me.displayGiftIds; current.displayGiftItems = me.displayGiftItems; renderHead();
    }
    const info = $("#infoGifts"); if (info) info.innerHTML = GiftsUI.miniHtml(me.displayGiftIds, me.displayGifts, { lg: true, items: me.displayGiftItems, showcase: me.username });
  } catch {}
}

async function openGifts(to, opts) {
  opts = opts || {};
  const st = giftsState;
  const target = to != null ? String(to || "") : (current?.type === "user" ? current.username : "");
  st.to = target.replace(/^@/, "");
  st.tab = opts.tab === "mine" ? "mine" : "catalog";
  st.sel = []; st.exMode = false; st.preselect = opts.preselect || "";
  st.data = null; st.mine = null; st.mineError = null; st.mineLoading = false;
  st.mineSeq = (st.mineSeq || 0) + 1;
  const seq = ++st.seq;
  giftsSheet(giftsShellHtml());
  giftsBindShell();
  let data;
  try { data = await api("/coins"); }
  catch (e) {
    if (seq !== st.seq || !giftsSheetOpen()) return;
    const pane = $("#gPane"); if (pane) pane.innerHTML = giftsErrorHtml("Не удалось открыть подарки", e.message || "Проверьте связь");
    return;
  }
  if (seq !== st.seq || !giftsSheetOpen()) return;
  st.data = data || { gifts: [], coins: 0 };
  GiftsUI.setCatalog(st.data.gifts || []);
  giftsRefreshBalance();
  giftsSetTab(st.tab);
  if (st.preselect) {
    const want = st.preselect; st.preselect = "";
    setTimeout(() => {
      if (!giftsSheetOpen() || st.tab !== "catalog") return;
      const card = $("#gcard-" + want);
      if (card) { try { card.scrollIntoView({ behavior: "smooth", block: "center" }); } catch {} card.classList.add("pulse"); setTimeout(() => card.classList.remove("pulse"), 2200); }
    }, 160);
  }
}

function giftsToggleExMode(on) {
  giftsState.exMode = !!on;
  giftsState.sel = [];
  if (giftsState.tab === "mine") giftsRerenderPane({ keepScroll: true });
}
function giftsToggleSelect(id) {
  const st = giftsState;
  const it = giftsFindItem(id); if (!it) return;
  const n = +id;
  const idx = st.sel.indexOf(n);
  if (idx >= 0) st.sel.splice(idx, 1);
  else {
    if (it.rarity === "Мифический") { toast("Мифические не обмениваются", "Выберите подарки другой редкости", { err: true }); return; }
    if (st.sel.length >= 3) { toast("Уже выбрано 3 подарка", "Снимите выбор с одного, чтобы выбрать другой", { err: true }); return; }
    const first = st.sel.length ? giftsFindItem(st.sel[0]) : null;
    if (first && first.rarity !== it.rarity) { toast("Нужна одна редкость", "Для обмена выберите 3 подарка одной редкости", { err: true }); return; }
    st.sel.push(n);
  }
  const el = Array.from($("#sheet").querySelectorAll(".gitem--mine")).find(x => +x.dataset.item === n);
  if (el) el.classList.toggle("sel", st.sel.indexOf(n) >= 0);
  const old = $("#gExBar");
  if (old) {
    const t = document.createElement("div"); t.innerHTML = giftsExchangeBarHtml();
    old.replaceWith(t.firstElementChild);
  }
}

async function giftsSend(giftId, opts) {
  const st = giftsState;
  if (st.busy) return;
  const cat = giftsCatalogGift(giftId);
  if (!cat) return;
  if (cat.left != null && cat.left <= 0) { toast("Тираж закончился", "Этот подарок больше нельзя отправить", { err: true }); return; }
  const toEl = $("#gTo");
  const toName = String(toEl ? toEl.value : st.to || "").trim().replace(/^@/, "");
  st.to = toName;
  if (!toName) { toast("Кому подарить?", "Введите юзернейм или нажмите «Себе»", { err: true }); if (toEl) { try { toEl.focus(); } catch {} } return; }
  const bdSel = opts && opts.backdrop ? String(opts.backdrop) : null;
  const skSel = opts && opts.skin ? String(opts.skin) : null;
  const cardEl = Array.from($("#sheet").querySelectorAll(".gitem--catalog")).find(x => x.dataset.gift === giftId) || null;
  st.busy = true;
  if (cardEl) cardEl.classList.add("sending");
  try {
    const body = { to: toName, gift: giftId };
    if (bdSel) body.backdrop = bdSel;
    if (skSel) body.skin = skSel;
    const r = await post("/gifts/send", body);
    if (st.data) {
      if (r.infinite != null) st.data.infinite = !!r.infinite;
      if (r.coins != null) st.data.coins = r.coins;
      if (cat.issued != null) cat.issued = +cat.issued + 1;
      if (cat.left != null) cat.left = Math.max(0, +cat.left - 1);
      if (r.item && r.item.gift) {
        const it = r.item;
        const c2 = (st.data.gifts || []).find(x => x.id === (it.model || it.gift));
        if (c2) { if (it.num != null && c2.issued != null && +it.num > c2.issued) c2.issued = +it.num; }
      }
    }
    giftsRefreshBalance();
    if (cardEl) {
      const g = GiftsUI.normalizeGift(cat);
      const stock = cardEl.querySelector(".gstock");
      if (stock) {
        stock.textContent = GiftsUI.stockText(g);
        stock.classList.toggle("out", g.left != null && g.left <= 0);
        stock.classList.toggle("low", g.left != null && g.left > 0 && g.left <= 10);
      }
      if (g.left != null && g.left <= 0) cardEl.classList.add("soldout");
    }
    const self = toName.toLowerCase() === String(me.username || "").toLowerCase();
    if (r.message && current && current.type === "user" && String(current.username || "").toLowerCase() === toName.toLowerCase()) {
      appendMsg(normalize(current, r.message));
    }
    reloadChatsSoon();
    const item = r.item ? GiftsUI.normalizeGift(r.item) : null;
    toast(self ? "Подарок у вас!" : "Подарок отправлен", item ? `«${item.title}»${item.num > 0 ? " #" + item.num : ""} · ${item.backdropName} · ${item.skinName} · ${GiftsUI.fmtNum(item.value)} scoins` : "Подарок уже в чате", { ms: 3600 });
    if (self) {
      // счётчик «Мои подарки» обновляем сразу, не дожидаясь перезагрузки коллекции
      const cnt = $("#gMineCount");
      if (cnt) { cnt.textContent = String((+cnt.textContent || 0) + 1); cnt.classList.remove("hidden"); }
      st.mine = null;
      // свежий запрос коллекции (последний по счёту выигрывает); при открытой вкладке — перерисуем
      giftsFetchMine().then(m => { if (m && giftsSheetOpen() && giftsState.tab === "mine") giftsRerenderPane({ keepScroll: true }); });
    }
    if (st.data && st.data.gifts) GiftsUI.setCatalog(st.data.gifts);
  } catch (e) {
    if (e.status === 402) toast("Не хватает scoins", e.message || "Пополните баланс", { err: true });
    else if (e.status === 409) toast("Тираж закончился", e.message || "Этот подарок больше нельзя отправить", { err: true });
    else if (e.status === 404) toast("Пользователь не найден", e.message || "Проверьте юзернейм", { err: true });
    else toast("Не удалось отправить", e.message || "Попробуйте ещё раз", { err: true });
  } finally {
    st.busy = false;
    if (cardEl) cardEl.classList.remove("sending");
  }
}

async function giftsTogglePin(giftId) {
  const ids = String(me.displayGiftIds || "").split(",").filter(Boolean);
  let list;
  if (ids.includes(giftId)) list = ids.filter(x => x !== giftId);
  else {
    if (ids.length >= 3) { toast("Можно показать три подарка", "Сначала уберите один из выбранных", { err: true }); return; }
    list = ids.concat(giftId);
  }
  try {
    const r = await post("/me/display-gifts", { gifts: list });
    me.displayGiftIds = r.displayGiftIds != null ? r.displayGiftIds : list.join(",");
    if (r.displayGifts != null) me.displayGifts = r.displayGifts;
    if (Array.isArray(r.displayGiftItems)) me.displayGiftItems = r.displayGiftItems;
    const own = chats.get(me.username); if (own) { own.gifts = me.displayGifts; own.giftIds = me.displayGiftIds; own.displayGiftItems = me.displayGiftItems; }
    renderList();
    if (current && current.type === "user" && current.username === me.username) { current.gifts = me.displayGifts; current.giftIds = me.displayGiftIds; current.displayGiftItems = me.displayGiftItems; renderHead(); }
    const info = $("#infoGifts"); if (info) info.innerHTML = GiftsUI.miniHtml(me.displayGiftIds, me.displayGifts, { lg: true, items: me.displayGiftItems, showcase: me.username });
    const prof = $("#profGifts"); if (prof) prof.innerHTML = GiftsUI.miniHtml(me.displayGiftIds, me.displayGifts, { lg: true, items: me.displayGiftItems, showcase: me.username });
    toast(me.displayGiftIds ? "Подарок у ника" : "Ник без подарков", me.displayGifts ? "У ника: " + me.displayGifts : "Подарки у ника скрыты", { ms: 2600 });
    if (giftsSheetOpen() && giftsState.tab === "mine") giftsRerenderPane({ keepScroll: true });
  } catch (e) { toast("Не вышло", e.message || "Попробуйте ещё раз", { err: true }); }
}

function giftsConfirmSell(it) {
  const g = GiftsUI.normalizeGift(it);
  const st = giftsState;
  const comm = st.mine && st.mine.commission != null ? +st.mine.commission : 20;
  const payout = it.sellPrice != null ? +it.sellPrice : GiftsUI.sellPrice(g.value, comm);
  st.tab = "mine";
  openSheet(`<h3>Продать подарок?</h3>
    <div class="gconf">
      <div class="gconf-art" style="--gfrom:${esc(g.bfrom)};--gto:${esc(g.bto)}">${esc(g.emoji)}</div>
      <div class="gconf-info"><b>${esc(g.title)}${g.num > 0 ? " #" + g.num : ""}</b><span>${esc(g.rarity)} · фон ${esc(g.backdropName)} (${esc(g.backdropRarityText)}) · стиль ${esc(g.skinName)}</span></div>
    </div>
    <p class="note">Ценность с учётом фона и стиля: <b>${GiftsUI.fmtNum(g.value)}</b> scoins. Комиссия сервиса ${comm}% — вы получите <b>${GiftsUI.fmtNum(payout)}</b> scoins. Подарок исчезнет из коллекции; сообщение в чате останется.</p>
    <div class="gconf-btns">
      <button type="button" class="gho" id="gSellNo">Отмена</button>
      <button type="button" class="primary" id="gSellOk">Продать за ${GiftsUI.fmtNum(payout)} scoins</button>
    </div>`);
  $("#gSellNo").onclick = () => giftsReopenMine();
  $("#gSellOk").onclick = async () => {
    const b = $("#gSellOk"); if (b.disabled) return;
    b.disabled = true; b.textContent = "Продаём…";
    try {
      const r = await post("/gifts/sell", { itemId: +it.id });
      if (st.data) { if (r.coins != null) st.data.coins = r.coins; if (st.data.infinite == null) st.data.infinite = false; }
      toast("Подарок продан", `+${GiftsUI.fmtNum(r.payout != null ? r.payout : payout)} scoins · комиссия ${comm}%`, { ms: 3200 });
      await Promise.all([giftsFetchMine(), giftsSyncMe()]);
      giftsReopenMine();
    } catch (e) {
      toast("Не удалось продать", e.message || "Попробуйте ещё раз", { err: true });
      if (b) { b.disabled = false; b.textContent = "Продать за " + GiftsUI.fmtNum(payout) + " scoins"; }
    }
  };
}
function giftsReopenMine() {
  const st = giftsState;
  if (!st.data) { openGifts(st.to, { tab: "mine" }); return; }
  st.tab = "mine"; st.exMode = false; st.sel = [];
  giftsSheet(giftsShellHtml());
  giftsBindShell();
  giftsRefreshBalance();
  giftsSetTab("mine");
  if (!st.mine && !st.mineLoading) giftsLoadMine();
}

async function giftsDoExchange() {
  const st = giftsState;
  if (st.busy) return;
  const items = (st.sel || []).map(id => giftsFindItem(id)).filter(Boolean);
  if (items.length !== 3) return;
  const rar = items[0].rarity;
  if (items.some(it => it.rarity !== rar)) { toast("Нужна одна редкость", "Выберите 3 подарка одной редкости", { err: true }); return; }
  if (rar === "Мифический") { toast("Мифические не обмениваются", "Выберите подарки другой редкости", { err: true }); return; }
  st.busy = true;
  const btn = $("#gExGo"); if (btn) { btn.disabled = true; btn.textContent = "Обмениваем…"; }
  try {
    const r = await post("/gifts/exchange", { itemIds: items.map(it => +it.id) });
    st.busy = false;
    st.sel = []; st.exMode = false;
    if (st.data && r.coins != null) st.data.coins = r.coins;
    const item = r.item || null;
    // обновляем коллекцию, ник и каталог (тираж/выпущено нового подарка)
    const [, , freshCoins] = await Promise.all([giftsFetchMine(), giftsSyncMe(), api("/coins").catch(() => null)]);
    if (freshCoins && st.data) {
      st.data.coins = freshCoins.coins; st.data.infinite = freshCoins.infinite;
      if (freshCoins.gifts) { st.data.gifts = freshCoins.gifts; GiftsUI.setCatalog(freshCoins.gifts); }
    }
    giftsRefreshBalance();
    if (giftsSheetOpen()) giftsSetTab("mine");
    const g = item ? GiftsUI.normalizeGift(item) : null;
    toast("Обмен прошёл!", g ? `Вы получили «${g.title}»${g.num > 0 ? " #" + g.num : ""} · ${g.backdropName} · ${g.skinName} · ${GiftsUI.fmtNum(g.value)} scoins` : "Новый подарок уже в коллекции", { ms: 3800 });
    if (item) openResultViewer(item);
  } catch (e) {
    st.busy = false;
    if (btn) { btn.disabled = false; btn.textContent = "Обменять 3 → 1"; }
    toast("Обмен не удался", e.message || "Попробуйте ещё раз", { err: true });
  }
}

/* ======================= 2.5: ОФОРМЛЕНИЕ ПОДАРКА (ФОН + СТИЛЬ) ======================= */
// Один шит для двух действий: send — выбрать фон/стиль и подарить (оплата = ценность);
// restyle — сменить фон/стиль у своего подарка (доплата = разница ценности + 10 scoins).
let giftDressState = null;
function giftDressRefs() {
  const S = window.SANDI_GIFTS || {};
  return { bds: S.BACKDROPS || [], sks: S.SKINS || [] };
}
function giftDressValue(price, bd, sk) {
  const S = window.SANDI_GIFTS || {};
  if (S.giftValue) return S.giftValue(price, bd, sk);
  const bds = S.BACKDROPS || [], sks = S.SKINS || [];
  const b = bds.find(x => x.id === bd) || {}, s = sks.find(x => x.id === sk) || {};
  return Math.round((+price || 0) * (1 + (+b.bonus || 0)) * (1 + (+s.bonus || 0)));
}
function giftDressDressed(g, bd, sk) {
  const raw = Object.assign({}, g || {});
  delete raw.backdropName; delete raw.backdropRarity; delete raw.skinName; delete raw.value;
  delete raw.bfrom; delete raw.bto; delete raw.sfrom; delete raw.sto;
  raw.backdrop = bd; raw.skin = sk;
  return GiftsUI.normalizeGift(raw);
}
function openGiftCompose(giftId) {
  const st = giftsState;
  const cat = giftsCatalogGift(giftId);
  if (!cat) return;
  if (cat.left != null && cat.left <= 0) { toast("Тираж закончился", "Этот подарок больше нельзя отправить", { err: true }); return; }
  const toEl = $("#gTo");
  const toName = String(toEl ? toEl.value : st.to || "").trim().replace(/^@/, "");
  st.to = toName;
  if (!toName) { toast("Кому подарить?", "Введите юзернейм или нажмите «Себе»", { err: true }); if (toEl) { try { toEl.focus(); } catch {} } return; }
  openGiftDress({ mode: "send", gift: cat, to: toName, bd: "classic", sk: "classic" });
}
function openGiftRestyle(item) {
  if (!item) return;
  const g = GiftsUI.normalizeGift(item);
  openGiftDress({ mode: "restyle", item, gift: g, bd: g.backdrop, sk: g.skin });
}
function closeGiftDress() {
  const st = giftDressState;
  if (!st) return;
  giftDressState = null;
  try { document.removeEventListener("keydown", st.keyHandler); } catch {}
  try { st.el && st.el.remove(); } catch {}
}
function openGiftDress(opts) {
  if (giftDressState) closeGiftDress();
  const st = Object.assign({ busy: false }, opts);
  const node = document.createElement("div");
  node.className = "gdress";
  node.id = "gdress";
  node.setAttribute("role", "dialog");
  node.setAttribute("aria-modal", "true");
  node.setAttribute("aria-label", st.mode === "send" ? "Оформление подарка" : "Стиль и фон подарка");
  document.body.appendChild(node);
  st.el = node;
  st.keyHandler = (e) => {
    if (e.key !== "Escape" || giftDressState !== st) return;
    if (window.GiftsUI && GiftsUI.isViewerOpen && GiftsUI.isViewerOpen()) return; // сначала закроется 3D-просмотр
    e.preventDefault();
    closeGiftDress();
  };
  document.addEventListener("keydown", st.keyHandler);
  node.addEventListener("click", giftDressClick);
  giftDressState = st;
  renderGiftDress(false);
}
function renderGiftDress(keepScroll) {
  const st = giftDressState;
  if (!st || !st.el) return;
  const card = st.el.querySelector(".gd-card");
  const sc = keepScroll && card ? card.scrollTop : 0;
  st.el.innerHTML = giftDressHtml(st);
  const c2 = st.el.querySelector(".gd-card");
  if (c2) c2.scrollTop = sc;
}
function giftDressHtml(st) {
  const S = giftDressRefs();
  const norm = st.mode === "restyle" ? st.gift : GiftsUI.normalizeGift(st.gift);
  const price = +norm.price || 0;
  const bd = S.bds.find(b => b.id === st.bd) || { id: "classic", name: "Классика", bonus: 0 };
  const sk = S.sks.find(s => s.id === st.sk) || { id: "classic", name: "Классика", bonus: 0 };
  const bdBonus = +bd.bonus || 0, skBonus = +sk.bonus || 0;
  const afterBd = Math.round(price * (1 + bdBonus));
  const value = Math.round(price * (1 + bdBonus) * (1 + skBonus));
  const addBd = afterBd - price;
  const addSk = value - afterBd;
  const oldValue = st.mode === "restyle" ? (+st.item.value || 0) : 0;
  const changed = st.mode !== "restyle" || st.bd !== norm.backdrop || st.sk !== norm.skin;
  const cost = st.mode === "restyle" ? (changed ? Math.max(0, value - oldValue) + 10 : 0) : value;
  const d = giftsState.data || {};
  const infinite = !!d.infinite;
  const coins = +d.coins || 0;
  const canPay = infinite || coins >= cost;
  const pct = (b) => { const n = Math.round((+b || 0) * 100); return n <= 0 ? "0%" : "+" + n + "%"; };
  const bdOpts = S.bds.map(b => {
    const v = giftDressValue(price, b.id, st.sk);
    const on = b.id === st.bd;
    return `<button type="button" class="gd-opt${on ? " on" : ""}" data-gd-bd="${esc(b.id)}" aria-pressed="${on}"><i class="gd-sw" style="--c1:${esc(b.from)};--c2:${esc(b.to)}"></i><span class="gd-opt-t"><b>${esc(b.name)}</b><em>${esc(b.rarity)} · ${pct(b.bonus)}</em></span><span class="gd-opt-v">${GiftsUI.fmtNum(v)}</span></button>`;
  }).join("");
  const skOpts = S.sks.map(s => {
    const v = giftDressValue(price, st.bd, s.id);
    const on = s.id === st.sk;
    return `<button type="button" class="gd-opt gd-opt--sk${on ? " on" : ""}" data-gd-sk="${esc(s.id)}" aria-pressed="${on}"><i class="gd-sw gd-sw--sk" style="--c1:${esc(s.from)};--c2:${esc(s.to)}"></i><span class="gd-opt-t"><b>${esc(s.name)}</b><em>${esc(s.rarity)} · ${pct(s.bonus)}</em></span><span class="gd-opt-v">${GiftsUI.fmtNum(v)}</span></button>`;
  }).join("");
  const costLabel = st.mode === "send" ? "Подарить за " + GiftsUI.fmtNum(cost) + " scoins" : (changed ? "Применить" + (cost ? " за " + GiftsUI.fmtNum(cost) + " scoins" : " бесплатно") : "Без изменений");
  const goDisabled = st.busy || (st.mode === "restyle" && !changed) || (!canPay && !infinite);
  return `
  <div class="gd-scrim" data-gd-close></div>
  <div class="gd-card" role="document">
    <button type="button" class="gd-x" data-gd-close aria-label="Закрыть">✕</button>
    <div class="gd-head">
      <div class="gd-art"><img src="gifts/${esc(norm.model || norm.giftId)}.png" alt="" draggable="false" onerror="this.style.display='none'" data-gift-id="${esc(norm.model || norm.giftId)}" data-gift-skin="${esc(st.sk)}" data-gift-backdrop="${esc(st.bd)}"><span>${esc(norm.emoji || "🎁")}</span></div>
      <div class="gd-title">
        <h3>${st.mode === "send" ? "Оформить подарок" : "Стиль и фон"}</h3>
        <b>${esc(norm.title)} <em>${esc(norm.rarity)}</em></b>
        <small>${st.mode === "send" ? "→ @" + esc(st.to) : "ваш подарок" + (norm.num > 0 ? " #" + norm.num : "")} · база ${GiftsUI.fmtNum(price)} scoins</small>
      </div>
    </div>
    <div class="gd-sec">
      <div class="gd-sec-head"><b>Фон</b><em>ценность каждого фона на этом подарке</em></div>
      <div class="gd-grid gd-grid--bd">${bdOpts}</div>
    </div>
    <div class="gd-sec">
      <div class="gd-sec-head"><b>Стиль</b><em>скин меняет вид (2D и 3D) и ценность</em></div>
      <div class="gd-grid gd-grid--sk">${skOpts}</div>
    </div>
    <div class="gd-sum">
      <div class="gd-sum-row"><span>Цена</span><b>${GiftsUI.fmtNum(price)} scoins</b></div>
      <div class="gd-sum-row"><span>Фон «${esc(bd.name)}»</span><b>+${GiftsUI.fmtNum(addBd)} <em>${pct(bdBonus)}</em></b></div>
      <div class="gd-sum-row"><span>Стиль «${esc(sk.name)}»</span><b>+${GiftsUI.fmtNum(addSk)} <em>${pct(skBonus)}</em></b></div>
      <div class="gd-sum-row gd-total"><span>${st.mode === "restyle" ? "Новая ценность" : "Ценность подарка"}</span><b>${GiftsUI.fmtNum(value)} scoins</b></div>
      ${st.mode === "restyle"
        ? `<div class="gd-sum-row"><span>Сейчас</span><b>${GiftsUI.fmtNum(oldValue)} scoins</b></div>
           <div class="gd-sum-row gd-cost"><span>Доплата</span><b>${changed ? GiftsUI.fmtNum(cost) + " scoins" : "—"}</b></div>`
        : `<div class="gd-sum-row gd-cost"><span>Спишется</span><b>${GiftsUI.fmtNum(cost)} scoins</b></div>`}
      ${!infinite ? `<div class="gd-bal">Баланс: <b>${GiftsUI.fmtNum(coins)}</b> scoins${!canPay ? ` · не хватает ${GiftsUI.fmtNum(cost - coins)}` : ""}</div>` : `<div class="gd-bal">Безлимит владельца — списания нет</div>`}
    </div>
    <div class="gd-actions">
      <button type="button" class="gho" data-gd-close>Отмена</button>
      <button type="button" class="gho gd-preview" data-gd-preview>3D-превью</button>
      <button type="button" class="primary gd-go" data-gd-go ${goDisabled ? "disabled" : ""}>${st.busy ? "Применяем…" : costLabel}</button>
    </div>
    <p class="gd-note">Ценность = цена × (1 + бонус фона) × (1 + бонус стиля). ${st.mode === "restyle" ? "Доплата = разница ценности + 10 scoins; сообщение-подарок в чате обновится." : "Фон и стиль выбираются для каждого подарка; отправитель платит ценность."}</p>
  </div>`;
}
function giftDressClick(e) {
  const st = giftDressState;
  if (!st) return;
  if (e.target.closest("[data-gd-close]")) { closeGiftDress(); return; }
  const b = e.target.closest("[data-gd-bd]");
  if (b) { const id = b.dataset.gdBd; if (id && id !== st.bd) { st.bd = id; renderGiftDress(true); } return; }
  const s = e.target.closest("[data-gd-sk]");
  if (s) { const id = s.dataset.gdSk; if (id && id !== st.sk) { st.sk = id; renderGiftDress(true); } return; }
  if (e.target.closest("[data-gd-preview]")) { giftDressPreview(); return; }
  if (e.target.closest("[data-gd-go]")) { giftDressApply(); return; }
}
function giftDressPreview() {
  const st = giftDressState;
  if (!st) return;
  try {
    const base = st.mode === "restyle" ? st.item : st.gift;
    const pg = giftDressDressed(base, st.bd, st.sk);
    GiftsUI.openViewer(pg, { context: "preview", actions: [{ id: "close", label: "Закрыть", kind: "ghost", close: true }] }).catch(giftsViewerFail);
  } catch (e) { toast("Не удалось открыть 3D-просмотр", (e && e.message) || "Попробуйте ещё раз", { err: true }); }
}
async function giftDressApply() {
  const st = giftDressState;
  if (!st || st.busy) return;
  const norm = st.mode === "restyle" ? st.gift : GiftsUI.normalizeGift(st.gift);
  if (st.mode === "restyle" && st.bd === norm.backdrop && st.sk === norm.skin) return;
  const S = giftDressRefs();
  const bd = S.bds.find(b => b.id === st.bd) || { bonus: 0 };
  const sk = S.sks.find(s => s.id === st.sk) || { bonus: 0 };
  const price = +norm.price || 0;
  const value = Math.round(price * (1 + (+bd.bonus || 0)) * (1 + (+sk.bonus || 0)));
  const oldValue = st.mode === "restyle" ? (+st.item.value || 0) : 0;
  const cost = st.mode === "restyle" ? Math.max(0, value - oldValue) + 10 : value;
  const d = giftsState.data || {};
  if (!d.infinite && (+d.coins || 0) < cost) { toast("Не хватает scoins", `Нужно ${GiftsUI.fmtNum(cost)}, на балансе ${GiftsUI.fmtNum(d.coins || 0)}`, { err: true }); return; }
  st.busy = true;
  renderGiftDress(true);
  try {
    if (st.mode === "send") {
      const giftId = st.gift.id || st.gift.gift;
      const r = await post("/gifts/send", { to: st.to, gift: giftId, backdrop: st.bd, skin: st.sk });
      if (d) {
        if (r.infinite != null) d.infinite = !!r.infinite;
        if (r.coins != null) d.coins = r.coins;
        const cat = giftsCatalogGift(giftId);
        if (cat) { if (cat.issued != null) cat.issued = +cat.issued + 1; if (cat.left != null) cat.left = Math.max(0, +cat.left - 1); }
      }
      const self = String(st.to || "").toLowerCase() === String(me.username || "").toLowerCase();
      if (r.message && current && current.type === "user" && String(current.username || "").toLowerCase() === String(st.to || "").toLowerCase()) appendMsg(normalize(current, r.message));
      reloadChatsSoon();
      const item = r.item ? GiftsUI.normalizeGift(r.item) : null;
      toast(self ? "Подарок у вас!" : "Подарок отправлен", item ? `«${item.title}»${item.num > 0 ? " #" + item.num : ""} · ${item.backdropName} · ${item.skinName} · ${GiftsUI.fmtNum(item.value)} scoins` : "Подарок уже в чате", { ms: 3600 });
      closeGiftDress();
      giftsRefreshBalance();
      if (giftsSheetOpen()) giftsRerenderPane({ keepScroll: true });
      if (self) {
        const cnt = $("#gMineCount");
        if (cnt) { cnt.textContent = String((+cnt.textContent || 0) + 1); cnt.classList.remove("hidden"); }
        giftsState.mine = null;
        giftsFetchMine().then(m => { if (m && giftsSheetOpen() && giftsState.tab === "mine") giftsRerenderPane({ keepScroll: true }); });
      }
    } else {
      const r = await post("/gifts/restyle", { itemId: +st.item.id, backdrop: st.bd, skin: st.sk });
      if (d && r.coins != null) d.coins = r.coins;
      const upd = r.item || null;
      if (upd && giftsState.mine && Array.isArray(giftsState.mine.items)) {
        const i = giftsState.mine.items.findIndex(x => +x.id === +upd.id);
        if (i >= 0) giftsState.mine.items[i] = upd;
      }
      closeGiftDress();
      giftsRefreshBalance();
      await giftsFetchMine();
      if (giftsSheetOpen() && giftsState.tab === "mine") giftsRerenderPane({ keepScroll: true });
      toast("Оформление обновлено", `«${norm.title}» · ${bd.name || st.bd} · ${sk.name || st.sk} · ценность ${GiftsUI.fmtNum(r.value != null ? r.value : value)} scoins${r.cost ? " · доплата " + GiftsUI.fmtNum(r.cost) : ""}`, { ms: 3600 });
      reloadChatsSoon();
      if (upd) openMineViewer(upd);
    }
  } catch (e) {
    st.busy = false;
    renderGiftDress(true);
    if (e.status === 402) toast("Не хватает scoins", e.message || "Пополните баланс", { err: true });
    else if (e.status === 409) toast("Тираж закончился", e.message || "Этот подарок больше нельзя отправить", { err: true });
    else if (e.status === 404) toast("Не найдено", e.message || "Обновите коллекцию", { err: true });
    else toast(st.mode === "send" ? "Не удалось отправить" : "Не удалось обновить", e.message || "Попробуйте ещё раз", { err: true });
  }
}

function giftsPaneClick(e) {
  const t = e.target;
  if (t.closest("[data-gifts-retry]")) { openGifts(giftsState.to, { tab: giftsState.tab }); return; }
  if (t.closest("[data-mine-retry]")) { giftsState.mineError = null; giftsState.mine = null; giftsRerenderPane(); giftsLoadMine(); return; }
  if (t.closest("[data-empty-go]")) { giftsSetTab("catalog"); return; }
  const jb = t.closest("[data-jump]");
  if (jb) {
    const r = jb.dataset.jump;
    const el = Array.from($("#sheet").querySelectorAll(".ggroup")).find(x => x.dataset.r === r);
    if (el) { try { el.scrollIntoView({ behavior: "smooth", block: "start" }); } catch {} }
    return;
  }
  if (t.closest("[data-ex-toggle]")) { giftsToggleExMode(t.closest("[data-ex-toggle]").dataset.exToggle !== "0"); return; }
  if (t.closest("[data-ex-cancel]")) { giftsToggleExMode(false); return; }
  if (t.closest("[data-ex-go]")) { giftsDoExchange(); return; }
  const g3d = t.closest("[data-view3d]");
  if (g3d) { e.stopPropagation(); const g = giftsCatalogGift(g3d.dataset.view3d); if (g) openCatalogViewer(g); return; }
  const g3dMine = t.closest("[data-g3d]");
  if (g3dMine) { e.stopPropagation(); const it = giftsFindItem(+g3dMine.dataset.g3d); if (it) openMineViewer(it); return; }
  const styleBtn = t.closest("[data-restyle]");
  if (styleBtn) { e.stopPropagation(); const it = giftsFindItem(+styleBtn.dataset.restyle); if (it) openGiftRestyle(it); return; }
  const pinBtn = t.closest("[data-pin-gift]");
  if (pinBtn) { e.stopPropagation(); giftsTogglePin(pinBtn.dataset.pinGift); return; }
  const sellBtn = t.closest("[data-sell]");
  if (sellBtn) { e.stopPropagation(); const it = giftsFindItem(+sellBtn.dataset.sell); if (it) giftsConfirmSell(it); return; }
  const selBtn = t.closest("[data-select]");
  if (selBtn) { e.stopPropagation(); giftsToggleSelect(+selBtn.dataset.select); return; }
  const mineItem = t.closest(".gitem--mine");
  if (mineItem) {
    const itemId = +mineItem.dataset.item;
    const it = giftsFindItem(itemId);
    if (!it) return;
    if (giftsState.exMode) {
      if (it.rarity === "Мифический") { toast("Мифические не обмениваются", "Выберите подарки другой редкости", { err: true }); return; }
      giftsToggleSelect(itemId); return;
    }
    if (t.closest(".gcard")) openMineViewer(it);
    return;
  }
  const catItem = t.closest(".gitem--catalog");
  if (catItem) {
    if (catItem.classList.contains("soldout")) { toast("Тираж закончился", "Этот подарок больше нельзя отправить", { err: true }); return; }
    openGiftCompose(catItem.dataset.gift);
  }
}

/* ---------------- 3D-просмотр: контекстные действия ---------------- */
function giftViewerData(it) {
  const id = it && (it.gift || it.giftId || it.model || it.id);
  const cat = id ? GiftsUI.giftById(id) : null;
  if (!cat) return it;
  const out = Object.assign({}, it);
  if (out.supply == null && cat.supply != null) out.supply = cat.supply;
  if (out.issued == null && cat.issued != null) out.issued = cat.issued;
  if (out.left == null && cat.left != null) out.left = cat.left;
  return out;
}
function giftsViewerFail(e) { toast("Не удалось открыть 3D-просмотр", (e && e.message) || "Попробуйте ещё раз", { err: true }); }

function openGiftMessage(card) {
  const m = msgs.find(x => x.id === +card.dataset.msg);
  if (!m) return;
  const p = GiftsUI.parseGiftText(m.text);
  if (p.legacy || !p.giftId) return;
  const to = current && current.type === "user" ? current.username : "";
  GiftsUI.openViewer(giftViewerData(p), {
    context: "chat",
    actions: [
      { id: "gift", label: "🎁 Подарить такой же", kind: "primary", close: true },
      { id: "close", label: "Закрыть", kind: "ghost", close: true }
    ],
    onAction: (id, g) => { if (id === "gift") openGifts(to, { preselect: g.giftId }); }
  }).catch(giftsViewerFail);
}

function openCatalogViewer(g) {
  const giftId = g.id || g.gift;
  const gift = Object.assign({}, g, { backdrop: "showcase" });
  GiftsUI.openViewer(gift, {
    context: "catalog",
    actions: [
      { id: "gift", label: "🎁 Оформить подарок", kind: "primary", close: true },
      { id: "close", label: "Закрыть", kind: "ghost", close: true }
    ],
    onAction: (id) => { if (id === "gift") openGiftCompose(giftId); }
  }).catch(giftsViewerFail);
}

function openMineViewer(it) {
  if (!it) return;
  const pinnedIds = String(me.displayGiftIds || "").split(",").filter(Boolean);
  const pinned = pinnedIds.includes(it.gift);
  const st = giftsState;
  const comm = st.mine && st.mine.commission != null ? +st.mine.commission : 20;
  const g = GiftsUI.normalizeGift(it);
  const payout = it.sellPrice != null ? +it.sellPrice : GiftsUI.sellPrice(g.value, comm);
  GiftsUI.openViewer(giftViewerData(it), {
    context: "mine",
    actions: [
      { id: "restyle", label: "🎨 Стиль и фон", kind: "primary", close: true },
      { id: "pin", label: pinned ? "✓ Снять с ника" : "⭐ У ника", kind: "ghost", close: true },
      { id: "sell", label: "Продать за " + GiftsUI.fmtNum(payout) + " scoins", kind: "danger", close: true },
      { id: "close", label: "Закрыть", kind: "ghost", close: true }
    ],
    onAction: (id) => {
      if (id === "restyle") openGiftRestyle(it);
      else if (id === "pin") giftsTogglePin(it.gift);
      else if (id === "sell") giftsConfirmSell(it);
    }
  }).catch(giftsViewerFail);
}

function openResultViewer(it) {
  if (!it) return;
  GiftsUI.openViewer(giftViewerData(it), {
    context: "result",
    actions: [{ id: "ok", label: "Отлично", kind: "primary", close: true }],
    onAction: () => {}
  }).catch(giftsViewerFail);
}

function openPromo() {
  openSheet(`<h3>Промокод</h3><p class="note">Код пополняет баланс scoins. Каждый код — один раз на человека.</p>
    <label>Код<input class="field" id="pCode" autocapitalize="characters" spellcheck="false" placeholder="SANDI100"></label>
    <button class="primary" id="pOk">Активировать</button><div class="msg" id="pMsg"></div>`);
  $("#pOk").onclick = async () => {
    try {
      const r = await post("/coins/promo", { code: $("#pCode").value.trim() });
      $("#pMsg").textContent = "+" + r.added + " scoins. Теперь на балансе " + r.coins;
    } catch (e) { $("#pMsg").textContent = e.message; }
  };
}

function openSettings(opts) {
  const page = !(opts && opts.page === false); // по умолчанию — на весь экран, как в Telegram
  const size = +(store.get("fs") || 16);
  const head = page
    ? `<div class="sheet-head"><button class="icon" id="setBack" aria-label="Назад">←</button><h3>Настройки</h3></div>`
    : `<h3>Настройки</h3>`;
  openSheet(`${head}
    <div class="set-group"><h4>Уведомления</h4>
      <label class="switch"><span>🔔 Уведомления о сообщениях</span><input type="checkbox" id="sNotif" ${store.get("notif") === "0" ? "" : "checked"}></label>
      ${IOS ? "" : `<label class="switch"><span>📳 Вибрация</span><input type="checkbox" id="sVib" ${store.get("vib") === "0" ? "" : "checked"}></label>`}
      <div id="iosHint"></div>
      <button class="rowbtn" id="nTest">🔔 <span>Проверить уведомление</span></button>
    </div>
    <div class="set-group"><h4>Аккаунт</h4>
      <button class="rowbtn" id="sProfile">👤 <span>Профиль и подарки</span></button>
      <button class="rowbtn" id="sBlocked">🚫 <span>Заблокированные</span></button>
    </div>
    <div class="set-group"><h4>Оформление</h4>
      <div class="switch"><span>🔠 Размер текста</span><span class="chips" style="margin:0">${[14, 16, 18, 20].map(s => `<button data-fs="${s}" class="${s === size ? "on" : ""}">${s}</button>`).join("")}</span></div>
      ${moreSettingsHtml()}
    </div>
    <div class="set-group"><h4>Данные</h4>
      <button class="rowbtn" id="sPromo">🎟 <span>Ввести промокод</span></button>
      <button class="rowbtn" id="sCache">🧹 <span>Очистить кэш</span></button>
        <button class="rowbtn" id="sSite">🌐 <span>Сайт Sandi</span></button>
    </div>
    <div class="set-group"><h4>Технические</h4>
      <label class="switch"><span>🔧 Диагностика звонка</span><input type="checkbox" id="sDiag" ${store.get("diag") === "1" ? "checked" : ""}></label>
      <p class="note">Sandi ${window.SandiIOS ? "для iPhone и iPad" : native ? "для Android" : "· веб-версия"} · сервер ${esc(new URL(API).host)}</p>
    </div>`);
  if (page) {
    $("#sheetWrap").classList.add("page-mode");
    const back = $("#setBack"); if (back) back.onclick = closeSheet;
  }
  $("#sProfile") && ($("#sProfile").onclick = () => { closeSheet(); openProfile(); });
  $("#sBlocked") && ($("#sBlocked").onclick = () => { showBlockedList(); });
  $("#sCache") && ($("#sCache").onclick = () => clearAppCache());
  $("#sPromo").onclick = openPromo;
    $("#sSite") && ($("#sSite").onclick = () => { const u = "https://floxy1397-ux.github.io/sandi-mes/"; if (native?.openUrl) native.openUrl(u); else window.open(u, "_blank", "noopener"); });
  $("#sDiag").onchange = (e) => store.set("diag", e.target.checked ? "1" : "0");
  // подсказка для iPhone: уведомления работают, только если Sandi добавлен на экран «Домой»
  if (/iphone|ipad|ipod/i.test(navigator.userAgent) && !native) {
    const host = $("#iosHint");
    const standalone = window.navigator.standalone === true;
    if (host) host.innerHTML = standalone
      ? `<p class="note" style="margin:6px 0">Sandi запущен с экрана «Домой» — включите уведомления и разрешите их, тогда сообщения будут приходить даже при закрытом Sandi.</p>`
      : `<div class="note" style="margin:6px 0;line-height:1.45"><b>Уведомления на iPhone</b><br>1. Откройте Sandi в <b>Safari</b><br>2. Кнопка «Поделиться» → «На экран Домой»<br>3. Запустите Sandi с появившейся иконки<br>4. Здесь включите «Уведомления» и разрешите их</div>`;
  }
  $("#nTest").onclick = async () => {
    // проверка уведомлений: на телефоне — системное, в браузере — через service worker
    if (native?.testNotify) { native.testNotify(); toast("Проверка отправлена", "Системное уведомление появится сверху"); return; }
    if (Notification.permission !== "granted") { const p = await Notification.requestPermission(); if (p !== "granted") { toast("Уведомления запрещены", "Разрешите их в настройках браузера", { err: true }); return; } }
    try {
      const reg = await navigator.serviceWorker?.ready;
      if (reg) await reg.showNotification("Sandi", { body: "Уведомления работают 🎉", tag: "test", icon: "icon-192.png" });
      else new Notification("Sandi", { body: "Уведомления работают 🎉" });
    } catch (e) { toast("Не получилось", e.message, { err: true }); }
  };
  $("#sNotif").onchange = (e) => {
    store.set("notif", e.target.checked ? "1" : "0"); native?.setNotifications?.(e.target.checked);
    if (!native) e.target.checked ? enablePush() : pushOff(); // iPhone/iPad и браузер: уведомления при закрытом Sandi
  };
  $("#sVib")?.addEventListener("change", (e) => store.set("vib", e.target.checked ? "1" : "0"));
  bindMoreSettings(openSettings);
  $("#sheet").querySelectorAll("[data-fs]").forEach(b => b.onclick = () => { store.set("fs", b.dataset.fs); applyFont(); openSettings(); });
}
function applyFont() { document.documentElement.style.setProperty("--fs", (store.get("fs") || 16) + "px"); }
const _vibrate = vibrate;
vibrate = (ms) => { if (store.get("vib") !== "0") _vibrate(ms); };

// ---------------- вкладки внизу (как в Telegram) ----------------
function setTab(tab) {
  const bar = $("#tabbar"); if (!bar) return;
  bar.querySelectorAll("button").forEach(b => b.classList.toggle("on", b.dataset.tab === tab));
  const calls = $("#callsPage"), side = $("#side"), chat = $("#chat");
  const onCalls = tab === "calls";
  calls?.classList.toggle("hidden", !onCalls);
  side?.classList.toggle("hidden-tab", onCalls);
  chat?.classList.toggle("hidden-tab", onCalls);
  if (onCalls) loadCalls();
  if (tab === "settings") { setTab("chats"); openSettings({ page: true }); }
}
$("#tabbar")?.querySelectorAll("button").forEach(b => b.addEventListener("click", () => setTab(b.dataset.tab)));
$("#callsRefresh")?.addEventListener("click", loadCalls);

function callDateText(iso) {
  const d = parseDate(iso), now = new Date();
  if (d.toDateString() === now.toDateString()) return hm(iso);
  const y = new Date(now); y.setDate(now.getDate() - 1);
  if (d.toDateString() === y.toDateString()) return "вчера";
  return `${String(d.getDate()).padStart(2, "0")}.${String(d.getMonth() + 1).padStart(2, "0")}`;
}
async function loadCalls() {
  const box = $("#callsList"); if (!box) return;
  box.innerHTML = `<p class="note" style="padding:18px">Загружаем звонки…</p>`;
  let items = [];
  try { items = await api("/calls"); }
  catch (e) { box.innerHTML = `<p class="note" style="padding:18px">${esc(e.message || "Не удалось загрузить")}</p>`; return; }
  if (!items.length) {
    box.innerHTML = `<div class="calls-empty"><div class="perm-ico" style="font-size:30px">📞</div>
      <p class="note">Пока нет звонков.<br>Позвоните из любого чата — история появится здесь.</p></div>`;
    return;
  }
  box.innerHTML = items.map(c => {
    const missed = c.status === "missed" || (c.incoming && (c.status === "canceled" || c.status === "declined"));
    const dur = c.status === "answered" ? fmtSec(c.seconds) : (c.incoming ? "пропущен" : "отменён");
    return `<button class="item call-item" data-user="${esc(c.username)}">
      <span class="av">${avatarHtml(c.avatar, c.username, 46)}</span>
      <span class="grow"><b>@${esc(c.username)}</b>
        <small class="${missed ? "missed" : ""}">${c.incoming ? "⬇ Входящий" : "⬆ Исходящий"} · ${c.video ? "видео" : "аудио"}</small></span>
      <span class="call-meta">${callDateText(c.startedAt)}<br><span class="${c.status === "answered" ? "ok" : "missed"}">${dur}</span></span>
    </button>`;
  }).join("");
  fillImages(box);
  box.querySelectorAll(".call-item").forEach(b => b.onclick = () => { setTab("chats"); openChat(b.dataset.user); });
}

// ---------------- блокировка и удаление переписки ----------------
async function toggleBlock(username, on) {
  try {
    await post(`/users/${username}/block`, { on });
    toast(on ? "Пользователь заблокирован" : "Пользователь разблокирован",
      on ? "Он не сможет писать и звонить" : "");
    reloadChatsSoon();
  } catch (e) { errToast(e); }
}
async function deleteChatWith(username) {
  if (!confirm(`Удалить переписку с @${username}? Она исчезнет только у вас — у собеседника останется.`)) return;
  try {
    await post(`/chats/${username}/delete`, {});
    chats.delete(username); closeChat(); renderList(); toast("Переписка удалена");
  } catch (e) { errToast(e); }
}
async function showBlockedList() {
  openSheet(`<h3>Заблокированные</h3><div id="blockedList"><p class="note">Загружаем…</p></div>`);
  try {
    const list = await api("/blocked");
    const box = $("#blockedList"); if (!box) return;
    if (!list.length) { box.innerHTML = `<p class="note">Никто не заблокирован.</p>`; return; }
    box.innerHTML = list.map(u => `<div class="rowbtn">${avatarHtml(u.avatar, u.username, 40)}
      <span style="flex:1">@${esc(u.username)}</span>
      <button class="ghost" data-unblock="${esc(u.username)}">Разблокировать</button></div>`).join("");
    fillImages(box);
    box.querySelectorAll("[data-unblock]").forEach(b => b.onclick = async () => {
      await toggleBlock(b.dataset.unblock, false); showBlockedList();
    });
  } catch (e) { const box = $("#blockedList"); if (box) box.innerHTML = `<p class="note">${esc(e.message)}</p>`; }
}

// ---------------- очистка кэша ----------------
async function clearAppCache() {
  const keep = new Set(["token", "look", "wall", "lang", "fs", "email", "notif", "vib", "sound", "pushAsked", "theme"]);
  let before = 0, after = 0;
  try { before = (await navigator.storage?.estimate?.())?.usage || 0; } catch {}
  try { const keys = await caches.keys(); await Promise.all(keys.map(k => caches.delete(k))); } catch {}
  try { for (const k of Object.keys(localStorage)) if (!keep.has(k)) localStorage.removeItem(k); } catch {}
  try { sessionStorage.clear(); } catch {}
  try { after = (await navigator.storage?.estimate?.())?.usage || 0; } catch {}
  const mb = Math.max(0, (before - after) / 1048576);
  toast("Кэш очищен", mb >= 0.1 ? `Освобождено ${mb.toFixed(1)} МБ` : "Готово, можно продолжать");
  setTimeout(() => location.reload(), 900);
}
// кнопка создания — в верхнюю панель рядом с меню (маленькая, стеклянная)
(function moveFab() {
  const fab = $("#fab"), head = document.querySelector("#side .side-head");
  if (fab && head) head.insertBefore(fab, $("#menuBtn"));
})();
// ---------------- свайп вправо: закрыть чат или страницу (как в Telegram) ----------------
function addSwipeBack(el, onBack, min = 80) {
  if (!el || el.dataset.swipeBack) return;
  el.dataset.swipeBack = "1";
  let sx = 0, sy = 0, dx = 0, active = false, decided = false;
  el.addEventListener("touchstart", (e) => {
    if (e.touches.length !== 1) return;
    sx = e.touches[0].clientX; sy = e.touches[0].clientY; dx = 0; active = true; decided = false;
  }, { passive: true });
  el.addEventListener("touchmove", (e) => {
    if (!active) return;
    const tx = e.touches[0].clientX, ty = e.touches[0].clientY;
    const ddx = tx - sx, ddy = ty - sy;
    if (!decided) {
      if (Math.abs(ddx) < 14 && Math.abs(ddy) < 14) return;
      decided = true;
      if (Math.abs(ddy) >= Math.abs(ddx)) { active = false; return; } // вертикальный скролл
      el.classList.add("swiping");
      el.style.transition = "none";
    }
    dx = Math.min(innerWidth * 0.9, Math.max(0, ddx));
    el.style.transform = `translateX(${dx * 0.92}px)`;
    el.style.opacity = String(Math.max(0.5, 1 - dx / 520));
  }, { passive: true });
  const finish = () => {
    if (!active) return;
    active = false;
    el.classList.remove("swiping");
    el.style.transition = "transform .32s cubic-bezier(.2,1.2,.3,1),opacity .3s";
    if (dx > min) {
      el.style.transform = "translateX(110%)";
      el.style.opacity = "0";
      setTimeout(() => { el.style.transition = ""; el.style.transform = ""; el.style.opacity = ""; onBack(); }, 250);
    } else {
      el.style.transform = "";
      el.style.opacity = "";
    }
    dx = 0;
  };
  el.addEventListener("touchend", finish);
  el.addEventListener("touchcancel", finish);
}
addSwipeBack($("#chat"), () => { if (current) { if (history.state?.chat) history.back(); else closeChat(); } }, 80);
addSwipeBack($("#callsPage"), () => setTab("chats"), 70);
// свайп вправо по полноэкранным настройкам — закрыть
(function settingsSwipeLeft() {
  const wrap = $("#sheetWrap"), sheet = $("#sheet");
  if (!wrap || !sheet) return;
  let sx = 0, sy = 0, dx = 0, active = false, decided = false;
  wrap.addEventListener("touchstart", (e) => {
    if (!wrap.classList.contains("page-mode") || e.touches.length !== 1) return;
    sx = e.touches[0].clientX; sy = e.touches[0].clientY; dx = 0; active = true; decided = false;
  }, { passive: true });
  wrap.addEventListener("touchmove", (e) => {
    if (!active) return;
    const tx = e.touches[0].clientX, ty = e.touches[0].clientY;
    const ddx = tx - sx, ddy = ty - sy;
    if (!decided) {
      if (Math.abs(ddx) < 14 && Math.abs(ddy) < 14) return;
      decided = true;
      if (Math.abs(ddy) >= Math.abs(ddx)) { active = false; return; }
      sheet.style.transition = "none";
    }
    dx = Math.min(innerWidth * 0.9, Math.max(0, ddx));
    sheet.style.transform = `translateX(${dx * 0.92}px)`;
      sheet.style.opacity = String(Math.max(0.5, 1 - dx / 520));
  }, { passive: true });
  const finish = () => {
    if (!active) return;
    active = false;
      sheet.style.transition = "transform .32s cubic-bezier(.2,1.2,.3,1),opacity .3s";
      if (dx > 80) {
        sheet.style.transform = "translateX(110%)";
        sheet.style.opacity = "0";
        setTimeout(() => { sheet.style.transition = ""; sheet.style.transform = ""; sheet.style.opacity = ""; closeSheet(); }, 240);
      } else {
        sheet.style.transform = "";
        sheet.style.opacity = "";
        setTimeout(() => { sheet.style.transition = ""; }, 320);
      }
      dx = 0;
    };
    wrap.addEventListener("touchend", finish);
    wrap.addEventListener("touchcancel", finish);
  })();
// истории: свайп вправо закрывает с той же анимацией
(function storiesSwipeRight() {
  let sx = 0, sy = 0, dx = 0, active = false, decided = false, sv = null;
  document.addEventListener("touchstart", (e) => {
    sv = e.target.closest(".story-view");
    if (!sv || e.touches.length !== 1) { sv = null; return; }
    sx = e.touches[0].clientX; sy = e.touches[0].clientY; dx = 0; active = true; decided = false;
  }, { passive: true });
  document.addEventListener("touchmove", (e) => {
    if (!active || !sv) return;
    const tx = e.touches[0].clientX, ty = e.touches[0].clientY;
    const ddx = tx - sx, ddy = ty - sy;
    if (!decided) {
      if (Math.abs(ddx) < 14 && Math.abs(ddy) < 14) return;
      decided = true;
      if (Math.abs(ddy) >= Math.abs(ddx)) { active = false; return; } // вертикально — как раньше
      sv.style.transition = "none";
    }
    dx = Math.min(innerWidth * 0.9, Math.max(0, ddx));
    sv.style.transform = `translateX(${dx * 0.92}px)`;
    sv.style.opacity = String(Math.max(0.4, 1 - dx / 520));
  }, { passive: true });
  const finish = () => {
    if (!active || !sv) { active = false; sv = null; return; }
    active = false;
    const el = sv; sv = null;
    el.style.transition = "transform .32s cubic-bezier(.2,1.2,.3,1),opacity .3s";
    if (dx > 80) {
      el.style.transform = "translateX(110%)";
      el.style.opacity = "0";
      setTimeout(() => { el.querySelector(".sv-close")?.click(); }, 230);
    } else {
      el.style.transform = "";
      el.style.opacity = "";
    }
    dx = 0;
  };
  document.addEventListener("touchend", finish);
  document.addEventListener("touchcancel", finish);
})();
// ---------------- клавиатура: не даём экрану уезжать ----------------
(function keyboardFix() {
  const vv = window.visualViewport;
  const root = document.documentElement;
  let lastKb = -1, raf = 0, lastScrollFix = 0;
  function apply() {
    raf = 0;
    const kb = vv ? Math.max(0, Math.round(window.innerHeight - vv.height)) : 0;
    const real = kb > 60 ? kb : 0;
    if (Math.abs(real - lastKb) < 6) return; // мелочь не трогаем — иначе экран дёргается
    lastKb = real;
    root.style.setProperty("--kb", real ? real + "px" : "0px");
    root.classList.toggle("kb-open", !!real);
  }
  const schedule = () => { if (!raf) raf = requestAnimationFrame(apply); };
  if (vv) vv.addEventListener("resize", schedule);
  // прокрутку страницы поправляем редко и только пока в фокусе поле ввода
  if (vv) vv.addEventListener("scroll", () => {
    const now = Date.now();
    if (now - lastScrollFix < 140) return;
    lastScrollFix = now;
    const el = document.activeElement;
    if (window.scrollY !== 0 && el && /^(INPUT|TEXTAREA)$/.test(el.tagName)) window.scrollTo(0, 0);
  }, { passive: true });
  document.addEventListener("focusin", (e) => {
    if (e.target && /^(INPUT|TEXTAREA)$/.test(e.target.tagName)) {
      setTimeout(() => { if (window.scrollY !== 0) window.scrollTo(0, 0); schedule(); }, 90);
    }
  });
  document.addEventListener("focusout", () => setTimeout(schedule, 220));
  window.addEventListener("orientationchange", () => setTimeout(apply, 300));
  schedule();
})();
// ---------------- запуск ----------------
applyFont();
(async () => {
  if (!token) return showAuth();
  try { await startMain(); }
  catch (e) {
    if (e.status === 401) return;
    $("#auth").classList.remove("hidden"); showStep("loginForm"); say(e.message);
    setTimeout(() => token && startMain().catch(() => {}), 5000);
  }
})();
