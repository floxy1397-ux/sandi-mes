/* Sandi 2.5.1 «Текстуры на максимум» — 3D-кит подарков (Three.js): примитивы, материалы, процедурные
   albedo/normal/roughness/glow-карты, студия с HDRI-подобным окружением, суперсэмплингом и bloom,
   сборка модели из рецепта и система скинов (applySkin).
   ES-модуль; используется и для рендера PNG (harness), и для интерактивного 3D-просмотра в вебе.

   Текстурный движок v2: 512 px, детерминированный; на каждую текстуру — albedo (тинтуемая base color × map),
   normalMap (Sobel из height), roughnessMap и, где уместно, emissive-glow карта. Всё без внешних ассетов.
   Автодетализация: части без `tex` получают уместную микро-текстуру по материалу/цвету/rough/metal.
   `mat` — премиум-пресеты: gold, silver, copper, bronze, chrome, glass, crystal, jade, obsidian, pearl,
   ceramic, porcelain, leather, velvet, plush, paper, kraft, wood, stone, rubber, neon, holo, wax, ice, candy,
   moss, organic, marble, rust, carbon, camo.
   `applySkin(group, skin)` — 14 стилей (gold, neon, ice, candy, chrome, sakura, obsidian, toxic, cosmic,
   flame, rainbow, aurora, celestial; classic — no-op/возврат к базе). */
import * as THREE from "./three.module.min.js";

const DEG = Math.PI / 180;
const clamp = (v, a, b) => Math.max(a, Math.min(b, v));
const lerp = (a, b, t) => a + (b - a) * t;
const smoothstep = (t) => { t = clamp(t, 0, 1); return t * t * (3 - 2 * t); };
const frac = (v) => v - Math.floor(v);

/* =========================================================================================
   ДЕТЕРМИНИРОВАННЫЙ PRNG + ПРОЦЕДУРНЫЕ ТЕКСТУРЫ v2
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

/* Периодический value-noise (бесшовный по обеим осям) + fbm. */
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
function wrapDelta(d) { if (d > 0.5) d -= 1; else if (d < -0.5) d += 1; return d; }
function starField(seed, count, bigCount, sizeMin, sizeMax) {
  const r = mulberry32(hashStr(seed));
  const out = [];
  for (let i = 0; i < count; i++) {
    const big = i < bigCount;
    out.push([r(), r(), big ? sizeMax * 0.7 + r() * sizeMax : sizeMin + r() * (sizeMax - sizeMin), big ? 0.85 + r() * 0.5 : 0.4 + r() * 0.6]);
  }
  return out;
}
/* Свечение от списка звёзд: сумма гауссовых пятен (бесшовно). */
function starGlow(list, x, y, fall = 1.5) {
  let s = 0;
  for (let i = 0; i < list.length; i++) {
    const st = list[i];
    const dx = wrapDelta(x - st[0]), dy = wrapDelta(y - st[1]);
    const d2 = (dx * dx + dy * dy) / (st[2] * st[2]);
    if (d2 < 6.5) s += st[3] * Math.exp(-d2 * fall);
  }
  return s;
}
/* Гексагональная сетка (бесшовная): возвращает нормированное расстояние до границы ячейки d≈1. */
function hexInfo(x, y, cols = 6, rowsD = 4) {
  const R = 1 / Math.sqrt(3), SQ3 = Math.sqrt(3);
  const U = x * cols;
  const W = y * rowsD * (3 * R);
  const row = Math.round(W / (1.5 * R));
  const cx = Math.round(U - (row & 1) * 0.5) + (row & 1) * 0.5;
  const cy = row * 1.5 * R;
  const dx = Math.abs(U - cx), dy = Math.abs(W - cy);
  return Math.max(dx / (SQ3 * 0.5 * R), (dy + dx / SQ3) / R);
}

/* ---------- описания текстур ---------- */
/* repeat — базовый тайлинг; normal — сила normalMap по умолчанию; rough — разброс roughnessMap;
   map — сила albedo-карты (0 = без карты); glow — есть ли emissive-карта. */
const TEX_DEFS = {
  grain:   { repeat: 8, normal: 0.5, rough: 0.06, map: 1, glow: false },
  brushed: { repeat: 3, normal: 0.55, rough: 0.10, map: 1, glow: false },
  foil:    { repeat: 3, normal: 1.0, rough: 0.12, map: 1, glow: false },
  fabric:  { repeat: 5, normal: 0.9, rough: 0.12, map: 1, glow: false },
  leather: { repeat: 4, normal: 0.95, rough: 0.10, map: 1, glow: false },
  kraft:   { repeat: 3, normal: 0.65, rough: 0.10, map: 1, glow: false },
  wood:    { repeat: 2.2, normal: 1.0, rough: 0.12, map: 1, glow: false },
  stone:   { repeat: 3, normal: 1.15, rough: 0.14, map: 1, glow: false },
  marble:  { repeat: 2.5, normal: 0.65, rough: 0.08, map: 1, glow: true },
  scales:  { repeat: 5, normal: 1.15, rough: 0.10, map: 1, glow: false },
  dots:    { repeat: 4, normal: 0.45, rough: 0.06, map: 1, glow: true },
  leaf:    { repeat: 4, normal: 0.75, rough: 0.08, map: 1, glow: false },
  frost:   { repeat: 3, normal: 0.95, rough: 0.10, map: 1, glow: true },
  stars:   { repeat: 2.5, normal: 0.3, rough: 0.05, map: 0.5, glow: true },
  galaxy:  { repeat: 2, normal: 0.3, rough: 0.06, map: 1, glow: true },
  hex:     { repeat: 3.5, normal: 0.9, rough: 0.08, map: 1, glow: true },
  water:   { repeat: 2.5, normal: 0.9, rough: 0.09, map: 1, glow: true },
  ember:   { repeat: 2.5, normal: 0.5, rough: 0.08, map: 1, glow: true },
  copper:  { repeat: 3, normal: 0.85, rough: 0.12, map: 1, glow: false },
  rust:    { repeat: 3, normal: 0.9, rough: 0.14, map: 1, glow: false },
  carbon:  { repeat: 6, normal: 0.8, rough: 0.08, map: 1, glow: false },
  camo:    { repeat: 2.5, normal: 0.5, rough: 0.10, map: 1, glow: false },
  plush:   { repeat: 5, normal: 1.2, rough: 0.12, map: 1, glow: false },
  ceramic: { repeat: 3, normal: 0.68, rough: 0.16, map: 1, glow: false },
  pearl:   { repeat: 3, normal: 0.52, rough: 0.09, map: 1, glow: false },
  holo:    { repeat: 3, normal: 0.5, rough: 0.06, map: 1, glow: true },
  candy:   { repeat: 2.5, normal: 0.4, rough: 0.05, map: 1, glow: false },
  moss:    { repeat: 4, normal: 1.1, rough: 0.12, map: 1, glow: false },
};
const TEX_ALIAS = {
  sparkle: "stars", sparkles: "stars", hologram: "holo", holographic: "holo", honeycomb: "hex",
  grass: "moss", ice: "frost", porcelain: "ceramic", crystal: "frost", jade: "marble", rock: "stone",
};

const TEX_SIZE = 512;

