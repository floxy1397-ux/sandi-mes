/* Sandi 2.5 — 3D-кит для подарков (Three.js): примитивы, материалы, процедурные текстуры, студия,
   сборка модели из рецепта и система скинов (applySkin).
   Рецепты (gifts-recipes-*.js) — декларативные списки частей. Один рецепт = один подарок (id = id подарка).
   ES-модуль; используется и для рендера PNG (harness), и для интерактивного 3D-просмотра в вебе.

   Новое в 2.5:
   - пресеты материалов `mat`: gold, silver, chrome, glass, crystal, velvet, paper, rubber, neon, stone, wood, organic, holo;
   - процедурные CanvasTexture `tex`: grain, brushed, fabric, kraft, wood, stone, scales, dots, leaf, frost, stars, hex, water (+ ember);
     используются как bumpMap / roughnessMap / map / emissiveMap; всё детерминированно, без внешних картинок;
   - лёгкая «зернистость» по умолчанию (bump), чтобы поверхность не выглядела пластиком;
   - студия: тёплый ключевой + холодный контровой + заполняющий свет, ACES, богатое окружение с софтбоксами,
     мягкая контактная тень под моделью (радиальный градиент на плоскости);
   - `applySkin(group, skin)` — скины/стили (gold, neon, ice, candy, chrome, sakura, obsidian, toxic, cosmic, flame,
     rainbow, aurora, celestial; classic — no-op). Исходные параметры материалов сохраняются, вызов идемпотентен. */
import * as THREE from "./three.module.min.js";

const DEG = Math.PI / 180;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerp = (a, b, t) => a + (b - a) * t;
const smoothstep = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };

/* =========================================================================================
   ДЕТЕРМИНИРОВАННЫЙ PRNG + ПРОЦЕДУРНЫЕ ТЕКСТУРЫ
   ========================================================================================= */
