/* Sandi 2.5 — 3D-рецепты 20 новых подарков (V25-SPEC §2): линейка «пакетиков» и креативные артефакты.
   Ключ = точный id из stores/gifts-catalog.json. Стиль — глянцевые «клэй/винил» фигурки + материалы
   пресетов кита (mat: gold, silver, chrome, glass, crystal, velvet, paper, rubber, neon, stone, wood,
   organic, holo) и процедурные текстуры (tex: grain, brushed, fabric, kraft, wood, stone, scales, dots,
   leaf, frost, stars, hex, water, ember). Только свои формы из примитивов кита; без внешних картинок. */

/* ---------- маленькие хелперы ---------- */
const sp = (r, pos, color, o = {}) => ({ t: "sphere", r, pos, color, ...o });
const gl = (pos, r = 0.06, o = {}) => sp(r, pos, "#ffffff", { emit: 1.15, metal: 0, rough: 0.06, clear: 1, seg: 20, rings: 14, ...o });
const bx = (w, h, d, pos, color, o = {}) => ({ t: "box", w, h, d, pos, color, ...o });
const rb = (w, h, d, rad, pos, color, o = {}) => ({ t: "rbox", w, h, d, rad, pos, color, ...o });
const cy = (rt, rb_, h, pos, color, o = {}) => ({ t: "cyl", rt, rb: rb_, h, pos, color, ...o });
const cone = (r, h, pos, color, o = {}) => ({ t: "cone", r, h, pos, color, ...o });
const cap = (r, h, pos, color, o = {}) => ({ t: "capsule", r, h, pos, color, ...o });
const tor = (R, r, pos, color, o = {}) => ({ t: "torus", R, r, pos, color, ...o });
const rod = (from, to, r, color, o = {}) => ({ t: "rod", from, to, r, color, ...o });
const leaf = (len, wid, pos, color, o = {}) => ({ t: "leaf", len, wid, pos, color, ...o });
const petal = (len, wid, pos, color, o = {}) => ({ t: "petal", len, wid, pos, color, ...o });
const gem = (R, h, pos, color, o = {}) => ({ t: "gem", R, h, pos, color, ...o });
const cry = (r, tall, pos, color, o = {}) => ({ t: "crystal", r, tall, pos, color, ...o });
const ico = (r, pos, color, o = {}) => ({ t: "icosa", r, pos, color, ...o });
const drop = (r, h, pos, color, o = {}) => ({ t: "drop", r, h, pos, color, ...o });
const lathe = (profile, pos, color, o = {}) => ({ t: "lathe", profile, pos, color, ...o });
const star = (R, pos, color, o = {}) => ({ t: "star", R, pos, color, ...o });
const ex = (shape, depth, pos, color, o = {}) => ({ t: "extrude", shape, depth, pos, color, ...o });
const exp = (pts, depth, pos, color, o = {}) => ({ t: "extrude", pts, depth, pos, color, ...o });
const grp = (parts, pos, rot, o = {}) => ({ t: "group", parts, pos, rot, ...o });
const ring = (count, radius, plane, parts, o = {}) => ({ t: "ring", count, radius, plane, parts, ...o });
const row = (count, dx, dy, dz, parts, o = {}) => ({ t: "row", count, dx, dy, dz, parts, ...o });
const tw = (pos, R = 0.12, color = "#fff6d8", o = {}) => ({ t: "star", R, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos, color, emit: 1.7, metal: 0.25, rough: 0.08, clear: 1, ...o });
const stars = (list) => list.map(([x, y, z, r, col, e]) => sp(r, [x, y, z], col || "#fffbe0", { emit: e == null ? 1.5 : e, metal: 0, rough: 0.06, clear: 1, seg: 18, rings: 12 }));

/* ---------- материалы-пресеты кита ---------- */
const GOLD = { mat: "gold" };
const SILVER = { mat: "silver" };
const CHROME = { mat: "chrome" };
const GLASS = { mat: "glass" };
const CRYSTAL = { mat: "crystal" };
const VELVET = { mat: "velvet" };
const PAPER = { mat: "paper" };
const RUBBER = { mat: "rubber" };
const STONE = { mat: "stone" };
const WOOD = { mat: "wood" };
const ORGANIC = { mat: "organic" };
const HOLO = { mat: "holo" };
const GLOSS = { metal: 0.1, rough: 0.16, clear: 1 };

/* ---------- кривые/щупальца/снежинка ---------- */
const mirrorPts = (pts) => pts.map((p) => [-p[0], p[1], p[2]]);
function curve(a, b, c, d, n = 5) {
  const out = [];
  for (let i = 0; i <= n; i++) {
    const t = i / n, u = 1 - t;
    const k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t;
    out.push([
      a[0] * k0 + b[0] * k1 + c[0] * k2 + d[0] * k3,
      a[1] * k0 + b[1] * k1 + c[1] * k2 + d[1] * k3,
      a[2] * k0 + b[2] * k1 + c[2] * k2 + d[2] * k3,
    ]);
  }
  return out;
}
/* цепочка сфер-щупалец с присосками (suckers:false — без присосок) */
function tentacle(pts, r0, r1, color, o = {}) {
  const { suckers = true, suckColor = "#ffd9e8", suckEmit = 0.25, ...rest } = o;
  const out = [];
  const n = pts.length;
  for (let i = 0; i < n; i++) {
    const t = n > 1 ? i / (n - 1) : 0;
    const r = r0 + (r1 - r0) * t;
    out.push(sp(r, pts[i], color, { metal: 0.26, rough: 0.22, clear: 1, tex: "scales", texScale: 2.6, bump: 0.05, ...rest }));
    if (suckers && i > 0 && i < n - 1) {
      out.push(sp(r * 0.46, [pts[i][0], pts[i][1] + r * 0.24, pts[i][2] + r * 0.86], suckColor, { metal: 0.12, rough: 0.3, clear: 0.8, emit: suckEmit, seg: 18, rings: 12 }));
    }
  }
  return out;
}
/* снежинка в плоскости XY */
function snowflake(R, color, pos = [0, 0, 0], o = {}) {
  const parts = [{ t: "torus", R: R * 0.17, r: R * 0.05, pos: [0, 0, 0], color, ...o }];
  for (let i = 0; i < 6; i++) {
    const a = (i * 60) * Math.PI / 180;
    const dx = Math.sin(a), dy = Math.cos(a);
    parts.push({ t: "rod", from: [dx * R * 0.15, dy * R * 0.15, 0], to: [dx * R, dy * R, 0], r: R * 0.072, color, ...o });
    for (const [k, len, ang] of [[0.42, 0.34, 58], [0.7, 0.27, 58]]) {
      for (const s of [-1, 1]) {
        const b = a + s * ang * Math.PI / 180;
        parts.push({
          t: "rod",
          from: [dx * R * k, dy * R * k, 0],
          to: [dx * R * k + Math.sin(b) * R * len, dy * R * k + Math.cos(b) * R * len, 0],
          r: R * 0.044, color, ...o,
        });
      }
    }
  }
  return grp(parts, pos);
}

/* кленовый/лавровый лист для эмблем (свои формы) */
const LEAF_EMBLEM = [[0, -0.52], [0.1, -0.2], [0.34, -0.28], [0.24, 0.0], [0.46, 0.16], [0.2, 0.24], [0.16, 0.48], [0, 0.34], [-0.16, 0.48], [-0.2, 0.24], [-0.46, 0.16], [-0.24, 0.0], [-0.34, -0.28], [-0.1, -0.2]];