/* ---------- сэмплеры: h — высота 0..1 (normal/rough), m — albedo-множитель (~0.55..1.1), g — свечение 0..1 ---------- */
function makeSamplers(name, rnd) {
  const TWO = Math.PI * 2;
  switch (name) {
    case "grain": {
      const n = fbm(rnd, 26, 26, 3), fine = fbm(rnd, 84, 84, 2);
      return {
        h: (x, y) => clamp(0.2 + 0.36 * n(x, y) + 0.44 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.86 + 0.20 * (0.55 * n(x, y) + 0.45 * fine(x, y)), 0, 1.12),
        g: null, tint: [1, 1, 1],
      };
    }
    case "brushed": {
      const l1 = makeNoise(rnd, 3, 110), l2 = makeNoise(rnd, 5, 190), fine = makeNoise(rnd, 10, 240);
      return {
        h: (x, y) => clamp(0.28 + 0.42 * l1(x, y) + 0.2 * l2(x, y) + 0.1 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.8 + 0.3 * l1(x, y) + 0.1 * l2(x, y), 0, 1.12),
        g: null, tint: [1, 1, 1],
      };
    }
    case "foil": {
      const n1 = fbm(rnd, 7, 7, 3), n2 = fbm(rnd, 15, 15, 3), rid = fbm(rnd, 5, 5, 3), fine = makeNoise(rnd, 40, 40);
      return {
        h: (x, y) => {
          const cr = Math.pow(Math.abs(n2(x, y) * 2 - 1), 0.55);
          return clamp(0.16 + 0.42 * n1(x, y) + 0.34 * cr + 0.1 * fine(x, y), 0, 1);
        },
        m: (x, y) => {
          const cr = Math.pow(Math.abs(n2(x, y) * 2 - 1), 0.55);
          return clamp(0.74 + 0.34 * n1(x, y) + 0.14 * cr, 0, 1.14);
        },
        g: null, tint: [1, 0.985, 0.95],
      };
    }
    case "fabric": {
      const n = fbm(rnd, 18, 18, 2), th = makeNoise(rnd, 40, 40);
      const weave = (x, y) => 0.5 + 0.5 * Math.sin(x * TWO * 28) * Math.sin(y * TWO * 28);
      return {
        h: (x, y) => clamp(0.16 + 0.48 * weave(x, y) + 0.2 * n(x, y) + 0.14 * th(x, y), 0, 1),
        m: (x, y) => clamp(0.76 + 0.26 * (0.55 * weave(x, y) + 0.45 * n(x, y)) + 0.06 * th(x, y), 0, 1.12),
        g: null, tint: [1, 1, 1],
      };
    }
    case "leather": {
      const n = fbm(rnd, 11, 11, 3), crease = fbm(rnd, 6, 6, 3), pore = makeNoise(rnd, 90, 90), pore2 = makeNoise(rnd, 55, 55);
      return {
        h: (x, y) => {
          const cr = Math.pow(Math.abs(crease(x, y) * 2 - 1), 1.3);
          const pr = Math.pow(pore(x, y), 4) * 0.8 + Math.pow(pore2(x, y), 6) * 0.6;
          return clamp(0.26 + 0.44 * n(x, y) - 0.3 * cr + 0.26 * pr, 0, 1);
        },
        m: (x, y) => {
          const cr = Math.pow(Math.abs(crease(x, y) * 2 - 1), 1.3);
          return clamp(0.8 + 0.22 * n(x, y) - 0.16 * cr, 0, 1.12);
        },
        g: null, tint: [1, 0.94, 0.85],
      };
    }
    case "kraft": {
      const n = fbm(rnd, 10, 10, 3), fiber = fbm(rnd, 46, 14, 3), spot = fbm(rnd, 24, 24, 2);
      return {
        h: (x, y) => clamp(0.2 + 0.4 * n(x, y) + 0.28 * fiber(x, y) + 0.12 * spot(x, y), 0, 1),
        m: (x, y) => clamp(0.78 + 0.22 * n(x, y) - 0.14 * Math.pow(fiber(x, y), 2.4) + 0.08 * spot(x, y), 0, 1.1),
        g: null, tint: [1, 0.95, 0.84],
      };
    }
    case "wood": {
      const warp = fbm(rnd, 4, 3, 3), streak = makeNoise(rnd, 2, 46), fine = makeNoise(rnd, 6, 90), gr = makeNoise(rnd, 16, 16);
      const knot = (x, y) => {
        let k = 0;
        for (const [kx, ky, kr] of [[0.28, 0.34, 0.075], [0.74, 0.7, 0.06], [0.6, 0.12, 0.045]]) {
          const dx = wrapDelta(x - kx), dy = wrapDelta(y - ky);
          const d = Math.sqrt(dx * dx + dy * dy);
          k += Math.exp(-(d * d) / (kr * kr * 0.85));
        }
        return clamp(k, 0, 1.2);
      };
      const ridge = (x, y) => {
        const kn = knot(x, y);
        const ring = Math.sin((y * 6.2 + warp(x, y) * 2.8 + kn * 0.9) * TWO);
        return Math.pow(Math.abs(ring), 0.55);
      };
      return {
        h: (x, y) => clamp(0.18 + 0.36 * ridge(x, y) + 0.24 * streak(x, y) + 0.12 * fine(x, y) + 0.12 * knot(x, y), 0, 1),
        m: (x, y) => {
          const kn = knot(x, y);
          return clamp(0.66 + 0.34 * ridge(x, y) + 0.1 * streak(x, y) + 0.07 * fine(x, y) - 0.3 * kn, 0, 1.12);
        },
        g: null, tint: [1, 0.9, 0.73],
      };
    }
    case "stone": {
      const big = fbm(rnd, 6, 6, 4), med = fbm(rnd, 16, 16, 3), ridge = fbm(rnd, 7, 7, 3), fine = makeNoise(rnd, 64, 64), speck = makeNoise(rnd, 48, 48);
      const crack = (x, y) => Math.pow(clamp(1 - Math.abs(ridge(x, y) - 0.5) * 15, 0, 1), 2.2);
      const spk = (x, y) => Math.pow(speck(x, y), 6);
      return {
        h: (x, y) => clamp(0.24 + 0.4 * big(x, y) + 0.2 * med(x, y) + 0.12 * fine(x, y) - 0.24 * crack(x, y) + 0.12 * spk(x, y), 0, 1),
        m: (x, y) => clamp(0.62 + 0.32 * big(x, y) + 0.18 * med(x, y) - 0.34 * crack(x, y) + 0.14 * spk(x, y), 0, 1.12),
        g: null, tint: [0.95, 0.97, 1.0],
      };
    }
    case "marble": {
      const warp = fbm(rnd, 4, 4, 3), cloud = fbm(rnd, 9, 9, 3), vn = fbm(rnd, 7, 7, 3), fine = makeNoise(rnd, 70, 70);
      const vein = (x, y) => {
        const w = warp(x, y) * 1.6;
        const a = Math.abs(Math.sin((x * 2.0 + y * 1.2 + w * 0.7) * TWO));
        const b = Math.abs(Math.sin((x * 0.9 - y * 1.8 + w * 0.5 + 0.22) * TWO));
        const v = Math.pow(clamp(1 - a * 2.4, 0, 1), 2) + 0.7 * Math.pow(clamp(1 - b * 2.8, 0, 1), 3);
        return clamp(v * (0.55 + 0.7 * vn(x, y)), 0, 1);
      };
      return {
        h: (x, y) => clamp(0.42 + 0.24 * cloud(x, y) + 0.22 * vein(x, y) + 0.08 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.9 + 0.12 * cloud(x, y) - 0.42 * vein(x, y) + 0.04 * fine(x, y), 0, 1.12),
        g: (x, y) => clamp(vein(x, y) * (0.6 + 0.6 * vn(x, y)) + 0.06 * cloud(x, y), 0, 1),
        tint: [0.97, 0.98, 1.0],
      };
    }
    case "scales": {
      const cols = 8, rows = 8, n = fbm(rnd, 12, 12, 2);
      const geo = (x, y) => {
        const rowF = y * rows, row = Math.floor(rowF), off = (row & 1) ? 0.5 : 0;
        const u = x * cols + off, col = Math.floor(u);
        const dx = (u - col - 0.5) * 0.92, dy = (rowF - row - 0.5) * 1.16;
        const rr = Math.sqrt(dx * dx + dy * dy);
        return { rr, dome: clamp(1 - rr * 1.5, 0, 1), edge: clamp(1 - Math.abs(rr - 0.62) * 7, 0, 1) };
      };
      return {
        h: (x, y) => { const q = geo(x, y); return clamp(0.16 + 0.52 * q.dome + 0.22 * q.edge + 0.1 * n(x, y), 0, 1); },
        m: (x, y) => { const q = geo(x, y); return clamp(0.56 + 0.48 * q.dome + 0.1 * q.edge + 0.08 * n(x, y), 0, 1.14); },
        g: null, tint: [1, 1, 1],
      };
    }
    case "dots": {
      const cols = 5, rows = 5, n = fbm(rnd, 14, 14, 2);
      const dot = (x, y) => {
        const rowF = y * rows, row = Math.floor(rowF), off = (row & 1) ? 0.5 : 0;
        const u = x * cols + off, col = Math.floor(u);
        const dx = u - col - 0.5, dy = rowF - row - 0.5;
        return smoothstep(clamp(1 - Math.sqrt(dx * dx + dy * dy) / 0.31, 0, 1));
      };
      return {
        h: (x, y) => clamp(0.18 + 0.58 * dot(x, y) + 0.14 * n(x, y), 0, 1),
        m: (x, y) => clamp(0.78 + 0.28 * dot(x, y) + 0.06 * n(x, y), 0, 1.12),
        g: (x, y) => dot(x, y),
        tint: [1, 1, 1],
      };
    }
    case "leaf": {
      const n = fbm(rnd, 10, 10, 3), fine = makeNoise(rnd, 48, 48), cell = fbm(rnd, 26, 26, 2);
      const vein = (x, y) => {
        const main = Math.pow(Math.abs(Math.sin(Math.PI * x * 2)), 9);
        const side = Math.pow(Math.abs(Math.sin(Math.PI * (y * 4 + Math.abs(x - 0.5) * 2.4))), 8);
        return clamp(main + 0.72 * side, 0, 1);
      };
      return {
        h: (x, y) => clamp(0.26 + 0.28 * n(x, y) + 0.12 * cell(x, y) + 0.1 * fine(x, y) + 0.38 * vein(x, y), 0, 1),
        m: (x, y) => clamp(0.76 + 0.22 * n(x, y) + 0.08 * cell(x, y) - 0.3 * vein(x, y) + 0.05 * fine(x, y), 0, 1.12),
        g: null, tint: [0.92, 1.0, 0.86],
      };
    }
    case "frost": {
      const big = fbm(rnd, 5, 5, 3), rid = fbm(rnd, 11, 11, 3), fine = makeNoise(rnd, 54, 54), cr = makeNoise(rnd, 30, 30);
      const spark = starField("frost-spark2", 52, 10, 0.007, 0.016);
      return {
        h: (x, y) => {
          const r = Math.pow(Math.abs(rid(x, y) * 2 - 1), 0.55);
          const shard = Math.pow(clamp(1 - Math.abs(cr(x, y) - 0.5) * 12, 0, 1), 2);
          return clamp(0.2 + 0.32 * big(x, y) + 0.36 * r + 0.16 * fine(x, y) + 0.2 * shard, 0, 1);
        },
        m: (x, y) => {
          const r = Math.pow(Math.abs(rid(x, y) * 2 - 1), 0.55);
          const shard = Math.pow(clamp(1 - Math.abs(cr(x, y) - 0.5) * 12, 0, 1), 2);
          return clamp(0.68 + 0.32 * big(x, y) + 0.18 * r + 0.14 * shard, 0, 1.14);
        },
        g: (x, y) => clamp(starGlow(spark, x, y, 1.6) + 0.14 * Math.pow(Math.abs(rid(x, y) * 2 - 1), 3), 0, 1),
        tint: [0.88, 0.95, 1.0],
      };
    }
    case "stars": {
      const n = fbm(rnd, 7, 7, 3), fine = makeNoise(rnd, 48, 48);
      const st = starField("stars-v2", 110, 16, 0.006, 0.013);
      return {
        h: (x, y) => clamp(0.34 + 0.34 * n(x, y) + 0.22 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.86 + 0.16 * n(x, y) + 0.06 * fine(x, y), 0, 1.1),
        g: (x, y) => clamp(starGlow(st, x, y, 1.45) + 0.18 * Math.pow(n(x, y), 2.2), 0, 1),
        tint: [1, 1, 1],
      };
    }
    case "galaxy": {
      const n1 = fbm(rnd, 5, 5, 4), n2 = fbm(rnd, 11, 11, 3), fine = makeNoise(rnd, 46, 46);
      const st = starField("galaxy-v2", 120, 20, 0.006, 0.014);
      const neb = (x, y) => {
        const wx = frac(x + 0.13 * Math.sin(TWO * y) + 0.05 * Math.sin(TWO * (y * 2 + x)));
        const wy = frac(y + 0.13 * Math.sin(TWO * x));
        const a = n1(wx, wy), b = n2(wx, wy);
        return clamp(Math.pow(a, 1.5) * 0.85 + Math.pow(b, 2.4) * 0.55, 0, 1);
      };
      return {
        h: (x, y) => clamp(0.36 + 0.32 * n1(x, y) + 0.22 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.2 + 0.9 * neb(x, y) + 0.1 * fine(x, y), 0, 1.12),
        g: (x, y) => clamp(starGlow(st, x, y, 1.35) + 0.65 * Math.pow(neb(x, y), 1.5), 0, 1),
        tint: [0.84, 0.86, 1.0],
      };
    }
    case "hex": {
      const n = fbm(rnd, 10, 10, 2);
      return {
        h: (x, y) => {
          const d = hexInfo(x, y);
          const border = clamp(1 - Math.abs(d - 1) * 5.0, 0, 1);
          return clamp(0.22 + 0.34 * border + 0.24 * n(x, y), 0, 1);
        },
        m: (x, y) => {
          const d = hexInfo(x, y);
          const border = Math.pow(clamp(1 - Math.abs(d - 1) * 5.0, 0, 1), 1.1);
          return clamp(0.66 + 0.42 * border + 0.1 * n(x, y), 0, 1.14);
        },
        g: (x, y) => {
          const d = hexInfo(x, y);
          const border = Math.pow(clamp(1 - Math.abs(d - 1) * 4.8, 0, 1), 1.1);
          return clamp(border * 0.96 + 0.12 * n(x, y), 0, 1);
        },
        tint: [1, 1, 1],
      };
    }
    case "water": {
      const n = fbm(rnd, 9, 9, 2), n2 = fbm(rnd, 20, 20, 2);
      const wav = (x, y) => {
        const a = Math.sin(TWO * (x * 2 + y * 1 + 0.26 * Math.sin(TWO * (x + y * 2))));
        const b = Math.sin(TWO * (x * 1 - y * 2 + 0.3 * Math.sin(TWO * (x * 2 - y))));
        return 0.5 + 0.5 * (0.6 * a + 0.4 * b);
      };
      return {
        h: (x, y) => clamp(0.16 + 0.58 * wav(x, y) + 0.26 * n(x, y) + 0.1 * n2(x, y), 0, 1),
        m: (x, y) => clamp(0.72 + 0.26 * wav(x, y) + 0.1 * n(x, y), 0, 1.12),
        g: (x, y) => clamp(Math.pow(clamp(wav(x, y) * 1.18, 0, 1), 2.4) + 0.18 * n2(x, y), 0, 1),
        tint: [0.9, 0.97, 1.0],
      };
    }
    case "ember": {
      const n1 = fbm(rnd, 9, 9, 3), n2 = fbm(rnd, 22, 22, 2), fine = makeNoise(rnd, 50, 50);
      const wav = (x, y) => 0.5 + 0.5 * Math.sin(TWO * (y * 3 + 0.38 * Math.sin(TWO * x * 2)));
      return {
        h: (x, y) => clamp(0.18 + 0.36 * n1(x, y) + 0.26 * n2(x, y) + 0.22 * wav(x, y), 0, 1),
        m: (x, y) => clamp(0.3 + 0.62 * clamp(0.62 * n1(x, y) + 0.5 * n2(x, y) + 0.26 * wav(x, y), 0, 1) + 0.12 * fine(x, y), 0, 1.14),
        g: (x, y) => clamp(Math.pow(clamp(0.62 * n1(x, y) + 0.5 * n2(x, y) + 0.24 * wav(x, y), 0, 1), 2.1) * 1.35 + 0.12 * fine(x, y), 0, 1),
        tint: [1, 0.86, 0.68],
      };
    }
    case "copper": {
      const n = fbm(rnd, 8, 8, 3), streak = makeNoise(rnd, 3, 40), pat = fbm(rnd, 6, 10, 3), fine = makeNoise(rnd, 60, 60);
      return {
        h: (x, y) => clamp(0.22 + 0.44 * n(x, y) + 0.26 * streak(x, y) + 0.1 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.68 + 0.3 * n(x, y) + 0.14 * streak(x, y) - 0.22 * Math.pow(pat(x, y), 2) + 0.06 * fine(x, y), 0, 1.12),
        g: null, tint: [1, 0.78, 0.62],
      };
    }
    case "rust": {
      const n1 = fbm(rnd, 7, 7, 3), n2 = fbm(rnd, 20, 20, 3), pits = makeNoise(rnd, 70, 70);
      const mask = (x, y) => clamp((n1(x, y) - 0.42) * 3.2, 0, 1);
      return {
        h: (x, y) => clamp(0.2 + 0.42 * n2(x, y) + 0.22 * pits(x, y) + 0.18 * mask(x, y), 0, 1),
        m: (x, y) => clamp(0.74 + 0.26 * n1(x, y) + 0.16 * n2(x, y) - 0.2 * (1 - mask(x, y)), 0, 1.12),
        g: null, tint: [1, 0.8, 0.58],
      };
    }
    case "carbon": {
      const n = makeNoise(rnd, 90, 90), weave = (x, y) => 0.5 + 0.5 * Math.sin(TWO * (x * 18 + y * 18));
      return {
        h: (x, y) => clamp(0.24 + 0.44 * weave(x, y) + 0.24 * n(x, y), 0, 1),
        m: (x, y) => clamp(0.46 + 0.52 * weave(x, y) + 0.14 * n(x, y), 0, 1.12),
        g: null, tint: [0.92, 0.94, 1.0],
      };
    }
    case "camo": {
      const a = fbm(rnd, 4, 4, 3), b = fbm(rnd, 8, 8, 3), fine = makeNoise(rnd, 52, 52);
      const patch = (x, y) => clamp((a(x, y) - 0.42) * 4.2, 0, 1);
      return {
        h: (x, y) => clamp(0.3 + 0.3 * b(x, y) + 0.26 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.52 + 0.5 * patch(x, y) + 0.12 * b(x, y) + 0.06 * fine(x, y), 0, 1.12),
        g: null, tint: [0.9, 0.95, 0.82],
      };
    }
    case "plush": {
      const strand = makeNoise(rnd, 130, 22), strand2 = makeNoise(rnd, 22, 130), n = fbm(rnd, 14, 14, 2);
      return {
        h: (x, y) => clamp(0.12 + 0.5 * strand(x, y) + 0.24 * strand2(x, y) + 0.24 * n(x, y), 0, 1),
        m: (x, y) => clamp(0.74 + 0.26 * (0.5 * strand(x, y) + 0.5 * n(x, y)) + 0.06 * strand2(x, y), 0, 1.12),
        g: null, tint: [1, 0.98, 0.95],
      };
    }
    case "ceramic": {
      const n = fbm(rnd, 10, 10, 3), fine = makeNoise(rnd, 60, 60), cr = fbm(rnd, 16, 16, 2), n2 = fbm(rnd, 24, 24, 2);
      const craze = (x, y) => Math.pow(clamp(1 - Math.abs(cr(x, y) - 0.5) * 20, 0, 1), 2);
      // глазурные «волны» + лёгкий кракелюр: ручная керамика, а не пластик
      const glaze = (x, y) => 0.5 + 0.5 * Math.sin((x * 5 + 0.62 * Math.sin(y * TWO * 3)) * TWO) * Math.sin((y * 4 + 0.45 * Math.sin(x * TWO * 2)) * TWO);
      return {
        h: (x, y) => clamp(0.32 + 0.24 * n(x, y) + 0.1 * fine(x, y) + 0.3 * glaze(x, y) - 0.2 * craze(x, y) + 0.1 * n2(x, y), 0, 1),
        m: (x, y) => clamp(0.88 + 0.1 * n(x, y) + 0.1 * glaze(x, y) - 0.16 * craze(x, y) + 0.04 * n2(x, y), 0, 1.08),
        g: null, tint: [1, 1, 1],
      };
    }
    case "pearl": {
      const n = fbm(rnd, 6, 6, 3), n2 = makeNoise(rnd, 40, 40), sw = (x, y) => 0.5 + 0.5 * Math.sin(TWO * (x * 2 + y * 2 + 0.42 * Math.sin(TWO * (y * 2 + x))));
      return {
        h: (x, y) => clamp(0.36 + 0.32 * sw(x, y) + 0.2 * n(x, y) + 0.12 * n2(x, y), 0, 1),
        m: (x, y) => clamp(0.86 + 0.16 * sw(x, y) + 0.07 * n(x, y) + 0.04 * n2(x, y), 0, 1.1),
        g: null, tint: [1.0, 0.97, 0.985],
      };
    }
    case "holo": {
      const n = fbm(rnd, 9, 9, 3), fine = makeNoise(rnd, 40, 40);
      const band = (x, y) => {
        const a = 0.5 + 0.5 * Math.sin(TWO * (x * 3 + y * 1.5 + 0.45 * Math.sin(TWO * (y * 2 + x))));
        const b = 0.5 + 0.5 * Math.sin(TWO * (x * 1.0 - y * 2.5 + 0.3 * Math.sin(TWO * x)));
        return clamp(0.6 * a + 0.4 * b, 0, 1);
      };
      return {
        h: (x, y) => clamp(0.38 + 0.34 * band(x, y) + 0.2 * n(x, y) + 0.08 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.7 + 0.36 * band(x, y) + 0.08 * n(x, y), 0, 1.14),
        g: (x, y) => clamp(Math.pow(band(x, y), 2.2) * 0.9 + 0.08 * n(x, y), 0, 1),
        tint: [0.95, 0.96, 1.0],
      };
    }
    case "candy": {
      const n = fbm(rnd, 10, 10, 2), fine = makeNoise(rnd, 44, 44);
      const band = (x, y) => 0.5 + 0.5 * Math.sin(TWO * (x * 3 + y * 1 + 0.36 * Math.sin(TWO * (x + y))));
      return {
        h: (x, y) => clamp(0.4 + 0.3 * band(x, y) + 0.18 * n(x, y) + 0.08 * fine(x, y), 0, 1),
        m: (x, y) => clamp(0.78 + 0.26 * band(x, y) + 0.07 * n(x, y), 0, 1.12),
        g: null, tint: [1, 1, 1],
      };
    }
    case "moss": {
      const n = fbm(rnd, 10, 10, 3), blades = makeNoise(rnd, 72, 72), clump = fbm(rnd, 20, 20, 2);
      return {
        h: (x, y) => clamp(0.12 + 0.52 * n(x, y) + 0.3 * blades(x, y) + 0.12 * clump(x, y), 0, 1),
        m: (x, y) => clamp(0.58 + 0.42 * n(x, y) + 0.16 * blades(x, y) + 0.08 * clump(x, y), 0, 1.14),
        g: null, tint: [0.86, 1.0, 0.8],
      };
    }
    default: {
      const n = fbm(rnd, 20, 20, 3);
      return { h: (x, y) => n(x, y), m: (x, y) => 0.9 + 0.1 * n(x, y), g: null, tint: [1, 1, 1] };
    }
  }
}

