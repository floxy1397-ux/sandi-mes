// Sandi для Android и iPhone/iPad: звонки, кружки, набор голосом, ИИ-помощник, истории, уведомления, пересылка, фото-аватарка.
// Звонки совместимы с программой для Windows: звук PCM 16 кГц моно кусками по 40 мс, видео — JPEG до 320 точек.
"use strict";

const b64 = {
  from(bytes) { let s = ""; const u = new Uint8Array(bytes); for (let i = 0; i < u.length; i += 0x8000) s += String.fromCharCode.apply(null, u.subarray(i, i + 0x8000)); return btoa(s); },
  to(str) { const s = atob(str); const u = new Uint8Array(s.length); for (let i = 0; i < s.length; i++) u[i] = s.charCodeAt(i); return u; },
};
const callBtn = (id) => document.getElementById(id);

// ======================= ЗВОНКИ =======================
let call = null; // {id, peer, video, incoming, active, started, ...}
// Диагностика звонка: откройте веб-версию с ?diag=1 — на экране появятся счётчики пакетов.
const CALL_DIAG = () => /[?&]diag=1/.test(location.search) || store.get("diag") === "1";

// На iPhone приложение должно перевести звук в режим разговора (микрофон + громкая связь),
// иначе звонок получается «немым»: Android этого не требует, поэтому и страдала пара iPhone ↔ Android.
const callSession = (on) => { try { native?.callSession?.(!!on); } catch {} };

function showCall(status, incoming) {
  const c = call;
  const chat = chats.get(c.peer);
  $("#callAv").innerHTML = avatarHtml(chat?.avatar, c.peer, 120);
  fillImages($("#callAv"));
  $("#callName").textContent = "@" + c.peer;
  $("#callStatus").textContent = status;
  $("#call").classList.remove("hidden");
  $("#callIncomingBtns").classList.toggle("hidden", !incoming);
  $("#callActiveBtns").classList.toggle("hidden", incoming);
  $("#cAcceptV").classList.toggle("hidden", !c.video);
  $("#cCam").classList.toggle("hidden", !c.video);
  $("#cFlip").classList.toggle("hidden", !c.video);
  native?.keepScreenOn?.(true);
}
const callSay = (t) => { $("#callStatus").textContent = t; };

// Звук звонка. На iPhone/iPad звук можно включить только в ответ на нажатие, поэтому создаём его сразу по кнопке.
function callAudioCtx() {
  const AC = window.AudioContext || window.webkitAudioContext;
  let ctx; try { ctx = new AC({ sampleRate: 16000 }); } catch { ctx = new AC(); }
  ctx.resume?.().catch(() => {});
  return ctx;
}
// Первое касание экрана «разблокирует» звук (гудки входящего звонка на iPhone)
["pointerdown", "touchend"].forEach(ev => document.addEventListener(ev, () => {
  try {
    ringCtx = ringCtx || new (window.AudioContext || window.webkitAudioContext)();
    if (ringCtx.state === "suspended") ringCtx.resume();
    if (call?.ctx?.state === "suspended") call.ctx.resume();
  } catch {}
}, { passive: true }));

async function startCall(video) {
  const c = current;
  if (!c || c.type !== "user" || c.saved) return;
  if (call) return toast("Уже идёт звонок", "");
  if (hub?.state !== "Connected") return toast("Нет связи с сервером", "Звонок сейчас невозможен", { err: true });
  call = { peer: c.username, video, incoming: false, facing: "user", ctx: callAudioCtx() };
  callSession(true);
  showCall(video ? "Видеозвонок… ждём ответа" : "Звоним… ждём ответа", false);
  if (video) await startCamera();
  let r;
  try { r = await hub.invoke("CallStart", c.username, video); }
  catch (e) { return endCallLocal("Не удалось позвонить"); }
  if (!call) { if (r && !r.startsWith("error:")) hub.invoke("CallEnd", r, "ended").catch(() => {}); return; }
  if (r.startsWith("error:")) return endCallLocal(r.slice(6));
  call.id = r;
  startRinging(false);
}

function onCallIncoming(id, from, video) {
  if (call || circle) { hub.invoke("CallEnd", id, "busy").catch(() => {}); return; }
  call = { id, peer: from, video, incoming: true, facing: "user" };
  showCall(video ? "Входящий видеозвонок" : "Входящий звонок", true);
  startRinging(true);
  if (document.hidden && native?.notify) native.notify("Входящий звонок", "@" + from + (video ? " · видео" : ""), from);
}