function hashStr(s) {
  let h = 2166136261 >>> 0;
  for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); }
  return h >>> 0;
}
function mulberry32(a) {
  return function () {
    a |= 0; a = (a + 0x6D2B79F5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/* Периодический value-noise (бесшовный по обеим осям) + fbm. x,y ∈ [0,1). */
function makeNoise(rnd, cx, cy) {
  cx = Math.max(1, Math.round(cx)); cy = Math.max(1, Math.round(cy));
  const g = new Float32Array(cx * cy);
  for (let i = 0; i < g.length; i++) g[i] = rnd();
  return (x, y) => {
    let fx = x * cx, fy = y * cy;
    let x0 = Math.floor(fx), y0 = Math.floor(fy);
    let tx = fx - x0, ty = fy - y0;
    tx = tx * tx * (3 - 2 * tx); ty = ty * ty * (3 - 2 * ty);
    x0 = ((x0 % cx) + cx) % cx; y0 = ((y0 % cy) + cy) % cy;
    const x1 = (x0 + 1) % cx, y1 = (y0 + 1) % cy;
    const a = g[y0 * cx + x0], b = g[y0 * cx + x1], c = g[y1 * cx + x0], d = g[y1 * cx + x1];
    return a + (b - a) * tx + (c - a) * ty + (a - b - c + d) * tx * ty;
  };
}
function fbm(rnd, cx, cy, oct = 3) {
  const ns = [];
  for (let i = 0; i < oct; i++) ns.push(makeNoise(rnd, cx * (1 << i), cy * (1 << i)));
  return (x, y) => {
    let v = 0, amp = 0.5, tot = 0;
    for (let i = 0; i < ns.length; i++) { v += ns[i](x, y) * amp; tot += amp; amp *= 0.5; }
    return v / tot;
  };
}

/* Описание текстур: repeat (базовый), bump (сила рельефа по умолчанию), map (есть ли цветовая карта),
   glow (есть ли карта свечения для emissiveMap). */
const TEX_DEFS = {
  grain:   { repeat: 6, bump: 0.020, map: false, glow: false },
  brushed: { repeat: 4, bump: 0.030, map: false, glow: false },
  fabric:  { repeat: 5, bump: 0.052, map: false, glow: false },
  kraft:   { repeat: 3, bump: 0.048, map: true,  glow: false },
  wood:    { repeat: 3, bump: 0.068, map: true,  glow: false },
  stone:   { repeat: 3, bump: 0.090, map: true,  glow: false },
  scales:  { repeat: 5, bump: 0.078, map: true,  glow: false },
  dots:    { repeat: 4, bump: 0.036, map: true,  glow: true  },
  leaf:    { repeat: 4, bump: 0.058, map: true,  glow: false },
  frost:   { repeat: 3, bump: 0.045, map: true,  glow: true  },
  stars:   { repeat: 3, bump: 0.016, map: false, glow: true  },
  hex:     { repeat: 4, bump: 0.045, map: false, glow: true  },
  water:   { repeat: 3, bump: 0.055, map: false, glow: true  },
  ember:   { repeat: 3, bump: 0.030, map: false, glow: true  },
};

const TEX_SIZE = 256;
const _texDataCache = new Map();
const _texCache = new Map();

/* Сэмплеры: h(x,y) — рельеф 0..1; g(x,y) — свечение 0..1; m(x,y) — тонировка карты 0..1 (1 = белый). */
function makeSamplers(name, rnd) {
  const TWO = Math.PI * 2;
  switch (name) {
    case "grain": {
      const n = fbm(rnd, 20, 20, 3);
      const fine = fbm(rnd, 64, 64, 2);
      return {
        h: (x, y) => clamp(0.16 + 0.46 * n(x, y) + 0.38 * fine(x, y), 0, 1),
        g: null,
        m: (x, y) => 0.86 + 0.14 * (0.6 * n(x, y) + 0.4 * fine(x, y)),
        tint: [1, 1, 1],
      };
    }
    case "brushed": {
      const long = makeNoise(rnd, 2, 96);
      const long2 = makeNoise(rnd, 3, 180);
      const fine = makeNoise(rnd, 8, 220);
      return {
        h: (x, y) => clamp(0.18 + 0.46 * long(x, y) + 0.24 * long2(x, y) + 0.12 * fine(x, y), 0, 1),
        g: null,
        m: (x, y) => 0.88 + 0.12 * long(x, y),
        tint: [1, 1, 1],
      };
    }
    case "fabric": {
      const n = fbm(rnd, 18, 18, 2);
      const thread = makeNoise(rnd, 30, 30);
      return {
        h: (x, y) => {
          const a = Math.sin(x * TWO * 22), b = Math.sin(y * TWO * 22);
          const weave = 0.5 + 0.5 * a * b;
          return clamp(0.16 + 0.42 * weave + 0.26 * n(x, y) + 0.16 * thread(x, y), 0, 1);
        },
        g: null,
        m: (x, y) => 0.86 + 0.14 * (0.5 + 0.5 * Math.sin(x * TWO * 22) * Math.sin(y * TWO * 22)),
        tint: [1, 1, 1],
      };
    }
    case "kraft": {
      const n = fbm(rnd, 9, 9, 3);
      const fiber = fbm(rnd, 46, 14, 2);
      const spot = fbm(rnd, 28, 28, 2);
      return {
        h: (x, y) => clamp(0.22 + 0.42 * n(x, y) + 0.24 * fiber(x, y) + 0.14 * spot(x, y), 0, 1),
        g: null,
        m: (x, y) => {
          const f = Math.pow(fiber(x, y), 2.4);
          return clamp(0.80 + 0.20 * n(x, y) - 0.10 * f + 0.07 * spot(x, y), 0, 1.12);
        },
        tint: [1.0, 0.955, 0.86],
      };
    }
    case "wood": {
      const warp = fbm(rnd, 4, 3, 3);
      const streak = makeNoise(rnd, 2, 46);
      const fine = makeNoise(rnd, 6, 90);
      return {
        h: (x, y) => {
          const ring = Math.sin((y * 6.5 + warp(x, y) * 2.8) * TWO);
          const ridge = Math.pow(Math.abs(ring), 0.55);
          return clamp(0.18 + 0.40 * ridge + 0.28 * streak(x, y) + 0.14 * fine(x, y), 0, 1);
        },
        g: null,
        m: (x, y) => {
          const ring = Math.sin((y * 6.5 + warp(x, y) * 2.8) * TWO);
          const ridge = Math.pow(Math.abs(ring), 0.55);
          return clamp(0.70 + 0.30 * ridge + 0.10 * streak(x, y), 0, 1.15);
        },
        tint: [1.0, 0.90, 0.74],
      };
    }
    case "stone": {
      const big = fbm(rnd, 6, 6, 4);
      const med = fbm(rnd, 16, 16, 3);
      const ridge = fbm(rnd, 7, 7, 3);
      const fine = makeNoise(rnd, 60, 60);
      return {
        h: (x, y) => {
          const r = Math.abs(ridge(x, y) - 0.5);
          const crack = Math.pow(clamp(1 - r * 16, 0, 1), 2.2);
          return clamp(0.24 + 0.42 * big(x, y) + 0.22 * med(x, y) + 0.12 * fine(x, y) - 0.24 * crack, 0, 1);
        },
        g: null,
        m: (x, y) => {
          const r = Math.abs(ridge(x, y) - 0.5);
          const crack = Math.pow(clamp(1 - r * 16, 0, 1), 2);
          return clamp(0.66 + 0.30 * big(x, y) + 0.16 * med(x, y) - 0.34 * crack, 0, 1.15);
        },
        tint: [0.95, 0.97, 1.0],
      };
    }
    case "scales": {
      const cols = 8, rows = 8;
      const n = fbm(rnd, 12, 12, 2);
      return {
        h: (x, y) => {
          const rowF = y * rows;
          const row = Math.floor(rowF);
          const off = (row & 1) ? 0.5 : 0;
          const u = x * cols + off;
          const col = Math.floor(u);
          const dx = (u - col - 0.5) * 0.92;
          const dy = (rowF - row - 0.5) * 1.16;
          const rr = Math.sqrt(dx * dx + dy * dy);
          const dome = clamp(1 - rr * 1.5, 0, 1);
          const edge = clamp(1 - Math.abs(rr - 0.62) * 7, 0, 1);
          return clamp(0.18 + 0.52 * dome + 0.20 * edge + 0.10 * n(x, y), 0, 1);
        },
        g: null,
        m: (x, y) => {
          const rowF = y * rows;
          const row = Math.floor(rowF);
          const off = (row & 1) ? 0.5 : 0;
          const u = x * cols + off;
          const col = Math.floor(u);
          const dx = (u - col - 0.5) * 0.92;
          const dy = (rowF - row - 0.5) * 1.16;
          const rr = Math.sqrt(dx * dx + dy * dy);
          const dome = clamp(1 - rr * 1.5, 0, 1);
          return clamp(0.60 + 0.40 * dome + 0.08 * n(x, y), 0, 1.1);
        },
        tint: [1, 1, 1],
      };
    }
    case "dots": {
      const cols = 5, rows = 5;
      const n = fbm(rnd, 14, 14, 2);
      const dot = (x, y) => {
        const rowF = y * rows;
        const row = Math.floor(rowF);
        const off = (row & 1) ? 0.5 : 0;
        const u = x * cols + off;
        const col = Math.floor(u);
        const dx = u - col - 0.5, dy = rowF - row - 0.5;
        const r = Math.sqrt(dx * dx + dy * dy);
        return smoothstep(clamp(1 - r / 0.30, 0, 1));
      };
      return {
        h: (x, y) => clamp(0.20 + 0.55 * dot(x, y) + 0.14 * n(x, y), 0, 1),
        g: (x, y) => dot(x, y),
        m: (x, y) => clamp(0.80 + 0.22 * dot(x, y) + 0.06 * n(x, y), 0, 1.1),
        tint: [1, 1, 1],
      };
    }
    case "leaf": {
      const n = fbm(rnd, 10, 10, 3);
      const fine = makeNoise(rnd, 42, 42);
      const vein = (x, y) => {
        const main = Math.pow(Math.abs(Math.sin(Math.PI * x * 2)), 10);
        const side = Math.pow(Math.abs(Math.sin(Math.PI * (y * 4 + Math.abs(x - 0.5) * 2.4))), 9);
        return clamp(main + 0.72 * side, 0, 1);
      };
      return {
        h: (x, y) => clamp(0.30 + 0.30 * n(x, y) + 0.10 * fine(x, y) + 0.34 * vein(x, y), 0, 1),
        g: null,
        m: (x, y) => clamp(0.84 + 0.14 * n(x, y) - 0.20 * vein(x, y), 0, 1.1),
        tint: [0.94, 1.0, 0.88],
      };
    }
    case "frost": {
      const big = fbm(rnd, 5, 5, 3);
      const rid = fbm(rnd, 11, 11, 3);
      const fine = makeNoise(rnd, 48, 48);
      const spark = [];
      const r2 = mulberry32(hashStr("frost-spark"));
      for (let i = 0; i < 46; i++) spark.push([r2(), r2(), 0.006 + r2() * 0.012, 0.45 + r2() * 0.55]);
      return {
        h: (x, y) => {
          const r = Math.pow(Math.abs(rid(x, y) * 2 - 1), 0.6);
          return clamp(0.22 + 0.34 * big(x, y) + 0.34 * r + 0.14 * fine(x, y), 0, 1);
        },
        g: (x, y) => {
          let s = 0;
          for (let i = 0; i < spark.length; i++) {
            const sp = spark[i];
            let dx = x - sp[0]; if (dx > 0.5) dx -= 1; else if (dx < -0.5) dx += 1;
            let dy = y - sp[1]; if (dy > 0.5) dy -= 1; else if (dy < -0.5) dy += 1;
            const d2 = (dx * dx + dy * dy) / (sp[2] * sp[2]);
            if (d2 < 6) s += sp[3] * Math.exp(-d2 * 1.9);
          }
          return clamp(s + 0.10 * Math.pow(Math.abs(rid(x, y) * 2 - 1), 3), 0, 1);
        },
        m: (x, y) => clamp(0.72 + 0.34 * big(x, y) + 0.12 * fine(x, y), 0, 1.15),
        tint: [0.90, 0.96, 1.0],
      };
    }
    case "stars": {
      const n = fbm(rnd, 7, 7, 3);
      const fine = makeNoise(rnd, 44, 44);
      const stars = [];
      const r2 = mulberry32(hashStr("stars-field"));
      for (let i = 0; i < 84; i++) {
        const big = i < 12;
        stars.push([r2(), r2(), big ? 0.028 + r2() * 0.036 : 0.007 + r2() * 0.013, big ? 0.85 + r2() * 0.5 : 0.45 + r2() * 0.6]);
      }
      return {
        h: (x, y) => clamp(0.34 + 0.34 * n(x, y) + 0.24 * fine(x, y), 0, 1),
        g: (x, y) => {
          let s = 0;
          for (let i = 0; i < stars.length; i++) {
            const st = stars[i];
            let dx = x - st[0]; if (dx > 0.5) dx -= 1; else if (dx < -0.5) dx += 1;
            let dy = y - st[1]; if (dy > 0.5) dy -= 1; else if (dy < -0.5) dy += 1;
            const d2 = (dx * dx + dy * dy) / (st[2] * st[2]);
            if (d2 < 7) s += st[3] * Math.exp(-d2 * 1.45);
          }
          const neb = Math.pow(n(x, y), 2.1);
          return clamp(s + 0.2 * neb, 0, 1);
        },
        m: (x, y) => 0.9 + 0.1 * n(x, y),
        tint: [1, 1, 1],
      };
    }
    case "hex": {
      const cols = 6, rowsD = 4; // 6 колонок, 4 двойных ряда — бесшовно
      const R = 1 / Math.sqrt(3);
      const SQ3 = Math.sqrt(3);
      const n = fbm(rnd, 10, 10, 2);
      const hexInfo = (x, y) => {
        const U = x * cols;
        const W = y * rowsD * (3 * R); // 4 двойных ряда по 3R
        const row = Math.round(W / (1.5 * R));
        const cx = Math.round(U - (row & 1) * 0.5) + (row & 1) * 0.5;
        const cy = row * 1.5 * R;
        const dx = Math.abs(U - cx), dy = Math.abs(W - cy);
        const d = Math.max(dx / (SQ3 * 0.5 * R), (dy + dx / SQ3) / R);
        return d;
      };
      return {
        h: (x, y) => {
          const d = hexInfo(x, y);
          const border = clamp(1 - Math.abs(d - 1) * 5.5, 0, 1);
          return clamp(0.24 + 0.28 * border + 0.22 * n(x, y), 0, 1);
        },
        g: (x, y) => {
          const d = hexInfo(x, y);
          const border = Math.pow(clamp(1 - Math.abs(d - 1) * 5.2, 0, 1), 1.15);
          return clamp(border * 0.95 + 0.12 * n(x, y), 0, 1);
        },
        m: (x, y) => 0.9,
        tint: [1, 1, 1],
      };
    }
    case "water": {
      const n = fbm(rnd, 8, 8, 2);
      const wav = (x, y) => {
        const a = Math.sin(TWO * (x * 2 + y * 1 + 0.25 * Math.sin(TWO * (x + y * 2))));
        const b = Math.sin(TWO * (x * 1 - y * 2 + 0.3 * Math.sin(TWO * (x * 2 - y))));
        return 0.5 + 0.5 * (0.62 * a + 0.38 * b);
      };
      return {
        h: (x, y) => clamp(0.18 + 0.62 * wav(x, y) + 0.20 * n(x, y), 0, 1),
        g: (x, y) => Math.pow(clamp(wav(x, y) * 1.15, 0, 1), 2.6),
        m: (x, y) => 0.9 + 0.1 * wav(x, y),
        tint: [1, 1, 1],
      };
    }
    case "ember": {
      const n1 = fbm(rnd, 9, 9, 3);
      const n2 = fbm(rnd, 22, 22, 2);
      const wav = (x, y) => 0.5 + 0.5 * Math.sin(TWO * (y * 3 + 0.38 * Math.sin(TWO * x * 2)));
      return {
        h: (x, y) => clamp(0.2 + 0.38 * n1(x, y) + 0.24 * n2(x, y) + 0.22 * wav(x, y), 0, 1),
        g: (x, y) => Math.pow(clamp(0.62 * n1(x, y) + 0.5 * n2(x, y) + 0.22 * wav(x, y), 0, 1), 2.3) * 1.15,
        m: (x, y) => 0.9,
        tint: [1, 1, 1],
      };
    }
    default: {
      const n = fbm(rnd, 20, 20, 3);
      return { h: (x, y) => n(x, y), g: null, m: () => 0.95, tint: [1, 1, 1] };
    }
  }
}

function buildTexData(name) {
  if (_texDataCache.has(name)) return _texDataCache.get(name);
  const def = TEX_DEFS[name] || TEX_DEFS.grain;
  const rnd = mulberry32(hashStr("sandi-gift-tex2:" + name));
  const s = makeSamplers(name, rnd);
  const N = TEX_SIZE;
  const canvases = {};
  const mk = () => { const c = document.createElement("canvas"); c.width = N; c.height = N; return c; };
  const ctxOf = (c) => { const x = c.getContext("2d"); return { x, img: x.createImageData(N, N) }; };

  // bump (grayscale) + roughness (0.86..1.0) + map (near-white tinted) + glow (black + pattern)
  const cBump = mk(), cRough = mk();
  const b = ctxOf(cBump), r = ctxOf(cRough);
  let cMap = null, cGlow = null, mctx = null, gctx = null;
  if (def.map) { cMap = mk(); mctx = ctxOf(cMap); }
  if (def.glow) { cGlow = mk(); gctx = ctxOf(cGlow); }
  const tint = s.tint || [1, 1, 1];
  for (let py = 0; py < N; py++) {
    const y = (py + 0.5) / N;
    for (let px = 0; px < N; px++) {
      const x = (px + 0.5) / N;
      const i = (py * N + px) * 4;
      const h = clamp(s.h(x, y), 0, 1);
      const hv = Math.round(h * 255);
      b.img.data[i] = b.img.data[i + 1] = b.img.data[i + 2] = hv; b.img.data[i + 3] = 255;
      const rv = Math.round((0.86 + 0.14 * h) * 255);
      r.img.data[i] = r.img.data[i + 1] = r.img.data[i + 2] = rv; r.img.data[i + 3] = 255;
      if (mctx) {
        const mv = clamp(s.m ? s.m(x, y) : 0.92, 0, 1.15);
        mctx.img.data[i] = Math.round(clamp(mv * tint[0], 0, 1) * 255);
        mctx.img.data[i + 1] = Math.round(clamp(mv * tint[1], 0, 1) * 255);
        mctx.img.data[i + 2] = Math.round(clamp(mv * tint[2], 0, 1) * 255);
        mctx.img.data[i + 3] = 255;
      }
      if (gctx) {
        const gv = s.g ? clamp(s.g(x, y), 0, 1) : 0;
        const g255 = Math.round(gv * 255);
        gctx.img.data[i] = gctx.img.data[i + 1] = gctx.img.data[i + 2] = g255;
        gctx.img.data[i + 3] = 255;
      }
    }
  }
  b.x.putImageData(b.img, 0, 0);
  r.x.putImageData(r.img, 0, 0);
  if (mctx) mctx.x.putImageData(mctx.img, 0, 0);
  if (gctx) gctx.x.putImageData(gctx.img, 0, 0);
  canvases.bump = cBump; canvases.rough = cRough; canvases.map = cMap; canvases.glow = cGlow;
  const out = { canvases, def, name };
  _texDataCache.set(name, out);
  return out;
}

function tuneTexture(tex, repeat, isColor) {
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(repeat, repeat);
  tex.anisotropy = 4;
  tex.magFilter = THREE.LinearFilter;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.generateMipmaps = true;
  if (isColor) tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  return tex;
}

/* getTex(name, scale) → { map, bump, rough, glow, def, repeat }; кэшируется по name@scale. */
function getTex(name, scale = 1) {
  if (!name || !TEX_DEFS[name]) return null;
  const sc = Math.round(clamp(+scale || 1, 0.1, 8) * 100) / 100;
  const key = name + "@" + sc;
  if (_texCache.has(key)) return _texCache.get(key);
  const data = buildTexData(name);
  const rep = Math.max(1, data.def.repeat * sc);
  const mk = (canvas, isColor) => canvas ? tuneTexture(new THREE.CanvasTexture(canvas), rep, isColor) : null;
  const out = {
    name, def: data.def, repeat: rep,
    map: mk(data.canvases.map, true),
    bump: mk(data.canvases.bump, false),
    rough: mk(data.canvases.rough, false),
    glow: mk(data.canvases.glow, false),
  };
  _texCache.set(key, out);
  return out;
}

/* =========================================================================================
   МАТЕРИАЛЫ: пресеты `mat` + текстуры `tex`
   ========================================================================================= */
const MAT_PRESETS = {
  gold:    { color: "#f5c542", metal: 0.92, rough: 0.15, clear: 1,    env: 1.25, tex: "brushed", texScale: 1.6, bump: 0.016 },
  silver:  { color: "#d9dfe9", metal: 0.94, rough: 0.13, clear: 1,    env: 1.32, tex: "brushed", texScale: 1.6, bump: 0.014 },
  chrome:  { color: "#eef2f8", metal: 1,    rough: 0.045, clear: 1,   env: 1.82, tex: "brushed", texScale: 2.2, bump: 0.007 },
  glass:   { color: "#cfe8ff", metal: 0.0,  rough: 0.045, clear: 1,   env: 1.7,  opacity: 0.36, grain: false },
  crystal: { color: "#a5e8ff", metal: 0.14, rough: 0.05, clear: 1,    env: 1.7,  flat: true, emit: 0.12, tex: "frost", texScale: 0.7, bump: 0.014 },
  velvet:  { color: "#9f1239", metal: 0.02, rough: 0.86, clear: 0.06, env: 0.55, sheen: 1, sheenRough: 0.6, tex: "fabric", texScale: 1.3, bump: 0.05 },
  paper:   { color: "#f0e2c8", metal: 0.02, rough: 0.8,  clear: 0.1,  env: 0.6,  tex: "kraft", texScale: 1.2, bump: 0.035 },
  rubber:  { color: "#2b303a", metal: 0.04, rough: 0.74, clear: 0.12, env: 0.7,  tex: "grain", texScale: 1.5, bump: 0.035 },
  neon:    { color: "#22d3ee", metal: 0.12, rough: 0.2,  clear: 1,    env: 1.2,  emit: 1.05, grain: false, bump: 0.008 },
  stone:   { color: "#8a8f98", metal: 0.08, rough: 0.8,  clear: 0.14, env: 0.7,  tex: "stone", texScale: 1.0, bump: 0.085 },
  wood:    { color: "#8a5a35", metal: 0.05, rough: 0.64, clear: 0.2,  env: 0.7,  tex: "wood", texScale: 1.0, bump: 0.06 },
  organic: { color: "#4ca64c", metal: 0.05, rough: 0.52, clear: 0.35, env: 0.85, tex: "grain", texScale: 1.2, bump: 0.03 },
  holo:    { color: "#c4b5fd", metal: 0.78, rough: 0.14, clear: 1,    env: 1.78, iro: 1, iroIOR: 1.5, iroRange: [120, 520], tex: "hex", texScale: 1.2, bump: 0.018 },
};

const _BASE_KEYS = [
  "metalness", "roughness", "clearcoat", "clearcoatRoughness", "emissiveIntensity", "envMapIntensity",
  "opacity", "transparent", "depthWrite", "bumpScale", "iridescence", "iridescenceIOR", "sheen", "sheenRoughness",
];

function snapshotMaterial(m) {
  const base = {
    color: m.color.clone(),
    emissive: m.emissive.clone(),
    map: m.map || null,
    bumpMap: m.bumpMap || null,
    roughnessMap: m.roughnessMap || null,
    emissiveMap: m.emissiveMap || null,
    iridescenceThicknessRange: Array.isArray(m.iridescenceThicknessRange) ? m.iridescenceThicknessRange.slice() : null,
    sheenColor: m.sheenColor ? m.sheenColor.clone() : null,
    side: m.side,
    flatShading: m.flatShading,
  };
  for (const k of _BASE_KEYS) base[k] = m[k];
  return base;
}

function makeMaterial(p) {
  p = p || {};
  const preset = (typeof p.mat === "string" && MAT_PRESETS[p.mat]) || null;
  const g = (k, d) => (p[k] !== undefined ? p[k] : (preset && preset[k] !== undefined ? preset[k] : d));

  const colorStr = g("color", "#cccccc");
  const color = new THREE.Color(colorStr);
  const metal = clamp(+g("metal", 0.12), 0, 1);
  const rough = clamp(+g("rough", 0.3), 0.02, 1);
  const clear = clamp(+g("clear", 0.85), 0, 1);
  const emit = Math.max(0, +g("emit", 0));
  const opacity = clamp(+g("opacity", 1), 0, 1);
  const flat = !!g("flat", false);
  const env = +g("env", 1);
  const iro = clamp(+g("iro", 0), 0, 1);
  const sheen = clamp(+g("sheen", 0), 0, 1);
  const double = !!g("double", false);
  const transparent = opacity < 1;

  const m = new THREE.MeshPhysicalMaterial({
    color,
    metalness: metal,
    roughness: rough,
    clearcoat: clear,
    clearcoatRoughness: 0.14,
    flatShading: flat,
    transparent,
    opacity,
    side: double ? THREE.DoubleSide : THREE.FrontSide,
    envMapIntensity: env,
    emissive: new THREE.Color(g("emitColor", colorStr)),
    emissiveIntensity: emit,
  });
  if (transparent) m.depthWrite = false;

  if (iro > 0) {
    m.iridescence = iro;
    m.iridescenceIOR = +g("iroIOR", 1.45);
    const rng = g("iroRange", null);
    m.iridescenceThicknessRange = rng ? [+rng[0], +rng[1]] : [120, 480];
  }
  if (sheen > 0) {
    m.sheen = sheen;
    m.sheenRoughness = +g("sheenRough", 0.5);
    m.sheenColor = new THREE.Color(g("sheenColor", colorStr));
  }

  // ---- текстуры ----
  const texName = g("tex", null);
  const texScale = +g("texScale", 1);
  let bumpOv = p.bump !== undefined ? +p.bump : (preset && preset.bump !== undefined ? +preset.bump : null);
  const grainOn = g("grain", true);
  let tx = null;
  let useMap = false;
  if (texName && TEX_DEFS[texName]) {
    tx = getTex(texName, texScale);
    useMap = !!(tx && tx.def.map) && !transparent && !flat;
  } else if (grainOn && !flat && !transparent && emit <= 0.35) {
    tx = getTex("grain", 1);
    useMap = false;
    if (bumpOv == null) bumpOv = 0.017;
  }
  if (tx) {
    if (useMap && tx.map) m.map = tx.map;
    if (bumpOv !== 0) { m.bumpMap = tx.bump; m.bumpScale = bumpOv == null ? tx.def.bump : bumpOv; }
    if (!transparent && tx.rough) m.roughnessMap = tx.rough;
  }

  m.userData.giftBase = snapshotMaterial(m);
  return m;
}

/* =========================================================================================
   ГЕОМЕТРИЯ
   ========================================================================================= */
function roundedRectShape(w, h, r) {
  const s = new THREE.Shape();
  const x = -w / 2, y = -h / 2;
  r = Math.min(r, w / 2, h / 2);
  s.moveTo(x + r, y);
  s.lineTo(x + w - r, y);
  s.quadraticCurveTo(x + w, y, x + w, y + r);
  s.lineTo(x + w, y + h - r);
  s.quadraticCurveTo(x + w, y + h, x + w - r, y + h);
  s.lineTo(x + r, y + h);
  s.quadraticCurveTo(x, y + h, x, y + h - r);
  s.lineTo(x, y + r);
  s.quadraticCurveTo(x, y, x + r, y);
  return s;
}

function starShape(points, R, inner) {
  const s = new THREE.Shape();
  const n = points || 5, ri = R * (inner == null ? 0.45 : inner);
  for (let i = 0; i < n * 2; i++) {
    const a = (i / (n * 2)) * Math.PI * 2 + Math.PI / 2;
    const r = i % 2 === 0 ? R : ri;
    const x = Math.cos(a) * r, y = Math.sin(a) * r;
    if (i === 0) s.moveTo(x, y); else s.lineTo(x, y);
  }
  s.closePath();
  return s;
}

function heartShape(S) {
  const s = new THREE.Shape();
  const k = S / 2;
  s.moveTo(0, -k * 0.95);
  s.bezierCurveTo(-k * 1.55, -k * 0.15, -k * 1.15, k * 1.05, 0, k * 0.42);
  s.bezierCurveTo(k * 1.15, k * 1.05, k * 1.55, -k * 0.15, 0, -k * 0.95);
  return s;
}

function leafShape(L, W) {
  const s = new THREE.Shape();
  s.moveTo(0, -L / 2);
  s.bezierCurveTo(W * 0.62, -L * 0.2, W * 0.62, L * 0.3, 0, L / 2);
  s.bezierCurveTo(-W * 0.62, L * 0.3, -W * 0.62, -L * 0.2, 0, -L / 2);
  return s;
}

function petalShape(L, W) {
  const s = new THREE.Shape();
  s.moveTo(0, 0);
  s.bezierCurveTo(W * 0.7, L * 0.25, W * 0.55, L * 1.05, 0, L);
  s.bezierCurveTo(-W * 0.55, L * 1.05, -W * 0.7, L * 0.25, 0, 0);
  return s;
}

function boltShape() {
  const pts = [[0.18, 1], [-0.42, 0.05], [-0.02, 0.05], [-0.2, -1], [0.46, -0.08], [0.04, -0.08]];
  const s = new THREE.Shape();
  pts.forEach((p, i) => i ? s.lineTo(p[0], p[1]) : s.moveTo(p[0], p[1]));
  s.closePath();
  return s;
}

function shieldShape() {
  const s = new THREE.Shape();
  s.moveTo(0, 0.95);
  s.bezierCurveTo(0.5, 0.8, 0.78, 0.72, 0.82, 0.62);
  s.lineTo(0.82, 0.05);
  s.bezierCurveTo(0.82, -0.55, 0.45, -0.86, 0, -1);
  s.bezierCurveTo(-0.45, -0.86, -0.82, -0.55, -0.82, 0.05);
  s.lineTo(-0.82, 0.62);
  s.bezierCurveTo(-0.78, 0.72, -0.5, 0.8, 0, 0.95);
  return s;
}

function noteShape() {
  const s = new THREE.Shape();
  s.moveTo(-0.34, -0.2);
  s.bezierCurveTo(-0.34, -0.55, 0.12, -0.62, 0.28, -0.42);
  s.lineTo(0.28, 0.72);
  s.lineTo(0.42, 0.72);
  s.bezierCurveTo(0.94, 0.6, 0.98, 0.02, 0.62, -0.08);
  s.lineTo(0.62, 0.42);
  s.bezierCurveTo(0.78, 0.36, 0.78, 0.56, 0.56, 0.56);
  s.lineTo(0.56, -0.42);
  s.bezierCurveTo(0.4, -0.62, -0.34, -0.55, -0.34, -0.2);
  return s;
}

function crownShape(w, h, spikes) {
  const s = new THREE.Shape();
  const n = spikes || 3;
  const half = w / 2;
  s.moveTo(-half, -h / 2);
  s.lineTo(-half, h / 4);
  for (let i = 0; i < n; i++) {
    const x0 = -half + (w * (i + 0.5)) / n;
    s.lineTo(x0 - w / n / 3, h / 2);
    s.lineTo(x0, h / 4);
    s.lineTo(x0 + w / n / 3, h / 2);
    if (i < n - 1) s.lineTo(x0 + w / n / 3 + 0.001, h / 4);
  }
  s.lineTo(half, h / 4);
  s.lineTo(half, -h / 2);
  s.closePath();
  return s;
}

function extrudeShape(shape, depth, bevel, curveSeg = 16) {
  const g = new THREE.ExtrudeGeometry(shape, {
    depth,
    bevelEnabled: bevel !== 0,
    bevelThickness: bevel == null ? 0.06 : bevel,
    bevelSize: bevel == null ? 0.05 : bevel,
    bevelSegments: 3,
    curveSegments: curveSeg,
  });
  g.translate(0, 0, -depth / 2);
  return g;
}

function makeGeometry(part) {
  const t = part.t || "sphere";
  switch (t) {
    case "sphere": {
      const r = part.r == null ? 0.5 : part.r;
      if (Array.isArray(r)) {
        const g = new THREE.SphereGeometry(1, part.seg || 44, part.rings || 30);
        g.scale(r[0], r[1], r[2]);
        return g;
      }
      return new THREE.SphereGeometry(r, part.seg || 44, part.rings || 30);
    }
    case "box": {
      const g = new THREE.BoxGeometry(part.w || 0.6, part.h || 0.6, part.d || 0.6, 1, 1, 1);
      return g;
    }
    case "rbox": {
      const g = extrudeShape(roundedRectShape(part.w || 0.6, part.h || 0.6, part.rad || 0.12), part.d || 0.4, part.bevel);
      return g;
    }
    case "cyl": {
      return new THREE.CylinderGeometry(part.rt == null ? 0.5 : part.rt, part.rb == null ? (part.rt == null ? 0.5 : part.rt) : part.rb, part.h || 1, part.seg || 44, 1, !!part.open);
    }
    case "cone":
      return new THREE.ConeGeometry(part.r || 0.5, part.h || 1, part.seg || 44);
    case "torus": {
      const g = new THREE.TorusGeometry(part.R || 0.7, part.r || 0.18, part.tubeSeg || 24, part.seg || 48, (part.arc == null ? 360 : part.arc) * DEG);
      return g;
    }
    case "capsule":
      return new THREE.CapsuleGeometry(part.r || 0.3, part.h || 0.8, 12, 28);
    case "rod": {
      const a = new THREE.Vector3(...(part.from || [0, 0, 0]));
      const b = new THREE.Vector3(...(part.to || [0, 1, 0]));
      const len = a.distanceTo(b);
      const g = new THREE.CylinderGeometry(part.r || 0.05, part.r || 0.05, len, part.seg || 16);
      const mid = a.clone().add(b).multiplyScalar(0.5);
      const dir = b.clone().sub(a).normalize();
      const q = new THREE.Quaternion().setFromUnitVectors(new THREE.Vector3(0, 1, 0), dir);
      g.applyQuaternion(q);
      g.translate(mid.x, mid.y, mid.z);
      return g;
    }
    case "star":
      return extrudeShape(starShape(part.points || 5, part.R || 0.8, part.inner), part.depth || 0.3, part.bevel, 8);
    case "heart":
      return extrudeShape(heartShape(part.size || 1.2), part.depth || 0.42, part.bevel);
    case "leaf":
      return extrudeShape(leafShape(part.len || 0.9, part.wid || 0.5), part.depth || 0.1, part.bevel == null ? 0.03 : part.bevel);
    case "petal":
      return extrudeShape(petalShape(part.len || 0.8, part.wid || 0.5), part.depth || 0.1, part.bevel == null ? 0.04 : part.bevel);
    case "extrude": {
      let sh;
      switch (part.shape) {
        case "bolt": sh = boltShape(); break;
        case "shield": sh = shieldShape(); break;
        case "note": sh = noteShape(); break;
        case "crown": sh = crownShape(part.w || 1.2, part.h || 0.9, part.spikes || 3); break;
        case "star": sh = starShape(part.points || 5, part.R || 0.8, part.inner); break;
        case "heart": sh = heartShape(part.size || 1.2); break;
        case "leaf": sh = leafShape(part.len || 0.9, part.wid || 0.5); break;
        case "petal": sh = petalShape(part.len || 0.8, part.wid || 0.5); break;
        default: {
          sh = new THREE.Shape();
          const pts = part.pts || [[-0.5, -0.5], [0.5, -0.5], [0.5, 0.5], [-0.5, 0.5]];
          pts.forEach((p, i) => i ? sh.lineTo(p[0], p[1]) : sh.moveTo(p[0], p[1]));
          sh.closePath();
        }
      }
      return extrudeShape(sh, part.depth || 0.3, part.bevel, part.curveSeg || 18);
    }
    case "gem": {
      const R = part.R || 0.7;
      const crownH = (part.h || 1) * 0.32, pavH = (part.h || 1) * 0.68;
      const crown = new THREE.CylinderGeometry(R * 0.62, R, crownH, 8, 1, false);
      crown.translate(0, crownH / 2, 0);
      const pav = new THREE.ConeGeometry(R, pavH, 8);
      pav.rotateX(Math.PI);
      pav.translate(0, -pavH / 2, 0);
      const g = mergeGeoms([crown, pav]);
      g.computeVertexNormals();
      return g;
    }
    case "crystal": {
      const g = new THREE.OctahedronGeometry(part.r || 0.7, 0);
      g.scale(1, part.tall || 1.45, 1);
      return g;
    }
    case "icosa": {
      return new THREE.IcosahedronGeometry(part.r || 0.7, part.detail || 0);
    }
    case "drop": {
      const r = part.r || 0.5, h = part.h || 1.3;
      const pts = [];
      const N = 22;
      for (let i = 0; i <= N; i++) {
        const t = i / N;
        const y = -h / 2 + h * t;
        let rad = r * Math.sin(Math.PI * Math.pow(t, 0.62));
        if (t > 0.82) rad *= Math.max(0, 1 - (t - 0.82) / 0.18 * 0.75);
        pts.push(new THREE.Vector2(Math.max(0.001, rad), y));
      }
      return new THREE.LatheGeometry(pts, part.seg || 36);
    }
    case "lathe": {
      const prof = (part.profile || [[0.01, -0.5], [0.5, 0], [0.01, 0.5]]).map((p) => new THREE.Vector2(Math.max(0.001, p[0]), p[1]));
      return new THREE.LatheGeometry(prof, part.seg || 44);
    }
    default:
      return new THREE.SphereGeometry(0.4, 32, 22);
  }
}

function mergeGeoms(list) {
  // простое объединение без индексов: конвертируем в non-indexed и склеиваем позиции/нормали/uv
  const parts = list.map((g) => (g.index ? g.toNonIndexed() : g));
  let total = 0;
  parts.forEach((g) => { total += g.attributes.position.count; });
  const pos = new Float32Array(total * 3), nor = new Float32Array(total * 3), uv = new Float32Array(total * 2);
  let o = 0;
  parts.forEach((g) => {
    const n = g.attributes.position.count;
    pos.set(g.attributes.position.array, o * 3);
    if (g.attributes.normal) nor.set(g.attributes.normal.array, o * 3);
    if (g.attributes.uv) uv.set(g.attributes.uv.array, o * 2);
    o += n;
  });
  const out = new THREE.BufferGeometry();
  out.setAttribute("position", new THREE.BufferAttribute(pos, 3));
  out.setAttribute("normal", new THREE.BufferAttribute(nor, 3));
  out.setAttribute("uv", new THREE.BufferAttribute(uv, 2));
  return out;
}

/* =========================================================================================
   СБОРКА
   ========================================================================================= */
function applyTransform(obj, p, mirror) {
  if (p.pos) obj.position.set(p.pos[0] * (mirror ? -1 : 1), p.pos[1] || 0, p.pos[2] || 0);
  if (p.rot) obj.rotation.set((p.rot[0] || 0) * DEG, (p.rot[1] || 0) * DEG * (mirror ? -1 : 1), (p.rot[2] || 0) * DEG * (mirror ? -1 : 1));
  if (p.scale != null) {
    if (Array.isArray(p.scale)) obj.scale.multiply(new THREE.Vector3(p.scale[0] * (mirror ? -1 : 1), p.scale[1], p.scale[2]));
    else obj.scale.multiplyScalar(p.scale);
  } else if (mirror) {
    obj.scale.x *= -1;
  }
}

function makeObject(part, mirror) {
  const t = part.t || "sphere";
  if (t === "group") {
    const g = new THREE.Group();
    (part.parts || []).forEach((p) => addPart(g, p, mirror));
    applyTransform(g, part, false);
    return g;
  }
  if (t === "ring" || t === "row") {
    const g = new THREE.Group();
    const count = part.count || 6;
    const sub = part.parts || [];
    for (let i = 0; i < count; i++) {
      const holder = new THREE.Group();
      sub.forEach((p) => addPart(holder, p, mirror));
      if (t === "row") {
        holder.position.set((part.dx || 0) * i, (part.dy || 0) * i, (part.dz || 0) * i);
      } else {
        const start = (part.start || 0) * DEG;
        const span = (part.arc == null ? 360 : part.arc) * DEG;
        const a = start + (span * i) / (part.arc != null && Math.abs(part.arc) < 359.9 ? Math.max(1, count - 1) : count);
        const R = part.radius || 0.6;
        const plane = part.plane || "xz";
        if (plane === "xz") { holder.position.set(Math.sin(a) * R, part.y || 0, Math.cos(a) * R); holder.rotation.y = a; }
        else if (plane === "xy") { holder.position.set(Math.cos(a) * R, Math.sin(a) * R, part.z || 0); holder.rotation.z = a - Math.PI / 2; }
        else { holder.position.set(part.x || 0, Math.sin(a) * R, Math.cos(a) * R); holder.rotation.x = -a; }
      }
      g.add(holder);
    }
    applyTransform(g, part, mirror);
    return g;
  }
  const geo = makeGeometry(part);
  const mat = makeMaterial(part);
  const mesh = new THREE.Mesh(geo, mat);
  mesh.castShadow = false; mesh.receiveShadow = false;
  applyTransform(mesh, part, mirror);
  return mesh;
}

function addPart(root, part, mirror) {
  root.add(makeObject(part, mirror));
  if (part.sym && !mirror) root.add(makeObject(part, true));
}

export function buildRawGroup(recipe) {
  if (typeof recipe === "function") recipe = recipe();
  if (Array.isArray(recipe)) recipe = { parts: recipe };
  const root = new THREE.Group();
  (recipe.parts || []).forEach((p) => addPart(root, p, false));
  root.userData.isGiftGroup = true;
  return root;
}

export function fitGroup(group, maxSize = 2.35) {
  group.updateMatrixWorld(true);
  const box = new THREE.Box3().setFromObject(group);
  const center = box.getCenter(new THREE.Vector3());
  const size = box.getSize(new THREE.Vector3());
  const maxDim = Math.max(size.x, size.y, size.z, 0.001);
  group.position.sub(center);
  const outer = new THREE.Group();
  outer.add(group);
  outer.scale.setScalar(maxSize / maxDim);
  outer.userData.isGiftOuter = true;
  return outer;
}

export function disposeGroup(obj) {
  if (!obj) return;
  obj.traverse((o) => {
    if (o.geometry) o.geometry.dispose();
    if (o.material) {
      if (Array.isArray(o.material)) o.material.forEach((m) => m.dispose());
      else o.material.dispose();
    }
  });
}

/* =========================================================================================
   СКИНЫ (applySkin): 14 стилей из V25-SPEC §1.2; classic — no-op / возврат к исходному виду.
   Ключевые поля скина: id (или preset) — выбор стиля; опциональные override-поля:
   from, to, tint, tintAmt, metal, rough, clear, env, emit, emitColor, iridescence, tex, texScale, bump.
   Исходные параметры каждого материала сохраняются в material.userData.giftBase, поэтому
   applySkin можно звать многократно и в любом порядке; classic возвращает базовый вид.
   ========================================================================================= */
const SKIN_PRESETS = {
  gold: {
    ramp: ["#8a4a00", "#e8ac2e", "#f8d36a"],
    metal: 0.95, rough: 0.18, clear: 1, env: 1.55,
    tex: "brushed", texScale: 1.6, bump: 0.014,
    emitColor: "#ffd27a", emitBase: 0.07, glow: 0, glowTex: null,
    sparkle: 1.65, sparkleColor: "#fff3c8",
    iridescence: 0, iroIOR: 1.4,
  },
  neon: {
    ramp: ["#05070f", "#101a3a", "#28307a"],
    from: "#22d3ee", to: "#f472b6", grad: true, gradBright: [0.02, 0.1], gradEmissive: true,
    metal: 0.2, rough: 0.26, clear: 0.55, env: 1.2,
    tex: "hex", texScale: 0.55, bump: 0.02,
    emitColor: "#22d3ee", emitBase: 0.6, glow: 1.9, glowTex: "hex",
    sparkle: 2.0, sparkleColor: null,
    iridescence: 0.15, iroIOR: 1.5,
  },
  ice: {
    ramp: ["#0c3b6e", "#7dd3fc", "#f0fbff"],
    metal: 0.1, rough: 0.06, clear: 1, env: 1.7,
    tex: "frost", texScale: 1.0, bump: 0.022,
    emitColor: "#9fe3ff", emitBase: 0.1, glow: 0.62, glowTex: "frost",
    sparkle: 1.7, sparkleColor: "#eaffff",
    iridescence: 0.22, iroIOR: 1.45,
  },
  candy: {
    ramp: ["#a3123f", "#fb7185", "#ffe066"],
    metal: 0.08, rough: 0.12, clear: 1, env: 1.5,
    tex: "dots", texScale: 1.0, bump: 0.02,
    emitColor: "#ffe3ea", emitBase: 0.1, glow: 0.4, glowTex: "dots",
    sparkle: 1.65, sparkleColor: "#fffbe0",
    iridescence: 0.3, iroIOR: 1.5,
  },
  chrome: {
    ramp: ["#333c4e", "#9aa7bb", "#ffffff"],
    metal: 1, rough: 0.05, clear: 1, env: 1.88,
    tex: "brushed", texScale: 2.4, bump: 0.007,
    emitColor: "#ffffff", emitBase: 0, glow: 0, glowTex: null,
    sparkle: 1.5, sparkleColor: "#ffffff",
    iridescence: 0, iroIOR: 1.4,
  },
  sakura: {
    ramp: ["#b03a63", "#f9a8d4", "#fff1f7"],
    metal: 0.2, rough: 0.2, clear: 1, env: 1.38,
    tex: "fabric", texScale: 1.2, bump: 0.018,
    emitColor: "#ffc2dd", emitBase: 0.09, glow: 0.42, glowTex: "stars",
    sparkle: 1.55, sparkleColor: "#fff5fa",
    iridescence: 0.42, iroIOR: 1.55,
  },
  obsidian: {
    ramp: ["#04050b", "#141a2e", "#3a3466"],
    metal: 0.72, rough: 0.08, clear: 1, env: 1.6,
    tex: "grain", texScale: 2.2, bump: 0.008,
    emitColor: "#8b5cf6", emitBase: 0.16, glow: 0.8, glowTex: "stars",
    sparkle: 1.85, sparkleColor: "#e9dcff",
    iridescence: 0.35, iroIOR: 1.6,
  },
  toxic: {
    ramp: ["#14532d", "#65d64a", "#e2ff9e"],
    from: "#a3e635", to: "#16a34a", grad: true, gradBright: [0.3, 0.88], gradEmissive: true,
    metal: 0.15, rough: 0.18, clear: 1, env: 1.45,
    tex: "hex", texScale: 1.5, bump: 0.022,
    emitColor: "#a3e635", emitBase: 0.3, glow: 1.0, glowTex: "hex",
    sparkle: 1.75, sparkleColor: null,
    iridescence: 0.18, iroIOR: 1.45,
  },
  cosmic: {
    ramp: ["#0a0720", "#312e81", "#8b5cf6"],
    from: "#312e81", to: "#7c3aed", grad: true, gradBright: [0.62, 1.15], gradEmissive: false,
    metal: 0.5, rough: 0.16, clear: 1, env: 1.58,
    tex: "stars", texScale: 0.9, bump: 0.012,
    emitColor: "#9d7bff", emitBase: 0.22, glow: 1.15, glowTex: "stars",
    sparkle: 1.9, sparkleColor: "#efe8ff",
    iridescence: 0.5, iroIOR: 1.6,
  },
  flame: {
    ramp: ["#7c1d0a", "#f97316", "#ffe08a"],
    from: "#f97316", to: "#ef4444", grad: true, gradBright: [0.42, 1.0], gradEmissive: true,
    metal: 0.55, rough: 0.25, clear: 1, env: 1.4,
    tex: "ember", texScale: 1.5, bump: 0.018,
    emitColor: "#ff7a1a", emitBase: 0.35, glow: 1.05, glowTex: "ember",
    sparkle: 1.9, sparkleColor: "#fff0b8",
    iridescence: 0.15, iroIOR: 1.45,
  },
  rainbow: {
    rainbow: true,
    metal: 0.8, rough: 0.12, clear: 1, env: 1.72,
    tex: "water", texScale: 1.2, bump: 0.014,
    emitColor: "#ffffff", emitBase: 0.08, glow: 0.3, glowTex: "water",
    sparkle: 1.75, sparkleColor: null,
    iridescence: 1, iroIOR: 1.75, iroRange: [90, 680],
    from: "#f472b6", to: "#38bdf8", gradEmissive: true,
  },
  aurora: {
    ramp: ["#0b3b4a", "#2dd4bf", "#e9d5ff"],
    from: "#2dd4bf", to: "#a855f7", grad: true, gradBright: [0.42, 1.0], gradEmissive: true,
    metal: 0.55, rough: 0.16, clear: 1, env: 1.58,
    tex: "water", texScale: 1.2, bump: 0.016,
    emitColor: "#2dd4bf", emitBase: 0.3, glow: 1.05, glowTex: "water",
    sparkle: 1.85, sparkleColor: null,
    iridescence: 0.65, iroIOR: 1.6, iroRange: [120, 620],
  },
  celestial: {
    ramp: ["#7a4a08", "#f2c552", "#fff3c4"],
    metal: 0.9, rough: 0.14, clear: 1, env: 1.82,
    tex: "stars", texScale: 0.9, bump: 0.012,
    emitColor: "#ffe07a", emitBase: 0.16, glow: 1.25, glowTex: "stars",
    sparkle: 2.0, sparkleColor: "#fffbe8",
    iridescence: 0.55, iroIOR: 1.6, iroRange: [130, 600],
  },
};

const _cA = new THREE.Color(), _cB = new THREE.Color(), _cC = new THREE.Color();
const _v3 = new THREE.Vector3();

function hexMix(a, b, t) {
  return "#" + new THREE.Color(a).lerp(new THREE.Color(b), clamp(t, 0, 1)).getHexString();
}
function colorLum(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b; }

function rampAt(out, ramp, t) {
  const tt = clamp((t - 0.06) / 0.86, 0, 1);
  if (tt <= 0.5) return out.set(ramp[0]).lerp(_cB.set(ramp[1]), smoothstep(tt * 2));
  return out.set(ramp[1]).lerp(_cB.set(ramp[2]), smoothstep((tt - 0.5) * 2));
}

/* Алиасы текстур из данных скинов (gifts-data.js) на процедурные текстуры кита. */
const TEX_ALIAS = { holo: "water", sparkle: "stars", sparkles: "stars", hologram: "water", holographic: "water" };

/* Bump в объекте скина: маленькое значение (<= 0.12) — прямой bumpScale; больше — относительная
   сила рельефа 0..1 (0.2–0.35 из gifts-data), масштабирующая базовый bump выбранной текстуры. */
function skinBumpScale(sk, tx) {
  const base = tx ? (tx.def.bump || 0.02) : 0.02;
  if (sk.bump == null) return tx ? base : 0;
  if (sk.bump <= 0.12) return sk.bump;
  return base * clamp(0.5 + sk.bump * 1.5, 0.4, 2.0);
}

/* Нормализует объект скина в полный дескриптор. null → classic/no-op.
   Поддерживаются объекты из SANDI_GIFTS.SKINS (поля style:{...} или плоские) и строковый id. */
function resolveSkin(skin) {
  if (!skin) return null;
  if (typeof skin === "string") skin = { id: skin };
  const st = (skin.style && typeof skin.style === "object") ? skin.style : {};
  const ov = (k) => (st[k] !== undefined ? st[k] : skin[k]);
  const presetRaw = st.preset !== undefined ? st.preset : skin.preset;
  const idRaw = String(skin.id || (typeof presetRaw === "string" ? presetRaw : "") || "").trim().toLowerCase();
  if (!idRaw || idRaw === "classic") return null;
  if (typeof presetRaw === "string" && presetRaw.trim().toLowerCase() === "classic") return null;
  const key = String(typeof presetRaw === "string" ? presetRaw : (skin.id || "")).trim().toLowerCase();
  let d = SKIN_PRESETS[key] || SKIN_PRESETS[idRaw] || null;
  if (d) d = Object.assign({}, d);
  else {
    const from = skin.from || "#c4b5fd", to = skin.to || "#7c3aed";
    d = {
      ramp: [hexMix(to, "#000000", 0.55), hexMix(to, from, 0.55), from],
      metal: 0.6, rough: 0.2, clear: 1, env: 1.45,
      tex: "grain", texScale: 1.3, bump: 0.018,
      emitColor: from, emitBase: 0.12, glow: 0, glowTex: null,
      sparkle: 1.6, sparkleColor: "#ffffff", iridescence: 0.2, iroIOR: 1.5,
    };
  }
  if (typeof presetRaw === "object" && presetRaw) Object.assign(d, presetRaw);

  // from/to (для градиентных скинов) — берём из данных, если заданы
  const origFrom = skin.from || d.from || null;
  const origTo = skin.to || d.to || null;
  if (d.grad) { d.from = origFrom || d.from; d.to = origTo || d.to; }

  // явные override-поля из объекта скина (gifts-data.js): используем, только если заданы
  if (ov("metal") != null) d.metal = clamp(+ov("metal"), 0, 1);
  if (ov("rough") != null) d.rough = clamp(+ov("rough"), 0.02, 1);
  if (ov("clear") != null) d.clear = clamp(+ov("clear"), 0, 1);
  // env и emit из данных — «пол» (можно поднять, но не заглушить настроенный пресет)
  if (ov("env") != null) d.env = Math.max(d.env || 0, +ov("env"));
  if (ov("iridescence") != null) d.iridescence = clamp(+ov("iridescence"), 0, 1);
  if (ov("iro") != null) d.iridescence = clamp(+ov("iro"), 0, 1);
  if (ov("iroIOR") != null) d.iroIOR = +ov("iroIOR");
  if (ov("bump") != null) d.bump = +ov("bump");
  if (ov("tex") !== undefined) {
    const tv = ov("tex");
    if (tv === null || tv === false || tv === "") d.tex = null;
    else {
      const nm = String(tv).toLowerCase();
      const mapped = TEX_DEFS[nm] ? nm : TEX_ALIAS[nm];
      if (mapped && TEX_DEFS[mapped]) d.tex = mapped;
    }
  }
  if (ov("texScale") != null) d.texScale = +ov("texScale");
  if (ov("emit") != null) {
    const e = Math.max(0, +ov("emit"));
    if (d.glowTex) d.glow = Math.max(d.glow == null ? 0 : d.glow, e);
    else d.emitBase = Math.max(d.emitBase == null ? 0 : d.emitBase, e);
    d.sparkle = Math.max(d.sparkle || 1.6, 1.35 + Math.min(1.8, e) * 0.4);
  }
  if (ov("emitColor")) d.emitColor = ov("emitColor");
  if (ov("glowTex") !== undefined) {
    const gt = ov("glowTex");
    if (!gt) d.glowTex = null;
    else { const nm = String(gt).toLowerCase(); d.glowTex = TEX_DEFS[nm] ? nm : (TEX_ALIAS[nm] || null); }
  }
  if (Array.isArray(ov("gradBright"))) d.gradBright = ov("gradBright");
  if (Array.isArray(ov("iroRange"))) d.iroRange = ov("iroRange");

  // градиент свечения: emitColor из данных становится началом градиента, конец — исходный to с примесью
  if (d.gradEmissive) {
    const ec = ov("emitColor");
    if (ec) {
      d.emitFrom = ec;
      d.emitTo = hexMix(origTo || d.emitColor || ec, ec, 0.25);
    } else {
      d.emitFrom = origFrom || d.emitColor || "#ffffff";
      d.emitTo = origTo || d.emitColor || "#ffffff";
    }
  }

  const tint = ov("tint");
  if (tint && !d.rainbow) {
    const amt = ov("tintAmt") == null ? 0.65 : clamp(+ov("tintAmt"), 0, 1);
    if (d.grad && d.from && d.to) {
      // градиент: tint подмешиваем к началу сильнее, к концу — слабее, чтобы сохранить двухцветность
      d.from = hexMix(d.from, tint, amt);
      d.to = hexMix(d.to, tint, amt * 0.12);
    } else if (d.ramp) {
      // у ramp светлый конец (F0 металла) тонируем слабее — так золото/хром остаются насыщенными
      const tr = [hexMix(tint, "#000000", 0.62), tint, hexMix(tint, "#ffffff", 0.55)];
      d.ramp = d.ramp.map((c, i) => hexMix(c, tr[i], i === 2 ? amt * 0.45 : amt));
    }
    d.tintColor = tint;
    d.tintAmt = amt;
  }
  d.id = skin.id || key || idRaw;
  d.key = key || idRaw;
  d.name = skin.name || d.name || d.id;
  return d;
}

function restoreBase(m) {
  const b = m.userData.giftBase || (m.userData.giftBase = snapshotMaterial(m));
  m.color.copy(b.color);
  m.emissive.copy(b.emissive);
  m.map = b.map;
  m.bumpMap = b.bumpMap;
  m.roughnessMap = b.roughnessMap;
  m.emissiveMap = b.emissiveMap;
  m.bumpScale = b.bumpScale;
  for (const k of _BASE_KEYS) { if (b[k] !== undefined) m[k] = b[k]; }
  if (b.iridescenceThicknessRange && "iridescenceThicknessRange" in m) {
    m.iridescenceThicknessRange = b.iridescenceThicknessRange.slice();
  }
  if (m.sheenColor && b.sheenColor) m.sheenColor.copy(b.sheenColor);
  m.side = b.side;
  m.flatShading = b.flatShading;
  m.userData.skin = null;
  m.needsUpdate = true;
}

function skinColorAt(out, sk, tt, u, bright) {
  if (sk.rainbow) {
    const h = (0.005 + u * 0.93 + (1 - tt) * 0.07 + 1) % 1;
    return out.setHSL(h, 0.85, bright ? 0.72 : (0.40 + 0.26 * tt));
  }
  if (sk.grad && sk.from && sk.to) {
    out.set(sk.from).lerp(_cB.set(sk.to), u);
    const mb = sk.gradBright || [0.5, 1.05];
    out.multiplyScalar(lerp(mb[0], mb[1], bright ? 1 : tt));
    return out;
  }
  rampAt(out, sk.ramp, bright ? 0.92 : tt);
  return out;
}

function skinEmitAt(out, sk, tt, u) {
  if (sk.rainbow) {
    const h = (0.005 + u * 0.93 + 1) % 1;
    return out.setHSL(h, 0.55, 0.62);
  }
  if (sk.gradEmissive) {
    const a = sk.emitFrom || sk.from, b = sk.emitTo || sk.to;
    if (a && b) return out.set(a).lerp(_cB.set(b), u);
  }
  out.set(sk.emitColor || (sk.ramp ? sk.ramp[2] : "#ffffff"));
  return out;
}

function skinSparkleAt(out, sk, tt, u) {
  if (sk.sparkleColor) return out.set(sk.sparkleColor);
  if (sk.rainbow) {
    const h = (0.005 + u * 0.93 + 1) % 1;
    return out.setHSL(h, 0.55, 0.8);
  }
  if (sk.gradEmissive) {
    const a = sk.emitFrom || sk.from, b = sk.emitTo || sk.to;
    if (a && b) { out.set(a).lerp(_cB.set(b), u).lerp(_cB.set("#ffffff"), 0.38); return out; }
  }
  out.set(sk.emitColor || (sk.ramp ? sk.ramp[2] : "#ffffff")).lerp(_cB.set("#ffffff"), 0.42);
  return out;
}

function applySkinMaterial(m, sk, u) {
  const b = m.userData.giftBase;
  if (!b) return;
  const tRaw = Math.pow(clamp(colorLum(b.color), 0, 1), 0.42);
  const tt = clamp((tRaw - 0.06) / 0.86, 0, 1);
  const isGlow = b.emissiveIntensity > 0.08;
  const isTrans = !!b.transparent && b.opacity < 0.98;
  const col = new THREE.Color(), emit = new THREE.Color(), spark = new THREE.Color();
  skinColorAt(col, sk, tt, u, false);
  skinEmitAt(emit, sk, tt, u);
  skinSparkleAt(spark, sk, tt, u);

  let tx = null;
  try { tx = sk.tex ? getTex(sk.tex, sk.texScale == null ? 1 : sk.texScale) : null; } catch { tx = null; }
  let glowTx = null;
  if (sk.glowTex) {
    try {
      const gScale = (sk.glowTex === sk.tex) ? (sk.texScale == null ? 1 : sk.texScale) : 0.85;
      glowTx = getTex(sk.glowTex, gScale);
    } catch { glowTx = null; }
  }

  if (isGlow) {
    // искры/свечение/глаза: остаются яркими, но перекрашиваются в тон скина
    skinColorAt(col, sk, 0.95, u, true);
    m.color.copy(col);
    m.metalness = Math.min(0.5, sk.metal * 0.35);
    m.roughness = Math.min(0.14, Math.max(0.04, sk.rough));
    m.clearcoat = 1; m.clearcoatRoughness = 0.06;
    m.envMapIntensity = Math.max(1.0, sk.env);
    if ("iridescence" in m) {
      m.iridescence = Math.min(1, (sk.iridescence || 0) * 0.4);
      m.iridescenceIOR = sk.iroIOR || 1.4;
    }
    m.map = null; m.bumpMap = null; m.roughnessMap = null; m.bumpScale = 0;
    m.emissiveMap = null;
    m.emissive.copy(spark);
    m.emissiveIntensity = Math.max(1.35, sk.sparkle == null ? 1.6 : sk.sparkle);
  } else if (isTrans) {
    // стекло/дымка: сохраняем прозрачность, красим в яркий тон скина
    skinColorAt(col, sk, 0.95, u, true);
    m.color.copy(col);
    m.metalness = Math.min(0.45, sk.metal * 0.4);
    m.roughness = Math.min(0.12, Math.max(0.03, sk.rough * 0.75));
    m.clearcoat = 1; m.clearcoatRoughness = 0.05;
    m.envMapIntensity = Math.max(1.5, sk.env * 1.1);
    if ("iridescence" in m) {
      m.iridescence = Math.min(1, (sk.iridescence || 0) * 0.7);
      m.iridescenceIOR = sk.iroIOR || 1.4;
    }
    m.map = null;
    m.bumpMap = tx ? tx.bump : null;
    m.bumpScale = tx ? Math.max(0.002, skinBumpScale(sk, tx) * 0.5) : 0;
    m.roughnessMap = null;
    if (glowTx && glowTx.glow) {
      m.emissiveMap = glowTx.glow;
      m.emissive.copy(emit);
      m.emissiveIntensity = Math.min(0.7, (sk.glow == null ? 0.3 : sk.glow) * 0.6);
    } else {
      m.emissiveMap = null;
      m.emissive.copy(emit);
      m.emissiveIntensity = (sk.emitBase == null ? 0.08 : sk.emitBase) * 0.7;
    }
  } else {
    skinColorAt(col, sk, tt, u, false);
    m.color.copy(col);
    m.metalness = sk.metal;
    m.roughness = sk.rough;
    m.clearcoat = sk.clear == null ? 1 : sk.clear;
    m.clearcoatRoughness = 0.08;
    m.envMapIntensity = sk.env;
    if ("iridescence" in m) {
      m.iridescence = sk.iridescence || 0;
      m.iridescenceIOR = sk.iroIOR || 1.45;
      m.iridescenceThicknessRange = sk.iroRange ? [sk.iroRange[0], sk.iroRange[1]] : [110, 560];
    }
    if (tx) {
      m.map = tx.map || null;
      m.bumpMap = tx.bump || null;
      m.bumpScale = skinBumpScale(sk, tx);
      m.roughnessMap = tx.rough || null;
    } else {
      m.map = null; m.bumpMap = null; m.roughnessMap = null; m.bumpScale = 0;
    }
    if (glowTx && glowTx.glow) {
      m.emissiveMap = glowTx.glow;
      m.emissive.copy(emit);
      m.emissiveIntensity = sk.glow == null ? 0.75 : sk.glow;
    } else {
      m.emissiveMap = null;
      m.emissive.copy(emit);
      m.emissiveIntensity = sk.emitBase == null ? 0.06 : sk.emitBase;
    }
  }
  if (m.sheenColor) m.sheenColor.copy(m.color);
  // прозрачность/режим — как в исходном материале
  m.transparent = b.transparent;
  m.opacity = b.opacity;
  m.depthWrite = b.depthWrite;
  m.needsUpdate = true;
}

/* applySkin(group, skin): применяет скин ко всей группе. skin — объект из SANDI_GIFTS.SKINS
   (или строка id). classic / null / undefined → возвращает исходный (базовый) вид. */
export function applySkin(group, skin) {
  if (!group || typeof group.traverse !== "function") return group;
  let sk = null;
  try { sk = resolveSkin(skin); } catch (e) { sk = null; }
  let box = null;
  try {
    group.updateMatrixWorld(true);
    const bb = new THREE.Box3().setFromObject(group);
    if (!bb.isEmpty()) box = bb;
  } catch { box = null; }
  const sx = box ? Math.max(1e-4, box.max.x - box.min.x) : 1;
  const sy = box ? Math.max(1e-4, box.max.y - box.min.y) : 1;
  let idx = 0;
  group.traverse((o) => {
    if (!o.isMesh || !o.material) return;
    let uPos = 0.5;
    try {
      o.getWorldPosition(_v3);
      if (box) {
        const ux = clamp((_v3.x - box.min.x) / sx, 0, 1);
        const uy = clamp((_v3.y - box.min.y) / sy, 0, 1);
        uPos = clamp(ux * 0.68 + uy * 0.32, 0, 1);
      }
    } catch { uPos = 0.5; }
    // для градиентных/радужных скинов добавляем «разброс по деталям», чтобы даже компактные
    // модели (сердце, корона) получали несколько оттенков, а не один тон
    const uIdx = ((idx * 0.37 + 0.11) % 1);
    const u = !sk ? uPos
      : sk.rainbow ? uIdx
      : sk.grad ? clamp(uPos * 0.55 + uIdx * 0.45, 0, 1)
      : uPos;
    idx++;
    const list = Array.isArray(o.material) ? o.material : [o.material];
    for (const m of list) {
      if (!m || !m.isMeshStandardMaterial) continue;
      restoreBase(m);
      if (!sk) continue;
      applySkinMaterial(m, sk, u);
      m.userData.skin = sk.id;
    }
  });
  return group;
}

/* skinToMaterialPreset(skin): параметры материала/скина для отладки и внешних инструментов. */
export function skinToMaterialPreset(skin) {
  const sk = resolveSkin(skin);
  if (!sk) return null;
  return {
    id: sk.id,
    preset: sk.key,
    color: sk.rainbow ? "#ff7ab8" : (sk.ramp ? sk.ramp[1] : (sk.from || "#94a3b8")),
    ramp: sk.ramp ? sk.ramp.slice() : null,
    metalness: sk.metal,
    roughness: sk.rough,
    clearcoat: sk.clear == null ? 1 : sk.clear,
    envMapIntensity: sk.env,
    iridescence: sk.iridescence || 0,
    iridescenceIOR: sk.iroIOR || 1.45,
    iridescenceThicknessRange: sk.iroRange ? sk.iroRange.slice() : [110, 560],
    emissive: sk.emitColor || null,
    emissiveIntensity: sk.glowTex ? (sk.glow == null ? 0.75 : sk.glow) : (sk.emitBase == null ? 0.06 : sk.emitBase),
    glowTex: sk.glowTex || null,
    tex: sk.tex || null,
    texScale: sk.texScale == null ? 1 : sk.texScale,
    bump: sk.bump == null ? null : sk.bump,
    sparkle: sk.sparkle == null ? 1.6 : sk.sparkle,
    sparkleColor: sk.sparkleColor || null,
    rainbow: !!sk.rainbow,
    gradient: !!sk.grad,
    from: sk.from || null,
    to: sk.to || null,
    tint: sk.tintColor || null,
    tintAmt: sk.tintAmt == null ? null : sk.tintAmt,
  };
}

/* =========================================================================================
   СТУДИЯ
   ========================================================================================= */
function makeEnvTexture() {
  const c = document.createElement("canvas");
  c.width = 1024; c.height = 512;
  const x = c.getContext("2d");
  // небо/горизонт: тёплый верх, холодная середина, тёмный низ — для выразительных бликов на металле
  const sky = x.createLinearGradient(0, 0, 0, 512);
  sky.addColorStop(0.0, "#fffdf6");
  sky.addColorStop(0.26, "#eef2ff");
  sky.addColorStop(0.46, "#c3d2ff");
  sky.addColorStop(0.60, "#7d84c8");
  sky.addColorStop(0.76, "#2c2f5c");
  sky.addColorStop(1.0, "#0a0c1c");
  x.fillStyle = sky; x.fillRect(0, 0, 1024, 512);

  const blob = (cx, cy, r, col, a) => {
    const g = x.createRadialGradient(cx, cy, 0, cx, cy, r);
    g.addColorStop(0, col); g.addColorStop(1, "rgba(0,0,0,0)");
    x.globalAlpha = a; x.fillStyle = g; x.beginPath(); x.arc(cx, cy, r, 0, Math.PI * 2); x.fill(); x.globalAlpha = 1;
  };
  // софтбоксы: тёплый ключевой, холодный контровой, розовый и мятный акценты
  blob(748, 104, 118, "#fff6dc", 1.0);
  blob(820, 168, 190, "#ffe8c4", 0.75);
  blob(170, 132, 130, "#dbe8ff", 1.0);
  blob(86, 210, 200, "#b9c8ff", 0.8);
  blob(452, 350, 280, "#ffc9e6", 0.42);
  blob(960, 308, 150, "#a8ffd9", 0.5);
  blob(520, 28, 90, "#ffffff", 0.95);
  blob(660, 420, 170, "#8f9cff", 0.32);

  // мягкие «панели» софтбоксов (прямоугольники со скруглением)
  const panel = (px, py, w, h, col, a) => {
    x.globalAlpha = a; x.fillStyle = col;
    x.beginPath();
    const rr = 16;
    x.moveTo(px + rr, py); x.arcTo(px + w, py, px + w, py + h, rr); x.arcTo(px + w, py + h, px, py + h, rr);
    x.arcTo(px, py + h, px, py, rr); x.arcTo(px, py, px + w, py, rr); x.closePath(); x.fill();
    x.globalAlpha = 1;
  };
  panel(700, 58, 96, 64, "#fff7e4", 0.85);
  panel(120, 92, 74, 52, "#e6eeff", 0.8);

  const tex = new THREE.CanvasTexture(c);
  tex.mapping = THREE.EquirectangularReflectionMapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  return tex;
}

/* Мягкая контактная тень: радиальный градиент на плоскости. */
let _shadowTex = null;
function getShadowTexture() {
  if (_shadowTex) return _shadowTex;
  const c = document.createElement("canvas");
  c.width = c.height = 512;
  const x = c.getContext("2d");
  x.clearRect(0, 0, 512, 512);
  const g = x.createRadialGradient(256, 256, 0, 256, 256, 250);
  g.addColorStop(0.0, "rgba(3,5,14,0.82)");
  g.addColorStop(0.28, "rgba(3,5,14,0.64)");
  g.addColorStop(0.52, "rgba(3,5,14,0.36)");
  g.addColorStop(0.74, "rgba(3,5,14,0.14)");
  g.addColorStop(0.9, "rgba(3,5,14,0.035)");
  g.addColorStop(1.0, "rgba(3,5,14,0)");
  x.fillStyle = g;
  x.fillRect(0, 0, 512, 512);
  const tex = new THREE.CanvasTexture(c);
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.needsUpdate = true;
  _shadowTex = tex;
  return tex;
}

export function createStage(canvas, size = 448) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, preserveDrawingBuffer: true, powerPreference: "high-performance" });
  renderer.setPixelRatio(1);
  renderer.setSize(size, size, false);
  renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 0.98;
  renderer.outputColorSpace = THREE.SRGBColorSpace;

  const scene = new THREE.Scene();
  const env = makeEnvTexture();
  scene.environment = env;
  scene.environmentIntensity = 0.78;

  const camera = new THREE.PerspectiveCamera(31, 1, 0.1, 100);
  camera.position.set(0, 0.62, 5.75);
  camera.lookAt(0, -0.02, 0);

  // тёплый ключевой, холодный контровой, мягкий заполняющий + лёгкий верхний холодный
  const key = new THREE.DirectionalLight(0xfff1dc, 2.0); key.position.set(3.4, 5.2, 4.6); scene.add(key);
  const rim = new THREE.DirectionalLight(0x8fb2ff, 1.72); rim.position.set(-4.4, 2.2, -3.6); scene.add(rim);
  const warm = new THREE.DirectionalLight(0xffd7c0, 0.68); warm.position.set(0.8, -2.4, 3.8); scene.add(warm);
  const top = new THREE.DirectionalLight(0xbfd4ff, 0.3); top.position.set(0, 5.0, -2.0); scene.add(top);
  const ambient = new THREE.AmbientLight(0xffffff, 0.24); scene.add(ambient);

  // мягкая контактная тень под моделью (видна и в PNG, и в viewer)
  const shadowGeo = new THREE.PlaneGeometry(5.0, 5.0);
  const shadowMat = new THREE.MeshBasicMaterial({
    map: getShadowTexture(),
    color: 0xffffff,
    transparent: true,
    opacity: 0.92,
    depthWrite: false,
    toneMapped: false,
    side: THREE.DoubleSide,
  });
  const contactShadow = new THREE.Mesh(shadowGeo, shadowMat);
  contactShadow.rotation.x = -Math.PI / 2;
  contactShadow.position.set(0, -1.17, 0);
  contactShadow.scale.set(1.12, 1.02, 1);
  contactShadow.renderOrder = -1;
  contactShadow.userData.isContactShadow = true;
  scene.add(contactShadow);

  return { renderer, scene, camera, canvas, size, key, rim, warm, top, ambient, env, contactShadow, shadowMat, shadowGeo };
}