const _texDataCache = new Map();
const _texCache = new Map();

function resolveTexName(name) {
  if (!name) return null;
  const nm = String(name).toLowerCase();
  if (TEX_DEFS[nm]) return nm;
  if (TEX_ALIAS[nm] && TEX_DEFS[TEX_ALIAS[nm]]) return TEX_ALIAS[nm];
  return null;
}

function buildTexData(name) {
  if (_texDataCache.has(name)) return _texDataCache.get(name);
  const def = TEX_DEFS[name] || TEX_DEFS.grain;
  const rnd = mulberry32(hashStr("sandi-gift-tex3:" + name));
  const s = makeSamplers(name, rnd);
  const N = TEX_SIZE;
  const H = new Float32Array(N * N), M = new Float32Array(N * N), G = new Float32Array(N * N);
  for (let py = 0; py < N; py++) {
    const y = (py + 0.5) / N;
    for (let px = 0; px < N; px++) {
      const x = (px + 0.5) / N;
      const i = py * N + px;
      H[i] = clamp(s.h(x, y), 0, 1);
      M[i] = s.m ? clamp(s.m(x, y), 0, 1.2) : 0.92;
      G[i] = s.g ? clamp(s.g(x, y), 0, 1) : 0;
    }
  }
  const mk = (w, h) => { const c = document.createElement("canvas"); c.width = w; c.height = h; return c; };
  const put = (canvas, fn) => {
    const cx = canvas.getContext("2d");
    const img = cx.createImageData(N, N);
    const d = img.data;
    for (let i = 0; i < N * N; i++) {
      const c = fn(i);
      d[i * 4] = c[0]; d[i * 4 + 1] = c[1]; d[i * 4 + 2] = c[2]; d[i * 4 + 3] = 255;
    }
    cx.putImageData(img, 0, 0);
    return canvas;
  };
  const tint = s.tint || [1, 1, 1];
  const canvases = {};
  // albedo: тинтуемая карта (base color × map); значения ~0.55..1.12, лёгкий цветовой оттенок
  if (def.map) {
    canvases.albedo = put(mk(N, N), (i) => {
      const v = clamp(M[i], 0, 1.15);
      return [clamp(v * tint[0], 0, 1) * 255, clamp(v * tint[1], 0, 1) * 255, clamp(v * tint[2], 0, 1) * 255];
    });
  }
  // normal: Sobel из height (бесшовно); сила рельефа зашита умеренно, финальная — normalScale
  canvases.normal = put(mk(N, N), (i) => {
    const px = i % N, py = (i / N) | 0;
    const xm = (px + N - 1) % N, xp = (px + 1) % N;
    const ym = (py + N - 1) % N, yp = (py + 1) % N;
    const hl = H[py * N + xm], hr = H[py * N + xp], hu = H[ym * N + px], hd = H[yp * N + px];
    const hul = H[ym * N + xm], hur = H[ym * N + xp], hdl = H[yp * N + xm], hdr = H[yp * N + xp];
    // Собель: Gx = правый столбец − левый, Gy = нижняя строка − верхняя
    const dx = (hur + 2 * hr + hdr) - (hul + 2 * hl + hdl);
    const dy = (hdl + 2 * hd + hdr) - (hul + 2 * hu + hur);
    const k = 2.6;
    // текстура flipY: v растёт вверх, поэтому ny = +dy (dy — разность по строкам изображения)
    let nx = -dx * k, ny = dy * k, nz = 1;
    const l = Math.sqrt(nx * nx + ny * ny + nz * nz) || 1;
    nx /= l; ny /= l; nz /= l;
    return [(nx * 0.5 + 0.5) * 255, (ny * 0.5 + 0.5) * 255, (nz * 0.5 + 0.5) * 255];
  });
  // roughness: множитель 0.8..1.0 (микровариации)
  canvases.rough = put(mk(N, N), (i) => {
    const v = clamp(1 - def.rough * (0.35 + 0.65 * (1 - H[i])), 0.72, 1);
    const q = Math.round(v * 255);
    return [q, q, q];
  });
  if (def.glow) {
    canvases.glow = put(mk(N, N), (i) => {
      const q = Math.round(clamp(G[i], 0, 1) * 255);
      return [q, q, q];
    });
  }
  const out = { canvases, def, name };
  _texDataCache.set(name, out);
  return out;
}