let ringTimer = 0, ringBeep = 0, ringCtx = null;
function startRinging(incoming) {
  stopRinging();
  const started = Date.now();
  const beep = () => {
    try {
      ringCtx = ringCtx || new (window.AudioContext || window.webkitAudioContext)();
      const o = ringCtx.createOscillator(), g = ringCtx.createGain(), t = ringCtx.currentTime;
      o.frequency.value = incoming ? 660 : 440; o.connect(g); g.connect(ringCtx.destination);
      g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(incoming ? 0.25 : 0.08, t + 0.05);
      g.gain.exponentialRampToValueAtTime(0.0001, t + 0.9); o.start(t); o.stop(t + 0.95);
    } catch {}
    if (incoming) vibrate(500);
  };
  beep(); ringBeep = setInterval(beep, 2500);
  ringTimer = setInterval(() => { if (call && !call.active && Date.now() - started > 45000) hangUp("no-answer", incoming ? "Пропущенный звонок" : "Нет ответа"); }, 1000);
}
function stopRinging() { clearInterval(ringTimer); clearInterval(ringBeep); }

async function acceptCall(video) {
  if (!call || !call.incoming) return;
  stopRinging();
  call.video = video;
  call.ctx = call.ctx || callAudioCtx();
  callSession(true);
  callSay("Соединяем…");
  try { await hub.invoke("CallAccept", call.id); }
  catch { return endCallLocal("Звонок уже завершён"); }
  if (video) await startCamera();
  await beginMedia();
}
function onCallAccepted(id) { if (call && call.id === id && !call.incoming) { stopRinging(); beginMedia(); } }

async function beginMedia() {
  const c = call; if (!c || c.active) return;
  c.active = true; c.started = Date.now();
  $("#callIncomingBtns").classList.add("hidden"); $("#callActiveBtns").classList.remove("hidden");
  $("#cAcceptV").classList.add("hidden");
  $("#cCam").classList.toggle("hidden", !c.video); $("#cFlip").classList.toggle("hidden", !c.video);
  c.timer = setInterval(() => {
    if (!call?.active) return;
    const base = fmtSec((Date.now() - c.started) / 1000);
    c.tx = c.tx || 0; c.rx = c.rx || 0; c.vtx = c.vtx || 0; c.vrx = c.vrx || 0;
    callSay(CALL_DIAG() ? `${base} · 🎤 ${c.tx} → ${c.rx} 🔊 ${(c.lvl || 0).toFixed(3)} / ${(c.rlvl || 0).toFixed(3)} | 📹 ${c.vtx} → ${c.vrx}${c.micError ? " · mic:" + c.micError : ""}${c.mic && c.ctx ? " · " + Math.round(c.ctx.sampleRate) + "Гц" : ""}` : base);
    if (c.lastFrame && Date.now() - c.lastFrame > 2000) { $("#remoteVideo").classList.add("hidden"); $("#callCenter").classList.remove("over"); }
  }, 500);
  // звук: микрофон → 16 кГц PCM → кусочки по 40 мс (640 отсчётов)
  try {
    if (!navigator.mediaDevices?.getUserMedia) throw new Error("no getUserMedia");
    try { c.mic = await navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true, autoGainControl: true } }); }
    catch (e1) {
      // некоторым Android-устройствам не нравятся «умные» настройки — пробуем обычный микрофон
      c.mic = await navigator.mediaDevices.getUserMedia({ audio: true });
    }
    const track = c.mic.getAudioTracks()[0];
    if (!track || track.readyState !== "live") throw new Error("mic track not live");
    track.enabled = true;
  } catch (e) {
    c.micError = (e && e.name) || "ошибка";
    toast("Нет доступа к микрофону", "Разрешите микрофон для Sandi и попробуйте снова", { err: true });
  }
  c.ctx = c.ctx || callAudioCtx();
  c.ctx.resume?.().catch(() => {});
  c.playAt = 0;
  if (c.mic) {
    const src = c.ctx.createMediaStreamSource(c.mic);
    const proc = c.ctx.createScriptProcessor(2048, 1, 1);
    const ratio = c.ctx.sampleRate / 16000;
    let pending = [], acc = 0, accN = 0, pos = 0;
    proc.onaudioprocess = (ev) => {
      if (!call?.active || c.muted) return;
      const data = ev.inputBuffer.getChannelData(0);
      for (let i = 0; i < data.length; i++) {
        acc += data[i]; accN++; pos += 1;
        if (pos >= ratio) { pos -= ratio; pending.push(acc / accN); acc = 0; accN = 0; }
        if (pending.length >= 640) {
          const pcm = new Int16Array(640);
          let peak = 0;
          for (let k = 0; k < 640; k++) { const x = Math.max(-1, Math.min(1, pending[k])); peak = Math.max(peak, Math.abs(x)); pcm[k] = x < 0 ? x * 0x8000 : x * 0x7FFF; }
          c.lvl = Math.max(peak, (c.lvl || 0) * 0.7);
          pending = pending.slice(640);
          c.tx = (c.tx || 0) + 1;
          hub.send("CallAudio", c.id, b64.from(pcm.buffer)).catch(() => {});
        }
      }
    };
    c.ctx.resume?.().catch(() => {});
    const mute = c.ctx.createGain(); mute.gain.value = 0; // обработчик должен быть подключён к выходу, но свой голос не слышим
    src.connect(proc); proc.connect(mute); mute.connect(c.ctx.destination);
    c.proc = proc;
  }
  if (c.video) startVideoSending();
}

