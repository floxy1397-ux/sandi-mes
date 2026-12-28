// Sandi: сохраняет оболочку приложения на телефоне, чтобы оно открывалось даже без интернета.
// Всегда сначала берём свежую версию из сети, а сохранённую — только если сети нет.
const CACHE = "sandi-shell-v33";
// gifts-data.js, gifts.js, gifts-showcase.js и advent.js — в оболочке; three.js и gifts-viewer.js грузятся только при открытии 3D-просмотра.
const SHELL = ["./", "index.html", "app.css", "app.js", "advent.js", "gifts-data.js", "gifts-skin.js", "gifts-skin.css", "gifts.js", "gifts-showcase.js", "extra.js", "signalr.min.js", "logo.png", "manifest.webmanifest", "apple-touch-icon.png"];

self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then(c => c.addAll(SHELL)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then(keys => Promise.all(keys.filter(k => k !== CACHE).map(k => caches.delete(k)))).then(() => self.clients.claim()));
});
// Уведомление о новом сообщении или звонке от сервера Sandi (приходит, даже когда Sandi закрыт).
// tag = ключ чата: уведомления из одного чата заменяют друг друга (группировка), а не плодят десяток.
self.addEventListener("push", (e) => {
  let d = {};
  try { d = e.data ? e.data.json() : {}; } catch { d = { body: e.data?.text() }; }
  const call = !!d.call;
  e.waitUntil(self.registration.showNotification(d.title || "Sandi", {
    body: d.body || "Новое сообщение",
    tag: d.key || "sandi",
    renotify: true,
    icon: "icon-192.png",
    badge: "icon-192.png",
    vibrate: d.vibrate || (call ? [300, 150, 300, 150, 300] : [120]),
    requireInteraction: call,
    silent: false,
    timestamp: d.ts ? d.ts * 1000 : Date.now(),
    data: { key: d.key || "", call },
  }));
});
// Нажали на уведомление — открываем Sandi и нужный чат
self.addEventListener("notificationclick", (e) => {
  e.notification.close();
  const key = e.notification.data?.key || "";
  e.waitUntil(self.clients.matchAll({ type: "window", includeUncontrolled: true }).then((list) => {
    for (const c of list) { c.postMessage({ open: key }); return c.focus(); }
    return self.clients.openWindow("./" + (key ? "?open=" + encodeURIComponent(key) : ""));
  }));
});

self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  if (e.request.method !== "GET" || url.origin !== location.origin) return; // запросы к серверу Sandi не трогаем
  e.respondWith(fetch(e.request).then(r => {
    if (r.ok) { const copy = r.clone(); caches.open(CACHE).then(c => c.put(e.request, copy)); }
    return r;
  }).catch(() => caches.match(e.request, { ignoreSearch: true }).then(r => r || caches.match("index.html"))));
});