function tuneTexture(tex, repeat, colorSpace) {
  tex.wrapS = tex.wrapT = THREE.RepeatWrapping;
  tex.repeat.set(repeat, repeat);
  tex.anisotropy = 8;
  tex.magFilter = THREE.LinearFilter;
  tex.minFilter = THREE.LinearMipmapLinearFilter;
  tex.generateMipmaps = true;
  if (colorSpace) tex.colorSpace = colorSpace;
  tex.needsUpdate = true;
  return tex;
}

/* getTex(name, scale) → { map, normal, rough, glow, def, repeat }; лениво и с кэшем по name@scale. */
function getTex(name, scale = 1) {
  const nm = resolveTexName(name);
  if (!nm) return null;
  const sc = Math.round(clamp(+scale || 1, 0.08, 10) * 100) / 100;
  const key = nm + "@" + sc;
  if (_texCache.has(key)) return _texCache.get(key);
  const data = buildTexData(nm);
  const rep = Math.max(1, data.def.repeat * sc);
  const mk = (canvas, cs) => canvas ? tuneTexture(new THREE.CanvasTexture(canvas), rep, cs) : null;
  const out = {
    name: nm, def: data.def, repeat: rep,
    map: mk(data.canvases.albedo, THREE.SRGBColorSpace),
    normal: mk(data.canvases.normal, null),
    rough: mk(data.canvases.rough, null),
    glow: mk(data.canvases.glow, THREE.SRGBColorSpace),
  };
  _texCache.set(key, out);
  return out;
}