/* Освобождает ресурсы студии (env, тень, renderer). */
export function disposeStage(stage) {
  if (!stage) return;
  try {
    if (stage.scene) {
      stage.scene.remove(stage.contactShadow);
      stage.scene.environment = null;
      stage.scene.clear?.();
    }
  } catch {}
  try { stage.env?.dispose?.(); } catch {}
  try { stage.shadowGeo?.dispose?.(); } catch {}
  try { stage.shadowMat?.dispose?.(); } catch {}
  try { stage.renderer?.dispose?.(); } catch {}
  try { stage.renderer?.forceContextLoss?.(); } catch {}
}

function placeShadowFor(stage, group) {
  const sh = stage.contactShadow;
  if (!sh) return null;
  const saved = { x: sh.position.x, y: sh.position.y, z: sh.position.z, sx: sh.scale.x, sy: sh.scale.y };
  try {
    group.updateMatrixWorld(true);
    const b = new THREE.Box3().setFromObject(group);
    if (!b.isEmpty()) {
      const w = Math.max(0.5, b.max.x - b.min.x);
      const d = Math.max(0.5, b.max.z - b.min.z);
      sh.position.set((b.min.x + b.max.x) / 2, b.min.y - 0.012, (b.min.z + b.max.z) / 2);
      sh.scale.set(clamp(w / 2.0, 0.72, 1.65) * 1.05, clamp(d / 2.0, 0.72, 1.65) * 1.05, 1);
    }
  } catch {}
  return saved;
}
function restoreShadow(stage, saved) {
  const sh = stage && stage.contactShadow;
  if (!sh) return;
  if (saved) {
    sh.position.set(saved.x, saved.y, saved.z);
    sh.scale.set(saved.sx, saved.sy, 1);
  } else {
    sh.position.set(0, -1.17, 0);
    sh.scale.set(1.12, 1.02, 1);
  }
}

/* renderRecipePng(stage, recipe, yawDeg, size, canvasOut, skin):
   старые 5 аргументов работают как раньше; 6-й (skin) — необязательный скин для тестового рендера. */
export function renderRecipePng(stage, recipe, yawDeg = -24, size, canvasOut, skin) {
  const canvas = canvasOut || stage.canvas;
  const sizeOut = size || stage.size;
  const prevSize = stage.size;
  if (sizeOut !== prevSize || stage.renderer.domElement !== canvas) {
    stage.renderer.setSize(sizeOut, sizeOut, false);
    stage.size = sizeOut;
  }
  const raw = buildRawGroup(recipe);
  if (skin) applySkin(raw, skin);
  const outer = fitGroup(raw);
  const yaw = new THREE.Group();
  yaw.add(outer);
  yaw.rotation.y = (recipe && recipe.yaw != null ? recipe.yaw : yawDeg) * DEG;
  stage.scene.add(yaw);
  const saved = placeShadowFor(stage, yaw);
  stage.renderer.render(stage.scene, stage.camera);
  const url = canvas.toDataURL("image/png");
  stage.scene.remove(yaw);
  restoreShadow(stage, saved);
  disposeGroup(yaw);
  return url;
}

export { THREE, DEG, makeMaterial };