function onCallAudio(data) {
  const c = call; if (!c?.active || !c.ctx) return;
  // на Android контекст иногда «засыпает» — будим при каждом входящем пакете
  if (c.ctx.state !== "running") c.ctx.resume?.().catch(() => {});
  c.rx = (c.rx || 0) + 1;
  const bytes = b64.to(data);
  const pcm = new Int16Array(bytes.buffer, 0, bytes.length >> 1);
  const buf = c.ctx.createBuffer(1, pcm.length, 16000);
  const ch = buf.getChannelData(0);
  let rpeak = 0;
  for (let i = 0; i < pcm.length; i++) { ch[i] = pcm[i] / 0x8000; rpeak = Math.max(rpeak, Math.abs(ch[i])); }
  c.rlvl = Math.max(rpeak, (c.rlvl || 0) * 0.7);
  const now = c.ctx.currentTime;
  if (c.playAt < now || c.playAt - now > 0.5) c.playAt = now + 0.06; // отставание больше полсекунды — догоняем
  const s = c.ctx.createBufferSource(); s.buffer = buf; s.connect(c.ctx.destination); s.start(c.playAt);
  c.playAt += buf.duration;
}

function onCallVideo(data) {
  const c = call; if (!c?.active) return;
  c.vrx = (c.vrx || 0) + 1;
  c.lastFrame = Date.now();
  const img = $("#remoteVideo");
  img.src = "data:image/jpeg;base64," + data;
  img.classList.remove("hidden"); $("#callCenter").classList.add("over");
}

async function startCamera() {
  const c = call; if (!c) return;
  try {
    c.cam?.getTracks().forEach(t => t.stop());
    c.cam = await navigator.mediaDevices.getUserMedia({ video: { facingMode: c.facing, width: { ideal: 640 }, height: { ideal: 480 } } });
    const v = $("#localVideo"); v.srcObject = c.cam; v.classList.remove("hidden");
    v.classList.toggle("mirror", c.facing === "user");
    c.camOff = false; $("#cCam").classList.remove("off");
  } catch { toast("Нет доступа к камере", "Разрешите камеру для Sandi", { err: true }); }
}
function startVideoSending() {
  const c = call; if (!c || c.sending) return;
  const canvas = document.createElement("canvas"), ctx = canvas.getContext("2d"), v = $("#localVideo");
  let busy = false;
  c.sending = setInterval(() => {
    if (!call?.active || c.camOff || !c.cam || busy || !v.videoWidth) return;
    const w = Math.min(320, v.videoWidth), h = Math.round(v.videoHeight * w / v.videoWidth);
    canvas.width = w; canvas.height = h; ctx.drawImage(v, 0, 0, w, h);
    busy = true;
    canvas.toBlob(async (blob) => {
      try { if (blob && call?.active) { c.vtx = (c.vtx || 0) + 1; await hub.send("CallVideo", c.id, b64.from(await blob.arrayBuffer())); } } catch {}
      busy = false;
    }, "image/jpeg", 0.6);
  }, 110);
}