export default {

  /* ============================================================
     1. herbpouch — Травяной пакетик (60, Редкий)
     Крафтовый пакет с загнутым верхом, шишками/травой, листом, бечёвкой и печатью.
     ============================================================ */
  herbpouch: {
    yaw: -22,
    parts: [
      // задняя панель и боковины
      rb(1.18, 1.28, 0.34, 0.16, [0, -0.02, -0.12], "#b3814a", { ...PAPER, tex: "kraft", texScale: 1.15, bump: 0.055, rot: [3, 0, 0] }),
      rb(1.02, 1.1, 0.34, 0.14, [0, -0.06, 0.08], "#c8965c", { ...PAPER, tex: "kraft", texScale: 1.2, bump: 0.05 }),
      // передняя панель
      rb(1.08, 1.14, 0.14, 0.13, [0, -0.06, 0.24], "#d9ac72", { ...PAPER, tex: "kraft", texScale: 1.25, bump: 0.055 }),
      // загнутый верх
      rb(1.24, 0.3, 0.42, 0.1, [0, 0.64, 0.02], "#c1905a", { ...PAPER, tex: "kraft", texScale: 1.1, bump: 0.05, rot: [2, 0, 0] }),
      rb(1.14, 0.28, 0.16, 0.07, [0, 0.84, 0.22], "#e2b982", { ...PAPER, tex: "kraft", texScale: 1.35, bump: 0.05, rot: [10, 0, 0] }),
      bx(0.92, 0.09, 0.3, [0, 0.62, 0.14], "#5a3d22", { rough: 0.7, metal: 0.02 }),
      // зелень сверху: шишки/соцветия
      ico(0.17, [-0.3, 0.88, 0.1], "#2f9e44", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.19, [0.0, 0.96, 0.04], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.16, [0.3, 0.88, 0.12], "#1f7a36", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.13, [-0.12, 0.78, 0.24], "#59d46a", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.12, [0.18, 0.76, 0.26], "#2f9e44", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.12, [-0.44, 0.76, 0.14], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      // листья
      leaf(0.58, 0.32, [0.34, 1.06, 0.06], "#3fbf5a", { ...ORGANIC, tex: "leaf", texScale: 1.3, bump: 0.045, depth: 0.06, rot: [0, 0, -30] }),
      leaf(0.46, 0.26, [-0.22, 1.06, 0.02], "#2f9e44", { ...ORGANIC, tex: "leaf", texScale: 1.4, bump: 0.04, depth: 0.055, rot: [8, 0, 32] }),
      leaf(0.4, 0.22, [0.06, 1.12, -0.06], "#59d46a", { ...ORGANIC, tex: "leaf", texScale: 1.4, bump: 0.04, depth: 0.05, rot: [0, 0, 8] }),
      // бечёвка и бант
      rod([-0.6, 0.24, 0.32], [0.6, 0.24, 0.32], 0.036, "#ead7ac", { ...ORGANIC, tex: "fabric", texScale: 2.2, bump: 0.04, rough: 0.62, clear: 0.3 }),
      petal(0.3, 0.14, [0.06, 0.29, 0.37], "#e6d2a2", { depth: 0.05, rot: [0, 0, 74], tex: "fabric", texScale: 2, rough: 0.6, metal: 0.05 }),
      petal(0.3, 0.14, [-0.06, 0.29, 0.37], "#e6d2a2", { depth: 0.05, rot: [0, 0, -74], tex: "fabric", texScale: 2, rough: 0.6, metal: 0.05 }),
      sp(0.07, [0, 0.28, 0.39], "#d9c28c", { rough: 0.55, metal: 0.05, tex: "fabric", texScale: 2, bump: 0.03 }),
      rod([0, 0.25, 0.37], [-0.16, -0.06, 0.38], 0.026, "#ead7ac", { rough: 0.6, metal: 0.04, tex: "fabric" }),
      rod([0, 0.25, 0.37], [0.12, -0.02, 0.38], 0.026, "#ead7ac", { rough: 0.6, metal: 0.04, tex: "fabric" }),
      // сургучная печать с золотым листом
      sp([0.17, 0.17, 0.06], [0.28, -0.34, 0.33], "#b3123f", { metal: 0.28, rough: 0.24, clear: 1, tex: "grain", bump: 0.02, sheen: 0.4 }),
      tor(0.13, 0.022, [0.28, -0.34, 0.38], "#f5c542", { ...GOLD, emit: 0.35 }),
      leaf(0.18, 0.11, [0.28, -0.4, 0.4], "#ffe07a", { ...GOLD, depth: 0.025, bevel: 0.01, rot: [0, 0, 6], emit: 0.3 }),
      // тиснёный лист на пакете
      leaf(0.54, 0.32, [-0.04, -0.2, 0.32], "#2f9e44", { ...ORGANIC, tex: "leaf", texScale: 1.2, bump: 0.04, depth: 0.035, bevel: 0.012, rot: [0, 0, -8] }),
      rod([-0.02, -0.5, 0.35], [-0.04, -0.12, 0.35], 0.018, "#1f7a36", { rough: 0.45, metal: 0.05, emit: 0.1 }),
      rod([-0.04, -0.34, 0.35], [0.15, -0.26, 0.35], 0.014, "#1f7a36", { rough: 0.45, metal: 0.05, emit: 0.1 }),
      rod([-0.04, -0.24, 0.35], [-0.2, -0.16, 0.35], 0.014, "#1f7a36", { rough: 0.45, metal: 0.05, emit: 0.1 }),
      // травка у основания
      leaf(0.36, 0.16, [-0.52, -0.8, 0.22], "#2f9e44", { ...ORGANIC, depth: 0.04, rot: [0, 0, 28] }),
      leaf(0.32, 0.14, [0.5, -0.82, 0.2], "#3fbf5a", { ...ORGANIC, depth: 0.04, rot: [0, 0, -32] }),
      ...stars([[-0.82, 0.56, 0.28, 0.055, "#fffbe0", 1.6], [0.86, 0.94, 0.24, 0.045, "#fffbe0", 1.5], [-0.72, -0.64, 0.3, 0.04, "#ffe9a8", 1.3]]),
      tw([0.74, 0.64, 0.32], 0.1, "#fff6d8"),
    ],
  },

  /* ============================================================
     2. ghost — Призрак (90, Редкий)
     Милый глянцевый призрак с волнистым низом, тёмными глазами, ручками и нимбом.
     ============================================================ */
  ghost: {
    yaw: -20,
    parts: [
      // свечение-аура
      sp([0.86, 0.92, 0.78], [0, 0.14, -0.34], "#bfe0ff", { opacity: 0.16, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // тело: голова, тулово, волнистый низ
      sp([0.62, 0.64, 0.56], [0, 0.38, 0], "#eef4ff", { metal: 0.04, rough: 0.11, clear: 1, emit: 0.2, emitColor: "#cfe4ff", env: 1.35, tex: "grain", texScale: 1.5, bump: 0.012 }),
      sp([0.58, 0.56, 0.52], [0, -0.06, 0], "#eaf2ff", { metal: 0.04, rough: 0.11, clear: 1, emit: 0.2, emitColor: "#cfe4ff", env: 1.35, tex: "grain", texScale: 1.5, bump: 0.012 }),
      sp(0.21, [-0.46, -0.66, 0.02], "#e8f0ff", { metal: 0.04, rough: 0.12, clear: 1, emit: 0.18, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.21, [-0.23, -0.76, 0.04], "#f2f7ff", { metal: 0.04, rough: 0.12, clear: 1, emit: 0.18, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.21, [0, -0.72, 0.05], "#eef4ff", { metal: 0.04, rough: 0.12, clear: 1, emit: 0.18, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.21, [0.23, -0.76, 0.04], "#f2f7ff", { metal: 0.04, rough: 0.12, clear: 1, emit: 0.18, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.21, [0.46, -0.66, 0.02], "#e8f0ff", { metal: 0.04, rough: 0.12, clear: 1, emit: 0.18, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.19, [-0.34, -0.62, -0.24], "#dfeaff", { metal: 0.04, rough: 0.14, clear: 1, emit: 0.15, emitColor: "#cfe4ff" }),
      sp(0.19, [0.34, -0.62, -0.24], "#dfeaff", { metal: 0.04, rough: 0.14, clear: 1, emit: 0.15, emitColor: "#cfe4ff" }),
      // ручки
      sp([0.15, 0.2, 0.15], [0.68, 0.1, 0.1], "#eef4ff", { sym: true, rot: [0, 0, -24], metal: 0.04, rough: 0.12, clear: 1, emit: 0.2, emitColor: "#cfe4ff", tex: "grain", bump: 0.012 }),
      sp(0.115, [0.83, 0.24, 0.17], "#f4f8ff", { sym: true, metal: 0.04, rough: 0.12, clear: 1, emit: 0.2, emitColor: "#cfe4ff" }),
      // глаза
      sp([0.1, 0.15, 0.07], [0.23, 0.42, 0.52], "#1b1626", { sym: true, metal: 0.24, rough: 0.07, clear: 1 }),
      gl([0.27, 0.48, 0.58], 0.038, { sym: true }),
      sp([0.045, 0.055, 0.03], [-0.21, 0.37, 0.585], "#3a3350", { metal: 0.1, rough: 0.1 }),
      // румянец и ротик
      sp([0.115, 0.075, 0.045], [0.43, 0.27, 0.47], "#ff9fbd", { sym: true, opacity: 0.55, rough: 0.6, clear: 0.2, metal: 0 }),
      sp([0.06, 0.08, 0.045], [0, 0.22, 0.56], "#3a2535", { metal: 0.12, rough: 0.25, clear: 0.8 }),
      sp([0.025, 0.04, 0.02], [0, 0.19, 0.6], "#ff7f9e", { metal: 0.1, rough: 0.3 }),
      // нимб
      tor(0.24, 0.045, [0, 1.04, -0.02], "#ffe07a", { ...GOLD, emit: 0.7, rot: [14, 0, 0] }),
      // парящие огоньки
      sp(0.07, [-0.78, 0.62, 0.2], "#eaf6ff", { opacity: 0.7, emit: 0.7, rough: 0.15, metal: 0.02 }),
      sp(0.055, [0.84, -0.28, 0.22], "#eaf6ff", { opacity: 0.7, emit: 0.7, rough: 0.15, metal: 0.02 }),
      sp(0.045, [-0.84, -0.34, 0.18], "#eaf6ff", { opacity: 0.65, emit: 0.7, rough: 0.15, metal: 0.02 }),
      ...stars([[-0.84, 0.9, 0.22, 0.06, "#fffbe0", 1.6], [0.86, 0.76, 0.24, 0.05, "#e0f2ff", 1.5], [0.74, -0.6, 0.26, 0.045, "#fffbe0", 1.4]]),
      tw([-0.66, 1.14, 0.24], 0.11, "#fff6d8"),
      tw([0.9, 0.28, 0.28], 0.08, "#e6f4ff"),
    ],
  },

  /* ============================================================
     3. blackrose — Чёрная роза (110, Редкий)
     Чёрно-бордовые лепестки с малиновым кантом, золотой стебель с шипами, капли.
     ============================================================ */
  blackrose: {
    yaw: -20,
    parts: [
      // малиновый кант-подложка + тёмные лепестки
      ring(6, 0.42, "xy", [petal(0.8, 0.68, [0, 0.12, 0], "#c2184a", { depth: 0.08, rot: [10, 0, 0], rough: 0.28, metal: 0.16, clear: 0.9, tex: "fabric", texScale: 1.8, bump: 0.04 })], { start: 8, z: -0.06 }),
      ring(6, 0.4, "xy", [petal(0.74, 0.62, [0, 0.12, 0], "#280812", { depth: 0.09, rot: [12, 0, 0], ...VELVET, rough: 0.3, clear: 0.45, sheen: 0.9 })], { start: 8, z: 0.02 }),
      ring(5, 0.34, "xy", [petal(0.76, 0.62, [0, 0.13, 0], "#e11d48", { depth: 0.085, rot: [16, 0, 0], rough: 0.28, metal: 0.16, clear: 0.9 })], { start: 30, z: 0.05 }),
      ring(5, 0.32, "xy", [petal(0.7, 0.56, [0, 0.13, 0], "#330b1a", { depth: 0.09, rot: [18, 0, 0], ...VELVET, rough: 0.3, clear: 0.45, sheen: 0.9 })], { start: 30, z: 0.09 }),
      ring(5, 0.2, "xy", [petal(0.64, 0.52, [0, 0.1, 0], "#3d0d1e", { depth: 0.085, rot: [24, 0, 0], ...VELVET, rough: 0.32, clear: 0.4, sheen: 0.8 })], { start: 6, z: 0.15 }),
      ring(4, 0.11, "xy", [petal(0.52, 0.44, [0, 0.08, 0], "#4a1024", { depth: 0.08, rot: [30, 0, 0], ...VELVET, rough: 0.34, clear: 0.35, sheen: 0.7 })], { start: 32, z: 0.2 }),
      ring(3, 0.05, "xy", [petal(0.38, 0.32, [0, 0.05, 0], "#5c142c", { depth: 0.07, rot: [36, 0, 0], ...VELVET, rough: 0.36, clear: 0.3 })], { start: 14, z: 0.25 }),
      sp(0.2, [0, 0.02, 0.27], "#1f0710", { metal: 0.34, rough: 0.18, clear: 1, tex: "grain", bump: 0.012 }),
      sp(0.075, [-0.07, 0.12, 0.39], "#ffd0da", { emit: 0.4, metal: 0.1, rough: 0.14, clear: 1 }),
      // капли росы
      drop(0.075, 0.22, [0.44, 0.36, 0.34], "#ffd9e8", { opacity: 0.72, metal: 0.05, rough: 0.06, clear: 1, emit: 0.38, tex: "grain", bump: 0.008 }),
      drop(0.06, 0.18, [-0.38, 0.5, 0.28], "#ffe3ee", { opacity: 0.72, metal: 0.05, rough: 0.06, clear: 1, emit: 0.38 }),
      drop(0.05, 0.15, [0.16, 0.62, 0.34], "#ffd0e0", { opacity: 0.68, metal: 0.05, rough: 0.06, clear: 1, emit: 0.36 }),
      // золотой стебель и шипы
      rod([0, -0.14, -0.04], [0.05, -0.62, -0.02], 0.058, "#d9a441", { ...GOLD, metal: 0.82, bump: 0.02 }),
      rod([0.05, -0.62, -0.02], [0.12, -1.04, 0.02], 0.048, "#d9a441", { ...GOLD, metal: 0.82, bump: 0.02 }),
      cone(0.055, 0.2, [0.17, -0.44, 0.04], "#f5c542", { ...GOLD, rot: [0, 0, -58], emit: 0.2 }),
      cone(0.05, 0.18, [-0.1, -0.74, 0.04], "#f5c542", { ...GOLD, rot: [0, 0, 62], emit: 0.2 }),
      cone(0.045, 0.16, [0.24, -0.84, 0.02], "#ffe07a", { ...GOLD, rot: [0, 0, -62], emit: 0.2 }),
      // тёмные листья с золотыми жилками
      leaf(0.74, 0.38, [0.4, -0.62, 0.0], "#1c3a2b", { ...ORGANIC, depth: 0.07, rot: [0, 0, -56], tex: "leaf", texScale: 1.4, bump: 0.045, rough: 0.44, clear: 0.55 }),
      leaf(0.64, 0.34, [-0.38, -0.84, -0.02], "#163024", { ...ORGANIC, depth: 0.065, rot: [0, 0, 120], tex: "leaf", texScale: 1.4, bump: 0.045, rough: 0.46, clear: 0.5 }),
      leaf(0.46, 0.24, [0.58, -0.34, -0.08], "#234a35", { ...ORGANIC, depth: 0.05, rot: [0, 0, -28], tex: "leaf", texScale: 1.5, bump: 0.04, rough: 0.46 }),
      rod([0.32, -0.56, 0.06], [0.62, -0.76, 0.05], 0.018, "#e9c46a", { ...GOLD, emit: 0.35 }),
      rod([-0.32, -0.76, 0.05], [-0.58, -0.94, 0.04], 0.016, "#e9c46a", { ...GOLD, emit: 0.35 }),
      // видимый стебель, шип и листья спереди
      rod([-0.04, -0.56, 0.34], [0.1, -1.04, 0.3], 0.058, "#e8b23c", { ...GOLD, metal: 0.86, bump: 0.02, emit: 0.18 }),
      cone(0.05, 0.18, [0.19, -0.74, 0.38], "#f5c542", { ...GOLD, rot: [0, 0, -58], emit: 0.25 }),
      leaf(0.68, 0.35, [0.34, -0.82, 0.3], "#1c3a2b", { ...ORGANIC, depth: 0.06, rot: [0, 0, -58], tex: "leaf", texScale: 1.4, bump: 0.045, rough: 0.44, clear: 0.55 }),
      leaf(0.56, 0.3, [-0.3, -0.9, 0.28], "#163024", { ...ORGANIC, depth: 0.055, rot: [0, 0, 122], tex: "leaf", texScale: 1.4, bump: 0.045, rough: 0.46, clear: 0.5 }),
      rod([0.36, -0.76, 0.36], [0.62, -0.92, 0.34], 0.018, "#e9c46a", { ...GOLD, emit: 0.35 }),
      // искры
      ...stars([[-0.84, 0.56, 0.24, 0.055, "#ffb3c7", 1.5], [0.84, 0.74, 0.28, 0.05, "#ffe9a8", 1.6], [0.66, -0.68, 0.26, 0.045, "#ffb3c7", 1.4], [0, 1.02, 0.18, 0.045, "#ffe9a8", 1.4]]),
      tw([-0.66, 0.9, 0.26], 0.11, "#ffd6e2"),
      tw([0.62, 0.32, 0.36], 0.075, "#ffe9a8"),
      gl([-0.7, -0.36, 0.28], 0.04),
      gl([0.78, -0.3, 0.24], 0.04),
    ],
  },

  /* ============================================================
     4. flyagaric — Гриб-мухомор (130, Редкий)
     Красная шляпка в белых пятнах, кремовая ножка, юбочка, травка, глянец.
     ============================================================ */
  flyagaric: {
    yaw: -20,
    parts: [
      // шляпка
      sp([1.0, 0.62, 1.0], [0, 0.52, 0], "#e21f2a", { metal: 0.16, rough: 0.1, clear: 1, env: 1.25, tex: "grain", texScale: 1.8, bump: 0.012 }),
      sp([0.86, 0.42, 0.86], [0, 0.44, 0], "#c9141f", { metal: 0.14, rough: 0.14, clear: 1, env: 1.15, tex: "grain", texScale: 1.8, bump: 0.012 }),
      cy(0.9, 0.97, 0.16, [0, 0.24, 0], "#f6e7c8", { metal: 0.04, rough: 0.42, clear: 0.4, tex: "grain", bump: 0.02 }),
      tor(0.95, 0.05, [0, 0.25, 0], "#fff4de", { rot: [90, 0, 0], metal: 0.04, rough: 0.4, clear: 0.5 }),
      // белые пятна
      sp([0.2, 0.07, 0.2], [0, 1.08, 0.02], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, tex: "grain", bump: 0.01 }),
      sp([0.15, 0.06, 0.15], [0.38, 0.9, 0.44], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [24, 0, -16] }),
      sp([0.15, 0.06, 0.16], [-0.46, 0.88, 0.3], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [20, 0, 20] }),
      sp([0.14, 0.055, 0.14], [0.62, 0.68, -0.02], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [0, 0, -28] }),
      sp([0.13, 0.055, 0.13], [-0.58, 0.7, -0.12], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [0, 0, 24] }),
      sp([0.12, 0.05, 0.12], [0.22, 0.74, 0.74], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [42, 0, 0] }),
      sp([0.11, 0.05, 0.11], [-0.2, 0.76, 0.74], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [42, 0, 0] }),
      sp([0.1, 0.05, 0.1], [0.08, 0.9, -0.62], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1 }),
      sp([0.09, 0.045, 0.09], [0.56, 0.76, 0.5], "#fff8ef", { metal: 0.02, rough: 0.36, clear: 0.7, emit: 0.1, rot: [28, 0, -40] }),
      // ножка
      cy(0.26, 0.44, 1.12, [0, -0.26, 0], "#f6ead0", { ...ORGANIC, tex: "fabric", texScale: 1.8, bump: 0.035, rough: 0.44, clear: 0.4 }),
      sp([0.3, 0.2, 0.3], [0, -0.82, 0], "#f0e2c2", { metal: 0.03, rough: 0.5, clear: 0.3, tex: "fabric", texScale: 1.6, bump: 0.03 }),
      // юбочка
      cone(0.54, 0.26, [0, -0.06, 0], "#fff6e2", { rot: [180, 0, 0], metal: 0.04, rough: 0.42, clear: 0.5, tex: "fabric", texScale: 1.8, bump: 0.03 }),
      tor(0.46, 0.07, [0, -0.02, 0], "#f6ead0", { rot: [90, 0, 0], metal: 0.04, rough: 0.46, clear: 0.4, tex: "fabric", bump: 0.03 }),
      // трава и мох
      sp([0.62, 0.2, 0.5], [0, -0.94, 0], "#3a2a1e", { ...ORGANIC, tex: "grain", texScale: 1.8, bump: 0.05, rough: 0.72, clear: 0.15 }),
      ico(0.18, [-0.52, -0.84, 0.24], "#2f9e44", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.05, rough: 0.5, clear: 0.4 }),
      ico(0.15, [0.54, -0.86, 0.22], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.05, rough: 0.5, clear: 0.4 }),
      ico(0.13, [0.24, -0.88, 0.4], "#1f7a36", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.05, rough: 0.5, clear: 0.4 }),
      leaf(0.5, 0.2, [-0.62, -0.74, 0.2], "#2f9e44", { ...ORGANIC, depth: 0.045, rot: [0, 0, 44], tex: "leaf", texScale: 1.5 }),
      leaf(0.46, 0.18, [-0.46, -0.78, 0.3], "#3fbf5a", { ...ORGANIC, depth: 0.04, rot: [0, 0, 12], tex: "leaf", texScale: 1.5 }),
      leaf(0.5, 0.2, [0.62, -0.74, 0.2], "#3fbf5a", { ...ORGANIC, depth: 0.045, rot: [0, 0, -42], tex: "leaf", texScale: 1.5 }),
      leaf(0.42, 0.17, [0.46, -0.8, 0.3], "#2f9e44", { ...ORGANIC, depth: 0.04, rot: [0, 0, -10], tex: "leaf", texScale: 1.5 }),
      leaf(0.36, 0.15, [0.06, -0.86, 0.46], "#59d46a", { ...ORGANIC, depth: 0.04, rot: [24, 0, -8], tex: "leaf", texScale: 1.5 }),
      // маленький грибок-дружок
      grp([
        sp([0.22, 0.14, 0.22], [0, 0.3, 0], "#e21f2a", { metal: 0.14, rough: 0.12, clear: 1, tex: "grain", bump: 0.012 }),
        sp([0.06, 0.03, 0.06], [0.06, 0.36, 0.14], "#fff8ef", { rough: 0.36, clear: 0.7 }),
        sp([0.05, 0.025, 0.05], [-0.08, 0.35, 0.1], "#fff8ef", { rough: 0.36, clear: 0.7 }),
        cy(0.07, 0.1, 0.3, [0, 0.14, 0], "#f6ead0", { rough: 0.46, metal: 0.03, tex: "fabric" }),
      ], [0.74, -0.62, 0.3], [0, 0, -6], { scale: 0.9 }),
      tw([0.9, 0.86, 0.18], 0.1, "#fff6d8"),
      tw([-0.9, 0.56, 0.2], 0.08, "#fff6d8"),
      ...stars([[0.82, 0.36, 0.26, 0.045, "#fffbe0", 1.5], [-0.78, 0.86, 0.2, 0.045, "#fffbe0", 1.5], [0.14, 1.34, 0.08, 0.04, "#fffbe0", 1.4]]),
    ],
  },

  /* ============================================================
     5. runestone — Руна (140, Редкий)
     Каменная плита с светящейся бирюзовой руной, золотым кольцом, мхом и трещинами.
     ============================================================ */
  runestone: {
    yaw: -20,
    parts: [
      // камни-основание
      ico(0.56, [0, -0.84, 0], "#4d5562", { flat: true, ...STONE, tex: "stone", texScale: 1.3, bump: 0.09, rough: 0.78, clear: 0.2 }),
      ico(0.3, [0.58, -0.92, 0.08], "#5b6470", { flat: true, ...STONE, tex: "stone", texScale: 1.6, bump: 0.08 }),
      ico(0.28, [-0.6, -0.9, 0.06], "#586170", { flat: true, ...STONE, tex: "stone", texScale: 1.6, bump: 0.08 }),
      ico(0.2, [0.4, -0.98, 0.42], "#6b7480", { flat: true, ...STONE, tex: "stone", texScale: 1.8, bump: 0.07 }),
      // плита
      rb(0.94, 1.68, 0.36, 0.17, [0, 0.12, 0], "#7e8794", { ...STONE, tex: "stone", texScale: 1.25, bump: 0.095, rough: 0.8, clear: 0.2, bevel: 0.085, rot: [0, 0, -3] }),
      rb(0.8, 1.48, 0.1, 0.13, [0, 0.14, 0.21], "#939ca8", { ...STONE, tex: "stone", texScale: 1.45, bump: 0.08, rough: 0.76, clear: 0.25, bevel: 0.04, rot: [0, 0, -3] }),
      ico(0.22, [0.44, 0.78, 0.1], "#6b7480", { flat: true, ...STONE, tex: "stone", texScale: 1.8, bump: 0.08 }),
      ico(0.16, [-0.46, -0.42, 0.16], "#6b7480", { flat: true, ...STONE, tex: "stone", texScale: 2, bump: 0.07 }),
      // светящаяся руна
      sp(0.36, [0, 0.14, 0.16], "#5ff0e0", { opacity: 0.16, emit: 0.9, metal: 0, rough: 0.3, clear: 0.2 }),
      rod([0, -0.38, 0.29], [0, 0.54, 0.29], 0.066, "#7cf7e8", { metal: 0.3, rough: 0.12, clear: 1, emit: 1.55, emitColor: "#38e8d0", tex: "grain", bump: 0.012 }),
      rod([0, 0.1, 0.29], [0.28, 0.5, 0.29], 0.06, "#7cf7e8", { metal: 0.3, rough: 0.12, clear: 1, emit: 1.55, emitColor: "#38e8d0" }),
      rod([0, 0.1, 0.29], [-0.28, 0.5, 0.29], 0.06, "#7cf7e8", { metal: 0.3, rough: 0.12, clear: 1, emit: 1.55, emitColor: "#38e8d0" }),
      rod([0, -0.16, 0.29], [0.2, -0.4, 0.29], 0.05, "#7cf7e8", { metal: 0.3, rough: 0.12, clear: 1, emit: 1.45, emitColor: "#38e8d0" }),
      rod([0, -0.16, 0.29], [-0.2, -0.4, 0.29], 0.05, "#7cf7e8", { metal: 0.3, rough: 0.12, clear: 1, emit: 1.45, emitColor: "#38e8d0" }),
      // золотое кольцо и самоцвет
      tor(0.46, 0.042, [0, 0.14, 0.3], "#f5c542", { ...GOLD, emit: 0.4 }),
      tor(0.54, 0.026, [0, 0.14, 0.25], "#ffe07a", { ...GOLD, emit: 0.5 }),
      gem(0.12, 0.2, [0, 0.14, 0.42], "#5ff0e0", { flat: true, metal: 0.35, rough: 0.06, clear: 1, emit: 1.3, emitColor: "#38e8d0" }),
      sp(0.06, [0.28, 0.5, 0.36], "#ffe07a", { ...GOLD, emit: 0.9 }),
      sp(0.06, [-0.28, 0.5, 0.36], "#ffe07a", { ...GOLD, emit: 0.9 }),
      sp(0.055, [0, 0.56, 0.36], "#ffe07a", { ...GOLD, emit: 0.95 }),
      // трещины
      rod([-0.38, 0.68, 0.27], [-0.18, 0.34, 0.29], 0.02, "#2a2f38", { rough: 0.85, metal: 0.05 }),
      rod([-0.18, 0.34, 0.29], [-0.3, 0.12, 0.29], 0.018, "#2a2f38", { rough: 0.85, metal: 0.05 }),
      rod([0.42, -0.18, 0.27], [0.24, -0.42, 0.29], 0.018, "#2a2f38", { rough: 0.85, metal: 0.05 }),
      rod([0.24, -0.42, 0.29], [0.34, -0.62, 0.28], 0.016, "#2a2f38", { rough: 0.85, metal: 0.05 }),
      rod([-0.36, -0.5, 0.28], [-0.2, -0.64, 0.3], 0.016, "#5ff0e0", { emit: 0.9, metal: 0.2, rough: 0.2, clear: 0.8 }),
      // мох и цветы
      ico(0.17, [-0.44, -0.5, 0.3], "#2f9e44", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.04, rough: 0.55, clear: 0.35 }),
      ico(0.13, [-0.34, -0.68, 0.34], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.04, rough: 0.55, clear: 0.35 }),
      ico(0.14, [0.38, 0.76, 0.28], "#2f9e44", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.04, rough: 0.55, clear: 0.35 }),
      ico(0.1, [0.3, 0.88, 0.32], "#59d46a", { flat: true, tex: "scales", texScale: 3, bump: 0.05, metal: 0.04, rough: 0.55, clear: 0.35 }),
      leaf(0.34, 0.15, [-0.56, -0.42, 0.26], "#3fbf5a", { ...ORGANIC, depth: 0.035, rot: [0, 0, 68], tex: "leaf", texScale: 1.6 }),
      leaf(0.3, 0.13, [0.56, 0.42, 0.24], "#3fbf5a", { ...ORGANIC, depth: 0.035, rot: [0, 0, -52], tex: "leaf", texScale: 1.6 }),
      sp(0.045, [-0.5, -0.38, 0.36], "#fff6d8", { emit: 0.5, rough: 0.4, clear: 0.6 }),
      sp(0.045, [-0.56, -0.46, 0.38], "#ffe07a", { emit: 0.5, rough: 0.4, clear: 0.6 }),
      // искры
      ...stars([[0.68, 0.9, 0.28, 0.055, "#eafffb", 1.7], [-0.72, 0.54, 0.26, 0.05, "#eafffb", 1.6], [0.72, -0.52, 0.28, 0.045, "#ffe9a8", 1.4], [-0.66, -0.7, 0.32, 0.045, "#eafffb", 1.4]]),
      tw([-0.56, 0.92, 0.26], 0.11, "#fffbe8"),
      tw([0.74, 0.44, 0.3], 0.085, "#d8fff8"),
    ],
  },

  /* ============================================================
     6. greenbag — Зелёный пакетик (160, Эпический)
     Прозрачный зип-пакетик с ярко-зелёными шишками, листом, биркой и свечением.
     ============================================================ */
  greenbag: {
    yaw: -20,
    parts: [
      // задняя стенка пакета
      rb(1.1, 1.3, 0.14, 0.14, [0, -0.06, -0.22], "#d8f8ec", { opacity: 0.3, metal: 0.02, rough: 0.05, clear: 1, env: 1.7, grain: false, bump: 0, depthWrite: false, color: "#d8f8ec", transparent: true }),
      // свечение внутри
      sp([0.58, 0.62, 0.34], [0, -0.22, -0.08], "#7dffb0", { opacity: 0.2, emit: 0.85, metal: 0, rough: 0.35, clear: 0.2 }),
      // шишки
      ico(0.16, [-0.32, -0.34, 0.0], "#2f9e44", { flat: true, tex: "scales", texScale: 2.4, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.17, [-0.04, -0.24, 0.03], "#4fd167", { flat: true, tex: "scales", texScale: 2.4, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.16, [0.24, -0.38, 0.0], "#1f7a36", { flat: true, tex: "scales", texScale: 2.4, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.15, [-0.22, -0.56, 0.1], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.16, [0.08, -0.58, 0.12], "#8fe36a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.14, [0.34, -0.26, 0.08], "#59d46a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.13, [-0.4, -0.14, 0.02], "#2f9e44", { flat: true, tex: "scales", texScale: 2.7, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.13, [-0.14, -0.04, 0.02], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.7, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.12, [0.18, -0.06, 0.0], "#59d46a", { flat: true, tex: "scales", texScale: 2.7, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.11, [-0.28, -0.72, 0.16], "#2f9e44", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.11, [0.2, -0.72, 0.16], "#4fd167", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      // листья
      leaf(0.68, 0.36, [-0.08, 0.16, 0.12], "#37c45a", { ...ORGANIC, depth: 0.065, rot: [0, 0, 26], tex: "leaf", texScale: 1.3, bump: 0.04 }),
      leaf(0.52, 0.28, [0.3, 0.22, 0.1], "#2aa84c", { ...ORGANIC, depth: 0.055, rot: [0, 0, -30], tex: "leaf", texScale: 1.4, bump: 0.04 }),
      leaf(0.42, 0.24, [-0.34, 0.3, 0.08], "#59d46a", { ...ORGANIC, depth: 0.05, rot: [0, 0, 62], tex: "leaf", texScale: 1.4, bump: 0.04 }),
      // передняя стенка (прозрачная) и блики
      rb(1.12, 1.32, 0.08, 0.14, [0, -0.06, 0.24], "#e6fff5", { opacity: 0.2, metal: 0.02, rough: 0.04, clear: 1, env: 1.85, grain: false, bump: 0, depthWrite: false, color: "#e6fff5", transparent: true }),
      rb(0.09, 0.92, 0.025, 0.03, [-0.42, 0.0, 0.3], "#ffffff", { opacity: 0.4, metal: 0, rough: 0.06, clear: 1, emit: 0.25, grain: false, bump: 0 }),
      rb(0.05, 0.7, 0.025, 0.02, [0.38, 0.06, 0.3], "#ffffff", { opacity: 0.32, metal: 0, rough: 0.06, clear: 1, emit: 0.2, grain: false, bump: 0 }),
      rb(0.05, 0.5, 0.025, 0.02, [0.46, -0.08, 0.29], "#ffffff", { opacity: 0.22, metal: 0, rough: 0.06, clear: 1, emit: 0.18, grain: false, bump: 0 }),
      // зип
      rb(1.18, 0.16, 0.3, 0.06, [0, 0.62, 0.02], "#3bb8d8", { metal: 0.25, rough: 0.22, clear: 1, env: 1.3, tex: "grain", texScale: 2, bump: 0.02 }),
      row(9, 0.115, 0, 0, [bx(0.05, 0.11, 0.09, [-0.46, 0.62, 0.18], "#e8f6ff", { metal: 0.8, rough: 0.18, clear: 1 })], {}),
      rb(0.15, 0.2, 0.15, 0.05, [0.6, 0.62, 0.12], "#f5c542", { ...GOLD, bevel: 0.03 }),
      tor(0.09, 0.026, [0.68, 0.5, 0.16], "#f5c542", { ...GOLD, emit: 0.35 }),
      rod([0.68, 0.44, 0.18], [0.74, 0.36, 0.24], 0.016, "#ffe9b0", { rough: 0.5, metal: 0.1 }),
      // бирка
      rb(0.3, 0.42, 0.05, 0.06, [0.8, 0.14, 0.26], "#fff3d6", { ...PAPER, tex: "kraft", texScale: 2, bump: 0.04, rot: [0, 0, 14] }),
      leaf(0.2, 0.12, [0.79, 0.16, 0.3], "#2f9e44", { ...ORGANIC, depth: 0.025, rot: [0, 0, 14], tex: "leaf", texScale: 2.4 }),
      tor(0.035, 0.014, [0.74, 0.34, 0.3], "#f5c542", { ...GOLD, emit: 0.3 }),
      // пара шишек у основания
      ico(0.13, [-0.62, -0.8, 0.2], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.11, [0.58, -0.84, 0.24], "#2f9e44", { flat: true, tex: "scales", texScale: 2.8, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      leaf(0.44, 0.22, [0.56, -0.76, 0.28], "#59d46a", { ...ORGANIC, depth: 0.045, rot: [0, 0, -44], tex: "leaf", texScale: 1.5 }),
      // искры
      ...stars([[-0.86, 0.56, 0.28, 0.055, "#d8fff0", 1.7], [0.9, 0.86, 0.26, 0.05, "#d8fff0", 1.6], [-0.82, -0.48, 0.3, 0.045, "#eaffb0", 1.4], [0.9, 0.2, 0.3, 0.04, "#fffbe0", 1.4]]),
      tw([-0.68, 0.98, 0.26], 0.11, "#e8fff6"),
      tw([0.84, -0.3, 0.32], 0.08, "#fff6c8"),
    ],
  },

  /* ============================================================
     7. medusa — Медуза (180, Эпический)
     Парящая медуза: полупрозрачный купол, светящиеся щупальца, глаза, пузырьки.
     ============================================================ */
  medusa: {
    yaw: -22,
    parts: [
      // аура
      sp([0.98, 0.9, 0.78], [0, 0.16, -0.34], "#8b5cf6", { opacity: 0.15, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // купол
      lathe([[0.02, 0.62], [0.3, 0.6], [0.58, 0.48], [0.8, 0.24], [0.9, 0.0], [0.88, -0.16], [0.78, -0.22], [0.62, -0.16]], [0, 0.02, 0], "#9d8cff", { opacity: 0.64, metal: 0.12, rough: 0.07, clear: 1, env: 1.75, emit: 0.38, emitColor: "#8be9ff", tex: "water", texScale: 1.5, bump: 0.02, iro: 0.45, iroIOR: 1.55, seg: 48 }),
      lathe([[0.02, 0.5], [0.26, 0.48], [0.48, 0.36], [0.64, 0.16], [0.7, -0.04], [0.66, -0.16], [0.56, -0.18]], [0, 0.04, 0], "#7cf5ff", { opacity: 0.34, metal: 0.05, rough: 0.08, clear: 1, env: 1.7, emit: 0.55, emitColor: "#7cf5ff", seg: 44 }),
      sp([0.3, 0.34, 0.26], [0, 0.18, 0], "#c8fbff", { opacity: 0.55, emit: 1.15, metal: 0.05, rough: 0.12, clear: 0.8 }),
      // ободок с камнями
      tor(0.84, 0.075, [0, -0.1, 0], "#7c3aed", { rot: [90, 0, 0], metal: 0.38, rough: 0.18, clear: 1, emit: 0.35, tex: "grain", bump: 0.015 }),
      ring(8, 0.88, "xz", [sp(0.078, [0, 0, 0], "#5ff0e0", { emit: 1.35, metal: 0.3, rough: 0.08, clear: 1 })], { start: 0, y: -0.1 }),
      ring(8, 0.88, "xz", [sp(0.062, [0, 0, 0], "#ff8ad8", { emit: 1.3, metal: 0.3, rough: 0.08, clear: 1 })], { start: 22.5, y: -0.1 }),
      ring(8, 0.9, "xz", [sp(0.045, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 1.2 })], { start: 11, y: -0.06 }),
      // гребешок на макушке
      ring(6, 0.3, "xz", [cry(0.1, 1.8, [0, 0.08, 0], "#d8fbff", { flat: true, metal: 0.15, rough: 0.06, clear: 1, env: 1.8, emit: 0.7, emitColor: "#8be9ff", tex: "frost", texScale: 1.6, bump: 0.02 })], { start: 0, y: 0.56 }),
      sp(0.12, [0, 0.72, 0], "#eaffff", { emit: 1.1, metal: 0.15, rough: 0.08, clear: 1 }),
      // глаза
      sp([0.15, 0.18, 0.09], [0.27, 0.16, 0.56], "#0a1224", { sym: true, metal: 0.22, rough: 0.08, clear: 1 }),
      sp(0.1, [0.27, 0.16, 0.64], "#5ff0e0", { sym: true, emit: 1.15, metal: 0.2, rough: 0.06, clear: 1 }),
      sp(0.052, [0.27, 0.16, 0.71], "#06101a", { sym: true, metal: 0.25, rough: 0.08, clear: 1 }),
      gl([0.3, 0.22, 0.73], 0.036, { sym: true }),
      // улыбка и румянец
      tor(0.095, 0.026, [0, -0.04, 0.7], "#1a1430", { arc: 150, rot: [0, 0, 200], metal: 0.12, rough: 0.28 }),
      sp([0.09, 0.055, 0.035], [0.4, 0.02, 0.58], "#ff9fd8", { sym: true, opacity: 0.5, rough: 0.6, clear: 0.2, metal: 0 }),
      // щупальца
      ...tentacle(curve([-0.3, -0.22, 0.32], [-0.46, -0.52, 0.44], [-0.3, -0.82, 0.52], [-0.44, -1.06, 0.4]), 0.115, 0.04, "#8b5cf6", { suckers: false, emit: 0.55, emitColor: "#8b5cf6", metal: 0.18, rough: 0.16, tex: "water", texScale: 2.2, bump: 0.025 }),
      ...tentacle(curve([0.3, -0.22, 0.32], [0.46, -0.52, 0.44], [0.3, -0.82, 0.52], [0.44, -1.06, 0.4]), 0.115, 0.04, "#8b5cf6", { suckers: false, emit: 0.55, emitColor: "#8b5cf6", metal: 0.18, rough: 0.16, tex: "water", texScale: 2.2, bump: 0.025 }),
      ...tentacle(curve([-0.54, -0.14, 0.1], [-0.72, -0.42, 0.2], [-0.62, -0.72, 0.08], [-0.76, -0.98, 0.0]), 0.1, 0.036, "#6ee7f9", { suckers: false, emit: 0.65, emitColor: "#6ee7f9", metal: 0.15, rough: 0.14, tex: "water", texScale: 2.4, bump: 0.025 }),
      ...tentacle(curve([0.54, -0.14, 0.1], [0.72, -0.42, 0.2], [0.62, -0.72, 0.08], [0.76, -0.98, 0.0]), 0.1, 0.036, "#6ee7f9", { suckers: false, emit: 0.65, emitColor: "#6ee7f9", metal: 0.15, rough: 0.14, tex: "water", texScale: 2.4, bump: 0.025 }),
      ...tentacle(curve([0, -0.22, 0.26], [0.12, -0.5, 0.36], [-0.1, -0.8, 0.42], [0.04, -1.08, 0.44]), 0.1, 0.038, "#c084fc", { suckers: false, emit: 0.6, emitColor: "#c084fc", metal: 0.16, rough: 0.16, tex: "water", texScale: 2.4, bump: 0.025 }),
      ...tentacle(curve([-0.38, -0.16, -0.1], [-0.62, -0.4, -0.2], [-0.52, -0.7, -0.12], [-0.64, -0.96, -0.2]), 0.09, 0.034, "#38bdf8", { suckers: false, emit: 0.55, emitColor: "#38bdf8", metal: 0.16, rough: 0.16, tex: "water", texScale: 2.4, bump: 0.025 }),
      ...tentacle(curve([0.38, -0.16, -0.1], [0.62, -0.4, -0.2], [0.52, -0.7, -0.12], [0.64, -0.96, -0.2]), 0.09, 0.034, "#38bdf8", { suckers: false, emit: 0.55, emitColor: "#38bdf8", metal: 0.16, rough: 0.16, tex: "water", texScale: 2.4, bump: 0.025 }),
      // светящиеся кончики
      sp(0.065, [-0.45, -1.08, 0.42], "#d8fbff", { emit: 1.8, metal: 0.1, rough: 0.08, clear: 1 }),
      sp(0.065, [0.45, -1.08, 0.42], "#d8fbff", { emit: 1.8, metal: 0.1, rough: 0.08, clear: 1 }),
      sp(0.055, [-0.77, -1.0, 0.0], "#d8fbff", { emit: 1.7, metal: 0.1, rough: 0.08, clear: 1 }),
      sp(0.055, [0.77, -1.0, 0.0], "#d8fbff", { emit: 1.7, metal: 0.1, rough: 0.08, clear: 1 }),
      sp(0.055, [0.04, -1.1, 0.46], "#f2d8ff", { emit: 1.8, metal: 0.1, rough: 0.08, clear: 1 }),
      // пузырьки и искры
      sp(0.09, [0.94, 0.72, 0.2], "#dff8ff", { opacity: 0.45, emit: 0.35, rough: 0.06, metal: 0.02 }),
      sp(0.065, [-0.96, 0.5, 0.22], "#e8fbff", { opacity: 0.45, emit: 0.3, rough: 0.06, metal: 0.02 }),
      sp(0.075, [0.86, -0.46, 0.26], "#dff8ff", { opacity: 0.42, emit: 0.3, rough: 0.06, metal: 0.02 }),
      sp(0.06, [-0.86, -0.58, 0.24], "#e8fbff", { opacity: 0.4, emit: 0.3, rough: 0.06, metal: 0.02 }),
      ...stars([[-0.9, 0.88, 0.24, 0.06, "#e8fbff", 1.7], [0.92, 0.34, 0.26, 0.05, "#ffe9ff", 1.6], [0.66, 0.94, 0.22, 0.045, "#e8fbff", 1.5], [-0.74, 0.16, 0.3, 0.04, "#ffe9ff", 1.4]]),
      tw([0.78, 0.98, 0.24], 0.11, "#e8fbff"),
      tw([-0.82, -0.22, 0.3], 0.08, "#ffe6ff"),
    ],
  },

  /* ============================================================
     8. mask — Маска духа (190, Эпический)
     Резная маска из дерева/обсидиана: камни-глаза, рога, перья, бирюза и золото.
     ============================================================ */
  mask: {
    yaw: -20,
    parts: [
      // перья-веер (за маской)
      leaf(0.92, 0.4, [-0.68, 0.54, -0.16], "#2aa8a0", { ...ORGANIC, sym: true, depth: 0.055, rot: [0, 0, 26], tex: "leaf", texScale: 1.3, bump: 0.04, emit: 0.12 }),
      leaf(0.76, 0.34, [-0.78, 0.18, -0.18], "#d81b4a", { ...ORGANIC, sym: true, depth: 0.05, rot: [0, 0, 64], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.1 }),
      leaf(0.66, 0.3, [-0.74, -0.2, -0.16], "#f6ead0", { ...ORGANIC, sym: true, depth: 0.045, rot: [0, 0, 112], tex: "leaf", texScale: 1.4, bump: 0.035 }),
      leaf(0.7, 0.3, [0.16, 0.86, -0.14], "#7c3aed", { ...ORGANIC, depth: 0.05, rot: [0, 0, -18], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.15 }),
      leaf(0.62, 0.28, [-0.2, 0.86, -0.14], "#f5c542", { ...GOLD, depth: 0.05, rot: [0, 0, 18], tex: "leaf", texScale: 1.6, bump: 0.035, emit: 0.25 }),
      rod([-0.62, 0.34, -0.1], [-0.94, 0.68, -0.12], 0.024, "#f5c542", { ...GOLD, sym: true, emit: 0.3 }),
      rod([-0.68, 0.02, -0.12], [-1.0, 0.1, -0.14], 0.022, "#ffe07a", { ...GOLD, sym: true, emit: 0.3 }),
      // основа маски (тёмное дерево)
      sp([0.72, 0.94, 0.32], [0, 0.06, 0.04], "#4a3020", { ...WOOD, tex: "wood", texScale: 1.1, bump: 0.055, rough: 0.52, clear: 0.55 }),
      rb(0.98, 0.2, 0.28, 0.09, [0, 0.38, 0.24], "#2a1a12", { ...WOOD, tex: "wood", texScale: 1.5, bump: 0.05, rough: 0.5, clear: 0.6 }),
      rb(0.5, 0.17, 0.2, 0.08, [0.32, 0.45, 0.33], "#2a1a12", { ...WOOD, rot: [0, 0, 14], sym: true, tex: "wood", bump: 0.05 }),
      // скулы
      sp([0.24, 0.2, 0.2], [0.44, -0.06, 0.3], "#5a3a28", { sym: true, ...WOOD, tex: "wood", texScale: 1.6, bump: 0.05, rough: 0.5, clear: 0.55 }),
      // глаза-камни в золотых оправах
      sp([0.2, 0.17, 0.11], [0.3, 0.2, 0.3], "#0a0810", { sym: true, metal: 0.35, rough: 0.16, clear: 0.9, env: 1.2 }),
      sp(0.115, [0.3, 0.2, 0.39], "#3fe6d0", { sym: true, metal: 0.35, rough: 0.07, clear: 1, emit: 1.1, emitColor: "#38e8d0", tex: "grain", bump: 0.01 }),
      sp([0.03, 0.08, 0.03], [0.3, 0.2, 0.47], "#061014", { sym: true, metal: 0.25, rough: 0.1, clear: 0.9 }),
      tor(0.16, 0.042, [0.3, 0.2, 0.41], "#f5c542", { ...GOLD, sym: true, emit: 0.4 }),
      gl([0.34, 0.25, 0.48], 0.034, { sym: true }),
      // нос
      rb(0.2, 0.44, 0.28, 0.09, [0, 0.02, 0.38], "#5a3a28", { ...WOOD, tex: "wood", texScale: 1.8, bump: 0.05, rough: 0.5, clear: 0.55 }),
      sp(0.055, [0.07, -0.14, 0.47], "#140d0c", { sym: true, metal: 0.15, rough: 0.35 }),
      tor(0.075, 0.024, [0, 0.08, 0.5], "#f5c542", { ...GOLD, emit: 0.35 }),
      // рот, зубы, клыки
      rb(0.46, 0.19, 0.15, 0.08, [0, -0.37, 0.35], "#120b0a", { metal: 0.15, rough: 0.4, clear: 0.5 }),
      row(5, 0.086, 0, 0, [bx(0.062, 0.095, 0.06, [-0.172, -0.36, 0.425], "#f6ead0", { metal: 0.04, rough: 0.34, clear: 0.8 })], {}),
      cone(0.05, 0.17, [0.2, -0.44, 0.43], "#f5c542", { ...GOLD, rot: [180, 0, 0], emit: 0.3, sym: true }),
      cone(0.045, 0.15, [0.11, -0.43, 0.45], "#ffe07a", { ...GOLD, rot: [180, 0, 0], emit: 0.35 }),
      cone(0.045, 0.15, [-0.11, -0.43, 0.45], "#ffe07a", { ...GOLD, rot: [180, 0, 0], emit: 0.35 }),
      // третий глаз / самоцвет на лбу
      tor(0.15, 0.038, [0, 0.64, 0.36], "#f5c542", { ...GOLD, emit: 0.45 }),
      gem(0.115, 0.18, [0, 0.64, 0.42], "#38e8d0", { flat: true, metal: 0.35, rough: 0.06, clear: 1, emit: 1.0, emitColor: "#38e8d0" }),
      rod([0, 0.8, 0.3], [0, 0.9, 0.26], 0.03, "#f5c542", { ...GOLD, emit: 0.35 }),
      // резной золотой узор на щеках
      rod([0.44, 0.1, 0.33], [0.56, -0.02, 0.3], 0.024, "#f5c542", { ...GOLD, sym: true, emit: 0.3 }),
      rod([0.56, -0.02, 0.3], [0.48, -0.16, 0.33], 0.022, "#f5c542", { ...GOLD, sym: true, emit: 0.3 }),
      rod([0.48, -0.16, 0.33], [0.58, -0.28, 0.28], 0.02, "#ffe07a", { ...GOLD, sym: true, emit: 0.35 }),
      ring(6, 0.52, "xy", [sp(0.042, [0, 0, 0.02], "#38e8d0", { emit: 0.9, metal: 0.35, rough: 0.08, clear: 1 })], { start: 25, arc: 130, z: 0.18 }),
      // рога
      rod([0.42, 0.82, 0.0], [0.58, 1.1, -0.02], 0.1, "#eadcc0", { sym: true, metal: 0.1, rough: 0.36, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      rod([0.58, 1.1, -0.02], [0.72, 1.32, -0.06], 0.068, "#f0e4cc", { sym: true, metal: 0.1, rough: 0.36, clear: 0.7, tex: "grain", bump: 0.03 }),
      cone(0.055, 0.18, [0.76, 1.42, -0.07], "#f5c542", { ...GOLD, sym: true, rot: [0, 0, -24], emit: 0.4 }),
      tor(0.085, 0.028, [0.46, 0.9, 0.0], "#f5c542", { ...GOLD, sym: true, emit: 0.4 }),
      tor(0.062, 0.022, [0.64, 1.2, -0.04], "#f5c542", { ...GOLD, sym: true, emit: 0.4 }),
      // подвески-бусины
      rod([0, -0.52, 0.36], [0, -0.68, 0.36], 0.014, "#ffe07a", { ...GOLD, emit: 0.3 }),
      sp(0.055, [0, -0.72, 0.37], "#38e8d0", { emit: 1.1, metal: 0.4, rough: 0.08, clear: 1 }),
      sp(0.04, [0.11, -0.66, 0.35], "#f5c542", { ...GOLD, emit: 0.7, sym: true }),
      // искры
      ...stars([[-0.86, 0.92, 0.22, 0.055, "#fffbe0", 1.6], [0.9, 0.76, 0.24, 0.05, "#e8fff8", 1.6], [0.78, -0.52, 0.3, 0.045, "#ffe9a8", 1.4], [-0.76, -0.4, 0.3, 0.04, "#e8fff8", 1.4]]),
      tw([0.62, 1.06, 0.26], 0.1, "#e8fff8"),
      tw([-0.74, 0.98, 0.22], 0.08, "#fff6d8"),
    ],
  },

  /* ============================================================
     9. eyeball — Око бездны (210, Эпический)
     Огромное мистическое око: белок, изумрудно-золотая радужка, зрачок, кольца, щупальца.
     ============================================================ */
  eyeball: {
    yaw: -20,
    parts: [
      // тёмная аура
      sp([1.0, 1.0, 0.86], [0, 0.04, -0.42], "#2a1240", { opacity: 0.22, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // белок
      sp(0.72, [0, 0.02, 0], "#f2efe4", { metal: 0.04, rough: 0.15, clear: 1, env: 1.15, tex: "grain", texScale: 1.6, bump: 0.012 }),
      // прожилки
      rod([-0.52, 0.34, 0.46], [-0.3, 0.2, 0.62], 0.02, "#c2415a", { sym: true, rough: 0.5, metal: 0.05, opacity: 0.82 }),
      rod([-0.62, 0.1, 0.34], [-0.44, 0.04, 0.55], 0.017, "#b83a55", { sym: true, rough: 0.5, metal: 0.05, opacity: 0.78 }),
      rod([-0.5, -0.24, 0.46], [-0.34, -0.18, 0.62], 0.016, "#c2415a", { sym: true, rough: 0.5, metal: 0.05, opacity: 0.78 }),
      // радужка: изумруд → золото
      cy(0.43, 0.43, 0.08, [0, 0.02, 0.6], "#0e7a55", { rot: [90, 0, 0], metal: 0.38, rough: 0.12, clear: 1, tex: "grain", texScale: 2.4, bump: 0.014 }),
      cy(0.33, 0.35, 0.06, [0, 0.02, 0.66], "#16a36a", { rot: [90, 0, 0], metal: 0.4, rough: 0.1, clear: 1, tex: "grain", texScale: 2.8, bump: 0.014, emit: 0.2, emitColor: "#1fbf7a" }),
      cy(0.25, 0.27, 0.06, [0, 0.02, 0.7], "#f5c542", { rot: [90, 0, 0], ...GOLD, emit: 0.35, tex: "brushed", texScale: 2.2, bump: 0.012 }),
      ring(16, 0.13, "xy", [{ t: "rod", from: [0, 0, 0], to: [0, 0.26, 0], r: 0.016, color: "#0a5a3e", rough: 0.4, metal: 0.25, clear: 0.8 }], { z: 0.71 }),
      ring(12, 0.18, "xy", [{ t: "rod", from: [0, 0, 0], to: [0, 0.2, 0], r: 0.013, color: "#ffe07a", rough: 0.3, metal: 0.5, clear: 0.9, emit: 0.35 }], { z: 0.73, start: 15 }),
      tor(0.44, 0.06, [0, 0.02, 0.63], "#ffe07a", { ...GOLD, emit: 0.5 }),
      tor(0.31, 0.035, [0, 0.02, 0.74], "#f5c542", { ...GOLD, emit: 0.6 }),
      // зрачок
      sp([0.17, 0.19, 0.09], [0, 0.02, 0.74], "#05060a", { metal: 0.5, rough: 0.06, clear: 1, env: 1.4 }),
      tor(0.185, 0.028, [0, 0.02, 0.79], "#ffd45e", { ...GOLD, emit: 1.35 }),
      gl([0.09, 0.12, 0.83], 0.055),
      gl([-0.08, -0.07, 0.82], 0.03),
      // золотая оправа и самоцветы
      tor(0.82, 0.085, [0, 0.02, 0.0], "#f5c542", { ...GOLD, emit: 0.35 }),
      tor(0.94, 0.055, [0, 0.02, -0.06], "#2a1a3a", { metal: 0.62, rough: 0.18, clear: 1, iro: 0.45, iroIOR: 1.6, tex: "grain", bump: 0.012 }),
      ring(8, 0.86, "xy", [sp(0.082, [0, 0, 0], "#38e8d0", { emit: 1.0, metal: 0.4, rough: 0.07, clear: 1 })], { z: 0.1 }),
      ring(8, 0.86, "xy", [sp(0.064, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 1.0 })], { start: 22.5, z: 0.1 }),
      ring(8, 0.86, "xy", [sp(0.042, [0, 0, 0], "#ff8ad8", { emit: 1.1, metal: 0.3, rough: 0.08, clear: 1 })], { start: 11, z: 0.12 }),
      // золотые ресницы сверху
      ring(7, 0.8, "xy", [petal(0.28, 0.13, [0, 0.06, 0], "#f5c542", { ...GOLD, depth: 0.05, rot: [0, 0, 0], emit: 0.4 })], { start: 26, arc: 128, z: 0.02 }),
      // щупальца из-под ока
      ...tentacle(curve([-0.52, -0.28, -0.08], [-0.84, -0.48, -0.02], [-1.0, -0.78, 0.08], [-0.84, -1.02, 0.18]), 0.11, 0.04, "#3b1d5e", { emit: 0.35, emitColor: "#7c3aed", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.6, bump: 0.05, suckColor: "#9dffd8", suckEmit: 0.5 }),
      ...tentacle(curve([0.52, -0.28, -0.08], [0.84, -0.48, -0.02], [1.0, -0.78, 0.08], [0.84, -1.02, 0.18]), 0.11, 0.04, "#3b1d5e", { emit: 0.35, emitColor: "#7c3aed", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.6, bump: 0.05, suckColor: "#9dffd8", suckEmit: 0.5 }),
      ...tentacle(curve([-0.2, -0.6, 0.02], [-0.34, -0.84, 0.12], [-0.16, -1.02, 0.2], [-0.28, -1.2, 0.26]), 0.1, 0.038, "#1f7a5a", { emit: 0.35, emitColor: "#38e8d0", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.8, bump: 0.05, suckColor: "#ffe9f4", suckEmit: 0.5 }),
      ...tentacle(curve([0.2, -0.6, 0.02], [0.34, -0.84, 0.12], [0.16, -1.02, 0.2], [0.28, -1.2, 0.26]), 0.1, 0.038, "#1f7a5a", { emit: 0.35, emitColor: "#38e8d0", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.8, bump: 0.05, suckColor: "#ffe9f4", suckEmit: 0.5 }),
      ...tentacle(curve([-0.66, -0.06, -0.22], [-0.96, -0.14, -0.3], [-1.12, -0.38, -0.24], [-1.06, -0.62, -0.16]), 0.09, 0.034, "#2a1444", { emit: 0.3, emitColor: "#7c3aed", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.8, bump: 0.05, suckColor: "#9dffd8", suckEmit: 0.45 }),
      ...tentacle(curve([0.66, -0.06, -0.22], [0.96, -0.14, -0.3], [1.12, -0.38, -0.24], [1.06, -0.62, -0.16]), 0.09, 0.034, "#2a1444", { emit: 0.3, emitColor: "#7c3aed", metal: 0.3, rough: 0.2, tex: "scales", texScale: 2.8, bump: 0.05, suckColor: "#9dffd8", suckEmit: 0.45 }),
      sp(0.07, [-0.86, -1.04, 0.2], "#9dffd8", { emit: 1.6, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.07, [0.86, -1.04, 0.2], "#9dffd8", { emit: 1.6, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.06, [-0.3, -1.22, 0.28], "#9dffd8", { emit: 1.6, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.06, [0.3, -1.22, 0.28], "#9dffd8", { emit: 1.6, metal: 0.2, rough: 0.08, clear: 1 }),
      // парящие осколки
      cry(0.1, 2.0, [-0.92, 0.62, 0.24], "#b18cff", { flat: true, metal: 0.3, rough: 0.08, clear: 1, env: 1.7, emit: 0.9, emitColor: "#a78bfa" }),
      cry(0.09, 2.0, [0.94, 0.52, 0.22], "#34d399", { flat: true, metal: 0.3, rough: 0.08, clear: 1, env: 1.7, emit: 0.9, emitColor: "#34d399" }),
      crystalSmall(),
      ...stars([[-0.88, 0.92, 0.26, 0.06, "#eafffb", 1.7], [0.94, 0.86, 0.24, 0.05, "#ffe9a8", 1.6], [-0.8, -0.44, 0.32, 0.045, "#ffe9a8", 1.4], [0.82, -0.6, 0.32, 0.045, "#eafffb", 1.4]]),
      tw([0.64, 1.12, 0.24], 0.12, "#fffbe8"),
      tw([-0.72, 1.06, 0.26], 0.09, "#eafffb"),
    ],
  },

  /* ============================================================
     10. robot — Робот-хранитель (260, Эпический)
     Милый ретро-робот: округлое тело, антенна, светящийся визор, ядро в груди, руки; хром/бирюза.
     ============================================================ */
  robot: {
    yaw: -20,
    parts: [
      // тело
      rb(0.94, 0.94, 0.7, 0.28, [0, -0.08, 0], "#dfe7ee", { ...CHROME, tex: "brushed", texScale: 1.8, bump: 0.012, bevel: 0.12 }),
      rb(0.66, 0.52, 0.1, 0.17, [0, -0.12, 0.35], "#143640", { metal: 0.35, rough: 0.22, clear: 1, tex: "grain", texScale: 2, bump: 0.02 }),
      // ядро в груди
      sp(0.14, [0, -0.1, 0.43], "#5ff6ff", { emit: 1.7, metal: 0.2, rough: 0.07, clear: 1 }),
      sp(0.21, [0, -0.1, 0.42], "#5ff6ff", { opacity: 0.28, emit: 1.0, metal: 0, rough: 0.25, clear: 0.2 }),
      tor(0.18, 0.042, [0, -0.1, 0.42], "#f5c542", { ...GOLD, emit: 0.45 }),
      sp(0.048, [-0.18, -0.34, 0.39], "#5ff6ff", { emit: 1.35, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.048, [0, -0.36, 0.39], "#ff5a7a", { emit: 1.35, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.048, [0.18, -0.34, 0.39], "#ffe07a", { emit: 1.35, metal: 0.2, rough: 0.08, clear: 1 }),
      row(3, 0.12, 0, 0, [rb(0.08, 0.03, 0.03, 0.014, [-0.12, -0.46, 0.36], "#0b2a33", { metal: 0.3, rough: 0.3 })], {}),
      // шея
      cy(0.2, 0.25, 0.16, [0, 0.38, 0], "#2b303a", { ...RUBBER, tex: "grain", texScale: 2.2, bump: 0.03 }),
      tor(0.235, 0.045, [0, 0.4, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.25 }),
      // голова
      rb(0.88, 0.66, 0.68, 0.27, [0, 0.68, 0], "#e8eef5", { ...CHROME, tex: "brushed", texScale: 1.8, bump: 0.012, bevel: 0.12 }),
      rb(0.64, 0.27, 0.1, 0.125, [0, 0.68, 0.33], "#0a1a22", { metal: 0.4, rough: 0.1, clear: 1, env: 1.4, tex: "grain", texScale: 2.4, bump: 0.01 }),
      sp([0.062, 0.078, 0.046], [0.14, 0.69, 0.385], "#6ff8ff", { sym: true, emit: 1.9, metal: 0.12, rough: 0.06, clear: 1 }),
      sp([0.03, 0.036, 0.022], [-0.14, 0.69, 0.4], "#d8ffff", { sym: true, emit: 2.2, metal: 0, rough: 0.05, clear: 1 }),
      rb(0.5, 0.045, 0.025, 0.02, [0, 0.63, 0.39], "#4fe6f5", { emit: 1.25, metal: 0.15, rough: 0.12, clear: 0.9 }),
      // уши-диски
      cy(0.16, 0.16, 0.13, [0.49, 0.68, 0], "#2bb8c4", { sym: true, rot: [0, 0, 90], metal: 0.42, rough: 0.18, clear: 1, emit: 0.25, tex: "grain", bump: 0.015 }),
      tor(0.13, 0.036, [0.56, 0.68, 0], "#f5c542", { ...GOLD, sym: true, rot: [0, 90, 0], emit: 0.35 }),
      sp(0.055, [0.575, 0.68, 0], "#ffe07a", { ...GOLD, sym: true, emit: 0.7 }),
      // антенна
      rod([0, 1.0, 0], [0, 1.3, 0], 0.036, "#cfd8e0", { ...CHROME, tex: "brushed", texScale: 2.4, bump: 0.008 }),
      tor(0.1, 0.03, [0, 1.2, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      sp(0.09, [0, 1.36, 0], "#ff5a7a", { emit: 1.5, metal: 0.25, rough: 0.08, clear: 1 }),
      sp(0.16, [0, 1.36, 0], "#ff5a7a", { opacity: 0.24, emit: 0.9, metal: 0, rough: 0.25, clear: 0.2 }),
      // руки
      sp(0.15, [0.57, 0.12, 0.02], "#2bb8c4", { sym: true, metal: 0.38, rough: 0.2, clear: 1, emit: 0.22, tex: "grain", bump: 0.015 }),
      rod([0.62, 0.12, 0.02], [0.86, 0.28, 0.13], 0.078, "#dfe7ee", { sym: true, ...CHROME, tex: "brushed", texScale: 2, bump: 0.01 }),
      tor(0.09, 0.03, [0.84, 0.27, 0.12], "#f5c542", { ...GOLD, sym: true, rot: [20, 0, -42], emit: 0.3 }),
      sp(0.15, [0.92, 0.35, 0.17], "#e8eef5", { sym: true, ...CHROME, tex: "brushed", texScale: 2.2, bump: 0.01 }),
      sp([0.06, 0.09, 0.07], [0.66, 0.44, 0.2], "#2bb8c4", { sym: true, metal: 0.35, rough: 0.22, clear: 1 }),
      // ноги и ботинки
      rb(0.3, 0.34, 0.4, 0.12, [0.29, -0.62, 0.04], "#cfd8e0", { sym: true, ...CHROME, tex: "brushed", texScale: 2, bump: 0.01, bevel: 0.07 }),
      rb(0.44, 0.17, 0.56, 0.085, [0.31, -0.86, 0.1], "#2b303a", { sym: true, ...RUBBER, tex: "grain", texScale: 1.8, bump: 0.035 }),
      rb(0.3, 0.045, 0.06, 0.025, [0.31, -0.82, 0.39], "#5ff6ff", { sym: true, emit: 1.35, metal: 0.15, rough: 0.12, clear: 0.9 }),
      tor(0.075, 0.026, [0.31, -0.79, 0.37], "#f5c542", { ...GOLD, sym: true, rot: [90, 0, 0], emit: 0.3 }),
      // рюкзак с вентиляцией
      rb(0.54, 0.56, 0.22, 0.12, [0, 0.02, -0.38], "#cfd8e0", { ...CHROME, tex: "brushed", texScale: 2, bump: 0.01, bevel: 0.07 }),
      sp(0.06, [0.16, 0.06, -0.5], "#5ff6ff", { sym: true, emit: 1.5, metal: 0.2, rough: 0.08, clear: 1 }),
      row(3, 0.1, 0, 0, [bx(0.06, 0.014, 0.03, [-0.1, -0.16, -0.5], "#0b2a33", { metal: 0.3, rough: 0.3 })], {}),
      // золотая полоска-эмблема на голове
      rb(0.42, 0.055, 0.14, 0.025, [0, 0.96, 0.28], "#f5c542", { ...GOLD, bevel: 0.02, emit: 0.25 }),
      // искры
      ...stars([[-0.86, 0.74, 0.26, 0.055, "#d8fbff", 1.7], [0.88, 0.62, 0.26, 0.05, "#fffbe0", 1.6], [-0.8, -0.62, 0.3, 0.045, "#d8fbff", 1.4], [0.86, -0.5, 0.28, 0.04, "#ffe9a8", 1.4]]),
      tw([0.78, 1.0, 0.26], 0.1, "#e8fbff"),
      tw([-0.7, 1.04, 0.24], 0.08, "#fff6d8"),
    ],
  },

  /* ============================================================
     11. skull — Череп-артефакт (300, Эпический)
     Тёмный кристаллический череп: светящиеся глазницы, золотые трещины, челюсть, зубы.
     ============================================================ */
  skull: {
    yaw: -18,
    parts: [
      // аура
      sp([1.0, 0.98, 0.82], [0, 0.06, -0.44], "#3b1d6e", { opacity: 0.2, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // черепная коробка
      sp([0.72, 0.68, 0.6], [0, 0.26, -0.16], "#2f3350", { metal: 0.46, rough: 0.11, clear: 1, env: 1.62, tex: "grain", texScale: 1.4, bump: 0.014, iro: 0.42, iroIOR: 1.55 }),
      // лицевая часть
      sp([0.64, 0.45, 0.27], [0, 0.0, 0.4], "#3a3e60", { metal: 0.46, rough: 0.12, clear: 1, env: 1.55, iro: 0.42, iroIOR: 1.55, tex: "grain", texScale: 1.6, bump: 0.014 }),
      sp([0.2, 0.17, 0.18], [0.46, -0.02, 0.42], "#3a3e60", { sym: true, metal: 0.46, rough: 0.12, clear: 1, env: 1.55, iro: 0.4, tex: "grain", bump: 0.014 }),
      rb(0.94, 0.16, 0.24, 0.075, [0, 0.25, 0.6], "#3c4066", { metal: 0.54, rough: 0.1, clear: 1, env: 1.6, iro: 0.35, tex: "grain", bump: 0.012 }),
      // глазницы и свечение
      sp([0.21, 0.19, 0.09], [0.28, 0.09, 0.64], "#05060a", { sym: true, metal: 0.3, rough: 0.2, clear: 0.6 }),
      sp([0.17, 0.16, 0.08], [0.28, 0.09, 0.68], "#5ff0e0", { sym: true, opacity: 0.32, emit: 1.35, metal: 0, rough: 0.2, clear: 0.3 }),
      sp(0.1, [0.28, 0.09, 0.73], "#7cffd4", { sym: true, emit: 2.0, metal: 0.12, rough: 0.06, clear: 1 }),
      sp(0.05, [0.28, 0.09, 0.8], "#eaffff", { sym: true, emit: 2.5, metal: 0, rough: 0.04, clear: 1 }),
      tor(0.2, 0.036, [0.28, 0.09, 0.74], "#f5c542", { ...GOLD, sym: true, emit: 0.6 }),
      gl([0.32, 0.14, 0.82], 0.032, { sym: true }),
      // нос
      exp([[-0.09, 0.1], [0.09, 0.1], [0.0, -0.12]], 0.06, [0, -0.03, 0.7], "#06070d", { metal: 0.25, rough: 0.3, clear: 0.5 }),
      // верхние зубы
      row(6, 0.085, 0, 0, [bx(0.07, 0.115, 0.06, [-0.212, -0.37, 0.71], "#f2ead8", { metal: 0.04, rough: 0.34, clear: 0.8, tex: "grain", bump: 0.01 })], {}),
      bx(0.52, 0.14, 0.12, [0, -0.43, 0.66], "#07080e", { metal: 0.2, rough: 0.35 }),
      // нижняя челюсть
      rb(0.62, 0.22, 0.34, 0.1, [0, -0.58, 0.5], "#3a3e60", { metal: 0.46, rough: 0.12, clear: 1, env: 1.55, iro: 0.35, tex: "grain", bump: 0.014, bevel: 0.04 }),
      row(5, 0.08, 0, 0, [bx(0.062, 0.09, 0.055, [-0.16, -0.48, 0.68], "#f2ead8", { metal: 0.04, rough: 0.34, clear: 0.8, tex: "grain", bump: 0.01 })], {}),
      sp(0.07, [0.34, -0.52, 0.38], "#f5c542", { ...GOLD, sym: true, emit: 0.45 }),
      rod([-0.3, -0.44, 0.36], [-0.3, -0.56, 0.34], 0.024, "#ffe07a", { ...GOLD, emit: 0.35 }),
      rod([0.3, -0.44, 0.36], [0.3, -0.56, 0.34], 0.024, "#ffe07a", { ...GOLD, emit: 0.35 }),
      // золотые трещины
      rod([-0.44, 0.58, 0.5], [-0.28, 0.4, 0.66], 0.03, "#ffe07a", { ...GOLD, emit: 0.7 }),
      rod([-0.28, 0.4, 0.66], [-0.42, 0.2, 0.68], 0.028, "#ffe07a", { ...GOLD, emit: 0.7 }),
      rod([-0.42, 0.2, 0.68], [-0.34, 0.02, 0.72], 0.024, "#ffe07a", { ...GOLD, emit: 0.65 }),
      rod([0.5, 0.48, 0.44], [0.34, 0.28, 0.68], 0.028, "#ffe07a", { ...GOLD, emit: 0.7 }),
      rod([0.34, 0.28, 0.68], [0.46, 0.08, 0.66], 0.024, "#ffe07a", { ...GOLD, emit: 0.65 }),
      rod([0.08, 0.86, 0.28], [0.22, 0.68, 0.54], 0.026, "#ffe07a", { ...GOLD, emit: 0.7 }),
      rod([0.22, 0.68, 0.54], [0.1, 0.5, 0.7], 0.024, "#ffe07a", { ...GOLD, emit: 0.65 }),
      sp(0.04, [-0.28, 0.4, 0.67], "#fff2b0", { emit: 1.7, metal: 0.4, rough: 0.08, clear: 1 }),
      sp(0.035, [0.34, 0.28, 0.69], "#fff2b0", { emit: 1.7, metal: 0.4, rough: 0.08, clear: 1 }),
      rod([-0.62, 0.34, 0.24], [-0.5, 0.12, 0.44], 0.022, "#b18cff", { emit: 1.1, metal: 0.25, rough: 0.16, clear: 1 }),
      rod([0.62, 0.3, 0.24], [0.52, 0.1, 0.44], 0.02, "#b18cff", { emit: 1.0, metal: 0.25, rough: 0.16, clear: 1 }),
      // нимб за головой
      tor(0.58, 0.042, [0, 0.76, -0.24], "#f5c542", { ...GOLD, rot: [26, 0, 0], emit: 0.5 }),
      tor(0.68, 0.022, [0, 0.76, -0.28], "#ffe07a", { ...GOLD, rot: [26, 0, 0], emit: 0.6, opacity: 0.9 }),
      // парящие самоцветы
      sp(0.075, [0.52, 1.0, 0.14], "#38e8d0", { emit: 1.25, metal: 0.4, rough: 0.07, clear: 1 }),
      sp(0.065, [0, 1.1, 0.08], "#ffe07a", { ...GOLD, emit: 1.05 }),
      sp(0.06, [-0.52, 0.98, 0.14], "#ff5a8a", { emit: 1.25, metal: 0.35, rough: 0.08, clear: 1 }),
      // осколки и искры
      cry(0.13, 2.2, [-0.86, 0.62, 0.22], "#b18cff", { flat: true, metal: 0.3, rough: 0.08, clear: 1, env: 1.7, emit: 0.95, emitColor: "#a78bfa" }),
      cry(0.11, 2.2, [0.86, -0.2, 0.32], "#5ff0e0", { flat: true, metal: 0.3, rough: 0.08, clear: 1, env: 1.7, emit: 0.95, emitColor: "#38e8d0" }),
      ico(0.13, [0.92, 0.56, 0.18], "#2a1638", { flat: true, metal: 0.4, rough: 0.3, clear: 0.8 }),
      ico(0.11, [-0.9, -0.36, 0.24], "#2a1638", { flat: true, metal: 0.4, rough: 0.3, clear: 0.8 }),
      ...stars([[-0.86, 0.98, 0.24, 0.055, "#eafffb", 1.7], [0.9, 0.84, 0.24, 0.05, "#ffe9a8", 1.6], [-0.72, -0.62, 0.32, 0.045, "#eafffb", 1.4], [0.78, -0.72, 0.3, 0.045, "#ffe9a8", 1.4]]),
      tw([0.68, 1.08, 0.24], 0.11, "#fffbe8"),
      tw([-0.66, 0.08, 0.32], 0.07, "#eafffb"),
    ],
  },

  /* ============================================================
     12. frostking — Ледяной дух (340, Эпический)
     Корона из льда, кристаллы, сосульки, снежинка, голубое свечение.
     ============================================================ */
  frostking: {
    yaw: -22,
    parts: [
      // аура
      sp([1.02, 1.0, 0.82], [0, 0.16, -0.36], "#4aa8e8", { opacity: 0.17, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // большая снежинка позади
      snowflake(0.98, "#dff8ff", [0, 0.52, -0.44], { emit: 0.95, emitColor: "#9fe3ff", metal: 0.35, rough: 0.12, clear: 1, env: 1.7, tex: "frost", texScale: 1.4, bump: 0.016 }),
      // кристаллы короны
      cry(0.16, 2.6, [0, 0.86, -0.06], "#eaffff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.45, emitColor: "#9fe3ff", tex: "frost", texScale: 1.3, bump: 0.018 }),
      cry(0.14, 2.3, [-0.34, 0.74, 0.0], "#c8f4ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.4, emitColor: "#9fe3ff", tex: "frost", texScale: 1.4, bump: 0.018 }),
      cry(0.14, 2.3, [0.34, 0.74, 0.0], "#c8f4ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.4, emitColor: "#9fe3ff", tex: "frost", texScale: 1.4, bump: 0.018 }),
      cry(0.12, 2.0, [-0.6, 0.56, -0.08], "#a8e8ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.4, emitColor: "#9fe3ff", tex: "frost", texScale: 1.5, bump: 0.018 }),
      cry(0.12, 2.0, [0.6, 0.56, -0.08], "#a8e8ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.4, emitColor: "#9fe3ff", tex: "frost", texScale: 1.5, bump: 0.018 }),
      cry(0.1, 1.8, [-0.24, 0.54, 0.3], "#dff8ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.45, emitColor: "#bff6ff", tex: "frost", texScale: 1.6, bump: 0.018 }),
      cry(0.1, 1.8, [0.24, 0.54, 0.3], "#dff8ff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.45, emitColor: "#bff6ff", tex: "frost", texScale: 1.6, bump: 0.018 }),
      cry(0.09, 1.7, [0, 0.58, 0.36], "#eaffff", { flat: true, metal: 0.2, rough: 0.05, clear: 1, env: 1.85, emit: 0.5, emitColor: "#c8fbff", tex: "frost", texScale: 1.6, bump: 0.018 }),
      // обод короны
      tor(0.56, 0.085, [0, 0.28, 0], "#d4f2ff", { rot: [90, 0, 0], metal: 0.58, rough: 0.08, clear: 1, env: 1.85, tex: "frost", texScale: 1.6, bump: 0.022, emit: 0.35, emitColor: "#9fe3ff", iro: 0.5, iroIOR: 1.6 }),
      ring(8, 0.6, "xz", [sp(0.072, [0, 0, 0], "#5ff0ff", { emit: 1.35, metal: 0.35, rough: 0.07, clear: 1 })], { start: 0, y: 0.28 }),
      ring(8, 0.6, "xz", [sp(0.055, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 1.15 })], { start: 22.5, y: 0.28 }),
      // голова духа
      sp([0.46, 0.52, 0.44], [0, 0.02, 0.05], "#c8efff", { opacity: 0.8, metal: 0.08, rough: 0.1, clear: 1, env: 1.75, emit: 0.5, emitColor: "#9fe3ff", tex: "frost", texScale: 1.5, bump: 0.018, iro: 0.42, iroIOR: 1.55 }),
      sp([0.34, 0.38, 0.28], [0, 0.04, 0.1], "#eaffff", { opacity: 0.35, emit: 1.05, metal: 0.02, rough: 0.15, clear: 0.8 }),
      sp([0.1, 0.13, 0.06], [0.17, 0.06, 0.44], "#0a2a44", { sym: true, metal: 0.24, rough: 0.1, clear: 1 }),
      sp(0.066, [0.17, 0.06, 0.49], "#9ff8ff", { sym: true, emit: 2.1, metal: 0.12, rough: 0.05, clear: 1 }),
      gl([0.2, 0.11, 0.52], 0.03, { sym: true }),
      tor(0.09, 0.026, [0, -0.1, 0.48], "#1d4e6e", { arc: 150, rot: [0, 0, 200], metal: 0.14, rough: 0.28 }),
      sp([0.08, 0.05, 0.03], [0.33, -0.02, 0.4], "#bfe6ff", { sym: true, opacity: 0.5, rough: 0.5, clear: 0.3, metal: 0 }),
      // ледяные "ручки"
      sp([0.13, 0.17, 0.13], [0.48, -0.08, 0.08], "#bfe9ff", { sym: true, opacity: 0.78, emit: 0.4, emitColor: "#9fe3ff", metal: 0.1, rough: 0.1, clear: 1, env: 1.7, tex: "frost", bump: 0.02 }),
      // тело-хвост
      lathe([[0.02, -0.1], [0.34, -0.3], [0.44, -0.58], [0.3, -0.84], [0.1, -1.02], [0.02, -1.12]], [0, 0, 0], "#7fd4ff", { opacity: 0.64, metal: 0.1, rough: 0.08, clear: 1, env: 1.75, emit: 0.42, emitColor: "#9fe3ff", tex: "frost", texScale: 1.4, bump: 0.02, iro: 0.35 }),
      // сосульки
      cone(0.075, 0.36, [-0.38, 0.02, 0.14], "#c8f4ff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      cone(0.075, 0.36, [0.38, 0.02, 0.14], "#c8f4ff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      cone(0.07, 0.4, [-0.62, -0.02, 0.0], "#b8eeff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      cone(0.07, 0.4, [0.62, -0.02, 0.0], "#b8eeff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      cone(0.06, 0.32, [-0.52, -0.32, 0.14], "#c8f4ff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      cone(0.06, 0.32, [0.52, -0.32, 0.14], "#c8f4ff", { rot: [180, 0, 0], metal: 0.16, rough: 0.06, clear: 1, env: 1.8, emit: 0.35, emitColor: "#bff6ff", tex: "frost", bump: 0.018 }),
      // парящие осколки
      cry(0.09, 2.2, [-0.86, 0.64, 0.16], "#bff0ff", { flat: true, metal: 0.22, rough: 0.06, clear: 1, env: 1.8, emit: 0.8, emitColor: "#9fe3ff", tex: "frost", bump: 0.018 }),
      cry(0.085, 2.2, [0.86, 0.2, 0.2], "#bff0ff", { flat: true, metal: 0.22, rough: 0.06, clear: 1, env: 1.8, emit: 0.8, emitColor: "#9fe3ff", tex: "frost", bump: 0.018 }),
      cry(0.075, 2.0, [-0.72, -0.58, 0.22], "#8fdcff", { flat: true, metal: 0.22, rough: 0.06, clear: 1, env: 1.8, emit: 0.7, emitColor: "#9fe3ff", tex: "frost", bump: 0.018 }),
      cry(0.075, 2.0, [0.68, -0.72, 0.2], "#8fdcff", { flat: true, metal: 0.22, rough: 0.06, clear: 1, env: 1.8, emit: 0.7, emitColor: "#9fe3ff", tex: "frost", bump: 0.018 }),
      // снежинки-точки и искры
      ...stars([[-0.86, 0.94, 0.24, 0.06, "#eaffff", 1.8], [0.9, 0.82, 0.24, 0.05, "#eaffff", 1.7], [-0.76, -0.6, 0.3, 0.045, "#c8fbff", 1.5], [0.8, -0.62, 0.3, 0.045, "#eaffff", 1.5], [0.1, 1.36, 0.12, 0.045, "#eaffff", 1.6], [-0.44, 1.18, 0.16, 0.04, "#c8fbff", 1.5]]),
      sp(0.045, [0.52, 0.96, 0.24], "#ffffff", { emit: 1.6, metal: 0, rough: 0.08, clear: 1 }),
      sp(0.04, [-0.56, 0.86, 0.24], "#ffffff", { emit: 1.6, metal: 0, rough: 0.08, clear: 1 }),
      sp(0.035, [0.66, 0.4, 0.28], "#ffffff", { emit: 1.5, metal: 0, rough: 0.08, clear: 1 }),
      tw([-0.6, 1.12, 0.24], 0.1, "#eaffff"),
      tw([0.7, 0.62, 0.3], 0.075, "#fffbe8"),
    ],
  },

  /* ============================================================
     13. goldbag — Золотой пакетик (450, Легендарный)
     Золотой фольгированный пакет с зеленью и кристаллами, золотой лист, искры.
     ============================================================ */
  goldbag: {
    yaw: -22,
    parts: [
      // задняя панель
      rb(1.16, 1.3, 0.36, 0.16, [0, -0.08, -0.12], "#d9a52c", { ...GOLD, tex: "brushed", texScale: 1.3, bump: 0.02, rough: 0.22 }),
      // зелень из пакета
      ico(0.17, [-0.3, 0.88, 0.08], "#2f9e44", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.18, [0.0, 0.96, 0.04], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.16, [0.3, 0.88, 0.1], "#1f7a36", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.13, [-0.12, 0.78, 0.22], "#59d46a", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.12, [0.2, 0.76, 0.24], "#2f9e44", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      ico(0.11, [-0.44, 0.74, 0.14], "#4fd167", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.5 }),
      sp(0.11, [0.06, 1.02, 0.14], "#7dffb0", { emit: 1.5, metal: 0.2, rough: 0.08, clear: 1 }),
      // изумрудные кристаллы
      cry(0.12, 2.2, [0.4, 1.0, 0.06], "#34d399", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 1.0, emitColor: "#34d399" }),
      cry(0.1, 2.0, [-0.44, 0.98, 0.02], "#5ff0b0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 0.95, emitColor: "#5ff0b0" }),
      // золотой лист сверху
      leaf(0.62, 0.34, [0.16, 1.08, 0.14], "#ffe07a", { ...GOLD, tex: "leaf", texScale: 1.5, bump: 0.035, depth: 0.075, rot: [0, 0, -24], emit: 0.35 }),
      rod([0.08, 0.8, 0.16], [0.2, 1.2, 0.14], 0.024, "#ffe07a", { ...GOLD, emit: 0.4 }),
      // передняя панель
      rb(1.12, 1.24, 0.16, 0.14, [0, -0.08, 0.22], "#f5c542", { ...GOLD, tex: "brushed", texScale: 1.5, bump: 0.02, bevel: 0.06 }),
      // тиснёные полосы
      rb(0.06, 1.0, 0.035, 0.02, [-0.44, -0.08, 0.3], "#ffdf7a", { ...GOLD, emit: 0.2, bevel: 0.02, rot: [0, 0, 3] }),
      rb(0.06, 1.0, 0.035, 0.02, [0.44, -0.08, 0.3], "#ffdf7a", { ...GOLD, emit: 0.2, bevel: 0.02, rot: [0, 0, -3] }),
      rb(0.05, 0.9, 0.03, 0.02, [-0.3, -0.06, 0.3], "#e0a92e", { ...GOLD, rough: 0.26, bevel: 0.02, rot: [0, 0, 2] }),
      rb(0.05, 0.9, 0.03, 0.02, [0.3, -0.06, 0.3], "#e0a92e", { ...GOLD, rough: 0.26, bevel: 0.02, rot: [0, 0, -2] }),
      // загнутый верх с зигзагом
      rb(1.2, 0.26, 0.38, 0.08, [0, 0.62, 0.02], "#ffd76a", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.02, bevel: 0.05 }),
      row(7, 0.16, 0, 0, [cone(0.065, 0.15, [-0.48, 0.8, 0.04], "#ffe07a", { ...GOLD, emit: 0.3, rot: [0, 0, 0] })], {}),
      // медальон с золотым листом
      tor(0.35, 0.048, [0, -0.1, 0.31], "#ffe07a", { ...GOLD, emit: 0.45 }),
      sp([0.3, 0.37, 0.07], [0, -0.1, 0.31], "#0d5c3a", { metal: 0.38, rough: 0.22, clear: 0.95, tex: "grain", texScale: 2.2, bump: 0.018, emit: 0.14, emitColor: "#1fbf7a" }),
      leaf(0.46, 0.28, [0.02, -0.22, 0.39], "#ffe07a", { ...GOLD, tex: "leaf", texScale: 1.8, bump: 0.035, depth: 0.06, rot: [0, 0, 8], emit: 0.45 }),
      rod([0, -0.36, 0.41], [0, -0.5, 0.39], 0.028, "#ffe07a", { ...GOLD, emit: 0.5 }),
      gem(0.095, 0.15, [0, -0.36, 0.44], "#2fe6a0", { flat: true, metal: 0.35, rough: 0.06, clear: 1, emit: 1.25, emitColor: "#34d399" }),
      sp(0.055, [0.26, 0.02, 0.38], "#ffe07a", { ...GOLD, emit: 0.8 }),
      sp(0.055, [-0.26, 0.02, 0.38], "#ffe07a", { ...GOLD, emit: 0.8 }),
      sp(0.05, [0, 0.2, 0.38], "#ffe07a", { ...GOLD, emit: 0.85 }),
      // нижний обод
      rb(1.16, 0.17, 0.5, 0.06, [0, -0.74, 0], "#e0a92e", { ...GOLD, tex: "brushed", texScale: 1.6, bump: 0.02, bevel: 0.04 }),
      ring(5, 0.5, "xz", [sp(0.05, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 0.7 })], { start: 0, y: -0.74 }),
      // зелень и кристаллы у основания
      ico(0.13, [-0.64, -0.72, 0.2], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.06, rough: 0.46, clear: 0.55 }),
      leaf(0.44, 0.22, [0.58, -0.76, 0.26], "#59d46a", { ...ORGANIC, depth: 0.045, rot: [0, 0, -44], tex: "leaf", texScale: 1.5 }),
      cry(0.1, 2.0, [0.74, -0.6, 0.18], "#34d399", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 0.9, emitColor: "#34d399" }),
      cry(0.085, 1.8, [-0.76, -0.5, 0.16], "#5ff0b0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 0.85, emitColor: "#5ff0b0" }),
      // золотые искры и звёзды
      tw([0.72, 1.1, 0.2], 0.13, "#fff2b0"),
      tw([-0.76, 0.92, 0.24], 0.1, "#fff2b0"),
      tw([0.86, -0.2, 0.32], 0.09, "#ffe07a"),
      tw([-0.86, 0.24, 0.3], 0.08, "#fff2b0"),
      ...stars([[-0.9, 0.64, 0.26, 0.06, "#fffbe0", 1.8], [0.92, 0.64, 0.28, 0.055, "#fff2b0", 1.7], [-0.82, -0.62, 0.3, 0.05, "#ffe9a8", 1.5], [0.84, 0.34, 0.3, 0.045, "#eaffb0", 1.5], [0.12, 1.42, 0.12, 0.05, "#fffbe0", 1.7], [-0.46, 1.2, 0.16, 0.045, "#fff2b0", 1.5]]),
      gl([0.62, 0.72, 0.34], 0.045),
      gl([-0.6, -0.32, 0.32], 0.04),
    ],
  },

  /* ============================================================
     14. ufo — Летающая тарелка (480, Легендарный)
     Ретро-НЛО: металлический диск, стеклянный купол с зелёным пришельцем, огни по кругу, луч.
     ============================================================ */
  ufo: {
    yaw: -20,
    parts: [
      // луч
      cy(0.26, 0.78, 1.05, [0, -0.66, 0], "#9dffd0", { opacity: 0.17, emit: 0.6, metal: 0, rough: 0.3, clear: 0.15, depthWrite: false, grain: false, bump: 0 }),
      cy(0.12, 0.4, 0.95, [0, -0.64, 0], "#e0ffe8", { opacity: 0.13, emit: 0.9, metal: 0, rough: 0.3, clear: 0.1, depthWrite: false, grain: false, bump: 0 }),
      // нижняя часть тарелки
      lathe([[0.02, 0.16], [0.38, 0.14], [0.78, 0.08], [1.06, 0.0], [1.16, -0.08], [1.02, -0.2], [0.7, -0.26], [0.3, -0.28], [0.02, -0.28]], [0, 0.12, 0], "#dfe7ee", { ...CHROME, tex: "brushed", texScale: 1.8, bump: 0.012, rough: 0.08, env: 1.85, seg: 48 }),
      tor(0.98, 0.075, [0, 0.08, 0], "#c9d3dc", { rot: [90, 0, 0], ...SILVER, tex: "brushed", texScale: 2, bump: 0.012 }),
      tor(0.72, 0.048, [0, 0.24, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      tor(0.46, 0.04, [0, 0.35, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      // огни по кругу
      ring(5, 1.02, "xz", [sp(0.08, [0, 0, 0], "#5ff6ff", { emit: 2.0, metal: 0.15, rough: 0.07, clear: 1 })], { start: 0, y: 0.13 }),
      ring(5, 1.02, "xz", [sp(0.08, [0, 0, 0], "#ff5aa8", { emit: 2.0, metal: 0.15, rough: 0.07, clear: 1 })], { start: 36, y: 0.13 }),
      ring(10, 1.02, "xz", [sp(0.045, [0, 0, 0], "#fff2b0", { emit: 2.2, metal: 0.2, rough: 0.06, clear: 1 })], { start: 18, y: 0.13 }),
      // купол
      sp([0.6, 0.64, 0.6], [0, 0.5, 0], "#c8f7ff", { opacity: 0.34, metal: 0.02, rough: 0.04, clear: 1, env: 1.95, emit: 0.14, emitColor: "#bff6ff", grain: false, bump: 0 }),
      tor(0.58, 0.045, [0, 0.34, 0], "#bff4ff", { rot: [90, 0, 0], metal: 0.3, rough: 0.1, clear: 1, env: 1.8, emit: 0.35, emitColor: "#9fe3ff" }),
      gl([0.36, 0.88, 0.34], 0.075, { emit: 1.3 }),
      gl([-0.3, 0.96, 0.36], 0.05, { emit: 1.1 }),
      // пришелец
      sp([0.26, 0.28, 0.24], [0, 0.64, 0.02], "#7fe36a", { metal: 0.08, rough: 0.17, clear: 1, emit: 0.14, emitColor: "#b6ff9e", tex: "grain", texScale: 2, bump: 0.014 }),
      sp([0.085, 0.13, 0.05], [0.11, 0.67, 0.23], "#0a0d12", { sym: true, metal: 0.26, rough: 0.08, clear: 1 }),
      gl([0.13, 0.72, 0.27], 0.03, { sym: true }),
      cap(0.14, 0.22, [0, 0.38, 0], "#6fd45e", { metal: 0.06, rough: 0.24, clear: 0.85, tex: "grain", bump: 0.014 }),
      sp([0.065, 0.11, 0.065], [0.21, 0.4, 0.12], "#7fe36a", { sym: true, rot: [0, 0, -28], metal: 0.06, rough: 0.24, clear: 0.85 }),
      rod([0.1, 0.88, 0], [0.19, 1.06, -0.02], 0.018, "#8fe36a", { sym: true, metal: 0.06, rough: 0.3 }),
      sp(0.045, [0.2, 1.08, -0.02], "#ff5a7a", { sym: true, emit: 1.7, metal: 0.2, rough: 0.08, clear: 1 }),
      // антенна-тарелка
      rod([0, 0.96, -0.24], [0, 1.2, -0.3], 0.026, "#cfd8e0", { ...CHROME, tex: "brushed", texScale: 2.4, bump: 0.008 }),
      tor(0.2, 0.045, [0, 1.26, -0.32], "#f5c542", { ...GOLD, rot: [72, 0, 0], emit: 0.4 }),
      sp(0.06, [0, 1.3, -0.32], "#ff5a7a", { emit: 1.7, metal: 0.25, rough: 0.08, clear: 1 }),
      // боковые стабилизаторы
      rb(0.38, 0.12, 0.34, 0.05, [0.92, 0.26, 0], "#cfd8e0", { sym: true, ...CHROME, tex: "brushed", texScale: 2.2, bump: 0.01, emit: 0.1 }),
      // мотыльки в луче
      sp(0.05, [0.24, -0.56, 0.16], "#d8ffe8", { emit: 1.5, metal: 0, rough: 0.1, clear: 1 }),
      sp(0.04, [-0.3, -0.82, 0.1], "#d8ffe8", { emit: 1.4, metal: 0, rough: 0.1, clear: 1 }),
      sp(0.035, [0.1, -1.04, 0.06], "#d8ffe8", { emit: 1.3, metal: 0, rough: 0.1, clear: 1 }),
      // искры и звёзды
      tw([0.86, 0.94, 0.26], 0.12, "#eaffff"),
      tw([-0.88, 0.72, 0.26], 0.09, "#fffbe8"),
      tw([-0.72, -0.48, 0.32], 0.08, "#d8ffe8"),
      ...stars([[-0.92, 0.36, 0.3, 0.055, "#eaffff", 1.7], [0.92, 0.44, 0.28, 0.05, "#fffbe0", 1.6], [0.78, -0.68, 0.3, 0.045, "#eaffff", 1.4], [0.12, 1.44, 0.16, 0.045, "#fffbe0", 1.6]]),
    ],
  },

  /* ============================================================
     15. dragonegg — Драконье яйцо (520, Легендарный)
     Яйцо в чешуе, светящиеся оранжевые трещины, рожки/шипы, гнездо, угли.
     ============================================================ */
  dragonegg: {
    yaw: -20,
    parts: [
      // аура
      sp([1.0, 0.98, 0.8], [0, 0.12, -0.36], "#ff7a2a", { opacity: 0.17, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // гнездо
      tor(0.84, 0.11, [0, -0.66, 0], "#7a4a22", { ...WOOD, tex: "wood", texScale: 1.4, bump: 0.06, rot: [90, 0, 0], rough: 0.62 }),
      tor(0.72, 0.08, [0, -0.56, 0], "#a86a32", { ...WOOD, tex: "wood", texScale: 1.6, bump: 0.055, rot: [90, 0, 0], rough: 0.58 }),
      tor(0.9, 0.065, [0, -0.72, 0], "#5e3a1a", { ...WOOD, tex: "wood", texScale: 1.8, bump: 0.055, rot: [90, 0, 0], rough: 0.66 }),
      rod([-0.86, -0.7, 0.14], [-1.06, -0.62, 0.22], 0.045, "#8a5a2a", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      rod([0.84, -0.72, 0.12], [1.06, -0.66, 0.2], 0.042, "#a86a32", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      rod([-0.78, -0.62, -0.18], [-1.0, -0.52, -0.26], 0.04, "#6b4a2a", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      rod([0.8, -0.6, -0.16], [1.0, -0.5, -0.24], 0.038, "#8a5a2a", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      rod([-0.5, -0.78, 0.38], [-0.66, -0.7, 0.52], 0.035, "#a86a32", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      rod([0.48, -0.78, 0.4], [0.64, -0.72, 0.52], 0.035, "#8a5a2a", { ...WOOD, tex: "wood", texScale: 2, bump: 0.04 }),
      leaf(0.5, 0.24, [-0.8, -0.6, 0.3], "#3f7a3a", { ...ORGANIC, depth: 0.045, rot: [0, 0, 62], tex: "leaf", texScale: 1.5, rough: 0.5 }),
      leaf(0.44, 0.22, [0.84, -0.62, 0.26], "#4a8a40", { ...ORGANIC, depth: 0.045, rot: [0, 0, -58], tex: "leaf", texScale: 1.5, rough: 0.5 }),
      // свечение под яйцом
      sp([0.62, 0.2, 0.52], [0, -0.56, 0], "#ff8a2a", { opacity: 0.34, emit: 1.15, metal: 0, rough: 0.35, clear: 0.2 }),
      // яйцо в чешуе
      sp([0.64, 0.86, 0.64], [0, 0.16, 0], "#5a3428", { metal: 0.34, rough: 0.3, clear: 0.8, env: 1.35, tex: "scales", texScale: 1.55, bump: 0.085, iro: 0.25, iroIOR: 1.5, emit: 0.08, emitColor: "#ff7a2a" }),
      sp([0.56, 0.74, 0.56], [0, 0.2, 0.04], "#63392b", { metal: 0.32, rough: 0.32, clear: 0.7, env: 1.3, tex: "scales", texScale: 1.75, bump: 0.075, iro: 0.22, emit: 0.06, emitColor: "#ff7a2a" }),
      // золотые обручи и заклёпки
      tor(0.6, 0.05, [0, 0.1, 0], "#e8b23c", { ...GOLD, rot: [90, 0, 0], emit: 0.3 }),
      ring(8, 0.57, "xz", [sp(0.058, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 0.65 })], { start: 0, y: 0.34 }),
      ring(8, 0.61, "xz", [sp(0.05, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 0.55 })], { start: 22.5, y: -0.14 }),
      // светящиеся трещины
      rod([-0.34, 0.62, 0.42], [-0.16, 0.32, 0.64], 0.038, "#ffb347", { sym: false, metal: 0.3, rough: 0.14, clear: 1, emit: 2.1, emitColor: "#ff9a2a", tex: "grain", bump: 0.015 }),
      rod([-0.16, 0.32, 0.64], [-0.28, 0.06, 0.64], 0.034, "#ffb347", { metal: 0.3, rough: 0.14, clear: 1, emit: 2.1, emitColor: "#ff9a2a" }),
      rod([-0.28, 0.06, 0.64], [-0.1, -0.22, 0.58], 0.03, "#ffb347", { metal: 0.3, rough: 0.14, clear: 1, emit: 2.0, emitColor: "#ff9a2a" }),
      rod([-0.16, 0.32, 0.64], [0.12, 0.46, 0.62], 0.03, "#ffc45a", { metal: 0.3, rough: 0.14, clear: 1, emit: 2.0, emitColor: "#ffb347" }),
      rod([0.42, 0.48, 0.4], [0.26, 0.24, 0.62], 0.034, "#ffb347", { metal: 0.3, rough: 0.14, clear: 1, emit: 2.1, emitColor: "#ff9a2a" }),
      rod([0.26, 0.24, 0.62], [0.4, 0.0, 0.54], 0.03, "#ffb347", { metal: 0.3, rough: 0.14, clear: 1, emit: 2.0, emitColor: "#ff9a2a" }),
      rod([0.26, 0.24, 0.62], [0.12, 0.06, 0.66], 0.026, "#ffc45a", { emit: 1.9, emitColor: "#ffb347", metal: 0.3, rough: 0.14, clear: 1 }),
      sp(0.07, [-0.16, 0.32, 0.66], "#ffe08a", { emit: 2.4, metal: 0.2, rough: 0.06, clear: 1 }),
      sp(0.06, [0.26, 0.24, 0.64], "#ffe08a", { emit: 2.4, metal: 0.2, rough: 0.06, clear: 1 }),
      sp(0.055, [-0.28, 0.06, 0.65], "#ffe08a", { emit: 2.3, metal: 0.2, rough: 0.06, clear: 1 }),
      sp([0.13, 0.18, 0.06], [0.0, 0.54, 0.55], "#ffcf6a", { opacity: 0.55, emit: 1.9, metal: 0.1, rough: 0.2, clear: 0.5 }),
      // рожки и шипы
      cone(0.095, 0.36, [0, 0.98, 0.02], "#e8c9a0", { metal: 0.16, rough: 0.34, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      sp(0.055, [0, 1.16, 0.02], "#ffb347", { emit: 2.0, metal: 0.2, rough: 0.08, clear: 1 }),
      cone(0.085, 0.3, [0.28, 0.9, 0.06], "#e8c9a0", { sym: true, rot: [0, 0, -18], metal: 0.16, rough: 0.34, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      sp(0.05, [0.34, 1.06, 0.06], "#ffb347", { sym: true, emit: 2.0, metal: 0.2, rough: 0.08, clear: 1 }),
      cone(0.075, 0.26, [0.5, 0.74, 0.08], "#e8c9a0", { sym: true, rot: [0, 0, -36], metal: 0.16, rough: 0.34, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      sp(0.045, [0.58, 0.86, 0.08], "#ffb347", { sym: true, emit: 1.9, metal: 0.2, rough: 0.08, clear: 1 }),
      cone(0.08, 0.28, [0.06, 0.82, -0.5], "#e8c9a0", { rot: [-24, 0, 0], metal: 0.16, rough: 0.34, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      cone(0.07, 0.24, [-0.26, 0.7, -0.46], "#e8c9a0", { rot: [-24, 0, 18], metal: 0.16, rough: 0.34, clear: 0.7, tex: "grain", texScale: 2, bump: 0.03 }),
      // золотые кольца на рожках
      tor(0.09, 0.026, [0.2, 0.9, 0.04], "#f5c542", { ...GOLD, sym: true, rot: [0, 0, -18], emit: 0.4 }),
      // угольки и искры
      sp(0.05, [0.7, 0.62, 0.32], "#ffb347", { emit: 2.0, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.04, [-0.74, 0.5, 0.3], "#ffc45a", { emit: 1.9, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.035, [-0.6, 0.98, 0.26], "#ffb347", { emit: 1.9, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.035, [0.82, 0.24, 0.28], "#ffc45a", { emit: 1.9, metal: 0.15, rough: 0.08, clear: 1 }),
      tw([0.78, 0.94, 0.24], 0.13, "#fff0c0"),
      tw([-0.82, 0.76, 0.26], 0.1, "#ffe0a8"),
      tw([0.2, 1.34, 0.12], 0.09, "#fff2c8"),
      ...stars([[-0.9, 0.36, 0.3, 0.055, "#fffbe0", 1.7], [0.92, 0.56, 0.28, 0.05, "#ffe9b0", 1.6], [-0.72, -0.34, 0.34, 0.045, "#ffcf6a", 1.5], [0.7, -0.44, 0.34, 0.045, "#fffbe0", 1.4], [-0.5, 1.18, 0.18, 0.045, "#ffcf6a", 1.5]]),
    ],
  },

  /* ============================================================
     16. kraken — Кракен (580, Легендарный)
     Голова с светящимися глазами и изогнутые щупальца с присосками; глубоководный фиолет/бирюза.
     ============================================================ */
  kraken: {
    yaw: -20,
    parts: [
      // аура
      sp([1.05, 1.0, 0.82], [0, 0.05, -0.4], "#3a1f7a", { opacity: 0.2, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // мантия/голова
      sp([0.62, 0.68, 0.6], [0, 0.36, 0], "#5a2f8f", { metal: 0.32, rough: 0.22, clear: 1, env: 1.42, tex: "scales", texScale: 1.9, bump: 0.065, iro: 0.38, iroIOR: 1.55 }),
      sp([0.5, 0.32, 0.44], [0, 0.76, -0.06], "#4a2578", { metal: 0.32, rough: 0.24, clear: 1, env: 1.35, tex: "scales", texScale: 2.1, bump: 0.06, iro: 0.35 }),
      // плавники-гребень
      petal(0.56, 0.3, [0, 0.92, -0.12], "#7a3fb0", { depth: 0.08, rot: [34, 0, 0], metal: 0.2, rough: 0.3, clear: 0.8, tex: "water", bump: 0.03, emit: 0.18, emitColor: "#b18cff", sym: true }),
      petal(0.46, 0.26, [0.34, 0.84, -0.08], "#8a4fc0", { depth: 0.07, rot: [26, 0, -40], metal: 0.2, rough: 0.3, clear: 0.8, tex: "water", bump: 0.03, sym: true }),
      leaf(0.5, 0.28, [0.58, 0.56, -0.04], "#3a9a8a", { ...ORGANIC, depth: 0.06, rot: [0, 0, -56], tex: "leaf", texScale: 1.6, bump: 0.04, sym: true, emit: 0.15 }),
      // глаза
      sp([0.15, 0.16, 0.1], [0.25, 0.42, 0.52], "#ffd45e", { sym: true, emit: 1.55, emitColor: "#ffb347", metal: 0.3, rough: 0.08, clear: 1 }),
      sp([0.14, 0.15, 0.1], [0.25, 0.42, 0.5], "#ffb347", { sym: true, opacity: 0.4, emit: 1.3, metal: 0, rough: 0.25, clear: 0.3 }),
      sp([0.032, 0.105, 0.03], [0.25, 0.42, 0.62], "#1a0f08", { sym: true, metal: 0.25, rough: 0.08, clear: 0.9 }),
      tor(0.17, 0.032, [0.25, 0.42, 0.58], "#f5c542", { ...GOLD, sym: true, emit: 0.5 }),
      gl([0.29, 0.47, 0.65], 0.032, { sym: true }),
      rb(0.34, 0.09, 0.08, 0.04, [0.27, 0.62, 0.56], "#2a1444", { sym: true, rot: [0, 0, -18], metal: 0.25, rough: 0.3, clear: 0.7 }),
      // клюв и щупальца у рта
      cone(0.12, 0.24, [0, 0.2, 0.58], "#1a1024", { rot: [76, 0, 0], metal: 0.25, rough: 0.28, clear: 0.8, tex: "grain", bump: 0.02 }),
      sp(0.09, [0.14, 0.12, 0.58], "#7a3fb0", { sym: true, metal: 0.25, rough: 0.26, clear: 0.9, tex: "scales", texScale: 3, bump: 0.05 }),
      // биолюминесцентные пятна
      sp(0.055, [0.5, 0.32, 0.28], "#5ff0e0", { sym: true, emit: 1.6, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.045, [0.56, 0.14, 0.06], "#5ff0e0", { sym: true, emit: 1.5, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.045, [0.1, 0.9, 0.06], "#5ff0e0", { emit: 1.5, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.04, [-0.26, 0.88, 0.08], "#5ff0e0", { emit: 1.4, metal: 0.15, rough: 0.08, clear: 1 }),
      // щупальца: большие передние
      ...tentacle(curve([-0.42, 0.1, 0.2], [-0.8, 0.12, 0.32], [-1.08, 0.42, 0.34], [-1.02, 0.76, 0.24]), 0.17, 0.055, "#6a35a8", { emit: 0.22, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.35 }),
      ...tentacle(curve([0.42, 0.1, 0.2], [0.8, 0.12, 0.32], [1.08, 0.42, 0.34], [1.02, 0.76, 0.24]), 0.17, 0.055, "#6a35a8", { emit: 0.22, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.35 }),
      // средние нижние
      ...tentacle(curve([-0.3, -0.16, 0.25], [-0.66, -0.36, 0.4], [-0.9, -0.66, 0.42], [-0.82, -0.98, 0.32]), 0.16, 0.05, "#7a3fb0", { emit: 0.22, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.35 }),
      ...tentacle(curve([0.3, -0.16, 0.25], [0.66, -0.36, 0.4], [0.9, -0.66, 0.42], [0.82, -0.98, 0.32]), 0.16, 0.05, "#7a3fb0", { emit: 0.22, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.35 }),
      // передние-малые
      ...tentacle(curve([-0.12, -0.2, 0.34], [-0.28, -0.5, 0.5], [-0.16, -0.8, 0.55], [-0.26, -1.05, 0.46]), 0.15, 0.045, "#3fb0a0", { emit: 0.25, emitColor: "#5ff0e0", suckColor: "#ffe9f4", suckEmit: 0.35 }),
      ...tentacle(curve([0.12, -0.2, 0.34], [0.28, -0.5, 0.5], [0.16, -0.8, 0.55], [0.26, -1.05, 0.46]), 0.15, 0.045, "#3fb0a0", { emit: 0.25, emitColor: "#5ff0e0", suckColor: "#ffe9f4", suckEmit: 0.35 }),
      ...tentacle(curve([0, -0.26, 0.15], [0.08, -0.55, 0.2], [-0.1, -0.85, 0.22], [0.04, -1.1, 0.2]), 0.16, 0.045, "#8a4fc0", { emit: 0.22, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.35 }),
      // задние
      ...tentacle(curve([-0.5, 0.2, -0.15], [-0.9, 0.3, -0.25], [-1.1, 0.55, -0.2], [-1.02, 0.84, -0.12]), 0.12, 0.04, "#4a2578", { emit: 0.2, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.3 }),
      ...tentacle(curve([0.5, 0.2, -0.15], [0.9, 0.3, -0.25], [1.1, 0.55, -0.2], [1.02, 0.84, -0.12]), 0.12, 0.04, "#4a2578", { emit: 0.2, emitColor: "#8b5cf6", suckColor: "#ffd0e8", suckEmit: 0.3 }),
      // светящиеся кончики
      sp(0.07, [-1.03, 0.78, 0.24], "#9dffd8", { emit: 1.9, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.07, [1.03, 0.78, 0.24], "#9dffd8", { emit: 1.9, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.06, [-0.83, -1.0, 0.32], "#9dffd8", { emit: 1.8, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.06, [0.83, -1.0, 0.32], "#9dffd8", { emit: 1.8, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.055, [-0.27, -1.07, 0.46], "#c8fbff", { emit: 1.8, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.055, [0.27, -1.07, 0.46], "#c8fbff", { emit: 1.8, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.055, [0.04, -1.12, 0.2], "#d8e8ff", { emit: 1.8, metal: 0.15, rough: 0.08, clear: 1 }),
      // водоворот и пузырьки
      tor(0.96, 0.045, [0, -0.74, 0], "#5ff0e0", { rot: [90, 0, 0], opacity: 0.5, emit: 0.9, metal: 0.2, rough: 0.25, clear: 0.5, grain: false, bump: 0 }),
      tor(1.1, 0.03, [0, -0.82, 0], "#8b5cf6", { rot: [90, 0, 0], opacity: 0.36, emit: 0.8, metal: 0.2, rough: 0.25, clear: 0.5, grain: false, bump: 0 }),
      sp(0.09, [0.92, 0.66, 0.2], "#dff8ff", { opacity: 0.45, emit: 0.35, rough: 0.06, metal: 0.02 }),
      sp(0.065, [-0.94, 0.42, 0.22], "#e8fbff", { opacity: 0.45, emit: 0.3, rough: 0.06, metal: 0.02 }),
      sp(0.075, [0.64, -0.34, 0.32], "#dff8ff", { opacity: 0.42, emit: 0.3, rough: 0.06, metal: 0.02 }),
      sp(0.06, [-0.84, -0.44, 0.3], "#e8fbff", { opacity: 0.4, emit: 0.3, rough: 0.06, metal: 0.02 }),
      ...stars([[-0.94, 0.94, 0.24, 0.06, "#eafffb", 1.7], [0.94, 0.96, 0.24, 0.055, "#ffe9a8", 1.7], [0.72, -0.6, 0.34, 0.05, "#eafffb", 1.5], [-0.74, -0.68, 0.32, 0.045, "#c8fbff", 1.4], [0.1, 1.24, 0.14, 0.045, "#fffbe0", 1.5]]),
      tw([0.84, 1.04, 0.26], 0.11, "#eafffb"),
      tw([-0.86, 1.02, 0.26], 0.085, "#ffe9a8"),
    ],
  },

  /* ============================================================
     17. genie — Джинн (650, Легендарный)
     Золотая лампа + дымчатый джинн, изумруд и золото, свечение, шар в руке.
     ============================================================ */
  genie: {
    yaw: -20,
    parts: [
      // сияние позади
      sp([1.06, 1.02, 0.84], [0, 0.44, -0.44], "#ffd45e", { opacity: 0.16, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      ring(10, 0.72, "xy", [petal(0.52, 0.16, [0, 0, 0], "#ffd45e", { ...GOLD, depth: 0.05, rot: [0, 0, 0], emit: 0.55, opacity: 0.8 })], { start: 18, z: -0.42, pos: [0, 0.48, 0] }),
      // лампа
      lathe([[0.02, -0.9], [0.24, -0.92], [0.52, -0.82], [0.66, -0.62], [0.58, -0.42], [0.34, -0.3], [0.24, -0.2], [0.2, -0.1], [0.24, -0.06]], [0, 0, 0], "#f5c542", { ...GOLD, tex: "brushed", texScale: 1.8, bump: 0.016, rough: 0.17, seg: 48 }),
      sp([0.56, 0.1, 0.44], [0, -0.94, 0], "#e2a52f", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.016 }),
      tor(0.5, 0.06, [0, -0.88, 0], "#ffe07a", { ...GOLD, rot: [90, 0, 0], emit: 0.4 }),
      sp(0.13, [0, -0.02, 0], "#ffe07a", { ...GOLD, emit: 0.3 }),
      sp(0.08, [0, 0.09, 0], "#fff2b0", { ...GOLD, emit: 0.7 }),
      // носик
      rod([0.5, -0.62, 0], [0.76, -0.58, 0], 0.095, "#f5c542", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.014 }),
      rod([0.76, -0.58, 0], [0.96, -0.43, 0], 0.078, "#f5c542", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.014 }),
      rod([0.96, -0.43, 0], [1.03, -0.26, 0], 0.062, "#ffe07a", { ...GOLD, emit: 0.25 }),
      tor(0.075, 0.026, [1.04, -0.25, 0], "#ffe07a", { ...GOLD, rot: [58, 0, 0], emit: 0.5 }),
      // ручка
      tor(0.27, 0.06, [-0.66, -0.56, 0], "#e8b23c", { ...GOLD, arc: 210, rot: [0, 0, 120], emit: 0.25, tex: "brushed", texScale: 2 }),
      tor(0.11, 0.035, [-0.83, -0.5, 0], "#ffe07a", { ...GOLD, emit: 0.4 }),
      // изумруды на лампе
      tor(0.115, 0.03, [0, -0.54, 0.6], "#ffe07a", { ...GOLD, emit: 0.5 }),
      sp(0.09, [0, -0.54, 0.57], "#22c55e", { emit: 1.05, metal: 0.38, rough: 0.06, clear: 1, tex: "grain", bump: 0.01 }),
      sp(0.06, [0.42, -0.66, 0.36], "#34d399", { emit: 0.9, metal: 0.35, rough: 0.07, clear: 1 }),
      sp(0.06, [-0.42, -0.66, 0.36], "#34d399", { emit: 0.9, metal: 0.35, rough: 0.07, clear: 1 }),
      tor(0.34, 0.022, [0, -0.44, 0], "#ffe07a", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      // дым-хвост из лампы
      ...tentacle(curve([0.03, -0.14, 0.02], [0.2, -0.02, 0.08], [0.12, 0.12, 0.06], [0.02, 0.22, 0.04]), 0.22, 0.34, "#8b6cff", { suckers: false, emit: 0.5, emitColor: "#8b6cff", opacity: 0.55, metal: 0.05, rough: 0.3, clear: 0.5, tex: "water", texScale: 2.2, bump: 0.025, depthWrite: false }),
      // торс джинна
      lathe([[0.03, -0.08], [0.26, 0.02], [0.42, 0.16], [0.44, 0.3], [0.36, 0.4]], [0, 0.08, 0], "#7c5cff", { opacity: 0.66, metal: 0.06, rough: 0.26, clear: 0.6, env: 1.35, emit: 0.48, emitColor: "#8b6cff", tex: "water", texScale: 1.6, bump: 0.025, seg: 44 }),
      sp([0.42, 0.24, 0.34], [0, 0.32, 0.02], "#8b6cff", { opacity: 0.5, emit: 0.5, metal: 0.04, rough: 0.3, clear: 0.4, tex: "water", bump: 0.025 }),
      // голова
      sp([0.32, 0.35, 0.31], [0, 0.68, 0.02], "#8d6bff", { metal: 0.12, rough: 0.22, clear: 0.9, env: 1.3, emit: 0.42, emitColor: "#a78bfa", tex: "grain", texScale: 1.8, bump: 0.012 }),
      sp([0.075, 0.09, 0.05], [0.12, 0.72, 0.3], "#fff2c8", { sym: true, emit: 1.4, metal: 0.1, rough: 0.08, clear: 1 }),
      sp([0.033, 0.047, 0.026], [0.12, 0.72, 0.35], "#1a1230", { sym: true, metal: 0.22, rough: 0.1, clear: 0.9 }),
      gl([0.145, 0.76, 0.36], 0.026, { sym: true }),
      rb(0.17, 0.05, 0.045, 0.02, [0.13, 0.84, 0.3], "#3a2a6a", { sym: true, rot: [0, 0, -12], metal: 0.15, rough: 0.4 }),
      sp(0.05, [0, 0.66, 0.35], "#6d4fe0", { metal: 0.1, rough: 0.25, clear: 0.8 }),
      tor(0.1, 0.026, [0, 0.57, 0.32], "#2a1a4a", { arc: 150, rot: [0, 0, 200], metal: 0.12, rough: 0.3 }),
      sp([0.075, 0.045, 0.035], [0.22, 0.62, 0.28], "#ff9fd0", { sym: true, opacity: 0.5, rough: 0.55, clear: 0.2, metal: 0 }),
      // борода-дым
      drop(0.12, 0.4, [0, 0.42, 0.22], "#dbe6ff", { opacity: 0.58, emit: 0.55, metal: 0.04, rough: 0.3, clear: 0.4, tex: "water", texScale: 2, bump: 0.02, grain: false }),
      drop(0.085, 0.3, [0.13, 0.46, 0.2], "#dbe6ff", { sym: true, opacity: 0.52, emit: 0.5, metal: 0.04, rough: 0.3, clear: 0.4, grain: false, bump: 0 }),
      // тюрбан, изумруд, перо
      sp([0.36, 0.2, 0.34], [0, 0.96, 0.0], "#f2c552", { ...GOLD, rough: 0.26, tex: "brushed", texScale: 1.8, bump: 0.016 }),
      tor(0.31, 0.065, [0, 0.86, 0], "#ffe07a", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      tor(0.14, 0.04, [0, 0.96, 0.34], "#ffe07a", { ...GOLD, emit: 0.5 }),
      gem(0.105, 0.17, [0, 0.96, 0.4], "#22c55e", { flat: true, metal: 0.36, rough: 0.06, clear: 1, emit: 1.2, emitColor: "#34d399" }),
      sp(0.07, [0.2, 1.06, 0.2], "#34d399", { emit: 1.2, metal: 0.35, rough: 0.07, clear: 1 }),
      leaf(0.5, 0.22, [0.14, 1.1, 0.1], "#fff3c8", { ...GOLD, depth: 0.06, rot: [0, 0, -16], emit: 0.35, tex: "leaf", texScale: 1.8, bump: 0.03 }),
      rod([0.08, 0.98, 0.14], [0.16, 1.28, 0.1], 0.022, "#ffe07a", { ...GOLD, emit: 0.40 }),
      // воротник с изумрудом
      tor(0.29, 0.055, [0, 0.44, 0.02], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.4 }),
      sp(0.065, [0, 0.44, 0.28], "#34d399", { emit: 1.1, metal: 0.36, rough: 0.06, clear: 1 }),
      // правая рука с изумрудным шаром
      ...tentacle(curve([0.38, 0.34, 0.08], [0.58, 0.4, 0.14], [0.7, 0.54, 0.18], [0.76, 0.68, 0.2]), 0.12, 0.085, "#8d6bff", { suckers: false, emit: 0.45, emitColor: "#a78bfa", opacity: 0.86, metal: 0.1, rough: 0.24, clear: 0.7, tex: "water", texScale: 2.2, bump: 0.02 }),
      sp(0.14, [0.78, 0.68, 0.2], "#a78bfa", { opacity: 0.88, emit: 0.5, emitColor: "#a78bfa", metal: 0.1, rough: 0.22, clear: 0.8 }),
      sp(0.17, [0.78, 0.94, 0.24], "#34e6a0", { emit: 1.55, emitColor: "#34e6a0", metal: 0.3, rough: 0.06, clear: 1, tex: "grain", bump: 0.012 }),
      sp(0.27, [0.78, 0.94, 0.24], "#7dffc0", { opacity: 0.24, emit: 0.95, metal: 0, rough: 0.3, clear: 0.2 }),
      tor(0.22, 0.035, [0.78, 0.94, 0.24], "#ffe07a", { ...GOLD, rot: [70, 0, 20], emit: 0.9 }),
      // левая рука (приветственный жест)
      ...tentacle(curve([-0.38, 0.34, 0.06], [-0.58, 0.32, 0.14], [-0.72, 0.28, 0.2], [-0.84, 0.34, 0.26]), 0.12, 0.085, "#8d6bff", { suckers: false, emit: 0.45, emitColor: "#a78bfa", opacity: 0.86, metal: 0.1, rough: 0.24, clear: 0.7, tex: "water", texScale: 2.2, bump: 0.02 }),
      sp(0.13, [-0.88, 0.36, 0.28], "#a78bfa", { opacity: 0.88, emit: 0.5, emitColor: "#a78bfa", metal: 0.1, rough: 0.22, clear: 0.8 }),
      sp(0.045, [-0.98, 0.48, 0.32], "#c4b5fd", { opacity: 0.9, emit: 0.55, metal: 0.08, rough: 0.25, clear: 0.8 }),
      sp(0.045, [-1.02, 0.4, 0.34], "#c4b5fd", { opacity: 0.9, emit: 0.55, metal: 0.08, rough: 0.25, clear: 0.8 }),
      // дымные завитки и искры
      ...tentacle(curve([-0.5, -0.5, 0.1], [-0.86, -0.34, 0.2], [-0.98, 0.0, 0.22], [-0.86, 0.24, 0.18]), 0.16, 0.06, "#8b6cff", { suckers: false, emit: 0.42, emitColor: "#8b6cff", opacity: 0.34, metal: 0.02, rough: 0.35, clear: 0.3, tex: "water", bump: 0.02 }),
      ...tentacle(curve([0.42, -0.44, 0.1], [0.66, -0.3, 0.18], [0.78, -0.06, 0.2], [0.7, 0.18, 0.18]), 0.14, 0.055, "#8b6cff", { suckers: false, emit: 0.42, emitColor: "#8b6cff", opacity: 0.32, metal: 0.02, rough: 0.35, clear: 0.3, tex: "water", bump: 0.02 }),
      sp(0.06, [-0.82, -0.66, 0.26], "#d8e6ff", { opacity: 0.55, emit: 0.7, rough: 0.2, metal: 0.02 }),
      sp(0.05, [0.86, -0.6, 0.28], "#e6dcff", { opacity: 0.55, emit: 0.7, rough: 0.2, metal: 0.02 }),
      // золотые звёзды
      tw([0.9, 1.14, 0.24], 0.13, "#fff2b0"),
      tw([-0.88, 0.94, 0.26], 0.1, "#fff2b0"),
      tw([-0.64, 1.26, 0.18], 0.085, "#fffbe8"),
      ...stars([[-0.94, 0.62, 0.28, 0.055, "#fffbe0", 1.8], [0.94, 0.44, 0.3, 0.055, "#fff2b0", 1.7], [0.44, 1.32, 0.16, 0.05, "#fffbe0", 1.6], [-0.16, 1.4, 0.12, 0.045, "#ffe9a8", 1.6], [0.66, -0.24, 0.34, 0.045, "#c8ffd8", 1.5], [-0.72, -0.24, 0.32, 0.045, "#fffbe0", 1.5]]),
      gl([0.86, 1.0, 0.36], 0.04),
      gl([-0.66, 0.5, 0.34], 0.035),
    ],
  },

  /* ============================================================
     18. eclipse — Затмение (900, Heirloom)
     Тёмная сфера в сияющей короне, лучи/всполохи, осколки; золото + фиолет.
     ============================================================ */
  eclipse: {
    yaw: -18,
    parts: [
      // свечение-аура
      sp([1.26, 1.2, 0.9], [0, 0.12, -0.52], "#5b21b6", { opacity: 0.28, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      sp([1.02, 0.98, 0.82], [0, 0.12, -0.42], "#ff8a2a", { opacity: 0.22, emit: 0.65, metal: 0, rough: 0.35, clear: 0.2 }),
      // лучи: золотые и фиолетовые
      ring(12, 0.62, "xy", [petal(0.86, 0.16, [0, 0, 0], "#ffb347", { depth: 0.055, rot: [0, 0, 0], emit: 1.15, emitColor: "#ff9a2a", metal: 0.5, rough: 0.18, clear: 0.8, tex: "grain", bump: 0.012 })], { start: 0, z: -0.22, pos: [0, 0.12, 0] }),
      ring(9, 0.72, "xy", [petal(1.05, 0.2, [0, 0, 0], "#8b5cf6", { depth: 0.05, rot: [0, 0, 0], emit: 0.85, emitColor: "#a78bfa", metal: 0.45, rough: 0.2, clear: 0.7, opacity: 0.92 })], { start: 20, z: -0.34, pos: [0, 0.12, 0] }),
      ring(6, 0.5, "xy", [petal(1.28, 0.1, [0, 0, 0], "#fff2b0", { depth: 0.04, rot: [0, 0, 0], emit: 1.5, emitColor: "#ffe07a", metal: 0.4, rough: 0.15, clear: 0.8 })], { start: 30, z: -0.08, pos: [0, 0.12, 0] }),
      // тёмная сфера
      sp(0.66, [0, 0.12, 0.05], "#07060e", { metal: 0.66, rough: 0.06, clear: 1, env: 1.7, tex: "grain", texScale: 1.9, bump: 0.008, iro: 0.48, iroIOR: 1.5, emit: 0.06, emitColor: "#7c3aed" }),
      sp([0.68, 0.68, 0.68], [0, 0.12, -0.04], "#3b1d6e", { opacity: 0.55, emit: 0.8, metal: 0.2, rough: 0.2, clear: 0.4 }),
      // корона-коронограф
      tor(0.72, 0.055, [0, 0.12, 0.02], "#ffd45e", { ...GOLD, emit: 2.0, emitColor: "#ffd45e", metal: 0.62, rough: 0.12, clear: 1 }),
      tor(0.81, 0.034, [0, 0.12, -0.03], "#ff8a2a", { emit: 1.85, emitColor: "#ff8a2a", metal: 0.5, rough: 0.15, clear: 0.8 }),
      tor(0.92, 0.026, [0, 0.12, -0.1], "#c084fc", { emit: 1.4, emitColor: "#c084fc", metal: 0.42, rough: 0.2, clear: 0.6 }),
      ring(16, 0.77, "xy", [{ t: "sphere", r: 0.052, pos: [0, 0, 0], color: "#fff2b0", emit: 2.1, emitColor: "#ffe07a", metal: 0.42, rough: 0.07, clear: 1 }], { z: 0.02, pos: [0, 0.12, 0] }),
      ring(12, 0.86, "xy", [{ t: "sphere", r: 0.038, pos: [0, 0, 0], color: "#e9d5ff", emit: 1.9, emitColor: "#c084fc", metal: 0.3, rough: 0.08, clear: 1 }], { start: 15, z: -0.04, pos: [0, 0.12, 0] }),
      // всполохи-протуберанцы
      rod([-0.6, 0.44, 0.16], [-0.94, 0.66, 0.1], 0.045, "#ffd45e", { ...GOLD, emit: 2.0, emitColor: "#ffd45e", metal: 0.5, rough: 0.12, clear: 0.9 }),
      rod([0.58, 0.5, 0.14], [0.96, 0.74, 0.08], 0.045, "#ffd45e", { ...GOLD, emit: 2.0, emitColor: "#ffd45e" }),
      rod([-0.66, -0.24, 0.14], [-1.0, -0.42, 0.08], 0.04, "#c084fc", { emit: 1.8, emitColor: "#c084fc", metal: 0.4, rough: 0.15, clear: 0.8 }),
      rod([0.64, -0.28, 0.14], [0.98, -0.5, 0.08], 0.04, "#c084fc", { emit: 1.8, emitColor: "#c084fc", metal: 0.4, rough: 0.15, clear: 0.8 }),
      // осколки
      cry(0.14, 2.2, [-0.84, 0.68, 0.3], "#ffd45e", { flat: true, ...GOLD, emit: 1.15, emitColor: "#ffd45e" }),
      cry(0.13, 2.2, [0.88, 0.52, 0.28], "#b18cff", { flat: true, metal: 0.32, rough: 0.07, clear: 1, env: 1.7, emit: 1.1, emitColor: "#a78bfa" }),
      cry(0.11, 2.0, [-0.72, -0.58, 0.34], "#b18cff", { flat: true, metal: 0.32, rough: 0.07, clear: 1, env: 1.7, emit: 1.0, emitColor: "#a78bfa" }),
      cry(0.12, 2.0, [0.74, -0.64, 0.32], "#ffd45e", { flat: true, ...GOLD, emit: 1.05, emitColor: "#ffd45e" }),
      ico(0.14, [0.94, -0.16, 0.26], "#2a1638", { flat: true, metal: 0.45, rough: 0.28, clear: 0.8, iro: 0.4 }),
      ico(0.13, [-0.94, -0.06, 0.24], "#2a1638", { flat: true, metal: 0.45, rough: 0.28, clear: 0.8, iro: 0.4 }),
      ico(0.1, [0.56, 1.02, 0.2], "#3a2460", { flat: true, metal: 0.4, rough: 0.3, clear: 0.8 }),
      ico(0.09, [-0.52, 1.0, 0.22], "#3a2460", { flat: true, metal: 0.4, rough: 0.3, clear: 0.8 }),
      // малые тела и орбиты
      sp(0.11, [0.98, 0.9, 0.3], "#b18cff", { emit: 0.7, emitColor: "#a78bfa", metal: 0.42, rough: 0.14, clear: 1 }),
      sp(0.08, [-1.0, -0.74, 0.28], "#ffd45e", { ...GOLD, emit: 0.95, emitColor: "#ffe07a" }),
      tor(1.06, 0.018, [0, 0.2, 0.05], "#ffd45e", { ...GOLD, rot: [74, 0, -14], emit: 0.55, opacity: 0.9 }),
      tor(1.18, 0.014, [0, 0.2, 0], "#c084fc", { rot: [66, 0, 18], emit: 0.65, emitColor: "#c084fc", metal: 0.42, rough: 0.2, clear: 0.7 }),
      // пыль и искры
      tw([0.9, 1.14, 0.24], 0.14, "#fff2b0"),
      tw([-0.92, 0.96, 0.26], 0.11, "#ffe9a8"),
      tw([-0.86, -0.52, 0.3], 0.09, "#e9d5ff"),
      tw([0.86, -0.34, 0.32], 0.085, "#fff2b0"),
      ...stars([[-1.02, 0.44, 0.28, 0.06, "#fffbe0", 1.9], [1.02, 0.36, 0.3, 0.06, "#e9d5ff", 1.8], [0.62, 1.24, 0.16, 0.055, "#fff2b0", 1.8], [-0.6, 1.24, 0.16, 0.05, "#ffe9a8", 1.7], [0.16, -1.18, 0.28, 0.055, "#ffe9a8", 1.7], [-0.34, -1.12, 0.3, 0.05, "#e9d5ff", 1.6], [0.96, -0.84, 0.24, 0.05, "#fffbe0", 1.6], [-1.0, 0.78, 0.22, 0.05, "#ffe9a8", 1.6]]),
      gl([0.54, 0.54, 0.46], 0.05),
      gl([-0.5, 0.56, 0.46], 0.045),
    ],
  },

  /* ============================================================
     19. bag420 — Пакетик 420 (1200, Heirloom)
     Премиальный тёмный пакет с золотым зипом, светящейся зеленью, кристаллами, искрами.
     ============================================================ */
  bag420: {
    yaw: -22,
    parts: [
      // аура
      sp([0.94, 0.96, 0.7], [0, 0.06, -0.34], "#22c55e", { opacity: 0.13, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      // корпус пакета
      rb(1.14, 1.34, 0.44, 0.14, [0, -0.1, -0.02], "#10141f", { metal: 0.18, rough: 0.42, clear: 0.55, env: 0.95, tex: "fabric", texScale: 1.35, bump: 0.05, sheen: 0.5, sheenColor: "#3a4466", bevel: 0.06 }),
      // золотые боковины и дно
      rb(0.075, 1.16, 0.46, 0.03, [0.555, -0.1, 0.0], "#f5c542", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.014, emit: 0.18, bevel: 0.025, sym: true }),
      rb(1.14, 0.15, 0.48, 0.055, [0, -0.76, 0], "#e8b23c", { ...GOLD, tex: "brushed", texScale: 1.8, bump: 0.016, emit: 0.2, bevel: 0.035 }),
      ring(5, 0.5, "xz", [sp(0.05, [0, 0, 0], "#ffe07a", { ...GOLD, emit: 0.7 })], { start: 0, y: -0.74 }),
      // зип
      rb(1.18, 0.2, 0.4, 0.07, [0, 0.6, 0.01], "#f5c542", { ...GOLD, tex: "brushed", texScale: 2, bump: 0.016, bevel: 0.05 }),
      row(11, 0.096, 0, 0, [bx(0.05, 0.12, 0.1, [-0.48, 0.6, 0.23], "#ffe07a", { ...GOLD, emit: 0.35, bevel: 0.015, rough: 0.2 })], {}),
      rb(0.16, 0.2, 0.15, 0.05, [0.64, 0.6, 0.12], "#ffe07a", { ...GOLD, emit: 0.3, bevel: 0.03 }),
      tor(0.09, 0.028, [0.72, 0.48, 0.18], "#ffe07a", { ...GOLD, emit: 0.45 }),
      rod([0.72, 0.42, 0.2], [0.74, 0.34, 0.24], 0.018, "#ffe9b0", { ...GOLD, emit: 0.25 }),
      sp(0.04, [0.76, 0.3, 0.26], "#ffe07a", { ...GOLD, emit: 0.8 }),
      // зелень сверху
      ico(0.17, [-0.3, 0.88, 0.06], "#2f9e44", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.18, [0.0, 0.96, 0.02], "#4fd167", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.16, [0.28, 0.88, 0.08], "#8fe36a", { flat: true, tex: "scales", texScale: 2.2, bump: 0.06, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.13, [-0.14, 0.78, 0.22], "#59d46a", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      ico(0.12, [0.2, 0.76, 0.24], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.4, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      sp(0.11, [0.04, 1.04, 0.12], "#7dffb0", { emit: 1.55, metal: 0.2, rough: 0.08, clear: 1 }),
      sp(0.42, [0, 0.52, 0.02], "#3fe67a", { opacity: 0.2, emit: 0.85, metal: 0, rough: 0.3, clear: 0.2 }),
      // изумрудные кристаллы
      cry(0.12, 2.3, [0.44, 1.02, 0.04], "#2fe6a0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 1.05, emitColor: "#34d399" }),
      cry(0.1, 2.1, [-0.46, 1.0, 0.0], "#7dffc0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 1.0, emitColor: "#5ff0b0" }),
      cry(0.09, 2.0, [0.02, 1.14, 0.08], "#34d399", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 1.0, emitColor: "#34d399" }),
      // золотой лист
      leaf(0.56, 0.3, [-0.08, 1.14, 0.12], "#ffe07a", { ...GOLD, tex: "leaf", texScale: 1.6, bump: 0.03, depth: 0.07, rot: [0, 0, 18], emit: 0.4 }),
      // передняя панель в золотой раме
      rb(0.96, 1.02, 0.04, 0.14, [0, -0.08, 0.225], "#f5c542", { ...GOLD, tex: "brushed", texScale: 1.8, bump: 0.014, bevel: 0.03, emit: 0.15 }),
      rb(0.86, 0.92, 0.07, 0.11, [0, -0.08, 0.26], "#0c101a", { metal: 0.32, rough: 0.32, clear: 0.75, env: 1.0, tex: "fabric", texScale: 2, bump: 0.04, bevel: 0.03 }),
      // эмблема: золотой лист + изумруд + звёзды
      exp(LEAF_EMBLEM, 0.06, [0, 0.0, 0.34], "#ffd45e", { ...GOLD, tex: "leaf", texScale: 1.8, bump: 0.03, bevel: 0.025, emit: 0.42, scale: 0.66 }),
      rod([0, -0.36, 0.35], [0, -0.5, 0.35], 0.03, "#ffe07a", { ...GOLD, emit: 0.45 }),
      tor(0.13, 0.032, [0, 0.0, 0.4], "#ffe07a", { ...GOLD, emit: 0.55 }),
      gem(0.1, 0.16, [0, 0.0, 0.44], "#2fe6a0", { flat: true, metal: 0.36, rough: 0.06, clear: 1, emit: 1.3, emitColor: "#34d399" }),
      sp(0.045, [0.28, 0.28, 0.36], "#ffe07a", { ...GOLD, emit: 0.85 }),
      sp(0.045, [-0.28, 0.28, 0.36], "#ffe07a", { ...GOLD, emit: 0.85 }),
      sp(0.04, [0.28, -0.32, 0.36], "#ffe07a", { ...GOLD, emit: 0.8 }),
      sp(0.04, [-0.28, -0.32, 0.36], "#ffe07a", { ...GOLD, emit: 0.8 }),
      // кристаллы и зелень у основания
      ico(0.13, [-0.62, -0.74, 0.22], "#3fbf5a", { flat: true, tex: "scales", texScale: 2.6, bump: 0.05, metal: 0.06, rough: 0.44, clear: 0.55 }),
      cry(0.105, 2.1, [0.72, -0.66, 0.2], "#2fe6a0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 0.95, emitColor: "#34d399" }),
      cry(0.085, 1.9, [-0.76, -0.58, 0.18], "#7dffc0", { flat: true, metal: 0.32, rough: 0.06, clear: 1, env: 1.7, emit: 0.9, emitColor: "#5ff0b0" }),
      cy(0.13, 0.13, 0.05, [0.6, -0.86, 0.34], "#f5c542", { ...GOLD, rot: [74, 0, 22], emit: 0.4, tex: "brushed", texScale: 2.4, bump: 0.012 }),
      tw([0.7, 1.1, 0.2], 0.13, "#fff2b0"),
      tw([-0.74, 0.94, 0.24], 0.1, "#fff2b0"),
      tw([0.88, 0.18, 0.32], 0.09, "#c8ffd8"),
      tw([-0.88, 0.14, 0.3], 0.08, "#fff2b0"),
      ...stars([[-0.92, 0.62, 0.26, 0.06, "#fffbe0", 1.8], [0.92, 0.68, 0.28, 0.055, "#fff2b0", 1.7], [-0.82, -0.64, 0.32, 0.05, "#ffe9a8", 1.5], [0.82, 0.42, 0.3, 0.045, "#c8ffd8", 1.5], [0.14, 1.44, 0.12, 0.05, "#fffbe0", 1.7], [-0.46, 1.22, 0.16, 0.045, "#fff2b0", 1.5], [0.64, -0.36, 0.34, 0.045, "#c8ffd8", 1.5]]),
      sp(0.045, [-0.66, 0.46, 0.32], "#7dffb0", { emit: 1.7, metal: 0.15, rough: 0.08, clear: 1 }),
      sp(0.04, [0.7, 0.3, 0.34], "#7dffb0", { emit: 1.7, metal: 0.15, rough: 0.08, clear: 1 }),
      gl([0.62, 0.68, 0.36], 0.045),
      gl([-0.6, -0.36, 0.32], 0.04),
    ],
  },

  /* ============================================================
     20. worldtree — Древо миров (11000, Мифический)
     Мощный ствол, светящаяся крона, звёзды, кристаллы и корни, золото, парящий остров.
     ============================================================ */
  worldtree: {
    yaw: -18,
    parts: [
      // аура и столп света
      sp([1.08, 1.04, 0.8], [0, 0.52, -0.46], "#7c3aed", { opacity: 0.15, emit: 0.55, metal: 0, rough: 0.35, clear: 0.2 }),
      cy(0.16, 0.62, 1.72, [0, 0.12, -0.34], "#ffe9a8", { opacity: 0.14, emit: 0.75, metal: 0, rough: 0.3, clear: 0.12, grain: false, bump: 0, depthWrite: false }),
      cy(0.08, 0.32, 1.5, [0, 0.12, -0.32], "#fffbe8", { opacity: 0.12, emit: 1.0, metal: 0, rough: 0.3, clear: 0.1, grain: false, bump: 0, depthWrite: false }),
      // парящий остров
      ico(0.62, [0, -1.0, 0], "#3a2f4a", { flat: true, detail: 1, metal: 0.2, rough: 0.56, clear: 0.25, env: 0.8, tex: "stone", texScale: 1.4, bump: 0.07 }),
      ico(0.32, [0.64, -1.08, 0.18], "#44365a", { flat: true, detail: 1, ...STONE, tex: "stone", texScale: 1.7, bump: 0.07, rough: 0.58 }),
      ico(0.28, [-0.62, -1.08, 0.16], "#44365a", { flat: true, detail: 1, ...STONE, tex: "stone", texScale: 1.7, bump: 0.07, rough: 0.58 }),
      ico(0.2, [0.1, -1.24, 0.1], "#3a2f4a", { flat: true, ...STONE, tex: "stone", texScale: 1.9, bump: 0.07, rough: 0.6 }),
      // корни
      rod([0, -0.68, 0], [-0.58, -0.96, 0.22], 0.115, "#6a4528", { ...WOOD, tex: "wood", texScale: 1.5, bump: 0.06 }),
      rod([0, -0.68, 0], [0.6, -0.98, 0.18], 0.11, "#6a4528", { ...WOOD, tex: "wood", texScale: 1.5, bump: 0.06 }),
      rod([0, -0.68, 0], [0.12, -1.06, 0.34], 0.1, "#7a5230", { ...WOOD, tex: "wood", texScale: 1.6, bump: 0.06 }),
      rod([0, -0.7, 0], [-0.24, -1.08, -0.28], 0.095, "#5e3a1e", { ...WOOD, tex: "wood", texScale: 1.6, bump: 0.06 }),
      rod([0, -0.7, 0], [0.34, -1.04, -0.24], 0.09, "#5e3a1e", { ...WOOD, tex: "wood", texScale: 1.6, bump: 0.06 }),
      tor(0.42, 0.055, [0, -0.68, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.4 }),
      tor(0.66, 0.04, [0, -0.86, 0], "#ffe07a", { ...GOLD, rot: [90, 0, 0], emit: 0.35, opacity: 0.9 }),
      // ствол
      lathe([[0.36, -0.72], [0.32, -0.5], [0.24, -0.2], [0.21, 0.1], [0.27, 0.34], [0.4, 0.48]], [0, 0, 0], "#6a4528", { ...WOOD, tex: "wood", texScale: 1.15, bump: 0.075, rough: 0.62, clear: 0.28, seg: 48 }),
      rod([0.24, -0.62, 0.12], [-0.16, -0.18, 0.2], 0.05, "#8a5a32", { ...WOOD, tex: "wood", texScale: 2, bump: 0.05 }),
      rod([-0.16, -0.18, 0.2], [0.18, 0.24, 0.14], 0.042, "#9a6a3a", { ...WOOD, tex: "wood", texScale: 2, bump: 0.05 }),
      rod([-0.22, -0.56, -0.1], [0.14, -0.06, -0.16], 0.042, "#7a5230", { ...WOOD, tex: "wood", texScale: 2, bump: 0.05 }),
      tor(0.28, 0.034, [0, 0.08, 0], "#f5c542", { ...GOLD, rot: [90, 0, 0], emit: 0.35 }),
      tor(0.32, 0.028, [0, -0.32, 0], "#ffe07a", { ...GOLD, rot: [90, 0, 0], emit: 0.32 }),
      // крона: тёмная основа
      sp([0.8, 0.62, 0.7], [0, 0.74, 0], "#14532d", { ...ORGANIC, tex: "leaf", texScale: 1.4, bump: 0.055, rough: 0.5, clear: 0.45, emit: 0.06, emitColor: "#2fbf5e" }),
      sp([0.62, 0.52, 0.56], [-0.52, 0.62, 0.1], "#1b6b3a", { ...ORGANIC, tex: "leaf", texScale: 1.5, bump: 0.05, rough: 0.5, clear: 0.45, emit: 0.06, emitColor: "#2fbf5e" }),
      sp([0.62, 0.52, 0.56], [0.54, 0.66, 0.1], "#1b6b3a", { ...ORGANIC, tex: "leaf", texScale: 1.5, bump: 0.05, rough: 0.5, clear: 0.45, emit: 0.06, emitColor: "#2fbf5e" }),
      sp([0.54, 0.46, 0.5], [0, 1.04, -0.06], "#1f8f52", { ...ORGANIC, tex: "leaf", texScale: 1.6, bump: 0.05, rough: 0.48, clear: 0.5, emit: 0.08, emitColor: "#3fd06a" }),
      sp([0.5, 0.42, 0.46], [-0.38, 0.98, 0.16], "#2aa850", { ...ORGANIC, tex: "leaf", texScale: 1.6, bump: 0.05, rough: 0.48, clear: 0.5, emit: 0.08, emitColor: "#3fd06a" }),
      sp([0.48, 0.4, 0.44], [0.4, 1.0, 0.14], "#2aa850", { ...ORGANIC, tex: "leaf", texScale: 1.6, bump: 0.05, rough: 0.48, clear: 0.5, emit: 0.08, emitColor: "#3fd06a" }),
      // листья по кроне
      leaf(0.58, 0.3, [0.8, 0.82, 0.24], "#3fd06a", { ...ORGANIC, depth: 0.065, rot: [0, 0, -48], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.12 }),
      leaf(0.56, 0.3, [-0.8, 0.78, 0.22], "#3fd06a", { ...ORGANIC, depth: 0.065, rot: [0, 0, 46], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.12 }),
      leaf(0.52, 0.28, [0.68, 1.1, 0.22], "#7ce08a", { ...ORGANIC, depth: 0.06, rot: [0, 0, -32], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.14 }),
      leaf(0.5, 0.27, [-0.68, 1.08, 0.22], "#7ce08a", { ...ORGANIC, depth: 0.06, rot: [0, 0, 30], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.14 }),
      leaf(0.46, 0.24, [0.28, 1.28, 0.16], "#f6d77a", { ...ORGANIC, depth: 0.055, rot: [0, 0, -16], tex: "leaf", texScale: 1.6, bump: 0.035, emit: 0.2, emitColor: "#ffe07a" }),
      leaf(0.44, 0.24, [-0.3, 1.26, 0.16], "#ffe07a", { ...ORGANIC, depth: 0.055, rot: [0, 0, 16], tex: "leaf", texScale: 1.6, bump: 0.035, emit: 0.2, emitColor: "#ffe07a" }),
      leaf(0.48, 0.25, [0.44, 1.24, 0.16], "#f6d77a", { ...ORGANIC, depth: 0.055, rot: [0, 0, -28], tex: "leaf", texScale: 1.6, bump: 0.035, emit: 0.2, emitColor: "#ffe07a" }),
      leaf(0.44, 0.23, [-0.46, 1.24, 0.16], "#ffe07a", { ...ORGANIC, depth: 0.05, rot: [0, 0, 28], tex: "leaf", texScale: 1.6, bump: 0.035, emit: 0.2, emitColor: "#ffe07a" }),
      leaf(0.5, 0.26, [0, 1.34, 0.16], "#fff2b0", { ...GOLD, depth: 0.055, rot: [0, 0, 0], emit: 0.35, tex: "leaf", texScale: 1.8, bump: 0.03 }),
      leaf(0.46, 0.24, [0.92, 0.54, 0.18], "#2fbf5e", { ...ORGANIC, depth: 0.055, rot: [0, 0, -82], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.1 }),
      leaf(0.46, 0.24, [-0.92, 0.52, 0.18], "#2fbf5e", { ...ORGANIC, depth: 0.055, rot: [0, 0, 82], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.1 }),
      // боковые листья, чтобы крона не читалась «шапкой»
      leaf(0.62, 0.3, [0.9, 0.46, 0.34], "#2aa850", { ...ORGANIC, depth: 0.06, rot: [0, 0, -86], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.1 }),
      leaf(0.62, 0.3, [-0.9, 0.44, 0.34], "#2aa850", { ...ORGANIC, depth: 0.06, rot: [0, 0, 86], tex: "leaf", texScale: 1.4, bump: 0.04, emit: 0.1 }),
      leaf(0.56, 0.28, [0.6, 0.36, 0.5], "#3fd06a", { ...ORGANIC, depth: 0.055, rot: [0, 0, -118], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.12 }),
      leaf(0.56, 0.28, [-0.6, 0.34, 0.5], "#3fd06a", { ...ORGANIC, depth: 0.055, rot: [0, 0, 118], tex: "leaf", texScale: 1.5, bump: 0.04, emit: 0.12 }),
      // сердце мира
      sp(0.22, [0, 0.8, 0.56], "#fff2b0", { emit: 1.8, emitColor: "#ffe07a", metal: 0.22, rough: 0.07, clear: 1 }),
      sp([0.32, 0.32, 0.24], [0, 0.8, 0.48], "#ffe07a", { opacity: 0.32, emit: 1.0, metal: 0, rough: 0.3, clear: 0.2 }),
      tor(0.29, 0.04, [0, 0.8, 0.58], "#f5c542", { ...GOLD, emit: 0.9 }),
      star(0.19, [0, 0.8, 0.66], "#fffbe0", { points: 4, inner: 0.32, depth: 0.045, bevel: 0.014, emit: 2.2, emitColor: "#fff2b0", metal: 0.3, rough: 0.08, clear: 1 }),
      // звёзды в кроне
      tw([0.66, 0.98, 0.42], 0.14, "#fff2b0"),
      tw([-0.7, 0.98, 0.4], 0.12, "#ffe9a8"),
      tw([0.06, 1.42, 0.3], 0.13, "#fffbe8"),
      tw([-0.36, 0.62, 0.6], 0.09, "#c8fbff"),
      tw([0.48, 0.56, 0.58], 0.09, "#c8fbff"),
      tw([-0.9, 0.62, 0.3], 0.085, "#fff2b0"),
      tw([0.94, 0.72, 0.28], 0.08, "#fff2b0"),
      ...stars([[-0.58, 1.24, 0.34, 0.06, "#c8fbff", 1.9], [0.6, 1.28, 0.32, 0.055, "#ffe9a8", 1.9], [0.26, 0.96, 0.56, 0.05, "#fffbe0", 1.8], [-0.3, 0.9, 0.58, 0.045, "#c8fbff", 1.7], [0.84, 0.36, 0.36, 0.045, "#ffe9a8", 1.6], [-0.86, 0.32, 0.36, 0.045, "#fffbe0", 1.6]]),
      // орбиты и малые миры
      tor(1.1, 0.026, [0, 0.72, 0], "#f5c542", { ...GOLD, rot: [74, 0, -14], emit: 0.55, opacity: 0.9 }),
      tor(1.24, 0.018, [0, 0.72, 0], "#5fe8ff", { rot: [66, 0, 18], emit: 0.75, emitColor: "#5fe8ff", metal: 0.35, rough: 0.2, clear: 0.7 }),
      sp(0.11, [1.02, 0.98, 0.34], "#b18cff", { emit: 0.75, emitColor: "#a78bfa", metal: 0.46, rough: 0.14, clear: 1 }),
      sp(0.09, [-1.06, 0.6, 0.32], "#ffe07a", { ...GOLD, emit: 0.95 }),
      sp(0.07, [0.3, 1.44, 0.2], "#5fe8ff", { emit: 1.5, emitColor: "#5fe8ff", metal: 0.3, rough: 0.08, clear: 1 }),
      tor(0.78, 0.032, [0, 0.3, 0], "#ffe07a", { ...GOLD, rot: [72, 0, -18], emit: 0.5, opacity: 0.9 }),
      // кристаллы в корнях и на острове
      cry(0.17, 2.4, [-0.64, -0.6, 0.34], "#5fe8ff", { flat: true, metal: 0.3, rough: 0.06, clear: 1, env: 1.75, emit: 1.05, emitColor: "#5fe8ff" }),
      cry(0.15, 2.2, [0.66, -0.64, 0.3], "#b18cff", { flat: true, metal: 0.3, rough: 0.06, clear: 1, env: 1.75, emit: 1.0, emitColor: "#a78bfa" }),
      cry(0.12, 2.0, [-0.42, -0.86, 0.44], "#7dffb0", { flat: true, metal: 0.3, rough: 0.06, clear: 1, env: 1.75, emit: 0.95, emitColor: "#7dffb0" }),
      cry(0.12, 2.0, [0.44, -0.9, 0.4], "#ffe07a", { flat: true, ...GOLD, emit: 0.95 }),
      cry(0.1, 1.8, [0.82, -0.84, 0.26], "#5fe8ff", { flat: true, metal: 0.3, rough: 0.06, clear: 1, env: 1.75, emit: 0.85, emitColor: "#5fe8ff" }),
      gem(0.09, 0.14, [-0.5, -0.84, 0.5], "#ffe07a", { flat: true, ...GOLD, emit: 0.9 }),
      // искры
      ...stars([[-1.06, 0.9, 0.26, 0.065, "#fffbe0", 1.9], [1.08, 0.86, 0.26, 0.06, "#ffe9a8", 1.8], [-0.94, -0.44, 0.34, 0.055, "#c8fbff", 1.7], [0.96, -0.46, 0.34, 0.055, "#ffe9a8", 1.7], [0.14, 1.56, 0.14, 0.055, "#fffbe0", 1.8], [-0.5, 1.44, 0.22, 0.05, "#ffe9a8", 1.7], [0.5, -1.14, 0.3, 0.05, "#e9d5ff", 1.6], [-0.34, -1.16, 0.3, 0.05, "#c8fbff", 1.6]]),
      gl([0.66, 0.7, 0.5], 0.05),
      gl([-0.62, 0.72, 0.5], 0.045),
      gl([0.06, 0.62, 0.68], 0.04),
    ],
  },

};

/* маленький вспомогательный осколок для eyeball (объявлен после default — hoisted function) */
function crystalSmall() {
  return cry(0.08, 2.2, [-0.94, -0.42, 0.28], "#ffe07a", { flat: true, ...GOLD, emit: 0.8 });
}