/* =========================================================================================
   МАТЕРИАЛЫ: премиум-пресеты `mat` + автодетализация текстур
   ========================================================================================= */
const MAT_PRESETS = {
  gold:      { color: "#f5c542", metal: 0.93, rough: 0.16, clear: 1,    env: 1.38, tex: "foil", texScale: 1.15, bump: 0.045 },
  silver:    { color: "#d9dfe9", metal: 0.95, rough: 0.13, clear: 1,    env: 1.42, tex: "brushed", texScale: 1.4, bump: 0.035 },
  copper:    { color: "#c9773f", metal: 0.9,  rough: 0.2,  clear: 1,    env: 1.32, tex: "copper", texScale: 1.3, bump: 0.045 },
  bronze:    { color: "#b07a3c", metal: 0.88, rough: 0.22, clear: 1,    env: 1.28, tex: "copper", texScale: 1.6, bump: 0.05 },
  chrome:    { color: "#eef2f8", metal: 1,    rough: 0.035, clear: 1,   env: 1.95, tex: "brushed", texScale: 2.2, bump: 0.02 },
  glass:     { color: "#cfe8ff", metal: 0.0,  rough: 0.04, clear: 1,    env: 1.8,  opacity: 0.36, grain: false },
  crystal:   { color: "#a5e8ff", metal: 0.12, rough: 0.05, clear: 1,    env: 1.85, flat: true, emit: 0.14, tex: "frost", texScale: 1.2, bump: 0.03 },
  jade:      { color: "#4fbf8a", metal: 0.12, rough: 0.16, clear: 1,    env: 1.5,  tex: "marble", texScale: 1.4, bump: 0.03 },
  obsidian:  { color: "#1a1626", metal: 0.62, rough: 0.07, clear: 1,    env: 1.78, tex: "marble", texScale: 1.6, bump: 0.03, iro: 0.35, iroIOR: 1.55, emit: 0.06, emitColor: "#7c3aed" },
  pearl:     { color: "#f2ece6", metal: 0.22, rough: 0.16, clear: 1,    env: 1.52, tex: "pearl", texScale: 1.5, bump: 0.025, iro: 0.45, iroIOR: 1.55, sheen: 0.6 },
  ceramic:   { color: "#f4f1ea", metal: 0.03, rough: 0.12, clear: 1,    env: 1.28, tex: "ceramic", texScale: 1.6, bump: 0.02 },
  porcelain: { color: "#f6f2ec", metal: 0.02, rough: 0.1,  clear: 1,    env: 1.32, tex: "ceramic", texScale: 2.0, bump: 0.018 },
  leather:   { color: "#6b4226", metal: 0.04, rough: 0.52, clear: 0.35, env: 0.85, tex: "leather", texScale: 1.4, bump: 0.045 },
  velvet:    { color: "#9f1239", metal: 0.02, rough: 0.86, clear: 0.06, env: 0.55, sheen: 1, sheenRough: 0.6, tex: "fabric", texScale: 1.5, bump: 0.05 },
  plush:     { color: "#c98a5a", metal: 0.02, rough: 0.82, clear: 0.05, env: 0.6,  sheen: 0.8, sheenRough: 0.7, tex: "plush", texScale: 1.3, bump: 0.06 },
  paper:     { color: "#f0e2c8", metal: 0.02, rough: 0.8,  clear: 0.1,  env: 0.6,  tex: "kraft", texScale: 1.2, bump: 0.035 },
  kraft:     { color: "#d9b07a", metal: 0.02, rough: 0.85, clear: 0.08, env: 0.55, tex: "kraft", texScale: 1.1, bump: 0.04 },
  wood:      { color: "#8a5a35", metal: 0.05, rough: 0.6,  clear: 0.3,  env: 0.8,  tex: "wood", texScale: 1.0, bump: 0.06 },
  stone:     { color: "#8a8f98", metal: 0.06, rough: 0.78, clear: 0.16, env: 0.75, tex: "stone", texScale: 1.0, bump: 0.08 },
  rubber:    { color: "#2b303a", metal: 0.04, rough: 0.72, clear: 0.12, env: 0.7,  tex: "grain", texScale: 1.6, bump: 0.035 },
  neon:      { color: "#22d3ee", metal: 0.1,  rough: 0.18, clear: 1,    env: 1.3,  emit: 1.1, grain: false },
  holo:      { color: "#c4b5fd", metal: 0.8,  rough: 0.12, clear: 1,    env: 1.9,  iro: 1, iroIOR: 1.5, iroRange: [100, 560], tex: "holo", texScale: 1.3, bump: 0.035 },
  wax:       { color: "#f2e3c2", metal: 0.02, rough: 0.42, clear: 0.5,  env: 0.9,  sheen: 0.5, tex: "ceramic", texScale: 1.3, bump: 0.025, emit: 0.05 },
  ice:       { color: "#c8f0ff", metal: 0.06, rough: 0.06, clear: 1,    env: 1.9,  tex: "frost", texScale: 1.2, bump: 0.035, iro: 0.3, iroIOR: 1.5, emit: 0.1, emitColor: "#9fe3ff" },
  candy:     { color: "#ff8fb0", metal: 0.06, rough: 0.09, clear: 1,    env: 1.6,  tex: "candy", texScale: 1.4, bump: 0.03, iro: 0.25 },
  moss:      { color: "#4a8a3a", metal: 0.03, rough: 0.78, clear: 0.15, env: 0.6,  tex: "moss", texScale: 1.4, bump: 0.06 },
  organic:   { color: "#4ca64c", metal: 0.04, rough: 0.5,  clear: 0.35, env: 0.85, tex: "leaf", texScale: 1.2, bump: 0.035 },
  marble:    { color: "#e8e4dc", metal: 0.04, rough: 0.22, clear: 1,    env: 1.1,  tex: "marble", texScale: 1.1, bump: 0.03 },
  rust:      { color: "#a65a2e", metal: 0.25, rough: 0.75, clear: 0.1,  env: 0.7,  tex: "rust", texScale: 1.2, bump: 0.05 },
  carbon:    { color: "#20242c", metal: 0.45, rough: 0.3,  clear: 0.8,  env: 1.2,  tex: "carbon", texScale: 1.8, bump: 0.035 },
  camo:      { color: "#5a6b3a", metal: 0.04, rough: 0.72, clear: 0.15, env: 0.65, tex: "camo", texScale: 1.4, bump: 0.035 },
};

/* Автодетализация: если у части нет явного `tex`, подбираем уместную микро-текстуру по материалу/цвету. */
function autoTexFor(p, color, metal, rough, emit, flat, opacity) {
  if (p.autoTex === false || flat || opacity < 0.98 || emit > 0.35) return null;
  if (p.tex === null || p.tex === false || p.tex === "none") return null;
  const hsl = { h: 0, s: 0, l: 0 };
  try { color.getHSL(hsl, THREE.SRGBColorSpace); } catch { color.getHSL(hsl); }
  const hue = hsl.h, sat = hsl.s, lum = hsl.l;
  if (metal > 0.66) {
    const warm = hue > 0.03 && hue < 0.17 && sat > 0.28;
    return warm ? "foil" : "brushed";
  }
  const green = hue > 0.2 && hue < 0.47 && sat > 0.28;
  if (green && rough < 0.78) return "leaf";
  if (rough >= 0.62) {
    if (sat < 0.16) return "stone";
    if (sat > 0.3) return "fabric";
    return "grain";
  }
  if (rough <= 0.24) return (sat < 0.2 && lum > 0.58) ? "pearl" : "ceramic";
  if (sat < 0.14 && rough > 0.42) return "stone";
  if (sat > 0.42 && rough > 0.35 && hue > 0.02 && hue < 0.12) return "leather";
  return "grain";
}

const _BASE_KEYS = [
  "metalness", "roughness", "clearcoat", "clearcoatRoughness", "emissiveIntensity", "envMapIntensity",
  "opacity", "transparent", "depthWrite", "bumpScale", "iridescence", "iridescenceIOR", "sheen", "sheenRoughness",
];