async function hangUp(reason, text) {
  const c = call; if (!c) return;
  if (c.id) hub.invoke("CallEnd", c.id, reason).catch(() => {});
  endCallLocal(text);
}
function onCallEnded(id, reason) {
  if (!call || call.id !== id) return;
  const map = { declined: "Звонок отклонён", busy: "Собеседник занят", offline: "Собеседник пропал из сети", "answered-elsewhere": "Ответили на другом устройстве",
    "no-answer": call.incoming ? "Пропущенный звонок" : "Нет ответа" };
  endCallLocal(map[reason] || "Звонок завершён");
}
function endCallLocal(text) {
  const c = call; if (!c) return;
  call = null;
  stopRinging(); clearInterval(c.timer); clearInterval(c.sending);
  try { c.proc?.disconnect(); } catch {}
  c.mic?.getTracks().forEach(t => t.stop()); c.cam?.getTracks().forEach(t => t.stop());
  try { c.ctx?.close(); } catch {}
  $("#localVideo").srcObject = null; $("#localVideo").classList.add("hidden");
  $("#remoteVideo").classList.add("hidden"); $("#remoteVideo").removeAttribute("src"); $("#callCenter").classList.remove("over");
  native?.keepScreenOn?.(false);
  callSession(false);
  callSay(text || "Звонок завершён");
  $("#callIncomingBtns").classList.add("hidden"); $("#callActiveBtns").classList.add("hidden");
  setTimeout(() => { if (!call) $("#call").classList.add("hidden"); }, 1400);
}

$("#audioCallBtn").onclick = () => startCall(false);
$("#videoCallBtn").onclick = () => startCall(true);
$("#cAcceptA").onclick = () => acceptCall(false);
$("#cAcceptV").onclick = () => acceptCall(true);
$("#cDecline").onclick = () => hangUp("declined", "Звонок отклонён");
$("#cEnd").onclick = () => hangUp(call?.active ? "ended" : call?.incoming ? "declined" : "ended", "Звонок завершён");
$("#cMute").onclick = () => { if (!call) return; call.muted = !call.muted; $("#cMute").textContent = call.muted ? "🔇" : "🎙"; $("#cMute").classList.toggle("off", call.muted); };
$("#cCam").onclick = () => {
  const c = call; if (!c) return;
  c.camOff = !c.camOff;
  c.cam?.getVideoTracks().forEach(t => t.enabled = !c.camOff);
  $("#localVideo").classList.toggle("hidden", c.camOff); $("#cCam").classList.toggle("off", c.camOff);
};
$("#cFlip").onclick = async () => { if (!call) return; call.facing = call.facing === "user" ? "environment" : "user"; await startCamera(); };

// ======================= КРУЖКИ =======================
let circle = null;
function circleMime() {
  if (!window.MediaRecorder) return null;
  for (const t of ["video/mp4;codecs=avc1.42E01E,mp4a.40.2", "video/mp4;codecs=avc1,mp4a", "video/mp4;codecs=avc1", "video/mp4"])
    if (MediaRecorder.isTypeSupported(t)) return t;
  return null;
}
async function openCircle() {
  if (!current || call) return;
  if (!circleMime()) return toast("Кружки на этом устройстве не записываются", IOS ? "Нужен iOS 14.3 или новее — обновите iPhone/iPad" : "Нужен Android WebView или Chrome 126+ — обновите их в Play Маркете", { err: true, ms: 7000 });
  circle = { facing: "user" };
  $("#circleRec").classList.remove("hidden");
  $("#circleGo").textContent = "●"; $("#circleTime").textContent = "Нажмите ● чтобы начать · до 60 с";
  $("#circleRing").style.strokeDashoffset = 302;
  await circleCamera();
}
async function circleCamera() {
  const c = circle; if (!c) return;
  if (typeof needPerm === "function" && !(await needPerm("camera"))) return closeCircle();
  c.stream?.getTracks().forEach(t => t.stop());
  try { native?.recordStart?.(); } catch {}
  try {
    c.stream = await navigator.mediaDevices.getUserMedia({ video: { facingMode: c.facing, width: { ideal: 480 }, height: { ideal: 480 }, aspectRatio: 1 }, audio: { echoCancellation: true, noiseSuppression: true } });
    const v = $("#circleVideo"); v.srcObject = c.stream; v.classList.toggle("mirror", c.facing === "user");
  } catch { try { native?.recordStop?.(); } catch {} closeCircle(); toast("Нет доступа к камере или микрофону", "Разрешите их для Sandi в настройках", { err: true }); }
}
function closeCircle() {
  const c = circle; circle = null;
  if (c) { clearInterval(c.timer); try { c.rec?.state === "recording" && c.rec.stop(); } catch {} c.stream?.getTracks().forEach(t => t.stop()); }
  try { native?.recordStop?.(); } catch {}
  $("#circleVideo").srcObject = null; $("#circleRec").classList.add("hidden");
}
function circleStart() {
  const c = circle; if (!c?.stream || c.rec) return;
  c.chunks = [];
  c.rec = new MediaRecorder(c.stream, { mimeType: circleMime(), videoBitsPerSecond: 900000, audioBitsPerSecond: 64000 });
  c.rec.ondataavailable = (e) => e.data.size && c.chunks.push(e.data);
  c.rec.onstop = () => c.done?.();
  c.rec.start(500);
  c.started = Date.now();
  vibrate(40);
  $("#circleGo").textContent = "➤";
  c.timer = setInterval(() => {
    const s = (Date.now() - c.started) / 1000;
    $("#circleTime").textContent = fmtSec(s) + " / 1:00";
    $("#circleRing").style.strokeDashoffset = 302 - 302 * Math.min(1, s / 60);
    if (s >= 60) circleSend();
  }, 200);
}
async function circleSend() {
  const c = circle; if (!c?.rec || c.sending) return;
  c.sending = true; clearInterval(c.timer);
  const secs = Math.max(1, Math.round((Date.now() - c.started) / 1000));
  await new Promise(res => { c.done = res; c.rec.stop(); });
  const blob = new Blob(c.chunks, { type: "video/mp4" });
  const target = current;
  closeCircle();
  if (secs < 1 || blob.size < 1000) return toast("Слишком короткий кружок", "");
  toast("Отправляем кружок…", "");
  try {
    const up = await api("/media?kind=circle", { method: "POST", body: blob, headers: { "Content-Type": "video/mp4" } });
    if (current !== target) return;
    await send(`${up.id}|${secs}`, "circle");
  } catch (e) { errToast(e); }
}
$("#circleBtn").onclick = openCircle;
$("#circleCancel").onclick = closeCircle;
$("#circleGo").onclick = () => circle?.rec ? circleSend() : circleStart();
$("#circleFlip").onclick = async () => { if (!circle || circle.rec) return; circle.facing = circle.facing === "user" ? "environment" : "user"; await circleCamera(); };

