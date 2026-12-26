/* Sandi 2.6 — 2D-скины подарков для web/Android (WebView).
   Классические скрипты: глобал window.GiftSkin.
   GiftSkin.image(giftId, skinId, backdropId?, size?) → URL (classic) или dataURL (остальные 13 скинов).
   Каждый скин — это canvas-обработка базового PNG (gifts/<id>.png):
     градиентная карта (duotone) по яркости, hue/sat/contrast, блик, свечение по альфе,
     узор (rays/grid/dots/shards/petals/stars/aurora/embers/sparkle/glow) и уникальный per-gift seed
     (сдвиг оттенка, фаза узора, интенсивность, смешение). Один скин на разных подарках выглядит по-разному,
     но остаётся узнаваемым.
   DOM: GiftSkin.enhance(root) + MutationObserver подменяют src у .gcard-img, .gmini, .gd-art img,
   .gview-fb-img и img[data-gift-skin]; classic = исходный PNG. */
(function (g) {
  "use strict";

  var VERSION = "1.0.0";
  var BASE_DIR = "gifts/";
  var DEFAULT_SIZE = 256;
  var MAX_CACHE = 260;

  /* ---------- палитры скинов (согласованы с SKINS в gifts-data.js и applySkin в gifts-kit.js) ---------- */
  var LOOKS = {
    gold:      { dark: "#5a2b00", mid: "#F6C453", light: "#FFF4CC", glow: "#FFD27A", pattern: "rays",    mix: 0.84, sat: 1.12, contrast: 1.14, gamma: 0.92, glowAmt: 0.85 },
    neon:      { dark: "#070b18", mid: "#22D3EE", light: "#F472B6", glow: "#22D3EE", pattern: "grid",    mix: 0.80, sat: 1.24, contrast: 1.18, gamma: 1.32, glowAmt: 1.00 },
    ice:       { dark: "#164a8a", mid: "#BAE6FD", light: "#FFFFFF", glow: "#9FE3FF", pattern: "shards",  mix: 0.82, sat: 1.06, contrast: 1.12, gamma: 0.94, glowAmt: 0.88 },
    candy:     { dark: "#7c1436", mid: "#FDA4AF", light: "#FDE047", glow: "#FFB4D1", pattern: "dots",    mix: 0.78, sat: 1.20, contrast: 1.08, gamma: 0.98, glowAmt: 0.78 },
    chrome:    { dark: "#26303f", mid: "#CBD5E1", light: "#FFFFFF", glow: "#E2E8F0", pattern: "rays",    mix: 0.86, sat: 0.42, contrast: 1.22, gamma: 0.95, glowAmt: 0.72 },
    sakura:    { dark: "#7a1e45", mid: "#FBCFE8", light: "#FFF1F7", glow: "#FF9EC4", pattern: "petals",  mix: 0.78, sat: 1.16, contrast: 1.06, gamma: 1.02, glowAmt: 0.76 },
    obsidian:  { dark: "#05040c", mid: "#2a2145", light: "#A78BFA", glow: "#8B5CF6", pattern: "stars",   mix: 0.85, sat: 1.08, contrast: 1.20, gamma: 1.38, glowAmt: 1.05 },
    toxic:     { dark: "#0c3318", mid: "#A3E635", light: "#F0FFB8", glow: "#A3E635", pattern: "grid",    mix: 0.82, sat: 1.22, contrast: 1.16, gamma: 1.14, glowAmt: 0.96 },
    cosmic:    { dark: "#08061c", mid: "#4C2FD6", light: "#C4B5FD", glow: "#8B5CF6", pattern: "galaxy",  mix: 0.83, sat: 1.18, contrast: 1.18, gamma: 1.26, glowAmt: 1.02 },
    flame:     { dark: "#3d0d04", mid: "#F97316", light: "#FFE08A", glow: "#FF7A1A", pattern: "embers",  mix: 0.83, sat: 1.20, contrast: 1.16, gamma: 1.06, glowAmt: 1.00 },
    rainbow:   { dark: "#3b1d5e", mid: "#F472B6", light: "#7DD3FC", glow: "#FF7AD9", pattern: "aurora",  mix: 0.78, sat: 1.10, contrast: 1.10, gamma: 1.00, glowAmt: 0.92, rainbow: true },
    aurora:    { dark: "#062f3c", mid: "#2DD4BF", light: "#E9D5FF", glow: "#38E8D0", pattern: "aurora",  mix: 0.80, sat: 1.18, contrast: 1.10, gamma: 1.04, glowAmt: 0.94 },
    celestial: { dark: "#5a3203", mid: "#FDE68A", light: "#FFFBE8", glow: "#FFF1B8", pattern: "sparkle", mix: 0.84, sat: 1.06, contrast: 1.12, gamma: 0.90, glowAmt: 0.96 }
  };

  /* ---------- утилиты ---------- */
  function clamp(v, a, b) { return v < a ? a : v > b ? b : v; }
  function lerp(a, b, t) { return a + (b - a) * t; }
  function smooth(t) { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); }
  function hashStr(s) {
    s = String(s == null ? "" : s);
    var h = 2166136261 >>> 0;
    for (var i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul ? Math.imul(h, 16777619) : (h * 16777619); }
    return h >>> 0;
  }
  function rngOf(seed) {
    var a = (seed >>> 0) || 1;
    return function () {
      a = (a + 0x6D2B79F5) >>> 0;
      var t = a;
      t = Math.imul ? Math.imul(t ^ (t >>> 15), t | 1) : (t ^ (t >>> 15)) | 1;
      t ^= t + (Math.imul ? Math.imul(t ^ (t >>> 7), t | 61) : (t ^ (t >>> 7)) * 61);
      return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
  }
  function hexToRgb(hex) {
    if (Array.isArray(hex)) return hex;
    var h = String(hex == null ? "" : hex).trim();
    if (h.charAt(0) === "#") h = h.slice(1);
    if (h.length === 3) h = h.charAt(0) + h.charAt(0) + h.charAt(1) + h.charAt(1) + h.charAt(2) + h.charAt(2);
    if (h.length < 6 || /[^0-9a-f]/i.test(h)) return [148, 163, 184];
    return [parseInt(h.slice(0, 2), 16), parseInt(h.slice(2, 4), 16), parseInt(h.slice(4, 6), 16)];
  }
  function rgbToHsl(r, gg, b) {
    r /= 255; gg /= 255; b /= 255;
    var mx = Math.max(r, gg, b), mn = Math.min(r, gg, b), l = (mx + mn) / 2, h = 0, s = 0;
    if (mx !== mn) {
      var d = mx - mn;
      s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn);
      if (mx === r) h = (gg - b) / d + (gg < b ? 6 : 0);
      else if (mx === gg) h = (b - r) / d + 2;
      else h = (r - gg) / d + 4;
      h /= 6;
    }
    return [h, s, l];
  }
  function hslToRgb(h, s, l) {
    h = ((h % 1) + 1) % 1;
    if (s <= 0) { var v = Math.round(l * 255); return [v, v, v]; }
    var q = l < 0.5 ? l * (1 + s) : l + s - l * s;
    var p = 2 * l - q;
    function hue(t) {
      t = ((t % 1) + 1) % 1;
      if (t < 1 / 6) return p + (q - p) * 6 * t;
      if (t < 1 / 2) return q;
      if (t < 2 / 3) return p + (q - p) * (2 / 3 - t) * 6;
      return p;
    }
    return [Math.round(hue(h + 1 / 3) * 255), Math.round(hue(h) * 255), Math.round(hue(h - 1 / 3) * 255)];
  }
  function adjustColor(rgb, hueDeg, satMul, lightAdd, satAdd) {
    var hsl = rgbToHsl(rgb[0], rgb[1], rgb[2]);
    hsl[0] = (hsl[0] + (hueDeg || 0) / 360 + 1) % 1;
    hsl[1] = clamp(hsl[1] * (satMul == null ? 1 : satMul) + (satAdd || 0), 0, 1);
    hsl[2] = clamp(hsl[2] + (lightAdd || 0), 0, 1);
    return hslToRgb(hsl[0], hsl[1], hsl[2]);
  }
  function rgba(rgb, a) {
    if (typeof rgb === "string") rgb = hexToRgb(rgb);
    return "rgba(" + Math.round(rgb[0]) + "," + Math.round(rgb[1]) + "," + Math.round(rgb[2]) + "," + clamp(a, 0, 1).toFixed(3) + ")";
  }
  function normId(id) {
    if (id && typeof id === "object") id = id.giftId || id.id || id.model || "";
    return String(id == null ? "" : id).trim().toLowerCase().replace(/[^a-z0-9_-]/g, "");
  }
  function normSkin(id) {
    if (id && typeof id === "object") id = id.id || id.skinId || "";
    id = String(id == null ? "" : id).trim().toLowerCase();
    return id || "classic";
  }
  function skinDef(skinId) {
    var S = g.SANDI_GIFTS || {};
    var list = S.SKINS || [];
    for (var i = 0; i < list.length; i++) if (list[i] && list[i].id === skinId) return list[i];
    return null;
  }
  function baseUrl(id) { return BASE_DIR + encodeURIComponent(id) + ".png"; }
  function hasDom() { return typeof document !== "undefined" && !!document.createElement; }
  function bucket(size) {
    size = +size || 0;
    if (!size) return DEFAULT_SIZE;
    if (size <= 48) return 96;
    if (size <= 96) return 128;
    if (size <= 160) return 192;
    if (size <= 220) return 256;
    if (size <= 320) return 320;
    return 448;
  }

  /* ---------- look на конкретный подарок: seed из giftId + скин + фон ---------- */
  function lookFor(giftId, skinId, backdropId) {
    var def = skinDef(skinId) || {};
    var base = LOOKS[skinId];
    if (!base) {
      // Неизвестный скин — выводим палитру из from/to (как fallback в gifts-kit).
      var from = hexToRgb(def.from || "#C4B5FD"), to = hexToRgb(def.to || "#7C3AED");
      base = {
        dark: adjustColor(to, 0, 0.75, -0.28), mid: adjustColor(from, 0, 0.9, -0.04), light: adjustColor(from, 0, 0.7, 0.26),
        glow: def.from || "#C4B5FD", pattern: def.pattern || "glow", mix: 0.82, sat: 1.1, contrast: 1.12, gamma: 1.0, glowAmt: 0.85
      };
    }
    var seed = hashStr(giftId + "|" + skinId + "|" + (backdropId || "classic"));
    var rnd = rngOf(seed);
    var spread = base.rainbow ? 0 : 9;
    var hueShift = (rnd() * 2 - 1) * spread;
    var look = {
      id: skinId, rainbow: !!base.rainbow,
      dark: base.dark, mid: base.mid, light: base.light, glow: base.glow, pattern: base.pattern,
      mix: clamp(base.mix + (rnd() * 2 - 1) * 0.06, 0.62, 0.93),
      sat: base.sat, contrast: base.contrast, gamma: base.gamma, glowAmt: base.glowAmt,
      hueShift: hueShift,
      hueBase: rnd() * 360,
      phase: rnd() * Math.PI * 2,
      intensity: 0.82 + rnd() * 0.36,
      sheenX: 0.16 + rnd() * 0.42,
      sheenAngle: (rnd() * 2 - 1) * 12,
      seed: seed
    };
    // Фон (если известен) слегка подмешивается в свечение/узор — подарок лучше дружит с карточкой.
    var bd = backdropId && backdropId !== "classic" && backdropId !== "showcase";
    if (bd) {
      var S = g.SANDI_GIFTS || {};
      var list = S.BACKDROPS || [], b = null;
      for (var i = 0; i < list.length; i++) if (list[i] && list[i].id === backdropId) { b = list[i]; break; }
      if (b) {
        var b1 = hexToRgb(b.from), b2 = hexToRgb(b.to);
        var gl = hexToRgb(base.glow);
        var mixc = [Math.round(lerp(gl[0], b2[0], 0.35)), Math.round(lerp(gl[1], b2[1], 0.35)), Math.round(lerp(gl[2], b2[2], 0.35))];
        look.glow = "rgb(" + mixc.join(",") + ")";
        look.hueShift += (hashStr(backdropId) % 13) - 6;
        if (base.pattern === "glow" && b.pattern) look.pattern = b.pattern;
        look.sheenX = clamp(look.sheenX + (b1[0] > b2[0] ? 0.05 : -0.05), 0.12, 0.62);
      }
    }
    return look;
  }

  function buildLut(look) {
    function prep(hex, add) {
      var c = hexToRgb(hex);
      return adjustColor(c, look.hueShift, look.sat, add || 0, 0);
    }
    var dark = prep(look.dark, 0), mid = prep(look.mid, 0), light = prep(look.light, 0.04);
    var lut = new Uint8Array(768);
    for (var i = 0; i < 256; i++) {
      var t = i / 255, c;
      if (t < 0.5) {
        var u = smooth(t * 2);
        c = [lerp(dark[0], mid[0], u), lerp(dark[1], mid[1], u), lerp(dark[2], mid[2], u)];
      } else {
        var v = smooth((t - 0.5) * 2);
        c = [lerp(mid[0], light[0], v), lerp(mid[1], light[1], v), lerp(mid[2], light[2], v)];
      }
      lut[i * 3] = clamp(Math.round(c[0]), 0, 255);
      lut[i * 3 + 1] = clamp(Math.round(c[1]), 0, 255);
      lut[i * 3 + 2] = clamp(Math.round(c[2]), 0, 255);
    }
    return lut;
  }

  /* ---------- узоры (рисуются поверх tint-слоя с source-atop → только по альфе подарка) ---------- */
  function drawPattern(ctx, out, look, rnd) {
    var S = out, light = hexToRgb(look.light), glow = hexToRgb(look.glow), mid = hexToRgb(look.mid);
    var I = look.intensity, phase = look.phase;
    var pat = look.pattern || "glow";
    var i, x, y, r, a, n, ang, len, c;
    ctx.save();
    ctx.lineCap = "round";

    function radial(x, y, rad, col, alpha) {
      var rg = ctx.createRadialGradient(x, y, 0, x, y, rad);
      rg.addColorStop(0, rgba(col, alpha));
      rg.addColorStop(0.55, rgba(col, alpha * 0.45));
      rg.addColorStop(1, rgba(col, 0));
      ctx.fillStyle = rg;
      ctx.fillRect(x - rad, y - rad, rad * 2, rad * 2);
    }
    function spark(x, y, rad, col, alpha) {
      ctx.strokeStyle = rgba(col, alpha);
      ctx.lineWidth = Math.max(1, rad * 0.28);
      ctx.beginPath();
      ctx.moveTo(x - rad, y); ctx.lineTo(x + rad, y);
      ctx.moveTo(x, y - rad); ctx.lineTo(x, y + rad);
      ctx.stroke();
      ctx.fillStyle = rgba(col, alpha);
      ctx.beginPath(); ctx.arc(x, y, Math.max(1, rad * 0.3), 0, Math.PI * 2); ctx.fill();
    }

    if (pat === "rays") {
      var cx = S * (0.44 + (rnd() - 0.5) * 0.18), cy = S * (0.38 + (rnd() - 0.5) * 0.16);
      radial(cx, cy, S * 0.78, glow, 0.34 * I);
      n = 18 + Math.floor(rnd() * 10);
      for (i = 0; i < n; i++) {
        ang = phase + i * Math.PI * 2 / n + (rnd() - 0.5) * 0.12;
        len = S * (0.62 + rnd() * 0.25);
        a = (0.10 + rnd() * 0.20) * I;
        ctx.strokeStyle = rgba(i % 3 === 0 ? light : glow, a);
        ctx.lineWidth = Math.max(1, S * (0.008 + rnd() * 0.016));
        ctx.beginPath();
        ctx.moveTo(cx + Math.cos(ang) * S * 0.10, cy + Math.sin(ang) * S * 0.10);
        ctx.lineTo(cx + Math.cos(ang) * len, cy + Math.sin(ang) * len);
        ctx.stroke();
      }
    } else if (pat === "grid") {
      radial(S * 0.5, S * 0.44, S * 0.7, glow, 0.30 * I);
      n = 6 + Math.floor(rnd() * 3);
      for (i = -n; i <= n; i++) {
        a = (0.10 + rnd() * 0.10) * I;
        ctx.strokeStyle = rgba(i % 2 === 0 ? glow : light, a);
        ctx.lineWidth = Math.max(1, S * (0.006 + rnd() * 0.008));
        var off = S * 0.5 + i * S / n + Math.sin(phase + i * 0.7) * S * 0.02;
        ctx.beginPath(); ctx.moveTo(off, 0); ctx.lineTo(off + S * 0.06, S); ctx.stroke();
        ctx.beginPath(); ctx.moveTo(0, off); ctx.lineTo(S, off + S * 0.06); ctx.stroke();
      }
      for (i = 0; i < 8; i++) radial(S * rnd(), S * rnd(), S * 0.16, glow, 0.22 * I);
    } else if (pat === "dots") {
      radial(S * 0.5, S * 0.42, S * 0.66, glow, 0.26 * I);
      n = 28 + Math.floor(rnd() * 16);
      for (i = 0; i < n; i++) {
        x = rnd() * S; y = rnd() * S; r = S * (0.010 + rnd() * 0.036);
        c = rnd() < 0.5 ? light : mid;
        ctx.fillStyle = rgba(c, (0.18 + rnd() * 0.34) * I);
        ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
        if (rnd() < 0.3) {
          ctx.strokeStyle = rgba(light, 0.28 * I); ctx.lineWidth = Math.max(1, S * 0.006);
          ctx.beginPath(); ctx.arc(x, y, r * 2.1, 0, Math.PI * 2); ctx.stroke();
        }
      }
    } else if (pat === "shards") {
      radial(S * 0.5, S * 0.4, S * 0.72, glow, 0.32 * I);
      n = 20 + Math.floor(rnd() * 10);
      for (i = 0; i < n; i++) {
        x = rnd() * S; y = rnd() * S;
        var s = S * (0.035 + rnd() * 0.075);
        ang = rnd() * Math.PI * 2;
        c = rnd() < 0.55 ? light : glow;
        ctx.fillStyle = rgba(c, (0.12 + rnd() * 0.24) * I);
        ctx.beginPath();
        ctx.moveTo(x + Math.cos(ang) * s, y + Math.sin(ang) * s);
        ctx.lineTo(x + Math.cos(ang + 2.3) * s * 0.68, y + Math.sin(ang + 2.3) * s * 0.68);
        ctx.lineTo(x + Math.cos(ang + 4.1) * s * 0.86, y + Math.sin(ang + 4.1) * s * 0.86);
        ctx.closePath(); ctx.fill();
      }
      for (i = 0; i < 9; i++) {
        x = rnd() * S; y = rnd() * S;
        ctx.strokeStyle = rgba(light, 0.22 * I); ctx.lineWidth = Math.max(1, S * 0.007);
        ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + S * 0.07, y - S * 0.06); ctx.stroke();
      }
    } else if (pat === "petals") {
      radial(S * 0.5, S * 0.42, S * 0.7, glow, 0.30 * I);
      n = 12 + Math.floor(rnd() * 8);
      for (i = 0; i < n; i++) {
        x = rnd() * S; y = rnd() * S; r = S * (0.035 + rnd() * 0.045);
        ang = rnd() * Math.PI * 2;
        ctx.save();
        ctx.translate(x, y); ctx.rotate(ang);
        ctx.fillStyle = rgba(rnd() < 0.5 ? light : mid, (0.22 + rnd() * 0.28) * I);
        ctx.beginPath();
        ctx.moveTo(-r, 0);
        ctx.bezierCurveTo(-r * 0.3, -r * 0.9, r * 0.8, -r * 0.55, r, 0);
        ctx.bezierCurveTo(r * 0.7, r * 0.65, -r * 0.2, r * 0.7, -r, 0);
        ctx.fill();
        ctx.restore();
      }
      for (i = 0; i < 18; i++) {
        ctx.fillStyle = rgba(light, (0.25 + rnd() * 0.3) * I);
        ctx.beginPath(); ctx.arc(rnd() * S, rnd() * S, S * (0.006 + rnd() * 0.01), 0, Math.PI * 2); ctx.fill();
      }
    } else if (pat === "stars") {
      radial(S * 0.5, S * 0.42, S * 0.74, glow, 0.34 * I);
      n = 46 + Math.floor(rnd() * 20);
      for (i = 0; i < n; i++) {
        x = rnd() * S; y = rnd() * S;
        r = S * (0.005 + rnd() * 0.013);
        ctx.fillStyle = rgba(rnd() < 0.6 ? light : "#FFFFFF", (0.35 + rnd() * 0.5) * I);
        ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
      }
      for (i = 0; i < 10; i++) spark(rnd() * S, rnd() * S, S * (0.018 + rnd() * 0.03), light, (0.40 + rnd() * 0.35) * I);
    } else if (pat === "aurora") {
      for (i = 0; i < 4; i++) {
        var y0 = S * (0.18 + i * 0.16 + rnd() * 0.06);
        var gcol = i % 2 === 0 ? glow : mid;
        var lg = ctx.createLinearGradient(0, y0 - S * 0.12, S, y0 + S * 0.12);
        lg.addColorStop(0, rgba(gcol, 0));
        lg.addColorStop(0.3, rgba(gcol, 0.30 * I));
        lg.addColorStop(0.65, rgba(light, 0.26 * I));
        lg.addColorStop(1, rgba(gcol, 0));
        ctx.strokeStyle = lg;
        ctx.lineWidth = S * (0.07 + rnd() * 0.05);
        ctx.beginPath();
        for (var k = 0; k <= 14; k++) {
          var px = k * S / 14;
          var py = y0 + Math.sin(px / S * Math.PI * 2.4 + phase + i * 1.3) * S * 0.09;
          if (k === 0) ctx.moveTo(px, py); else ctx.lineTo(px, py);
        }
        ctx.stroke();
      }
      radial(S * 0.5, S * 0.38, S * 0.72, glow, 0.26 * I);
      for (i = 0; i < 24; i++) {
        ctx.fillStyle = rgba(light, (0.3 + rnd() * 0.45) * I);
        ctx.beginPath(); ctx.arc(rnd() * S, rnd() * S, S * (0.004 + rnd() * 0.009), 0, Math.PI * 2); ctx.fill();
      }
    } else if (pat === "embers") {
      radial(S * 0.5, S * 0.82, S * 0.7, glow, 0.38 * I);
      radial(S * 0.5, S * 0.38, S * 0.62, glow, 0.22 * I);
      n = 38 + Math.floor(rnd() * 16);
      for (i = 0; i < n; i++) {
        x = rnd() * S; y = S * (0.15 + rnd() * 0.85);
        r = S * (0.006 + rnd() * 0.016);
        radial(x, y, r * 5.5, glow, 0.20 * I);
        ctx.fillStyle = rgba(rnd() < 0.45 ? light : glow, (0.55 + rnd() * 0.4) * I);
        ctx.beginPath(); ctx.arc(x, y, r, 0, Math.PI * 2); ctx.fill();
        if (rnd() < 0.35) {
          ctx.strokeStyle = rgba(light, 0.32 * I); ctx.lineWidth = Math.max(1, S * 0.005);
          ctx.beginPath(); ctx.moveTo(x, y); ctx.lineTo(x + (rnd() - 0.5) * S * 0.02, y - S * (0.03 + rnd() * 0.05)); ctx.stroke();
        }
      }
    } else if (pat === "sparkle") {
      radial(S * 0.5, S * 0.42, S * 0.72, glow, 0.36 * I);
      for (i = 0; i < 16; i++) spark(rnd() * S, rnd() * S, S * (0.02 + rnd() * 0.045), rnd() < 0.5 ? light : "#FFFFFF", (0.45 + rnd() * 0.4) * I);
      for (i = 0; i < 34; i++) {
        ctx.fillStyle = rgba(light, (0.28 + rnd() * 0.42) * I);
        ctx.beginPath(); ctx.arc(rnd() * S, rnd() * S, S * (0.004 + rnd() * 0.009), 0, Math.PI * 2); ctx.fill();
      }
    } else if (pat === "galaxy") {
      radial(S * 0.62, S * 0.38, S * 0.62, glow, 0.32 * I);
      radial(S * 0.28, S * 0.58, S * 0.48, mid, 0.26 * I);
      radial(S * 0.74, S * 0.74, S * 0.46, "#EC4899", 0.18 * I);
      for (i = 0; i < 90; i++) {
        ctx.fillStyle = rgba(rnd() < 0.7 ? "#FFFFFF" : light, (0.25 + rnd() * 0.55) * I);
        ctx.beginPath(); ctx.arc(rnd() * S, rnd() * S, S * (0.003 + rnd() * 0.009), 0, Math.PI * 2); ctx.fill();
      }
      for (i = 0; i < 8; i++) spark(rnd() * S, rnd() * S, S * (0.02 + rnd() * 0.03), "#FFFFFF", (0.5 + rnd() * 0.35) * I);
    } else {
      radial(S * 0.5, S * 0.4, S * 0.72, glow, 0.34 * I);
      for (i = 0; i < 14; i++) radial(rnd() * S, rnd() * S, S * 0.16, mid, 0.16 * I);
    }

    // диагональный блик (по альфе подарка)
    ctx.save();
    ctx.translate(S * look.sheenX, S * 0.5);
    ctx.rotate(look.sheenAngle * Math.PI / 180);
    var sg = ctx.createLinearGradient(-S * 0.26, 0, S * 0.26, 0);
    sg.addColorStop(0, "rgba(255,255,255,0)");
    sg.addColorStop(0.42, rgba("#FFFFFF", 0.26 * I));
    sg.addColorStop(0.5, rgba("#FFFFFF", 0.40 * I));
    sg.addColorStop(0.58, rgba("#FFFFFF", 0.24 * I));
    sg.addColorStop(1, "rgba(255,255,255,0)");
    ctx.fillStyle = sg;
    ctx.fillRect(-S * 0.27, -S * 1.2, S * 0.54, S * 2.4);
    ctx.restore();

    // точечная пыль/искры поверх (совсем чуть-чуть)
    for (i = 0; i < 10; i++) {
      ctx.fillStyle = rgba("#FFFFFF", (0.22 + rnd() * 0.35) * I);
      ctx.beginPath(); ctx.arc(rnd() * S, rnd() * S, S * (0.004 + rnd() * 0.007), 0, Math.PI * 2); ctx.fill();
    }
    ctx.restore();
  }

  /* ---------- рендер ---------- */
  function makeCanvas(w, h) {
    var c = document.createElement("canvas");
    c.width = w; c.height = h || w;
    return c;
  }

  function renderSprite(giftId, skinId, backdropId, out, img) {
    var look = lookFor(giftId, skinId, backdropId);
    var tint = makeCanvas(out, out);
    var tctx = tint.getContext("2d", { willReadFrequently: true });
    // 1) базовый PNG → пиксели
    tctx.clearRect(0, 0, out, out);
    tctx.drawImage(img, 0, 0, out, out);
    var imageData = tctx.getImageData(0, 0, out, out);
    var data = imageData.data;

    // 2) duotone / hue / sat / contrast + per-gift смешение (α сохраняем)
    var lut = look.rainbow ? null : buildLut(look);
    var total = out * out;
    for (var i = 0; i < total; i++) {
      var p = i * 4;
      var a = data[p + 3];
      if (!a) { data[p] = 0; data[p + 1] = 0; data[p + 2] = 0; continue; }
      var r = data[p], gg = data[p + 1], b = data[p + 2];
      var lum = (0.2126 * r + 0.7152 * gg + 0.0722 * b) / 255;
      var t = clamp((lum - 0.5) * look.contrast + 0.5, 0, 1);
      t = Math.pow(t, look.gamma);
      var mr, mg, mb;
      if (look.rainbow) {
        var px = i % out, py = (i / out) | 0;
        var hue = ((look.hueBase + (px / out) * 170 + (py / out) * 60 + t * 110) % 360) / 360;
        var rgb = hslToRgb(hue, 0.82, 0.28 + t * 0.46);
        mr = rgb[0]; mg = rgb[1]; mb = rgb[2];
      } else {
        var li = Math.round(t * 255) * 3;
        mr = lut[li]; mg = lut[li + 1]; mb = lut[li + 2];
      }
      var inv = 1 - look.mix;
      data[p] = clamp(Math.round(r * inv + mr * look.mix), 0, 255);
      data[p + 1] = clamp(Math.round(gg * inv + mg * look.mix), 0, 255);
      data[p + 2] = clamp(Math.round(b * inv + mb * look.mix), 0, 255);
    }
    tctx.putImageData(imageData, 0, 0);

    // 3) узор + блик только по альфе подарка
    var rnd = rngOf(look.seed ^ 0x9E3779B9);
    tctx.save();
    tctx.globalCompositeOperation = "source-atop";
    drawPattern(tctx, out, look, rnd);
    tctx.restore();

    // 4) финал: свечение по силуэту + tint-слой
    var finalC = makeCanvas(out, out);
    var fctx = finalC.getContext("2d");
    fctx.clearRect(0, 0, out, out);
    fctx.save();
    fctx.shadowColor = rgba(look.glow, 0.9);
    fctx.shadowBlur = Math.max(4, out * 0.07 * (look.glowAmt || 1));
    fctx.drawImage(img, 0, 0, out, out);
    fctx.restore();
    fctx.drawImage(tint, 0, 0);
    return finalC;
  }

  /* ---------- кэш результата и базовых PNG ---------- */
  var cache = new Map();       // key → dataURL
  var failed = new Set();      // key → base fallback
  var pending = new Map();     // key → [cb]
  var baseCache = new Map();   // id → { state: 0/1/2, img, cbs: [] }
  var renderCount = 0;

  function cacheKey(id, skin, bd, out) { return id + "|" + skin + "|" + (bd || "classic") + "|" + out; }

  function loadBase(id, cb) {
    var rec = baseCache.get(id);
    if (rec && rec.state === 1) { cb(null, rec.img); return; }
    if (rec && rec.state === 2) { cb(new Error("base image failed")); return; }
    if (rec && rec.state === 0) { rec.cbs.push(cb); return; }
    if (!hasDom()) { cb(new Error("no DOM")); return; }
    rec = { state: 0, img: null, cbs: [cb] };
    baseCache.set(id, rec);
    var img = new Image();
    img.decoding = "async";
    img.onload = function () {
      rec.img = img; rec.state = 1;
      var cbs = rec.cbs.slice(); rec.cbs.length = 0;
      for (var i = 0; i < cbs.length; i++) { try { cbs[i](null, img); } catch (e) { } }
    };
    img.onerror = function () {
      rec.state = 2;
      var cbs = rec.cbs.slice(); rec.cbs.length = 0;
      for (var i = 0; i < cbs.length; i++) { try { cbs[i](new Error("base image failed")); } catch (e) { } }
    };
    img.src = baseUrl(id);
  }

  function request(giftId, skinId, backdropId, size, cb) {
    var out = bucket(size);
    var key = cacheKey(giftId, skinId, backdropId, out);
    var base = baseUrl(giftId);
    if (cache.has(key)) { if (cb) cb(cache.get(key)); return; }
    if (failed.has(key)) { if (cb) cb(base); return; }
    if (pending.has(key)) { if (cb) pending.get(key).push(cb); return; }
    var list = cb ? [cb] : [];
    pending.set(key, list);
    loadBase(giftId, function (err, img) {
      var url = base;
      if (!err && img) {
        try {
          var c = renderSprite(giftId, skinId, backdropId, out, img);
          url = c.toDataURL("image/png");
          renderCount++;
          cache.set(key, url);
          if (cache.size > MAX_CACHE) {
            var first = cache.keys().next();
            if (!first.done) cache.delete(first.value);
          }
        } catch (e) {
          failed.add(key);
          url = base;
        }
      } else {
        failed.add(key);
      }
      var cbs = pending.get(key) || [];
      pending.delete(key);
      for (var i = 0; i < cbs.length; i++) { try { cbs[i](url); } catch (e2) { } }
    });
  }

  function currentSizeArg(size) {
    if (size && typeof size === "object") return size.size;
    return size;
  }

  /* ---------- публичный API ---------- */
  // URL/DataURL. classic → исходный PNG; неизвестный/не готовый — base URL (рендер стартует в фоне).
  function image(giftId, skinId, backdropId, size) {
    var id = normId(giftId), sk = normSkin(skinId);
    if (!id) return "";
    var base = baseUrl(id);
    if (sk === "classic") return base;
    if (!hasDom()) return base;
    var bd = backdropId ? String(backdropId) : "classic";
    var out = bucket(currentSizeArg(size));
    var key = cacheKey(id, sk, bd, out);
    if (cache.has(key)) return cache.get(key);
    if (failed.has(key)) return base;
    request(id, sk, bd, out, null);
    return base;
  }

  // Promise<URL/DataURL>: дожидается рендера; при ошибке вернёт исходный PNG.
  function imageAsync(giftId, skinId, backdropId, size) {
    return new Promise(function (resolve) {
      var id = normId(giftId), sk = normSkin(skinId);
      if (!id) { resolve(""); return; }
      var base = baseUrl(id);
      if (sk === "classic" || !hasDom()) { resolve(base); return; }
      var bd = backdropId ? String(backdropId) : "classic";
      var out = bucket(currentSizeArg(size));
      request(id, sk, bd, out, function (url) { resolve(url || base); });
    });
  }

  // Пара {url, done}: url — что показывать сейчас, done — true, если это уже финальный dataURL.
  function preview(giftId, skinId, backdropId, size) {
    var id = normId(giftId), sk = normSkin(skinId);
    var base = id ? baseUrl(id) : "";
    if (!id || sk === "classic") return { url: base, done: true };
    var bd = backdropId ? String(backdropId) : "classic";
    var out = bucket(currentSizeArg(size));
    var key = cacheKey(id, sk, bd, out);
    if (cache.has(key)) return { url: cache.get(key), done: true };
    if (failed.has(key) || !hasDom()) return { url: base, done: true };
    request(id, sk, bd, out, null);
    return { url: base, done: false };
  }

  // Прогреть (например, при наведении/открытии шита). cb(url) по готовности.
  function ready(giftId, skinId, backdropId, size, cb) {
    var id = normId(giftId), sk = normSkin(skinId);
    if (!id) { if (cb) cb(""); return; }
    if (sk === "classic" || !hasDom()) { if (cb) cb(baseUrl(id)); return; }
    request(id, sk, backdropId ? String(backdropId) : "classic", bucket(currentSizeArg(size)), cb || function () { });
  }

  function invalidate(giftId, skinId) {
    var id = giftId ? normId(giftId) : null;
    var sk = skinId ? normSkin(skinId) : null;
    cache.forEach(function (v, k) {
      if (!id && !sk) { cache.delete(k); return; }
      var parts = k.split("|");
      if ((!id || parts[0] === id) && (!sk || parts[1] === sk)) cache.delete(k);
    });
  }

  /* ---------- DOM: подмена картинок ---------- */
  var SELECTOR = ".gcard-img, .gmini, .gd-art img, .gview-fb-img, img[data-gift-skin]";

  function infoFor(el) {
    if (!el || el.tagName !== "IMG") return null;
    var id = "", skin = "classic", bd = "classic", size = 0;
    if (el.classList.contains("gmini")) {
      id = el.getAttribute("data-mini-id") || "";
      skin = el.getAttribute("data-skin") || "classic";
      bd = el.getAttribute("data-backdrop") || "classic";
      size = 96;
    } else if (el.classList.contains("gcard-img")) {
      var card = el.closest ? el.closest(".gcard") : null;
      id = el.getAttribute("data-model") || (card && card.getAttribute("data-gift")) || "";
      skin = (card && card.getAttribute("data-skin")) || "classic";
      bd = (card && card.getAttribute("data-backdrop")) || "classic";
      size = 256;
    } else if (el.hasAttribute("data-gift-id") || el.hasAttribute("data-gift-skin")) {
      id = el.getAttribute("data-gift-id") || el.getAttribute("data-model") || "";
      skin = el.getAttribute("data-gift-skin") || "classic";
      bd = el.getAttribute("data-gift-backdrop") || "classic";
      size = el.classList.contains("gview-fb-img") ? 320 : 256;
    } else return null;
    id = normId(id); skin = normSkin(skin);
    if (!id) return null;
    return { id: id, skin: skin, bd: bd || "classic", size: size, key: id + "|" + skin + "|" + (bd || "classic") };
  }

  function paint(el, force) {
    var info = infoFor(el);
    if (!info) return;
    var wantKey = info.key;
    if (!force && el.__gsKey === wantKey) return;
    if (info.skin === "classic") {
      // вернуть исходный PNG (например, при переключении на «Классику»)
      if (el.__gsKey) {
        el.src = baseUrl(info.id);
        el.removeAttribute("data-gs");
        el.classList.remove("gs-skinned");
      }
      el.__gsKey = "";
      return;
    }
    el.__gsKey = wantKey;
    request(info.id, info.skin, info.bd, info.size, function (url) {
      if (!el.isConnected) return;
      if (el.__gsKey !== wantKey) return; // скин/фон уже сменился
      if (url && url.indexOf("data:") === 0) {
        el.src = url;
        el.setAttribute("data-gs", "1");
        el.classList.add("gs-skinned");
      } else {
        el.__gsKey = ""; // не смогли — остается base PNG; попробуем позже
      }
    });
  }

  function enhance(root, force) {
    root = root || (typeof document !== "undefined" ? document : null);
    if (!root || !root.querySelectorAll) return 0;
    var list = [];
    if (root.tagName === "IMG" && root.matches && root.matches(SELECTOR)) list.push(root);
    var found = root.querySelectorAll(SELECTOR);
    for (var i = 0; i < found.length; i++) list.push(found[i]);
    var n = 0;
    for (var j = 0; j < list.length; j++) { paint(list[j], force); n++; }
    return n;
  }

  var scanQueued = false;
  function queueScan() {
    if (scanQueued) return;
    scanQueued = true;
    var run = function () {
      scanQueued = false;
      try { enhance(document, false); } catch (e) { }
    };
    if (typeof requestAnimationFrame === "function") requestAnimationFrame(run);
    else setTimeout(run, 40);
  }

  function startObserver() {
    if (typeof MutationObserver === "undefined" || typeof document === "undefined") return;
    if (!document.body) { setTimeout(startObserver, 30); return; }
    try {
      var mo = new MutationObserver(function (muts) {
        for (var i = 0; i < muts.length; i++) {
          if (muts[i].addedNodes && muts[i].addedNodes.length) { queueScan(); return; }
        }
      });
      mo.observe(document.body, { childList: true, subtree: true });
    } catch (e) { }
    // Маршруты, где DOM меняется без добавления узлов (смена src/атрибутов), тоже освежаем.
    document.addEventListener("click", function () { setTimeout(function () { try { enhance(document, false); } catch (e) { } }, 0); }, true);
    document.addEventListener("change", function () { setTimeout(function () { try { enhance(document, false); } catch (e) { } }, 0); }, true);
  }

  function stats() {
    return { version: VERSION, rendered: renderCount, cached: cache.size, failed: failed.size, pending: pending.size, bases: baseCache.size, looks: Object.keys(LOOKS).length + 1 };
  }

  g.GiftSkin = {
    version: VERSION,
    skins: Object.keys(LOOKS).concat("classic"),
    image: image,
    imageAsync: imageAsync,
    preview: preview,
    ready: ready,
    baseUrl: baseUrl,
    look: lookFor,
    enhance: enhance,
    refresh: function () { return enhance(document, false); },
    repaint: function (root) { return enhance(root || document, true); },
    invalidate: invalidate,
    stats: stats,
    _cache: cache
  };

  if (hasDom()) {
    if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", function () { try { enhance(document, false); } catch (e) { } startObserver(); });
    else { startObserver(); queueScan(); }
  }
})(typeof window !== "undefined" ? window : globalThis);