function snapshotMaterial(m) {
  const base = {
    color: m.color.clone(),
    emissive: m.emissive.clone(),
    map: m.map || null,
    normalMap: m.normalMap || null,
    normalScale: [m.normalScale ? m.normalScale.x : 1, m.normalScale ? m.normalScale.y : 1],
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
    clearcoatRoughness: 0.085,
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

  // ---- текстуры: явные (`tex`) или автодетализация ----
  const explicitTex = g("tex", null);
  const texScale = +g("texScale", 1);
  const bumpOv = p.bump !== undefined ? +p.bump : (preset && preset.bump !== undefined ? +preset.bump : null);
  const grainOn = g("grain", true);
  let tx = null, auto = false;
  if (explicitTex && resolveTexName(explicitTex)) {
    tx = getTex(explicitTex, texScale);
  } else if (grainOn) {
    const at = autoTexFor(p, color, metal, rough, emit, flat, opacity);
    if (at) { tx = getTex(at, p.autoTexScale != null ? +p.autoTexScale : 1); auto = true; }
  }
  if (tx) {
    const def = tx.def || {};
    let ns = 0;
    if (p.normal != null) ns = +p.normal;
    else if (bumpOv != null) ns = (def.normal || 0.6) * clamp(bumpOv / 0.04, 0.15, 2.6);
    else ns = def.normal || 0.6;
    if (auto) ns *= 0.84;
    if (transparent) {
      m.map = null;
      m.normalMap = (explicitTex && tx.normal) ? tx.normal : null;
      if (m.normalMap) m.normalScale.set(ns * 0.4, ns * 0.4);
      m.roughnessMap = null;
    } else {
      m.map = tx.map || null;
      m.normalMap = tx.normal || null;
      if (m.normalMap) m.normalScale.set(ns, ns);
      m.roughnessMap = tx.rough || null;
    }
  }

  m.userData.giftBase = snapshotMaterial(m);
  m.userData.texName = tx ? tx.name : null;
  m.userData.autoTex = auto;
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
   СКИНЫ v2 (applySkin): 14 стилей из V25-SPEC §1.2; classic — no-op / возврат к базе.
   Скины используют новые albedo/normal/roughness/glow-карты: золото — чеканная фольга, неон — тёмная
   база + неоновая сетка, лёд — морозные кристаллы, космос — галактика, пламя — угли, радуга — голография и т.д.
   Поля скина: id / preset (выбор стиля); опциональные override-поля: from, to, tint, tintAmt, metal, rough,
   clear, env, emit, emitColor, iridescence, iroIOR, iroRange, tex, texScale, normal, bump, glowTex.
   Для известных стилей текстура выбирается пресетом (v2), override `tex` влияет только на неизвестные стили.
   Исходные параметры материалов сохраняются в material.userData.giftBase — applySkin идемпотентен.
   ========================================================================================= */
const SKIN_PRESETS = {
  gold: {
    ramp: ["#8f4200", "#e8a11f", "#f8c64a"],
    metal: 0.9, rough: 0.17, clear: 1, env: 1.0,
    tex: "foil", texScale: 1.15, normal: 1.15,
    emitColor: "#ffd27a", emitBase: 0.06, glow: 0, glowTex: null,
    sparkle: 1.85, sparkleColor: "#fff3c8",
    iridescence: 0, iroIOR: 1.4,
  },
  neon: {
    ramp: ["#05070f", "#101a3a", "#28307a"],
    from: "#22d3ee", to: "#f472b6", grad: true, gradBright: [0.02, 0.1], gradEmissive: true,
    metal: 0.25, rough: 0.22, clear: 0.9, env: 1.35,
    tex: "hex", texScale: 0.72, normal: 0.9,
    emitColor: "#22d3ee", emitBase: 0.6, glow: 2.0, glowTex: "hex",
    sparkle: 2.2, sparkleColor: null,
    iridescence: 0.15, iroIOR: 1.5,
  },
  ice: {
    ramp: ["#0a3566", "#6fcdfb", "#eefcff"],
    metal: 0.14, rough: 0.05, clear: 1, env: 1.65,
    tex: "frost", texScale: 1.1, normal: 1.05,
    emitColor: "#9fe3ff", emitBase: 0.1, glow: 0.95, glowTex: "frost",
    sparkle: 2.0, sparkleColor: "#eaffff",
    iridescence: 0.35, iroIOR: 1.45,
  },
  candy: {
    ramp: ["#a3123f", "#fb7185", "#ffe066"],
    metal: 0.06, rough: 0.08, clear: 1, env: 1.65,
    tex: "candy", texScale: 1.2, normal: 0.55,
    emitColor: "#ffe3ea", emitBase: 0.1, glow: 0.5, glowTex: "dots",
    sparkle: 1.9, sparkleColor: "#fffbe0",
    iridescence: 0.3, iroIOR: 1.5,
  },
  chrome: {
    ramp: ["#2c3444", "#98a5b9", "#ffffff"],
    metal: 1, rough: 0.04, clear: 1, env: 1.85,
    tex: "brushed", texScale: 2.6, normal: 0.28,
    emitColor: "#ffffff", emitBase: 0, glow: 0, glowTex: null,
    sparkle: 1.7, sparkleColor: "#ffffff",
    iridescence: 0, iroIOR: 1.4,
  },
  sakura: {
    ramp: ["#a8325c", "#f9a8d4", "#fff1f7"],
    metal: 0.18, rough: 0.19, clear: 1, env: 1.5,
    tex: "pearl", texScale: 1.5, normal: 0.4,
    emitColor: "#ffc2dd", emitBase: 0.09, glow: 0.55, glowTex: "stars",
    sparkle: 1.8, sparkleColor: "#fff5fa",
    iridescence: 0.5, iroIOR: 1.55,
  },
  obsidian: {
    ramp: ["#04050b", "#141a2e", "#3a3466"],
    metal: 0.72, rough: 0.06, clear: 1, env: 1.55,
    tex: "marble", texScale: 1.5, normal: 0.5,
    emitColor: "#8b5cf6", emitBase: 0.16, glow: 1.15, glowTex: "marble",
    sparkle: 2.1, sparkleColor: "#e9dcff",
    iridescence: 0.4, iroIOR: 1.6,
  },
  toxic: {
    ramp: ["#14532d", "#65d64a", "#e2ff9e"],
    from: "#a3e635", to: "#16a34a", grad: true, gradBright: [0.3, 0.88], gradEmissive: true,
    metal: 0.18, rough: 0.16, clear: 1, env: 1.55,
    tex: "hex", texScale: 1.3, normal: 1.0,
    emitColor: "#a3e635", emitBase: 0.3, glow: 1.15, glowTex: "hex",
    sparkle: 2.0, sparkleColor: null,
    iridescence: 0.2, iroIOR: 1.45,
  },
  cosmic: {
    ramp: ["#0a0720", "#312e81", "#8b5cf6"],
    from: "#312e81", to: "#7c3aed", grad: true, gradBright: [0.62, 1.15], gradEmissive: false,
    metal: 0.5, rough: 0.13, clear: 1, env: 1.55,
    tex: "galaxy", texScale: 1.2, normal: 0.3,
    emitColor: "#9d7bff", emitBase: 0.22, glow: 1.35, glowTex: "galaxy",
    sparkle: 2.1, sparkleColor: "#efe8ff",
    iridescence: 0.55, iroIOR: 1.6,
  },
  flame: {
    ramp: ["#7c1d0a", "#f97316", "#ffe08a"],
    from: "#f97316", to: "#ef4444", grad: true, gradBright: [0.42, 1.0], gradEmissive: true,
    metal: 0.5, rough: 0.2, clear: 1, env: 1.55,
    tex: "ember", texScale: 1.2, normal: 0.6,
    emitColor: "#ff7a1a", emitBase: 0.35, glow: 1.35, glowTex: "ember",
    sparkle: 2.1, sparkleColor: "#fff0b8",
    iridescence: 0.15, iroIOR: 1.45,
  },
  rainbow: {
    rainbow: true,
    metal: 0.85, rough: 0.1, clear: 1, env: 1.65,
    tex: "holo", texScale: 1.2, normal: 0.55,
    emitColor: "#ffffff", emitBase: 0.08, glow: 0.6, glowTex: "holo",
    sparkle: 1.95, sparkleColor: null,
    iridescence: 1, iroIOR: 1.75, iroRange: [90, 680],
    from: "#f472b6", to: "#38bdf8", gradEmissive: true,
  },
  aurora: {
    ramp: ["#0b3b4a", "#2dd4bf", "#e9d5ff"],
    from: "#2dd4bf", to: "#a855f7", grad: true, gradBright: [0.42, 1.0], gradEmissive: true,
    metal: 0.55, rough: 0.13, clear: 1, env: 1.55,
    tex: "holo", texScale: 1.25, normal: 0.5,
    emitColor: "#2dd4bf", emitBase: 0.3, glow: 1.15, glowTex: "water",
    sparkle: 2.05, sparkleColor: null,
    iridescence: 0.7, iroIOR: 1.6, iroRange: [120, 620],
  },
  celestial: {
    ramp: ["#844a05", "#f0bd45", "#ffe9a8"],
    metal: 0.9, rough: 0.13, clear: 1, env: 1.08,
    tex: "foil", texScale: 1.15, normal: 1.0,
    emitColor: "#ffe07a", emitBase: 0.16, glow: 1.5, glowTex: "stars",
    sparkle: 2.3, sparkleColor: "#fffbe8",
    iridescence: 0.6, iroIOR: 1.6, iroRange: [130, 600],
  },
};

const _cB = new THREE.Color();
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

/* Нормализует объект скина в полный дескриптор. null → classic/no-op. */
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
  const known = !!d;
  if (d) d = Object.assign({}, d);
  else {
    const from = skin.from || "#c4b5fd", to = skin.to || "#7c3aed";
    d = {
      ramp: [hexMix(to, "#000000", 0.55), hexMix(to, from, 0.55), from],
      metal: 0.6, rough: 0.2, clear: 1, env: 1.5,
      tex: "grain", texScale: 1.3, normal: 0.7,
      emitColor: from, emitBase: 0.12, glow: 0, glowTex: null,
      sparkle: 1.7, sparkleColor: "#ffffff", iridescence: 0.2, iroIOR: 1.5,
    };
  }
  if (typeof presetRaw === "object" && presetRaw) Object.assign(d, presetRaw);

  const origFrom = skin.from || d.from || null;
  const origTo = skin.to || d.to || null;
  if (d.grad) { d.from = origFrom || d.from; d.to = origTo || d.to; }

  // override-поля из данных скина (gifts-data.js / style).
  // v2: для известных стилей metal/env откалиброваны пресетом под новое HDRI-окружение
  // (иначе золото/серебро ловят холодные софтбоксы и уходят в зелень); rough/clear/tint/emit — из данных.
  if (ov("metal") != null && !known) d.metal = clamp(+ov("metal"), 0, 1);
  if (ov("rough") != null) d.rough = clamp(+ov("rough"), 0.02, 1);
  if (ov("clear") != null) d.clear = clamp(+ov("clear"), 0, 1);
  if (ov("env") != null && !known) d.env = Math.max(d.env || 0, +ov("env"));
  if (ov("iridescence") != null) d.iridescence = clamp(+ov("iridescence"), 0, 1);
  if (ov("iro") != null) d.iridescence = clamp(+ov("iro"), 0, 1);
  if (ov("iroIOR") != null) d.iroIOR = +ov("iroIOR");
  if (ov("bump") != null) d.bump = +ov("bump");
  if (ov("normal") != null) d.normal = +ov("normal");
  if (ov("texScale") != null) d.texScale = +ov("texScale");
  // v2: для известных стилей текстуру выбирает пресет (золото — фольга, космос — галактика и т.д.);
  // override tex применяем только к неизвестным/кастомным стилям
  if (!known && ov("tex") !== undefined) {
    const tv = ov("tex");
    if (tv === null || tv === false || tv === "") d.tex = null;
    else { const nm = resolveTexName(tv); if (nm) d.tex = nm; }
  }
  if (known && d.tex) d.tex = resolveTexName(d.tex) || d.tex;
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
    else { const nm = resolveTexName(gt); if (nm) d.glowTex = nm; }
  }
  if (Array.isArray(ov("gradBright"))) d.gradBright = ov("gradBright");
  if (Array.isArray(ov("iroRange"))) d.iroRange = ov("iroRange");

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
      d.from = hexMix(d.from, tint, amt);
      d.to = hexMix(d.to, tint, amt * 0.12);
    } else if (d.ramp) {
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
  m.normalMap = b.normalMap || null;
  if (m.normalScale) {
    if (b.normalScale) m.normalScale.set(b.normalScale[0], b.normalScale[1]);
    else m.normalScale.set(1, 1);
  }
  m.bumpMap = b.bumpMap || null;
  m.roughnessMap = b.roughnessMap || null;
  m.emissiveMap = b.emissiveMap || null;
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
    return out.setHSL(h, 0.58, 0.62);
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
    return out.setHSL(h, 0.58, 0.8);
  }
  if (sk.gradEmissive) {
    const a = sk.emitFrom || sk.from, b = sk.emitTo || sk.to;
    if (a && b) { out.set(a).lerp(_cB.set(b), u).lerp(_cB.set("#ffffff"), 0.38); return out; }
  }
  out.set(sk.emitColor || (sk.ramp ? sk.ramp[2] : "#ffffff")).lerp(_cB.set("#ffffff"), 0.42);
  return out;
}