// ======================= НАБОР ГОЛОСОМ =======================
window.sandiDictation = (text) => {
  $("#dictateBtn").classList.remove("on");
  if (text == null) return toast("Голосовой ввод недоступен", "Установите или обновите приложение Google", { err: true });
  if (!text) return;
  input.value = (input.value ? input.value.replace(/\s*$/, " ") : "") + text;
  input.oninput(); input.focus();
};
$("#dictateBtn").onclick = () => {
  if (native?.dictate) { $("#dictateBtn").classList.add("on"); native.dictate(); return; }
  const SR = window.SpeechRecognition || window.webkitSpeechRecognition;
  // iPhone/iPad: если распознавание в браузере не сработает — подсказываем микрофон на клавиатуре (он работает всегда)
  const iosHint = () => { input.focus(); toast("Нажмите 🎤 на клавиатуре", "Диктовка iPhone/iPad: включается в Настройки → Основные → Клавиатура → Диктовка", { ms: 7000 }); };
  if (!SR) return IOS ? iosHint() : toast("Набор голосом здесь недоступен", "Работает в приложении Sandi для Android и в Chrome", { err: true });
  const r = new SR(); r.lang = "ru-RU"; r.interimResults = false;
  $("#dictateBtn").classList.add("on");
  let got = false;
  r.onresult = (e) => { got = true; sandiDictation(e.results[0][0].transcript); };
  r.onerror = (e) => { $("#dictateBtn").classList.remove("on"); if (IOS && !got && e.error !== "no-speech" && e.error !== "aborted") iosHint(); };
  r.onend = () => $("#dictateBtn").classList.remove("on");
  try { r.start(); } catch { $("#dictateBtn").classList.remove("on"); if (IOS) iosHint(); }
};

// ======================= УВЕДОМЛЕНИЯ (вкладка) =======================
let notifications = [];
function addNotification(key, title, text, at, avatar) {
  notifications.unshift({ key, title, text, at, avatar });
  if (notifications.length > 100) notifications.pop();
  updateNotifBadge();
}
function removeNotifications(key) { notifications = notifications.filter(n => n.key !== key); updateNotifBadge(); }
function updateNotifBadge() {
  const b = $("#notifCount");
  b.textContent = notifications.length > 99 ? "99+" : notifications.length;
  b.classList.toggle("hidden", !notifications.length);
}
$("#notifBtn").onclick = () => {
  openSheet(`<h3>Уведомления</h3>${notifications.length ? notifications.map((n, i) => `<button class="rowbtn" data-n="${i}">${avatarHtml(n.avatar, n.title, 40)}<span style="flex:1;min-width:0"><b>${esc(n.title)}</b> <small class="note">${timeOf(n.at)}</small><br><span class="note">${esc(n.text)}</span></span></button>`).join("")
    + `<button class="primary" id="nClear">Очистить</button>` : `<p class="note">Новых уведомлений нет.</p>`}`);
  fillImages($("#sheet"));
  $("#sheet").querySelectorAll("[data-n]").forEach(b => b.onclick = () => { const n = notifications[+b.dataset.n]; closeSheet(); openChat(n.key); });
  $("#nClear")?.addEventListener("click", () => { notifications = []; updateNotifBadge(); closeSheet(); });
};

// ======================= ИСТОРИИ КОНТАКТОВ =======================
$("#storiesBtn").onclick = () => {
  const people = [...chats.values()].filter(c => c.type === "user" && !c.saved)
    .sort((a, b) => (b.online - a.online) || ((parseDate(b.lastSeen || b.lastAt) || 0) - (parseDate(a.lastSeen || a.lastAt) || 0)));
  openSheet(`<h3>Истории контактов</h3><p class="note">Кто из контактов и когда был в сети</p>${people.length ? people.map(c => `<button class="rowbtn" data-k="${esc(c.key)}">${avatarHtml(c.avatar, c.title, 44, c.online)}<span style="flex:1"><b>@${esc(c.username)}</b><br><span class="note">${esc(lastSeenText(c.online, c.lastSeen))}${c.lastAt ? " · последнее сообщение " + timeOf(c.lastAt) : ""}</span></span></button>`).join("")
    : `<p class="note">Здесь появятся ваши контакты, когда вы начнёте с кем-нибудь переписку.</p>`}`);
  fillImages($("#sheet"));
  $("#sheet").querySelectorAll("[data-k]").forEach(b => b.onclick = () => { closeSheet(); openChat(b.dataset.k); });
};

// ======================= ИИ-ПОМОЩНИК =======================
function openUrl(url) { if (native?.openUrl) native.openUrl(url); else window.open(url, "_blank", "noopener"); }
$("#aiBtn").onclick = () => {
  openSheet(`<h3>✦ ИИ-помощник</h3><p class="note">Спросите что угодно — отвечу по вашей переписке. Могу и открыть свежие новости.</p>
    <div class="inline-send"><input class="field" id="aiQ" placeholder="Например: о чём мы договаривались с Катей?"><button class="round" id="aiGo">➤</button></div>
    <div class="chips"><button data-ex="о чём мы договаривались на этой неделе?">«договорённости за неделю»</button><button data-ex="найди домашка">«найди домашка»</button><button data-ex="новости за неделю">«новости за неделю»</button></div>
    <div id="aiOut"></div>`);
  const go = () => runAssistant($("#aiQ").value);
  $("#aiGo").onclick = go;
  $("#aiQ").onkeydown = (e) => { if (e.key === "Enter") go(); };
  $("#sheet").querySelectorAll("[data-ex]").forEach(b => b.onclick = () => { $("#aiQ").value = b.dataset.ex; go(); });
  setTimeout(() => $("#aiQ").focus(), 200);
};
async function runAssistant(query) {
  const q = (query || "").trim(), out = $("#aiOut"); if (!q || !out) return;
  const lower = q.toLowerCase();
  const say = (t) => `<p style="margin:12px 0 6px">${esc(t)}</p>`;
  if (lower.includes("новост") || lower.includes("news")) {
    const m = /(\d+)\s*(час|дн|ден|недел|месяц|год|лет)/.exec(lower);
    let when = "7d", label = "за неделю";
    if (m) {
      const n = +m[1], u = m[2];
      [when, label] = u === "час" ? [n + "h", `за ${n} ч`] : u === "недел" ? [n * 7 + "d", `за ${n} нед.`] : u === "месяц" ? [n * 30 + "d", `за ${n} мес.`] : (u === "год" || u === "лет") ? [n * 365 + "d", `за ${n} г.`] : [n + "d", `за ${n} дн.`];
    } else if (/сегодня|сутки|день/.test(lower)) [when, label] = ["1d", "за сутки"];
    else if (/вчера/.test(lower)) [when, label] = ["2d", "за последние два дня"];
    else if (/месяц/.test(lower)) [when, label] = ["30d", "за месяц"];
    else if (/год/.test(lower)) [when, label] = ["365d", "за год"];
    const topic = lower.replace(/(^|\s)(открой|покажи|найди|новости|новость|за|последн\S*|сегодня|вчера|сутки|день|неделю|неделя|месяц|год|про|о|об|\d+\s*\S*)(?=\s|$)/g, " ").replace(/\s+/g, " ").trim();
    openUrl("https://news.google.com/search?q=" + encodeURIComponent((topic ? topic + " " : "") + "when:" + when) + "&hl=ru&gl=RU&ceid=RU:ru");
    out.innerHTML = say(`Открываю новости ${label}${topic ? ` по теме «${topic}»` : ""}.`);
    return;
  }
  const term = q.replace(/^(найди|найти|поищи|поиск|ищи|где|покажи)\s+(мне\s+)?(сообщени\S*\s+)?(про\s+|о\s+|об\s+|со?\s+словом\s+)?/i, "").replace(/^["«]|["»]$/g, "").trim();
  if (term.length < 2) { out.innerHTML = say("Напишите, что найти. Например: «найди встреча в 18:00» или «новости за неделю»."); return; }
  // 1) ИИ-помощник: отвечает по переписке (DeepSeek на сервере)
  out.innerHTML = say("Думаю…");
  try {
    const r = await post("/ai/ask", { question: q });
    if (r && r.answer) {
      out.innerHTML = `<div class="ai-answer">${esc(r.answer).replace(/\n/g, "<br>")}</div><p class="note">Ответ ИИ · ${r.tokens} токенов</p>`;
      return;
    }
  } catch (e) {
    if (e.status === 429 || e.status === 401) { out.innerHTML = say(e.message); return; }
    // остальные ошибки — тихо переходим к поиску по сообщениям
  }
  const t0 = performance.now();
  let found;
  try { found = await api("/messages/search?q=" + encodeURIComponent(term)); } catch (e) { out.innerHTML = say(e.message); return; }
  out.innerHTML = say(found.length ? `Найдено сообщений: ${found.length} (за ${Math.max(1, Math.round(performance.now() - t0))} мс). Нажмите, чтобы открыть чат:` : `По запросу «${term}» ничего не найдено.`)
    + found.map(m => { const mine = m.from.toLowerCase() === me.username.toLowerCase(), p = mine ? m.to : m.from;
      return `<button class="rowbtn" data-k="${esc(p)}"><span style="flex:1;min-width:0"><b>@${esc(p)}</b> <small class="note">${timeOf(m.sentAt)} ${hm(m.sentAt)}</small><br><span class="note">${mine ? "Вы: " : ""}${esc(m.text)}</span></span></button>`; }).join("");
  out.querySelectorAll("[data-k]").forEach(b => b.onclick = () => { closeSheet(); openChat(b.dataset.k); });
}