function skinNormalScale(sk, tx) {
  const base = tx ? (tx.def.normal || 0.6) : 0.6;
  if (sk.normal != null) return clamp(+sk.normal, 0, 3);
  if (sk.bump == null) return base * 0.95;
  if (sk.bump <= 0.12) return clamp(sk.bump / 0.04, 0.15, 2.6) * base;
  return clamp(0.68 + sk.bump * 1.35, 0.5, 1.8) * base;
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
      const gScale = (sk.glowTex === sk.tex) ? (sk.texScale == null ? 1 : sk.texScale) : 0.9;
      glowTx = getTex(sk.glowTex, gScale);
    } catch { glowTx = null; }
  }
  const ns = tx ? skinNormalScale(sk, tx) : 0;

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
    m.map = null; m.normalMap = null; m.bumpMap = null; m.roughnessMap = null; m.bumpScale = 0;
    if (m.normalScale) m.normalScale.set(1, 1);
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
    m.normalMap = tx ? tx.normal : null;
    if (m.normalScale) m.normalScale.set(ns * 0.5, ns * 0.5);
    m.bumpMap = null; m.bumpScale = 0;
    m.roughnessMap = null;
    if (glowTx && glowTx.glow) {
      m.emissiveMap = glowTx.glow;
      m.emissive.copy(emit);
      m.emissiveIntensity = Math.min(0.8, (sk.glow == null ? 0.3 : sk.glow) * 0.65);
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
    m.clearcoatRoughness = 0.07;
    m.envMapIntensity = sk.env;
    if ("iridescence" in m) {
      m.iridescence = sk.iridescence || 0;
      m.iridescenceIOR = sk.iroIOR || 1.45;
      m.iridescenceThicknessRange = sk.iroRange ? [sk.iroRange[0], sk.iroRange[1]] : [110, 560];
    }
    if (tx) {
      m.map = tx.map || null;
      m.normalMap = tx.normal || null;
      if (m.normalScale) m.normalScale.set(ns, ns);
      m.roughnessMap = tx.rough || null;
    } else {
      m.map = null; m.normalMap = null; m.roughnessMap = null;
      if (m.normalScale) m.normalScale.set(1, 1);
    }
    m.bumpMap = null; m.bumpScale = 0;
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
  m.transparent = b.transparent;
  m.opacity = b.opacity;
  m.depthWrite = b.depthWrite;
  m.needsUpdate = true;
}

/* applySkin(group, skin): применяет скин ко всей группе. skin — объект из SANDI_GIFTS.SKINS
   (или строка id, или {id}). classic / null / undefined → возвращает исходный (базовый) вид. */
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
    normal: sk.normal == null ? null : sk.normal,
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
   СТУДИЯ v2: HDRI-подобное окружение (тёмная студия + крупные софтбоксы), тёплый ключевой,
   холодный заполняющий и контровой свет, мягкая контактная тень, ACES, суперсэмплинг и bloom.
   ========================================================================================= */