// ======================= ПЕРЕСЫЛКА, ИЗМЕНЕНИЕ ПОСТА =======================
function forwardMessage(m) {
  const src = current;
  const targets = sortedChats().filter(c => c.key !== src.key && (c.type !== "channel" || c.role === "owner" || c.role === "admin"));
  openSheet(`<h3>Переслать</h3>${targets.length ? targets.map(c => `<button class="rowbtn" data-k="${esc(c.key)}">${avatarHtml(c.avatar, c.title, 40)}<span style="flex:1">${esc(c.title)}</span></button>`).join("") : `<p class="note">Пока некуда пересылать: начните переписку с кем-нибудь.</p>`}`);
  fillImages($("#sheet"));
  $("#sheet").querySelectorAll("[data-k]").forEach(b => b.onclick = async () => {
    const t = chats.get(b.dataset.k);
    const from = src.type === "channel" ? `↪ Из канала «${src.title}»` : `↪ Переслано от @${m.from}`;
    const text = m.kind === "sticker" ? m.text : `${from}:\n${m.text}`.slice(0, 4000);
    try {
      if (t.type === "channel") await post(`/channels/${t.id}/posts`, { text, kind: m.kind });
      else if (t.type === "group") await post(`/groups/${t.id}/messages`, { text, kind: m.kind });
      else await post("/messages", { to: t.username, text, kind: m.kind });
      closeSheet(); toast("Переслано", t.title); reloadChatsSoon();
    } catch (e) { errToast(e); }
  });
}
function editPost(m) {
  openSheet(`<h3>Изменить пост</h3><textarea class="field" id="epText" rows="6" style="resize:vertical">${esc(m.text)}</textarea><button class="primary" id="epOk">Сохранить</button><div class="msg" id="epMsg"></div>`);
  $("#epOk").onclick = async () => {
    try { await post(`/channels/${current.id}/posts/${m.id}/edit`, { text: $("#epText").value.trim(), kind: "text" }); closeSheet(); }
    catch (e) { $("#epMsg").textContent = e.message; }
  };
}

// ======================= ФОТО НА АВАТАРКУ =======================
async function uploadAvatarPhoto(file) {
  try {
    const img = await createImageBitmap(file);
    const s = Math.min(img.width, img.height), cv = document.createElement("canvas");
    cv.width = cv.height = 256;
    cv.getContext("2d").drawImage(img, (img.width - s) / 2, (img.height - s) / 2, s, s, 0, 0, 256, 256);
    const blob = await new Promise(r => cv.toBlob(r, "image/jpeg", 0.88));
    const up = await api("/media?kind=avatar", { method: "POST", body: blob });
    const avatar = "img:" + up.id;
    await post("/me/avatar", { avatar });
    me.avatar = avatar;
    $("#meBtn").innerHTML = avatarHtml(me.avatar, me.username, 40); fillImages($("#meBtn"));
    closeSheet(); toast("Фото поставлено на аватарку");
  } catch (e) { errToast(e.message ? e : new Error("Не удалось загрузить фото")); }
}

// назад на Android: сначала закрываем звонок/кружок
window.addEventListener("popstate", () => { if (circle) closeCircle(); }, true);

// ======================= УВЕДОМЛЕНИЯ, КОГДА SANDI ЗАКРЫТ (iPhone/iPad, браузеры) =======================
// Сервер шлёт Web Push через службу Apple/Google, а sw.js показывает уведомление — даже если Sandi закрыт.
// В приложении для Android вместо этого работает своя фоновая служба.
const pushSupported = () => !native && "serviceWorker" in navigator && "PushManager" in window && "Notification" in window;
function b64urlBytes(s) {
  s = s.replace(/-/g, "+").replace(/_/g, "/");
  return Uint8Array.from(atob(s + "===".slice((s.length + 3) % 4)), c => c.charCodeAt(0));
}
async function pushSubscribe() {
  const reg = await navigator.serviceWorker.ready;
  const key = b64urlBytes(String(await api("/push/key")).trim());
  let sub = await reg.pushManager.getSubscription();
  // подписка от другого ключа сервера — оформляем заново
  if (sub?.options?.applicationServerKey) {
    const old = new Uint8Array(sub.options.applicationServerKey);
    if (old.length !== key.length || old.some((b, i) => b !== key[i])) { await sub.unsubscribe(); sub = null; }
  }
  if (!sub) sub = await reg.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key });
  const j = sub.toJSON();
  await post("/push/subscribe", { endpoint: j.endpoint, p256dh: j.keys.p256dh, auth: j.keys.auth });
}
async function enablePush() {
  if (!pushSupported()) return toast("Уведомления в этом браузере недоступны", "Обновите браузер или установите Sandi для Windows или Android", { err: true, ms: 7000 });
  const p = await Notification.requestPermission(); // спросить можно только по нажатию — поэтому сразу здесь
  if (p !== "granted") return toast("Уведомления запрещены", IOS ? "Включите их: Настройки → Уведомления → Sandi" : "Разрешите их в настройках браузера для этого сайта", { err: true, ms: 8000 });
  store.set("notif", "1");
  try { await pushSubscribe(); toast("Уведомления включены", "Сообщения будут приходить, даже когда Sandi закрыт"); }
  catch (e) { toast("Не удалось включить уведомления", String(e?.message || e), { err: true }); }
}
async function pushOff() {
  if (!pushSupported()) return;
  try {
    const sub = await (await navigator.serviceWorker.getRegistration())?.pushManager.getSubscription();
    if (sub) { await post("/push/unsubscribe", { endpoint: sub.endpoint }).catch(() => {}); await sub.unsubscribe(); }
  } catch {}
}
// после входа: если разрешение уже есть — тихо обновляем подписку, иначе один раз предлагаем включить
function setupPush() {
  if (store.get("notif") === "0") return;
  if (!pushSupported()) return;
  if (Notification.permission === "granted") return pushSubscribe().catch(() => {});
  if (Notification.permission === "denied" || store.get("pushAsked")) return;
  store.set("pushAsked", "1");
  openSheet(`<div class="perm">
    <div class="perm-ico">🔔</div>
    <h3>Не пропускайте сообщения</h3>
    <p class="note">Sandi предупредит, когда вам пишут или звонят.</p>
    <div class="perm-list">
      <div><b>Зачем</b><span>Узнавать о новых сообщениях и звонках.</span></div>
      <div><b>Когда</b><span>Когда вам пишут, а Sandi свёрнут или закрыт.</span></div>
      <div><b>Где</b><span>На экране блокировки и в центре уведомлений.</span></div>
    </div>
    <button class="primary" id="pushYes">Разрешить</button>
    <button class="rowbtn" id="pushNo" style="justify-content:center;margin-top:6px">Не сейчас</button>
  </div>`);
  $("#pushYes").onclick = () => { closeSheet(); enablePush(); };
  $("#pushNo").onclick = closeSheet;
}