function makeEnvTexture() {
  const c = document.createElement("canvas");
  c.width = 1024; c.height = 512;
  const x = c.getContext("2d");
  // тёмная студия: верх чуть светлее, низ почти чёрный
  const sky = x.createLinearGradient(0, 0, 0, 512);
  sky.addColorStop(0.0, "#3b4256");
  sky.addColorStop(0.28, "#1e2433");
  sky.addColorStop(0.5, "#121722");
  sky.addColorStop(0.72, "#0a0e16");
  sky.addColorStop(1.0, "#04060b");
  x.fillStyle = sky; x.fillRect(0, 0, 1024, 512);

  // мягкий эллиптический софтбокс (радиальный градиент, без фильтров — быстро)
  const box = (cx, cy, rx, ry, col, a, core = 0.3) => {
    x.save();
    x.translate(cx, cy);
    x.scale(rx, ry);
    const g = x.createRadialGradient(0, 0, 0, 0, 0, 1);
    g.addColorStop(0, col);
    g.addColorStop(core, col);
    g.addColorStop(0.62, col);
    g.addColorStop(1, "rgba(0,0,0,0)");
    x.globalAlpha = a;
    x.fillStyle = g;
    x.beginPath(); x.arc(0, 0, 1, 0, Math.PI * 2); x.fill();
    x.restore();
    x.globalAlpha = 1;
  };
  const strip = (px, py, w, h, col, a) => {
    const g = x.createLinearGradient(px, py, px, py + h);
    g.addColorStop(0, col); g.addColorStop(0.5, col); g.addColorStop(1, "rgba(0,0,0,0)");
    x.globalAlpha = a; x.fillStyle = g; x.fillRect(px, py, w, h); x.globalAlpha = 1;
  };

  // тёплый ключевой софтбокс (справа-сверху) + гало
  box(760, 118, 320, 220, "#ffd9a8", 0.5, 0.15);
  box(760, 112, 148, 96, "#fff6e2", 1.0, 0.42);
  box(792, 124, 70, 40, "#ffffff", 0.95, 0.35);
  // холодный заполняющий (слева)
  box(186, 168, 300, 230, "#9db8ff", 0.42, 0.15);
  box(190, 164, 168, 128, "#dbe8ff", 0.95, 0.42);
  box(172, 176, 80, 58, "#ffffff", 0.85, 0.35);
  // мягкий фронтальный (для широких бликов)
  box(520, 150, 150, 76, "#fff8ec", 0.55, 0.2);
  // цветной контровой: розовый и циан
  box(468, 338, 160, 76, "#ff6ac8", 0.72, 0.25);
  box(952, 300, 78, 92, "#5ff0ff", 0.82, 0.3);
  // тёплый нижний отскок
  box(320, 448, 380, 56, "#8a5a36", 0.5, 0.2);
  // яркие полосы-лампы сверху
  strip(350, 18, 320, 26, "#ffffff", 0.85);
  strip(70, 56, 150, 14, "#eaf2ff", 0.75);
  strip(890, 46, 100, 12, "#ffd9a8", 0.7);
  // маленькие яркие блики (искры отражений на металле/стекле)
  for (const [gx, gy, gr, gc, ga] of [
    [806, 250, 11, "#ffffff", 1.0], [246, 330, 10, "#fff2d8", 0.95], [566, 116, 8, "#ffffff", 0.9],
    [634, 262, 7, "#cfe0ff", 0.9], [420, 92, 9, "#fff6e2", 0.9], [980, 190, 7, "#ffffff", 0.9],
  ]) box(gx, gy, gr * 3.2, gr * 3.2, gc, ga, 0.22);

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
  g.addColorStop(0.0, "rgba(3,5,14,0.86)");
  g.addColorStop(0.28, "rgba(3,5,14,0.68)");
  g.addColorStop(0.52, "rgba(3,5,14,0.38)");
  g.addColorStop(0.74, "rgba(3,5,14,0.15)");
  g.addColorStop(0.9, "rgba(3,5,14,0.04)");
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
  renderer.toneMappingExposure = 1.08;
  renderer.outputColorSpace = THREE.SRGBColorSpace;

  const scene = new THREE.Scene();
  const env = makeEnvTexture();
  scene.environment = env;
  scene.environmentIntensity = 1.36;

  const camera = new THREE.PerspectiveCamera(31, 1, 0.1, 100);
  camera.position.set(0, 0.62, 5.75);
  camera.lookAt(0, -0.02, 0);

  // тёплый ключевой, холодный заполняющий, контровой (холодный + тёплый), верхний, ambient
  const key = new THREE.DirectionalLight(0xfff2dc, 2.6); key.position.set(3.4, 5.4, 4.6); scene.add(key);
  const fill = new THREE.DirectionalLight(0xbfd4ff, 1.1); fill.position.set(-4.6, 2.0, 3.4); scene.add(fill);
  const rim = new THREE.DirectionalLight(0x9db4ff, 2.35); rim.position.set(-4.4, 2.6, -3.8); scene.add(rim);
  const warm = new THREE.DirectionalLight(0xffb27a, 1.1); warm.position.set(2.6, 1.4, -4.4); scene.add(warm);
  const top = new THREE.DirectionalLight(0xcfe0ff, 0.4); top.position.set(0, 5.0, -2.0); scene.add(top);
  const ambient = new THREE.AmbientLight(0xffffff, 0.2); scene.add(ambient);

  // мягкая контактная тень под моделью
  const shadowGeo = new THREE.PlaneGeometry(5.0, 5.0);
  const shadowMat = new THREE.MeshBasicMaterial({
    map: getShadowTexture(),
    color: 0xffffff,
    transparent: true,
    opacity: 0.95,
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

  const stage = {
    renderer, scene, camera, canvas, size, key, rim, warm, fill, top, ambient, env,
    contactShadow, shadowMat, shadowGeo,
    supersample: 2,   // PNG: рендер в 2× и даунскейл; viewer рендерит напрямую (dpr≤2 у клиента)
    bloom: true,      // PNG: мягкое свечение ярких участков/эмиссивов
    render() { renderer.render(scene, camera); },
  };
  return stage;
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

/* Качественный даунскейл (2 ступени, imageSmoothingQuality=high). */
function downscaleCanvas(srcCanvas, sizeOut) {
  const out = document.createElement("canvas");
  out.width = out.height = sizeOut;
  const octx = out.getContext("2d");
  octx.imageSmoothingEnabled = true;
  octx.imageSmoothingQuality = "high";
  const sw = srcCanvas.width || sizeOut;
  if (sw > sizeOut * 1.35) {
    const ms = Math.round(sizeOut * 1.4);
    const mid = document.createElement("canvas");
    mid.width = mid.height = ms;
    const mctx = mid.getContext("2d");
    mctx.imageSmoothingEnabled = true;
    mctx.imageSmoothingQuality = "high";
    mctx.drawImage(srcCanvas, 0, 0, ms, ms);
    octx.drawImage(mid, 0, 0, sizeOut, sizeOut);
  } else {
    octx.drawImage(srcCanvas, 0, 0, sizeOut, sizeOut);
  }
  return out;
}

/* Bloom: bright-pass (порог по яркости) → blur (Canvas2D filter) → screen поверх базы.
   Работает только для PNG; в viewer не используется (быстро, без тяжёлых пассов). */
function applyBloom(srcCanvas, size) {
  try {
    if (typeof document === "undefined") return srcCanvas;
    const half = Math.max(112, Math.round(size / 2));
    const bp = document.createElement("canvas");
    bp.width = bp.height = half;
    const bctx = bp.getContext("2d");
    bctx.imageSmoothingEnabled = true;
    bctx.imageSmoothingQuality = "high";
    bctx.drawImage(srcCanvas, 0, 0, half, half);
    const img = bctx.getImageData(0, 0, half, half);
    const d = img.data;
    const TH = 0.7, SPAN = 0.32;
    for (let i = 0; i < d.length; i += 4) {
      const a = d[i + 3];
      if (!a) continue;
      const l = (0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]) / 255;
      let k = (l - TH) / SPAN;
      if (k <= 0) { d[i + 3] = 0; continue; }
      if (k > 1) k = 1;
      k = k * k * (3 - 2 * k);
      d[i] = Math.min(255, d[i] * k * 1.2 + 24 * k);
      d[i + 1] = Math.min(255, d[i + 1] * k * 1.2 + 24 * k);
      d[i + 2] = Math.min(255, d[i + 2] * k * 1.2 + 24 * k);
      d[i + 3] = Math.min(255, a * Math.min(1, k * 1.15));
    }
    bctx.putImageData(img, 0, 0);

    const mkGlow = (radius) => {
      const gc = document.createElement("canvas");
      gc.width = gc.height = size;
      const gx = gc.getContext("2d");
      gx.imageSmoothingEnabled = true;
      gx.imageSmoothingQuality = "high";
      try { gx.filter = "blur(" + Math.max(1, Math.round(radius)) + "px)"; } catch {}
      gx.drawImage(bp, 0, 0, size, size);
      try { gx.filter = "none"; } catch {}
      return gc;
    };
    const glowWide = mkGlow(size * 0.019);
    const glowTight = mkGlow(size * 0.008);

    const out = document.createElement("canvas");
    out.width = out.height = size;
    const octx = out.getContext("2d");
    octx.drawImage(srcCanvas, 0, 0, size, size);
    octx.globalCompositeOperation = "screen";
    octx.globalAlpha = 0.44; octx.drawImage(glowWide, 0, 0);
    octx.globalAlpha = 0.34; octx.drawImage(glowTight, 0, 0);
    octx.globalAlpha = 1;
    octx.globalCompositeOperation = "source-over";
    return out;
  } catch (e) {
    return srcCanvas;
  }
}

/* renderRecipePng(stage, recipe, yawDeg, size, canvasOut, skin):
   — рендер с суперсэмплингом (stage.supersample, по умолчанию 2×) и bloom (stage.bloom);
   — старые 5 аргументов работают как раньше; 6-й (skin) — необязательный скин для тестового рендера;
   — возвращает dataURL PNG size×size. */
export function renderRecipePng(stage, recipe, yawDeg = -24, size, canvasOut, skin) {
  const sizeOut = size || stage.size || 448;
  const prevStageSize = stage.size;
  const ss = stage.supersample == null ? 2 : Math.max(1, Math.min(3, +stage.supersample || 1));
  const rw = Math.round(sizeOut * ss);
  const raw = buildRawGroup(recipe);
  if (skin) applySkin(raw, skin);
  const outer = fitGroup(raw);
  const yaw = new THREE.Group();
  yaw.add(outer);
  yaw.rotation.y = (recipe && recipe.yaw != null ? recipe.yaw : yawDeg) * DEG;
  stage.scene.add(yaw);
  const saved = placeShadowFor(stage, yaw);
  try {
    stage.renderer.setSize(rw, rw, false);
    stage.renderer.render(stage.scene, stage.camera);
    const down = downscaleCanvas(stage.renderer.domElement, sizeOut);
    const finalCanvas = (stage.bloom === false) ? down : applyBloom(down, sizeOut);
    let url;
    if (canvasOut && canvasOut !== stage.canvas && canvasOut.getContext) {
      try {
        canvasOut.width = sizeOut; canvasOut.height = sizeOut;
        canvasOut.getContext("2d").drawImage(finalCanvas, 0, 0);
        url = canvasOut.toDataURL("image/png");
      } catch { url = finalCanvas.toDataURL("image/png"); }
    } else {
      url = finalCanvas.toDataURL("image/png");
    }
    return url;
  } finally {
    stage.scene.remove(yaw);
    restoreShadow(stage, saved);
    disposeGroup(yaw);
    try { stage.renderer.setSize(prevStageSize || sizeOut, prevStageSize || sizeOut, false); } catch {}
  }
}

export { THREE, DEG, makeMaterial };
