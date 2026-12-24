/* Sandi 2.4 — 3D-рецепты подарков: Эпические, Легендарные, Heirloom, Мифические (id 101–188).
   Ключ = точный id из stores/gifts-catalog.json. Стиль — глянцевые «клэй/винил» фигурки. */
const GOLD = { metal: 0.88, rough: 0.13, clear: 0.85 };
const SILVER = { metal: 0.9, rough: 0.12, clear: 0.85 };

/* ——— маленькие помощники для повторяющихся деталей ——— */
function sp(x, y, z, r = 0.055, col = "#fffbe0", e = 1.4) {
  return { t: "sphere", r, pos: [x, y, z], color: col, emit: e, metal: 0, rough: 0.06, clear: 1 };
}
function stars(list) {
  return list.map(([x, y, z, r, col, e]) => sp(x, y, z, r, col || "#fffbe0", e == null ? 1.4 : e));
}
function gemBall(x, y, z, r, col, e = 0.35) {
  return { t: "sphere", r, pos: [x, y, z], color: col, metal: 0.35, rough: 0.05, clear: 1, emit: e };
}
function disc(x, y, z, r, col, h = 0.08, o = {}) {
  return { t: "cyl", rt: r, rb: r, h, pos: [x, y, z], rot: [90, 0, 0], color: col, ...o };
}

/* полумесяц: внешняя дуга большого круга + внутренняя дуга смещённого круга */
function crescentPts(R = 1, r = 0.82, d = 0.5, n = 20) {
  const a = Math.acos((R * R + d * d - r * r) / (2 * R * d));
  const b = Math.atan2(-R * Math.sin(a), R * Math.cos(a) - d);
  const pts = [];
  for (let i = 0; i <= n; i++) {
    const t = a + ((2 * Math.PI - 2 * a) * i) / n;
    pts.push([R * Math.cos(t), R * Math.sin(t)]);
  }
  const m = Math.max(6, Math.round(n * 0.7));
  for (let i = 1; i <= m; i++) {
    const t = b + ((-2 * Math.PI - 2 * b) * i) / m;
    pts.push([d + r * Math.cos(t), r * Math.sin(t)]);
  }
  return pts;
}

/* крыло дракона (перепончатое), корень в (0,0), растёт вправо-вверх */
function wingPts() {
  return [[0, 0], [0.12, 0.42], [0.36, 0.8], [0.62, 1.02], [0.58, 0.62], [0.96, 0.84], [0.82, 0.42], [1.22, 0.5], [1.02, 0.1], [0.84, 0.16], [0.62, -0.14], [0.44, -0.06], [0.3, -0.24], [0.12, -0.1]];
}

/* волнистый флаг: крепится слева (x=0), развевается вправо */
function flagPts(w = 1.35, h = 0.78, amp = 0.09) {
  const pts = [], n = 10;
  for (let i = 0; i <= n; i++) {
    const t = i / n;
    pts.push([t * w, h / 2 + Math.sin(t * Math.PI * 1.7) * amp]);
  }
  for (let i = n; i >= 0; i--) {
    const t = i / n;
    pts.push([t * w, -h / 2 + Math.sin(t * Math.PI * 1.7 + 0.8) * amp * 0.8 + 0.1 * t]);
  }
  return pts;
}

/* цветок сакуры */
function blossom(x, y, z, s = 1, rz = 0, ry = 0, col = "#ff9ec4") {
  return {
    t: "group", pos: [x, y, z], rot: [0, ry, rz], scale: s, parts: [
      { t: "ring", count: 5, radius: 0.13, plane: "xy", parts: [
        { t: "petal", len: 0.42, wid: 0.36, depth: 0.09, color: col, metal: 0.08, rough: 0.22, clear: 0.8, emit: 0.14 },
      ] },
      { t: "sphere", r: 0.12, pos: [0, 0, 0.07], color: "#ffe07a", metal: 0.2, rough: 0.25, emit: 0.55 },
      { t: "ring", count: 5, radius: 0.1, plane: "xy", parts: [
        { t: "sphere", r: 0.028, pos: [0, 0.06, 0.13], color: "#fff6c8", emit: 1.2, metal: 0, rough: 0.06 },
      ] },
    ],
  };
}

/* лошадка карусели (смотрит в +X) */
function carouselHorse(x, y, z, ry, body = "#fff4e0", saddle = "#e0245e") {
  return {
    t: "group", pos: [x, y, z], rot: [0, ry, 0], parts: [
      { t: "sphere", r: [0.29, 0.2, 0.16], pos: [0, 0, 0], color: body, metal: 0.12, rough: 0.26, clear: 0.85 },
      { t: "capsule", r: 0.1, h: 0.26, pos: [0.18, 0.17, 0], rot: [0, 0, -32], color: body, metal: 0.12, rough: 0.26, clear: 0.85 },
      { t: "sphere", r: [0.15, 0.13, 0.12], pos: [0.36, 0.31, 0], color: body, metal: 0.12, rough: 0.26, clear: 0.85 },
      { t: "sphere", r: [0.08, 0.075, 0.07], pos: [0.48, 0.25, 0], color: body, metal: 0.12, rough: 0.26 },
      { t: "cone", r: 0.035, h: 0.11, pos: [0.31, 0.45, 0.055], rot: [0, 0, -12], color: body, metal: 0.12, rough: 0.26 },
      { t: "cone", r: 0.035, h: 0.11, pos: [0.31, 0.45, -0.055], rot: [0, 0, -12], color: body, metal: 0.12, rough: 0.26 },
      { t: "sphere", r: 0.028, pos: [0.42, 0.34, 0.1], color: "#1c1410", rough: 0.1 },
      { t: "sphere", r: 0.028, pos: [0.42, 0.34, -0.1], color: "#1c1410", rough: 0.1 },
      { t: "drop", r: 0.07, h: 0.2, pos: [0.28, 0.38, 0], rot: [0, 0, -40], color: "#ffd23f", metal: 0.35, rough: 0.25, emit: 0.2 },
      { t: "drop", r: 0.06, h: 0.18, pos: [0.22, 0.3, 0], rot: [0, 0, -34], color: "#ffb020", metal: 0.35, rough: 0.25, emit: 0.2 },
      { t: "sphere", r: [0.17, 0.075, 0.18], pos: [0, 0.15, 0], color: saddle, metal: 0.2, rough: 0.26, emit: 0.15 },
      { t: "torus", R: 0.15, r: 0.03, pos: [0, 0.14, 0], color: "#f5c542", metal: 0.88, rough: 0.13 },
      { t: "capsule", r: 0.045, h: 0.24, pos: [0.17, -0.24, 0.08], rot: [0, 0, -34], color: body, metal: 0.12, rough: 0.28 },
      { t: "capsule", r: 0.045, h: 0.24, pos: [0.17, -0.24, -0.08], rot: [0, 0, -34], color: body, metal: 0.12, rough: 0.28 },
      { t: "capsule", r: 0.045, h: 0.24, pos: [-0.17, -0.24, 0.08], rot: [0, 0, 34], color: body, metal: 0.12, rough: 0.28 },
      { t: "capsule", r: 0.045, h: 0.24, pos: [-0.17, -0.24, -0.08], rot: [0, 0, 34], color: body, metal: 0.12, rough: 0.28 },
      { t: "sphere", r: 0.05, pos: [0.27, -0.36, 0.08], color: "#f5c542", metal: 0.88, rough: 0.14 },
      { t: "sphere", r: 0.05, pos: [0.27, -0.36, -0.08], color: "#f5c542", metal: 0.88, rough: 0.14 },
      { t: "sphere", r: 0.05, pos: [-0.27, -0.36, 0.08], color: "#f5c542", metal: 0.88, rough: 0.14 },
      { t: "sphere", r: 0.05, pos: [-0.27, -0.36, -0.08], color: "#f5c542", metal: 0.88, rough: 0.14 },
      { t: "petal", len: 0.34, wid: 0.15, depth: 0.06, pos: [-0.28, 0.02, 0], rot: [0, 0, 128], color: "#ffd23f", metal: 0.35, rough: 0.26 },
    ],
  };
}

/* подвесной мост: быки, настил, тросы, подвесы, вода, лодочка */
function bridgeParts() {
  const RED = "#e8542f", DARK = "#b93a1e", P = [];
  P.push({ t: "sphere", r: [1.3, 0.14, 0.62], pos: [0, -0.6, 0], color: "#38bdf8", metal: 0.2, rough: 0.2, clear: 0.85 });
  P.push({ t: "sphere", r: [1.05, 0.12, 0.5], pos: [0, -0.54, 0], color: "#0ea5e9", metal: 0.2, rough: 0.22 });
  for (const x of [-0.62, 0.62]) {
    for (const z of [-0.3, 0.3]) {
      P.push({ t: "rbox", w: 0.15, h: 1.42, d: 0.15, rad: 0.04, bevel: 0.025, pos: [x, 0.42, z], color: RED, metal: 0.35, rough: 0.24, clear: 0.85 });
      P.push({ t: "rbox", w: 0.17, h: 0.1, d: 0.17, rad: 0.03, bevel: 0.02, pos: [x, 0.0, z], color: "#f5c542", ...GOLD });
      P.push({ t: "sphere", r: 0.085, pos: [x, 1.16, z], color: "#ffe07a", ...GOLD, emit: 0.35 });
    }
    P.push({ t: "rbox", w: 0.7, h: 0.11, d: 0.62, rad: 0.04, bevel: 0.02, pos: [x, 0.62, 0], color: RED, metal: 0.35, rough: 0.24 });
    P.push({ t: "rbox", w: 0.66, h: 0.1, d: 0.58, rad: 0.04, bevel: 0.02, pos: [x, 0.98, 0], color: RED, metal: 0.35, rough: 0.24 });
    P.push({ t: "rbox", w: 0.72, h: 0.08, d: 0.66, rad: 0.04, bevel: 0.02, pos: [x, 0.44, 0], color: "#f5c542", ...GOLD });
  }
  P.push({ t: "rbox", w: 2.3, h: 0.13, d: 0.64, rad: 0.05, bevel: 0.03, pos: [0, -0.14, 0], color: RED, metal: 0.35, rough: 0.24, clear: 0.85 });
  P.push({ t: "rbox", w: 2.26, h: 0.035, d: 0.3, rad: 0.02, bevel: 0.01, pos: [0, -0.06, 0], color: "#2a2a35", metal: 0.2, rough: 0.35 });
  P.push({ t: "rbox", w: 2.32, h: 0.05, d: 0.06, rad: 0.02, bevel: 0.01, pos: [0, -0.02, 0.33], color: "#f5c542", ...GOLD });
  P.push({ t: "rbox", w: 2.32, h: 0.05, d: 0.06, rad: 0.02, bevel: 0.01, pos: [0, -0.02, -0.33], color: "#f5c542", ...GOLD });
  for (const z of [-0.33, 0.33]) {
    P.push({ t: "rbox", w: 2.2, h: 0.035, d: 0.035, rad: 0.015, bevel: 0.008, pos: [0, 0.14, z], color: "#f5c542", ...GOLD });
    P.push({ t: "row", count: 9, dx: 0.27, parts: [{ t: "rbox", w: 0.035, h: 0.16, d: 0.035, rad: 0.015, bevel: 0.008, pos: [-1.08, 0.08, z], color: "#f5c542", ...GOLD }] });
    P.push({ t: "row", count: 5, dx: 0.48, parts: [{ t: "sphere", r: 0.055, pos: [-0.96, 0.22, z + 0.01], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 1.2 }] });
  }
  const cableY = (x) => {
    const ax = Math.abs(x);
    if (ax <= 0.62) return 0.66 + 0.46 * Math.pow(ax / 0.62, 2);
    return 1.12 + (-0.05 - 1.12) * ((ax - 0.62) / 0.58);
  };
  const xs = [-1.16, -0.62, -0.5, -0.38, -0.26, -0.14, 0, 0.14, 0.26, 0.38, 0.5, 0.62, 1.16];
  for (const z of [-0.31, 0.31]) {
    for (let i = 0; i < xs.length - 1; i++) {
      const a = xs[i], b = xs[i + 1];
      P.push({ t: "rod", from: [a, cableY(a), z], to: [b, cableY(b), z], r: 0.024, color: DARK, metal: 0.5, rough: 0.25 });
    }
    for (const x of [-0.52, -0.36, -0.2, -0.06, 0.08, 0.22, 0.38, 0.52]) {
      P.push({ t: "rod", from: [x, -0.08, z], to: [x, cableY(x), z], r: 0.016, color: DARK, metal: 0.5, rough: 0.25 });
    }
  }
  // лодочка под мостом
  P.push({ t: "rbox", w: 0.36, h: 0.13, d: 0.19, rad: 0.06, bevel: 0.03, pos: [-0.28, -0.48, 0.44], color: "#fff4e0", metal: 0.1, rough: 0.3 });
  P.push({ t: "rod", from: [-0.28, -0.42, 0.44], to: [-0.28, 0.02, 0.44], r: 0.022, color: "#f5c542", ...GOLD });
  P.push({ t: "petal", len: 0.36, wid: 0.22, depth: 0.025, pos: [-0.27, -0.38, 0.46], color: "#fff8ea", metal: 0.05, rough: 0.35 });
  return P;
}

export default {
  /* ================= ЭПИЧЕСКИЕ (101–150) ================= */

  gift: {
    yaw: -24,
    parts: [
      { t: "rbox", w: 1.22, h: 1.0, d: 1.22, rad: 0.1, bevel: 0.06, pos: [0, -0.28, 0], color: "#e0245e", metal: 0.25, rough: 0.18, clear: 0.95 },
      { t: "rbox", w: 1.36, h: 0.32, d: 1.36, rad: 0.1, bevel: 0.06, pos: [0, 0.36, 0], color: "#ff4d7d", metal: 0.3, rough: 0.15, clear: 1 },
      { t: "rbox", w: 0.3, h: 1.0, d: 0.08, rad: 0.03, bevel: 0.02, pos: [0, -0.28, 0.63], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.3, h: 0.34, d: 0.08, rad: 0.03, bevel: 0.02, pos: [0, 0.36, 0.69], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.3, h: 0.08, d: 1.36, rad: 0.03, bevel: 0.02, pos: [0, 0.54, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.36, h: 0.08, d: 0.3, rad: 0.03, bevel: 0.02, pos: [0, 0.54, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.2, r: 0.075, pos: [0.24, 0.73, 0.04], rot: [68, 0, -24], color: "#f5c542", ...GOLD, sym: true },
      { t: "torus", R: 0.13, r: 0.055, pos: [0.14, 0.74, 0.1], rot: [68, 0, -16], color: "#ffe07a", ...GOLD, sym: true },
      { t: "sphere", r: 0.115, pos: [0, 0.72, 0.12], color: "#f5c542", ...GOLD },
      { t: "petal", len: 0.34, wid: 0.18, depth: 0.07, pos: [0.08, 0.68, 0.2], rot: [0, 0, -135], color: "#f5c542", ...GOLD, sym: true },
      { t: "rbox", w: 0.28, h: 0.36, d: 0.04, rad: 0.05, bevel: 0.02, pos: [0.62, -0.12, 0.68], rot: [0, 0, -12], color: "#fff4dc", metal: 0.05, rough: 0.4 },
      { t: "rod", from: [0.48, 0.14, 0.66], to: [0.62, 0.02, 0.7], r: 0.018, color: "#ffe07a", ...GOLD },
      { t: "star", R: 0.085, points: 5, depth: 0.03, bevel: 0.012, pos: [0.62, -0.12, 0.71], rot: [0, 0, -12], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.15, points: 5, depth: 0.05, bevel: 0.02, pos: [0, -0.06, 0.69], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "sphere", r: 0.06, pos: [0, -0.06, 0.75], color: "#e0245e", emit: 0.5, metal: 0.3, rough: 0.06 },
      ...stars([[0.78, 0.72, 0.36, 0.06], [-0.72, 0.58, 0.42, 0.045], [0.86, -0.55, 0.46, 0.05, "#ffe9b0"], [-0.82, -0.62, 0.32, 0.04], [0.16, 0.98, 0.1, 0.04]]),
    ],
  },

  diamond: {
    yaw: -24,
    parts: [
      { t: "gem", R: 0.88, h: 1.3, color: "#bfe9ff", metal: 0.18, rough: 0.05, clear: 1, flat: true, emit: 0.08 },
      { t: "gem", R: 0.54, h: 0.8, color: "#ffffff", metal: 0.12, rough: 0.04, clear: 1, pos: [0, 0.54, 0.08], flat: true, emit: 0.12 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.03, bevel: 0.01, pos: [0.34, 0.72, 0.62], color: "#ffffff", emit: 1.8, metal: 0, rough: 0.05 },
      ...stars([[0.86, 0.66, 0.3, 0.075, "#ffffff", 1.6], [-0.74, 0.8, 0.24, 0.05, "#dff6ff", 1.3], [0.58, -0.58, 0.5, 0.055, "#ffffff", 1.1], [-0.66, -0.5, 0.36, 0.038, "#e0f2ff", 1.0]]),
    ],
  },

  crown: {
    yaw: -24,
    parts: [
      { t: "cyl", rt: 0.72, rb: 0.78, h: 0.34, pos: [0, -0.35, 0], color: "#f5c542", ...GOLD, clear: 0.7 },
      { t: "torus", R: 0.77, r: 0.09, pos: [0, -0.17, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "ring", count: 5, radius: 0.6, plane: "xz", parts: [
        { t: "cone", r: 0.16, h: 0.62, pos: [0, 0.34, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.1, pos: [0, 0.68, 0], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.45 },
      ] },
      { t: "sphere", r: 0.15, pos: [0, 0.02, 0.74], color: "#e0245e", metal: 0.35, rough: 0.07, emit: 0.45 },
      { t: "sphere", r: 0.11, pos: [0.64, 0.0, 0.38], color: "#3b82f6", metal: 0.35, rough: 0.07, emit: 0.4, sym: true },
      { t: "sphere", r: 0.1, pos: [0, -0.32, 0.86], color: "#10b981", metal: 0.35, rough: 0.07, emit: 0.4 },
      ...stars([[0.92, 0.7, 0.3, 0.06], [-0.84, 0.74, 0.28, 0.045], [0.56, -0.56, 0.55, 0.04], [-0.62, -0.5, 0.46, 0.035]]),
    ],
  },

  phoenix: {
    yaw: -20,
    parts: [
      { t: "torus", R: 0.98, r: 0.05, arc: 300, rot: [0, 0, 120], pos: [0, 0.05, -0.55], color: "#e8a51c", ...GOLD, emit: 0.6 },
      // хвост
      { t: "petal", len: 0.95, wid: 0.38, depth: 0.1, pos: [0, -0.26, -0.2], rot: [0, 0, 143], color: "#d81b4a", metal: 0.2, rough: 0.22, emit: 0.3 },
      { t: "petal", len: 0.95, wid: 0.38, depth: 0.1, pos: [0, -0.26, -0.2], rot: [0, 0, 217], color: "#d81b4a", metal: 0.2, rough: 0.22, emit: 0.3 },
      { t: "petal", len: 1.15, wid: 0.44, depth: 0.1, pos: [0, -0.28, -0.12], rot: [0, 0, 160], color: "#f97316", metal: 0.2, rough: 0.22, emit: 0.35 },
      { t: "petal", len: 1.15, wid: 0.44, depth: 0.1, pos: [0, -0.28, -0.12], rot: [0, 0, 200], color: "#f97316", metal: 0.2, rough: 0.22, emit: 0.35 },
      { t: "petal", len: 1.35, wid: 0.46, depth: 0.11, pos: [0, -0.3, -0.04], rot: [0, 0, 180], color: "#fbbf24", metal: 0.25, rough: 0.2, emit: 0.45 },
      { t: "sphere", r: 0.08, pos: [0, -1.66, 0.0], color: "#ffe07a", emit: 1.3, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.04, pos: [0, -1.68, 0.08], color: "#38bdf8", emit: 1.5, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.065, pos: [0.4, -1.4, -0.06], color: "#ffe07a", emit: 1.2, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.03, pos: [0.41, -1.42, 0.02], color: "#38bdf8", emit: 1.4, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.065, pos: [-0.4, -1.4, -0.06], color: "#ffe07a", emit: 1.2, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.03, pos: [-0.41, -1.42, 0.02], color: "#38bdf8", emit: 1.4, metal: 0, rough: 0.06 },
      // крылья
      { t: "petal", len: 1.0, wid: 0.4, depth: 0.09, pos: [0.16, 0.22, -0.16], rot: [0, 0, -30], color: "#d81b4a", metal: 0.2, rough: 0.22, emit: 0.3, sym: true },
      { t: "petal", len: 1.22, wid: 0.46, depth: 0.1, pos: [0.2, 0.1, -0.1], rot: [0, 0, -55], color: "#f97316", metal: 0.2, rough: 0.22, emit: 0.35, sym: true },
      { t: "petal", len: 1.0, wid: 0.4, depth: 0.09, pos: [0.26, 0.0, -0.02], rot: [0, 0, -82], color: "#fb923c", metal: 0.22, rough: 0.2, emit: 0.4, sym: true },
      { t: "petal", len: 0.72, wid: 0.32, depth: 0.08, pos: [0.32, -0.08, 0.06], rot: [0, 0, -104], color: "#fbbf24", metal: 0.25, rough: 0.18, emit: 0.5, sym: true },
      // тело
      { t: "sphere", r: [0.38, 0.44, 0.35], pos: [0, 0.02, 0.04], color: "#f04a1a", metal: 0.22, rough: 0.2, clear: 0.9, emit: 0.3 },
      { t: "sphere", r: [0.28, 0.32, 0.2], pos: [0, 0.0, 0.28], color: "#fbbf24", metal: 0.28, rough: 0.18, emit: 0.5 },
      { t: "sphere", r: [0.2, 0.28, 0.2], pos: [0, 0.46, 0.1], color: "#f97316", metal: 0.22, rough: 0.2, emit: 0.3 },
      { t: "sphere", r: [0.27, 0.26, 0.26], pos: [0, 0.76, 0.16], color: "#fb923c", metal: 0.22, rough: 0.2, clear: 0.95, emit: 0.32 },
      { t: "cone", r: 0.1, h: 0.34, pos: [0, 0.69, 0.46], rot: [96, 0, 0], color: "#f5c542", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.065, pos: [0.15, 0.83, 0.37], color: "#241a2e", metal: 0.25, rough: 0.08, sym: true },
      { t: "sphere", r: 0.026, pos: [0.17, 0.86, 0.41], color: "#ffffff", emit: 1.5, metal: 0, rough: 0.05, sym: true },
      // хохолок
      { t: "petal", len: 0.58, wid: 0.19, depth: 0.07, pos: [0, 0.94, 0.04], rot: [0, 0, 0], color: "#fbbf24", metal: 0.28, rough: 0.2, emit: 0.55 },
      { t: "petal", len: 0.48, wid: 0.17, depth: 0.07, pos: [0.08, 0.92, 0.02], rot: [0, 0, -28], color: "#f97316", metal: 0.24, rough: 0.2, emit: 0.45, sym: true },
      // лапки
      { t: "rod", from: [0.15, -0.36, 0.2], to: [0.15, -0.54, 0.26], r: 0.04, color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.07, pos: [0.15, -0.58, 0.3], color: "#f5c542", ...GOLD, emit: 0.3 },
      { t: "cone", r: 0.032, h: 0.13, pos: [0.19, -0.62, 0.38], rot: [70, 0, -16], color: "#ffe07a", ...GOLD },
      { t: "cone", r: 0.032, h: 0.13, pos: [0.11, -0.62, 0.38], rot: [70, 0, 16], color: "#ffe07a", ...GOLD },
      { t: "rod", from: [-0.15, -0.36, 0.2], to: [-0.15, -0.54, 0.26], r: 0.04, color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.07, pos: [-0.15, -0.58, 0.3], color: "#f5c542", ...GOLD, emit: 0.3 },
      { t: "cone", r: 0.032, h: 0.13, pos: [-0.19, -0.62, 0.38], rot: [70, 0, 16], color: "#ffe07a", ...GOLD },
      { t: "cone", r: 0.032, h: 0.13, pos: [-0.11, -0.62, 0.38], rot: [70, 0, -16], color: "#ffe07a", ...GOLD },
      // искры
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.72, 0.98, 0.32], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.84, 0.74, 0.34, 0.06, "#ffe07a", 1.6], [-0.82, 0.68, 0.34, 0.05, "#ffd6a0", 1.5], [0.86, -0.5, 0.4, 0.05, "#ffb020", 1.5], [-0.84, -0.54, 0.38, 0.045, "#ffe07a", 1.4], [0.2, 1.3, 0.16, 0.045, "#fffbe0", 1.5], [-0.68, 1.1, 0.24, 0.04, "#ffb020", 1.4], [0.5, -1.46, 0.34, 0.04, "#ffb020", 1.4], [-0.42, -1.5, 0.34, 0.035, "#fffbe0", 1.3]]),
    ],
  },

  unicorn: {
    yaw: -22,
    parts: [
      { t: "sphere", r: [0.4, 0.52, 0.4], pos: [0, -0.56, -0.08], color: "#fff6fb", metal: 0.08, rough: 0.22, clear: 0.9 },
      { t: "sphere", r: [0.3, 0.3, 0.26], pos: [0, -0.82, 0.05], color: "#ffe4f1", metal: 0.06, rough: 0.26 },
      { t: "sphere", r: [0.58, 0.54, 0.56], pos: [0, 0.19, 0.1], color: "#fff6fb", metal: 0.08, rough: 0.2, clear: 1 },
      { t: "sphere", r: [0.36, 0.29, 0.38], pos: [0, -0.07, 0.54], color: "#ffe4f1", metal: 0.06, rough: 0.24 },
      { t: "sphere", r: 0.045, pos: [0.12, 0.0, 0.86], color: "#f472b6", rough: 0.2, sym: true },
      { t: "cone", r: 0.16, h: 0.74, pos: [0, 0.94, 0.06], rot: [14, 0, 0], color: "#f5b81e", ...GOLD, emit: 0.3 },
      { t: "torus", R: 0.185, r: 0.04, pos: [0, 0.8, 0.1], rot: [76, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "torus", R: 0.135, r: 0.032, pos: [0, 0.99, 0.13], rot: [76, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "torus", R: 0.085, r: 0.024, pos: [0, 1.16, 0.15], rot: [76, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "star", R: 0.11, points: 4, inner: 0.3, depth: 0.03, bevel: 0.01, pos: [0, 1.36, 0.17], color: "#fff6c8", emit: 1.5, metal: 0, rough: 0.05 },
      { t: "petal", len: 0.36, wid: 0.22, depth: 0.09, pos: [0.38, 0.68, -0.06], rot: [0, 0, -20], color: "#fff6fb", metal: 0.08, rough: 0.24, sym: true },
      { t: "petal", len: 0.22, wid: 0.12, depth: 0.06, pos: [0.38, 0.7, 0.0], rot: [0, 0, -20], color: "#ffb7d5", metal: 0.06, rough: 0.26, sym: true },
      { t: "sphere", r: [0.1, 0.12, 0.07], pos: [0.33, 0.27, 0.53], color: "#2a1c36", metal: 0.25, rough: 0.06, clear: 1, sym: true },
      { t: "sphere", r: 0.036, pos: [0.36, 0.32, 0.59], color: "#ffffff", emit: 1.3, metal: 0, rough: 0.04, sym: true },
      { t: "sphere", r: [0.1, 0.06, 0.035], pos: [0.42, 0.1, 0.54], color: "#ff9ec4", metal: 0, rough: 0.3, opacity: 0.75, sym: true },
      { t: "drop", r: 0.15, h: 0.46, pos: [0.58, 0.48, -0.18], rot: [18, 0, -32], color: "#ff8fc0", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.16, h: 0.48, pos: [0.66, 0.22, -0.22], rot: [16, 0, -38], color: "#c084fc", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.15, h: 0.46, pos: [0.66, -0.04, -0.24], rot: [14, 0, -42], color: "#60a5fa", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.14, h: 0.44, pos: [0.56, -0.32, -0.22], rot: [10, 0, -40], color: "#34d399", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.12, h: 0.38, pos: [0.44, -0.58, -0.16], rot: [8, 0, -34], color: "#fde047", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.14, h: 0.4, pos: [0.28, 0.52, -0.46], rot: [22, 0, -16], color: "#ff8fc0", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.13, h: 0.38, pos: [0.3, 0.24, -0.52], rot: [18, 0, -22], color: "#c084fc", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "drop", r: 0.13, h: 0.38, pos: [0.28, -0.04, -0.54], rot: [14, 0, -26], color: "#60a5fa", metal: 0.08, rough: 0.28, emit: 0.2, clear: 0.7 },
      { t: "petal", len: 0.36, wid: 0.2, depth: 0.09, pos: [0.04, 0.62, 0.36], rot: [24, 0, -34], color: "#ff8fc0", metal: 0.08, rough: 0.28, emit: 0.25 },
      { t: "petal", len: 0.3, wid: 0.17, depth: 0.08, pos: [0.16, 0.62, 0.32], rot: [20, 0, -48], color: "#c084fc", metal: 0.08, rough: 0.28, emit: 0.25 },
      { t: "torus", R: 0.43, r: 0.075, pos: [0, -0.44, -0.02], rot: [86, 0, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.11, pos: [0, -0.45, 0.42], color: "#e0245e", emit: 0.45, metal: 0.35, rough: 0.06 },
      ...stars([[0.86, 0.72, 0.3, 0.06, "#fffbe0", 1.5], [-0.74, 0.66, 0.3, 0.05, "#ffd6ec", 1.3], [0.82, -0.38, 0.34, 0.045, "#c4b5fd", 1.3], [-0.68, -0.24, 0.34, 0.04, "#fffbe0", 1.2], [0.58, 1.06, 0.1, 0.04, "#fffbe0", 1.2]]),
    ],
  },

  sakura: {
    yaw: -18,
    parts: [
      { t: "rod", from: [-0.86, -0.86, -0.12], to: [-0.46, -0.12, -0.06], r: 0.085, color: "#6d4428", metal: 0.04, rough: 0.55 },
      { t: "rod", from: [-0.46, -0.12, -0.06], to: [0.02, 0.34, 0.0], r: 0.075, color: "#7a4c2c", metal: 0.04, rough: 0.55 },
      { t: "rod", from: [0.02, 0.34, 0.0], to: [0.58, 0.66, -0.06], r: 0.058, color: "#6d4428", metal: 0.04, rough: 0.55 },
      { t: "rod", from: [0.02, 0.34, 0.0], to: [-0.14, 0.78, -0.1], r: 0.05, color: "#7a4c2c", metal: 0.04, rough: 0.55 },
      { t: "rod", from: [-0.46, -0.12, -0.06], to: [-0.76, 0.22, 0.1], r: 0.052, color: "#7a4c2c", metal: 0.04, rough: 0.55 },
      { t: "rod", from: [0.02, 0.34, 0.0], to: [0.34, 0.12, 0.16], r: 0.042, color: "#6d4428", metal: 0.04, rough: 0.55 },
      { t: "leaf", len: 0.5, wid: 0.26, depth: 0.05, pos: [-0.58, -0.36, 0.08], rot: [0, 0, 42], color: "#35c96a", metal: 0.06, rough: 0.38, double: true },
      { t: "leaf", len: 0.44, wid: 0.24, depth: 0.05, pos: [-0.7, 0.06, 0.02], rot: [0, 0, 76], color: "#2fbf5b", metal: 0.06, rough: 0.38, double: true },
      { t: "leaf", len: 0.42, wid: 0.22, depth: 0.05, pos: [0.4, 0.34, 0.06], rot: [0, 0, -32], color: "#35c96a", metal: 0.06, rough: 0.38, double: true },
      blossom(0.62, 0.66, 0.16, 1.0, 8, -8),
      blossom(-0.76, 0.3, 0.18, 0.9, -12, 10),
      blossom(-0.14, 0.88, 0.08, 0.82, 4, 0),
      blossom(0.28, 0.18, 0.34, 0.72, 16, 12),
      { t: "sphere", r: 0.1, pos: [0.82, 0.42, 0.06], color: "#ff8fbb", emit: 0.15, metal: 0.08, rough: 0.3 },
      { t: "sphere", r: 0.09, pos: [0.76, 0.34, 0.06], color: "#2fbf5b", metal: 0.06, rough: 0.4 },
      { t: "sphere", r: 0.085, pos: [-0.4, 0.62, -0.02], color: "#ff8fbb", emit: 0.15, metal: 0.08, rough: 0.3 },
      { t: "sphere", r: 0.075, pos: [-0.36, 0.68, -0.02], color: "#2fbf5b", metal: 0.06, rough: 0.4 },
      { t: "petal", len: 0.16, wid: 0.1, depth: 0.03, pos: [0.7, -0.66, 0.35], rot: [0, 0, -110], color: "#ffb3cf", metal: 0.05, rough: 0.3 },
      { t: "petal", len: 0.14, wid: 0.09, depth: 0.03, pos: [0.48, -0.82, 0.36], rot: [0, 0, -70], color: "#ffd0e2", metal: 0.05, rough: 0.3 },
      { t: "petal", len: 0.13, wid: 0.085, depth: 0.03, pos: [-0.24, -0.9, 0.32], rot: [0, 0, 30], color: "#ffb3cf", metal: 0.05, rough: 0.3 },
      ...stars([[0.84, 0.86, 0.2, 0.055], [-0.88, 0.62, 0.2, 0.05], [0.06, -0.44, 0.42, 0.04, "#fffbe0", 1.2], [0.94, -0.28, 0.28, 0.04, "#ffd0e2", 0.9], [-0.6, 0.94, 0.14, 0.04, "#fffbe0", 1.2]]),
    ],
  },

  moon: {
    yaw: -20,
    parts: [
      { t: "group", pos: [0, 0.05, 0], rot: [0, 0, -12], parts: [
        { t: "extrude", pts: crescentPts(1.05, 0.86, 0.52, 22), depth: 0.42, bevel: 0.08, pos: [0, 0, 0], color: "#ffe9a8", metal: 0.35, rough: 0.18, clear: 1, emit: 0.22 },
        { t: "extrude", pts: crescentPts(0.9, 0.73, 0.45, 20), depth: 0.1, bevel: 0.04, pos: [0, 0.0, 0.26], color: "#fff6d6", metal: 0.3, rough: 0.12, emit: 0.35 },
        { t: "torus", R: 0.075, r: 0.022, arc: 180, rot: [0, 0, 180], pos: [-0.82, 0.12, 0.38], color: "#6d4428", metal: 0.1, rough: 0.3 },
        { t: "torus", R: 0.075, r: 0.022, arc: 180, rot: [0, 0, 180], pos: [-0.5, 0.1, 0.38], color: "#6d4428", metal: 0.1, rough: 0.3 },
        { t: "sphere", r: [0.075, 0.045, 0.035], pos: [-0.88, -0.08, 0.38], color: "#ff9ec4", metal: 0, rough: 0.3, opacity: 0.75 },
        { t: "sphere", r: [0.075, 0.045, 0.035], pos: [-0.44, -0.1, 0.38], color: "#ff9ec4", metal: 0, rough: 0.3, opacity: 0.75 },
        { t: "torus", R: 0.1, r: 0.026, arc: 140, rot: [0, 0, 200], pos: [-0.66, -0.1, 0.39], color: "#6d4428", metal: 0.1, rough: 0.3 },
        ...stars([[0.1, 0.73, 0.52, 0.05, "#fff6c8", 1.4], [0.03, 0.56, 0.54, 0.035, "#fff6c8", 1.1]]),
      ] },
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.05, bevel: 0.015, pos: [0.72, 0.58, 0.3], color: "#fff2b0", emit: 1.4, metal: 0.2, rough: 0.1 },
      { t: "star", R: 0.1, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.28, 0.96, 0.18], color: "#fff6d6", emit: 1.2, metal: 0.2, rough: 0.1, rot: [0, 0, 20] },
      { t: "sphere", r: [0.3, 0.17, 0.2], pos: [0.52, -0.66, 0.24], color: "#e6efff", metal: 0.04, rough: 0.35, clear: 0.4 },
      { t: "sphere", r: [0.23, 0.14, 0.16], pos: [0.82, -0.62, 0.14], color: "#dbeafe", metal: 0.04, rough: 0.35, clear: 0.4 },
      { t: "sphere", r: [0.17, 0.11, 0.13], pos: [0.32, -0.8, 0.3], color: "#f1f6ff", metal: 0.04, rough: 0.35, clear: 0.4 },
      ...stars([[0.96, 0.2, 0.32, 0.05, "#fffbe0", 1.3], [0.44, 0.94, 0.26, 0.045, "#fffbe0", 1.3], [0.9, -0.3, 0.3, 0.04, "#ffe9b0", 1.1], [0.24, -0.98, 0.34, 0.045, "#fffbe0", 1.2], [-0.34, -0.86, 0.3, 0.04, "#ffe9b0", 1.1]]),
    ],
  },

  lightning: {
    yaw: -22,
    parts: [
      { t: "sphere", r: [0.42, 0.32, 0.36], pos: [0, 0.78, 0], color: "#5b5bd6", metal: 0.2, rough: 0.35, emit: 0.12 },
      { t: "sphere", r: [0.3, 0.24, 0.28], pos: [0.42, 0.7, 0.02], color: "#6d6df0", metal: 0.2, rough: 0.35, emit: 0.12, sym: true },
      { t: "sphere", r: [0.27, 0.22, 0.24], pos: [0.2, 0.88, -0.06], color: "#818cf8", metal: 0.2, rough: 0.35, emit: 0.15 },
      { t: "sphere", r: [0.22, 0.2, 0.22], pos: [-0.22, 0.92, -0.04], color: "#a5b4fc", metal: 0.2, rough: 0.35, emit: 0.18 },
      { t: "extrude", shape: "bolt", depth: 0.3, bevel: 0.06, pos: [0, -0.14, 0.05], scale: [1.0, 0.74, 1], color: "#ffd23f", metal: 0.35, rough: 0.12, emit: 1.0 },
      { t: "extrude", shape: "bolt", depth: 0.12, bevel: 0.03, pos: [0, -0.16, 0.22], scale: [0.46, 0.58, 1], color: "#fff6c8", metal: 0.1, rough: 0.1, emit: 1.7 },
      { t: "extrude", shape: "bolt", depth: 0.16, bevel: 0.04, pos: [-0.52, 0.04, 0.14], rot: [0, 0, 26], scale: [0.4, 0.42, 1], color: "#ffe07a", metal: 0.25, rough: 0.12, emit: 1.2 },
      { t: "extrude", shape: "bolt", depth: 0.16, bevel: 0.04, pos: [0.5, 0.0, 0.14], rot: [0, 0, -24], scale: [0.44, 0.44, 1], color: "#ffe07a", metal: 0.25, rough: 0.12, emit: 1.2 },
      { t: "torus", R: 0.2, r: 0.024, arc: 150, rot: [0, 0, 40], pos: [-0.42, 0.32, 0.4], color: "#c4b5fd", emit: 1.3, metal: 0.2, rough: 0.1 },
      { t: "torus", R: 0.16, r: 0.022, arc: 140, rot: [0, 0, 210], pos: [0.48, 0.28, 0.42], color: "#93c5fd", emit: 1.3, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: [0.3, 0.12, 0.26], pos: [0, 0.58, 0.24], color: "#fff2b0", opacity: 0.35, emit: 1.2, metal: 0, rough: 0.2 },
      ...stars([[0.78, 0.62, 0.32, 0.06, "#fff6c8", 1.6], [-0.74, 0.66, 0.3, 0.05, "#e0e7ff", 1.4], [0.66, -0.68, 0.34, 0.05, "#ffe07a", 1.4], [-0.6, -0.74, 0.32, 0.04, "#c4b5fd", 1.3], [0.14, -1.0, 0.3, 0.045, "#fffbe0", 1.5], [-0.2, 1.02, 0.12, 0.035, "#fffbe0", 1.2]]),
    ],
  },

  pearl: {
    yaw: -22,
    parts: [
      // задняя створка-веер
      { t: "ring", count: 5, radius: 0.14, plane: "xy", start: 15, arc: 150, z: -0.34, pos: [0, 0.12, 0], parts: [
        { t: "petal", len: 1.12, wid: 0.38, depth: 0.1, color: "#f48fb1", metal: 0.35, rough: 0.18, clear: 0.85 },
      ] },
      { t: "ring", count: 4, radius: 0.14, plane: "xy", start: 33.75, arc: 112.5, z: -0.34, pos: [0, 0.12, 0], parts: [
        { t: "petal", len: 1.0, wid: 0.34, depth: 0.11, color: "#ffe0ec", metal: 0.35, rough: 0.16, clear: 0.9 },
      ] },
      { t: "sphere", r: [0.36, 0.36, 0.18], pos: [0, 0.06, -0.34], color: "#f7a8c4", metal: 0.35, rough: 0.2 },
      // нижняя чаша-ракушка
      { t: "lathe", profile: [[0.02, -0.26], [0.5, -0.24], [0.76, -0.1], [0.82, 0.08], [0.78, 0.2]], seg: 36, pos: [0, -0.52, 0.2], color: "#f48fb1", metal: 0.38, rough: 0.16, clear: 0.9 },
      { t: "lathe", profile: [[0.02, -0.2], [0.42, -0.18], [0.64, -0.06], [0.7, 0.08], [0.66, 0.18]], seg: 36, pos: [0, -0.52, 0.2], color: "#ffe0ec", metal: 0.3, rough: 0.14, clear: 0.9 },
      { t: "cyl", rt: 0.56, rb: 0.66, h: 0.14, pos: [0, -0.84, 0.2], color: "#2a1b4e", metal: 0.3, rough: 0.3 },
      { t: "torus", R: 0.58, r: 0.07, pos: [0, -0.77, 0.2], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // жемчужина
      { t: "sphere", r: 0.58, pos: [0, -0.08, 0.12], color: "#fff4f7", metal: 0.38, rough: 0.03, clear: 1, emit: 0.38 },
      { t: "sphere", r: 0.66, pos: [0, -0.08, 0.12], color: "#ffd0e4", opacity: 0.16, emit: 0.6, metal: 0, rough: 0.2, clear: 0.2 },
      { t: "sphere", r: 0.1, pos: [0.3, 0.18, 0.55], color: "#ffffff", emit: 1.4, metal: 0, rough: 0.03 },
      { t: "sphere", r: 0.05, pos: [0.41, 0.02, 0.54], color: "#ffffff", emit: 1.0, metal: 0, rough: 0.03 },
      { t: "sphere", r: [0.13, 0.13, 0.11], pos: [-0.52, -0.48, 0.44], color: "#fff0f5", metal: 0.35, rough: 0.05, emit: 0.3 },
      { t: "sphere", r: [0.11, 0.11, 0.1], pos: [0.55, -0.46, 0.4], color: "#fff0f5", metal: 0.35, rough: 0.05, emit: 0.3 },
      { t: "sphere", r: [0.09, 0.09, 0.08], pos: [0.18, -0.6, 0.56], color: "#fff0f5", metal: 0.35, rough: 0.05, emit: 0.3 },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.72, 0.86, 0.3], color: "#fff6d6", emit: 1.5, metal: 0.2, rough: 0.1 },
      ...stars([[0.94, 0.4, 0.3, 0.055, "#fffbe0", 1.5], [-0.92, 0.82, 0.24, 0.05, "#fffbe0", 1.4], [0.72, -0.68, 0.58, 0.045, "#ffe4ec", 1.2], [-0.8, -0.58, 0.5, 0.04, "#fffbe0", 1.2], [0.16, 1.24, 0.28, 0.045, "#ffe4ec", 1.3], [-0.96, 0.3, 0.3, 0.04, "#ffe4ec", 1.1]]),
    ],
  },

  crystal: {
    yaw: -24,
    parts: [
      { t: "icosa", r: 0.62, detail: 1, pos: [0, -0.76, 0], flat: true, color: "#3b2a6e", metal: 0.25, rough: 0.45, clear: 0.2 },
      { t: "torus", R: 0.66, r: 0.075, pos: [0, -0.86, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "crystal", r: 0.44, tall: 2.1, pos: [0, 0.14, 0], rot: [0, 18, 0], flat: true, color: "#b388ff", metal: 0.35, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "crystal", r: 0.3, tall: 1.8, pos: [-0.44, -0.1, 0.1], rot: [0, 18, 20], flat: true, color: "#7dd3fc", metal: 0.35, rough: 0.06, clear: 1, emit: 0.5 },
      { t: "crystal", r: 0.3, tall: 1.7, pos: [0.45, -0.14, 0], rot: [0, 18, -22], flat: true, color: "#f0abfc", metal: 0.35, rough: 0.06, clear: 1, emit: 0.5 },
      { t: "crystal", r: 0.2, tall: 1.5, pos: [-0.18, -0.25, 0.42], rot: [18, 0, 12], flat: true, color: "#c4b5fd", metal: 0.35, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "crystal", r: 0.18, tall: 1.4, pos: [0.24, -0.3, 0.36], rot: [-14, 0, -10], flat: true, color: "#93c5fd", metal: 0.35, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "crystal", r: 0.14, tall: 1.3, pos: [0.06, -0.38, 0.52], rot: [20, 0, -4], flat: true, color: "#e9d5ff", metal: 0.3, rough: 0.05, clear: 1, emit: 0.6 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.64, 0.72, 0.34], color: "#e9d5ff", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.8, 0.5, 0.42, 0.06, "#fffbe0", 1.6], [-0.8, 0.66, 0.36, 0.05, "#d8b4fe", 1.4], [0.74, -0.6, 0.46, 0.05, "#93c5fd", 1.3], [-0.66, -0.66, 0.4, 0.045, "#fffbe0", 1.2], [0.1, 1.18, 0.16, 0.04, "#fffbe0", 1.3], [-0.44, -0.14, 0.62, 0.04, "#e9d5ff", 1.2]]),
    ],
  },

  ruby: {
    yaw: -22,
    parts: [
      { t: "cyl", rt: 0.56, rb: 0.7, h: 0.18, pos: [0, -0.9, 0], color: "#2a1b4e", metal: 0.3, rough: 0.3 },
      { t: "cyl", rt: 0.5, rb: 0.58, h: 0.12, pos: [0, -0.76, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.63, r: 0.075, pos: [0, -0.68, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "gem", R: 0.86, h: 1.28, pos: [0, 0.02, 0], color: "#e11d48", metal: 0.4, rough: 0.05, clear: 1, flat: true, emit: 0.32 },
      { t: "gem", R: 0.5, h: 0.76, pos: [0, 0.48, 0.1], color: "#ff5c7a", metal: 0.3, rough: 0.04, clear: 1, flat: true, emit: 0.38 },
      { t: "torus", R: 0.7, r: 0.075, pos: [0, -0.14, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "ring", count: 4, radius: 0.64, plane: "xz", start: 45, y: -0.22, parts: [
        { t: "cone", r: 0.075, h: 0.3, pos: [0, 0.12, 0.02], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.07, pos: [0, 0.3, 0.02], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.4 },
      ] },
      { t: "sphere", r: 0.13, pos: [-0.7, -0.52, 0.34], color: "#ff3d6e", metal: 0.35, rough: 0.06, emit: 0.45 },
      { t: "sphere", r: 0.11, pos: [0.7, -0.52, 0.34], color: "#ff3d6e", metal: 0.35, rough: 0.06, emit: 0.45 },
      { t: "sphere", r: 0.09, pos: [0, -0.56, 0.66], color: "#ffd23f", metal: 0.4, rough: 0.08, emit: 0.4 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.6, 0.74, 0.42], color: "#ffd6dd", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.84, 0.5, 0.36, 0.06, "#fffbe0", 1.6], [-0.8, 0.62, 0.34, 0.05, "#ffd6dd", 1.4], [0.7, -0.66, 0.46, 0.045, "#ffd6dd", 1.3], [-0.72, -0.62, 0.42, 0.045, "#fffbe0", 1.2], [0.1, 1.02, 0.2, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  emerald: {
    yaw: -20,
    parts: [
      { t: "cyl", rt: 0.62, rb: 0.74, h: 0.18, pos: [0, -0.92, 0], color: "#1f1633", metal: 0.35, rough: 0.3 },
      { t: "cyl", rt: 0.56, rb: 0.62, h: 0.12, pos: [0, -0.79, 0], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.66, r: 0.07, pos: [0, -0.72, 0], rot: [90, 0, 0], color: "#ffd24a", ...GOLD, emit: 0.2 },
      { t: "group", pos: [0, 0.02, 0], rot: [0, -26, 0], parts: [
        { t: "extrude", pts: [[-0.46, -0.62], [0.46, -0.62], [0.65, -0.46], [0.65, 0.46], [0.46, 0.62], [-0.46, 0.62], [-0.65, 0.46], [-0.65, -0.46]], depth: 0.54, bevel: 0.09, pos: [0, 0, 0], color: "#065f46", metal: 0.42, rough: 0.07, clear: 1, flat: true, emit: 0.1 },
        { t: "extrude", pts: [[-0.46, -0.62], [0.46, -0.62], [0.65, -0.46], [0.65, 0.46], [0.46, 0.62], [-0.46, 0.62], [-0.65, 0.46], [-0.65, -0.46]], depth: 0.14, bevel: 0.05, pos: [0, 0, 0.34], scale: [0.8, 0.8, 1], color: "#059669", metal: 0.42, rough: 0.06, clear: 1, flat: true, emit: 0.18 },
        { t: "extrude", pts: [[-0.46, -0.62], [0.46, -0.62], [0.65, -0.46], [0.65, 0.46], [0.46, 0.62], [-0.46, 0.62], [-0.65, 0.46], [-0.65, -0.46]], depth: 0.12, bevel: 0.045, pos: [0, 0, 0.47], scale: [0.58, 0.58, 1], color: "#10b981", metal: 0.4, rough: 0.05, clear: 1, flat: true, emit: 0.24 },
        { t: "extrude", pts: [[-0.46, -0.62], [0.46, -0.62], [0.65, -0.46], [0.65, 0.46], [0.46, 0.62], [-0.46, 0.62], [-0.65, 0.46], [-0.65, -0.46]], depth: 0.09, bevel: 0.035, pos: [0, 0, 0.58], scale: [0.36, 0.36, 1], color: "#34d399", metal: 0.35, rough: 0.04, clear: 1, flat: true, emit: 0.3 },
        { t: "sphere", r: 0.09, pos: [0.55, 0.52, 0.3], color: "#e8a51c", ...GOLD, emit: 0.2 },
        { t: "sphere", r: 0.09, pos: [-0.55, 0.52, 0.3], color: "#e8a51c", ...GOLD, emit: 0.2 },
        { t: "sphere", r: 0.09, pos: [0.55, -0.52, 0.3], color: "#e8a51c", ...GOLD, emit: 0.2 },
        { t: "sphere", r: 0.09, pos: [-0.55, -0.52, 0.3], color: "#e8a51c", ...GOLD, emit: 0.2 },
        { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.14, 0.18, 0.68], color: "#eafff4", emit: 1.7, metal: 0.2, rough: 0.08 },
      ] },
      { t: "sphere", r: 0.13, pos: [-0.76, -0.52, 0.36], color: "#10b981", metal: 0.38, rough: 0.06, emit: 0.4 },
      { t: "sphere", r: 0.11, pos: [0.76, -0.52, 0.36], color: "#10b981", metal: 0.38, rough: 0.06, emit: 0.4 },
      { t: "leaf", len: 0.42, wid: 0.22, depth: 0.055, pos: [0.62, -0.72, 0.44], rot: [0, 0, -62], color: "#16a34a", metal: 0.15, rough: 0.32, double: true },
      { t: "leaf", len: 0.42, wid: 0.22, depth: 0.055, pos: [-0.62, -0.72, 0.44], rot: [0, 0, 62], color: "#16a34a", metal: 0.15, rough: 0.32, double: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.86, 0.68, 0.38], color: "#d1fae5", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.5, 0.42, 0.06, "#fffbe0", 1.6], [-0.84, 0.62, 0.4, 0.055, "#d1fae5", 1.5], [0.82, -0.58, 0.46, 0.05, "#a7f3d0", 1.4], [-0.8, -0.56, 0.44, 0.045, "#fffbe0", 1.3], [0.1, 0.98, 0.22, 0.045, "#fffbe0", 1.5], [-0.5, 0.92, 0.3, 0.04, "#d1fae5", 1.4]]),
    ],
  },

  sapphire: {
    yaw: -22,
    parts: [
      { t: "cyl", rt: 0.56, rb: 0.7, h: 0.18, pos: [0, -0.94, 0], color: "#141a3a", metal: 0.35, rough: 0.28 },
      { t: "cyl", rt: 0.52, rb: 0.58, h: 0.12, pos: [0, -0.82, 0], color: "#dfe7f5", ...SILVER },
      { t: "torus", R: 0.62, r: 0.07, pos: [0, -0.74, 0], rot: [90, 0, 0], color: "#f1f5ff", ...SILVER },
      { t: "sphere", r: [0.72, 0.88, 0.5], pos: [0, 0.06, 0], seg: 8, rings: 6, rot: [0, 22.5, 0], flat: true, color: "#1d4ed8", metal: 0.42, rough: 0.05, clear: 1, emit: 0.28 },
      { t: "sphere", r: [0.54, 0.68, 0.34], pos: [0, 0.08, 0.3], seg: 8, rings: 6, rot: [0, 22.5, 0], flat: true, color: "#3b82f6", metal: 0.36, rough: 0.04, clear: 1, emit: 0.36 },
      { t: "star", R: 0.24, points: 4, inner: 0.24, depth: 0.035, bevel: 0.012, pos: [0, 0.14, 0.66], color: "#ffffff", emit: 1.8, metal: 0, rough: 0.04 },
      { t: "ring", count: 4, radius: 0.5, plane: "xz", start: 45, y: -0.82, parts: [
        { t: "rod", from: [0, 0, 0], to: [0, 0.68, 0.22], r: 0.055, color: "#e8eefc", ...SILVER },
        { t: "sphere", r: 0.075, pos: [0, 0.7, 0.23], color: "#ffffff", metal: 0.6, rough: 0.08, emit: 0.35 },
      ] },
      { t: "sphere", r: 0.12, pos: [-0.7, -0.56, 0.36], color: "#93c5fd", metal: 0.35, rough: 0.06, emit: 0.45 },
      { t: "sphere", r: 0.11, pos: [0.7, -0.56, 0.36], color: "#93c5fd", metal: 0.35, rough: 0.06, emit: 0.45 },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.66, 0.76, 0.44], color: "#dbeafe", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.88, 0.48, 0.36, 0.06, "#fffbe0", 1.6], [-0.84, 0.62, 0.34, 0.05, "#dbeafe", 1.4], [0.74, -0.66, 0.46, 0.045, "#bfdbfe", 1.2], [-0.76, -0.62, 0.42, 0.045, "#fffbe0", 1.2], [0.1, 1.04, 0.2, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  amethyst: {
    yaw: -22,
    parts: [
      { t: "lathe", profile: [[0.04, -0.62], [0.55, -0.58], [0.86, -0.36], [0.98, -0.05], [0.94, 0.22], [0.84, 0.34]], seg: 14, pos: [0, -0.05, 0], flat: true, color: "#3b2a5e", metal: 0.22, rough: 0.5, clear: 0.25 },
      { t: "sphere", r: [0.74, 0.16, 0.74], pos: [0, 0.08, 0], color: "#c084fc", emit: 0.55, metal: 0.2, rough: 0.25 },
      { t: "ring", count: 7, radius: 0.78, plane: "xz", y: 0.22, parts: [
        { t: "icosa", r: 0.22, pos: [0, 0, 0], flat: true, color: "#4c3a75", metal: 0.2, rough: 0.5, clear: 0.2 },
      ] },
      { t: "crystal", r: 0.32, tall: 2.2, pos: [0, 0.72, 0], rot: [0, 16, 0], flat: true, color: "#a855f7", metal: 0.35, rough: 0.06, clear: 1, emit: 0.6 },
      { t: "crystal", r: 0.24, tall: 1.9, pos: [-0.36, 0.52, 0.06], rot: [0, 16, 16], flat: true, color: "#c084fc", metal: 0.35, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "crystal", r: 0.24, tall: 1.8, pos: [0.36, 0.54, 0.02], rot: [0, 16, -18], flat: true, color: "#d8b4fe", metal: 0.35, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "crystal", r: 0.2, tall: 1.5, pos: [0, 0.44, 0.34], rot: [22, 0, 4], flat: true, color: "#e9d5ff", metal: 0.35, rough: 0.05, clear: 1, emit: 0.65 },
      { t: "crystal", r: 0.15, tall: 1.3, pos: [-0.2, 0.38, 0.34], rot: [18, 0, 12], flat: true, color: "#f0abfc", metal: 0.35, rough: 0.05, clear: 1, emit: 0.6 },
      { t: "crystal", r: 0.14, tall: 1.2, pos: [0.24, 0.36, 0.32], rot: [16, 0, -10], flat: true, color: "#c4b5fd", metal: 0.35, rough: 0.05, clear: 1, emit: 0.6 },
      { t: "cyl", rt: 0.84, rb: 0.92, h: 0.14, pos: [0, -0.68, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.86, r: 0.075, pos: [0, -0.58, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.86, 0.34], color: "#f3e8ff", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.9, 0.42, 0.36, 0.06, "#fffbe0", 1.6], [-0.88, 0.62, 0.32, 0.05, "#e9d5ff", 1.4], [0.8, -0.56, 0.44, 0.05, "#d8b4fe", 1.3], [-0.8, -0.58, 0.4, 0.045, "#fffbe0", 1.2], [0.14, 1.28, 0.16, 0.045, "#fffbe0", 1.4], [-0.5, 0.98, 0.2, 0.04, "#e9d5ff", 1.2]]),
    ],
  },

  ingot: {
    yaw: -24,
    parts: [
      // задние слитки
      { t: "extrude", pts: [[-0.42, -0.22], [0.42, -0.22], [0.32, 0.22], [-0.32, 0.22]], depth: 0.56, bevel: 0.055, pos: [-0.38, 0.32, -0.24], rot: [0, 0, 4], color: "#d99416", metal: 0.94, rough: 0.11, clear: 0.9, emit: 0.06 },
      { t: "extrude", pts: [[-0.42, -0.22], [0.42, -0.22], [0.32, 0.22], [-0.32, 0.22]], depth: 0.56, bevel: 0.055, pos: [0.38, 0.32, -0.26], rot: [0, 0, -4], color: "#e3a01a", metal: 0.94, rough: 0.11, clear: 0.9, emit: 0.06 },
      { t: "rbox", w: 0.5, h: 0.035, d: 0.46, rad: 0.02, bevel: 0.01, pos: [-0.38, 0.55, -0.24], color: "#ffe07a", metal: 0.82, rough: 0.14, emit: 0.22 },
      { t: "rbox", w: 0.5, h: 0.035, d: 0.46, rad: 0.02, bevel: 0.01, pos: [0.38, 0.55, -0.26], color: "#ffe07a", metal: 0.82, rough: 0.14, emit: 0.22 },
      // верхний слиток
      { t: "extrude", pts: [[-0.48, -0.24], [0.48, -0.24], [0.36, 0.24], [-0.36, 0.24]], depth: 0.6, bevel: 0.06, pos: [0.0, 0.28, 0.02], rot: [0, 0, -2], color: "#f7bd2a", metal: 0.94, rough: 0.09, clear: 1, emit: 0.1 },
      { t: "rbox", w: 0.58, h: 0.04, d: 0.5, rad: 0.02, bevel: 0.012, pos: [0.0, 0.53, 0.02], color: "#fff2b0", metal: 0.82, rough: 0.1, emit: 0.32 },
      { t: "star", R: 0.15, points: 5, depth: 0.045, bevel: 0.015, pos: [0.0, 0.3, 0.4], color: "#fff6c8", emit: 0.7, metal: 0.55, rough: 0.1 },
      { t: "sphere", r: 0.05, pos: [0.0, 0.3, 0.45], color: "#e0245e", emit: 0.65, metal: 0.35, rough: 0.06 },
      // большой передний слиток
      { t: "extrude", pts: [[-0.64, -0.36], [0.64, -0.36], [0.46, 0.32], [-0.46, 0.32]], depth: 0.56, bevel: 0.07, pos: [0.0, -0.3, 0.22], color: "#f0b21e", metal: 0.94, rough: 0.1, clear: 1, emit: 0.08 },
      { t: "rbox", w: 0.86, h: 0.05, d: 0.08, rad: 0.02, bevel: 0.012, pos: [0.0, 0.045, 0.52], color: "#fff2b0", metal: 0.84, rough: 0.12, emit: 0.35 },
      { t: "star", R: 0.21, points: 5, depth: 0.055, bevel: 0.018, pos: [0.0, -0.26, 0.6], color: "#fff6c8", emit: 0.75, metal: 0.55, rough: 0.1 },
      { t: "star", R: 0.11, points: 5, depth: 0.035, bevel: 0.012, pos: [0.0, -0.26, 0.65], color: "#ffe07a", emit: 0.7, metal: 0.5, rough: 0.1 },
      { t: "sphere", r: 0.065, pos: [0.0, -0.26, 0.69], color: "#e0245e", emit: 0.7, metal: 0.35, rough: 0.06 },
      // монеты
      { t: "cyl", rt: 0.15, rb: 0.15, h: 0.07, pos: [0.9, -0.6, 0.42], color: "#ffd24a", ...GOLD, emit: 0.18 },
      { t: "cyl", rt: 0.15, rb: 0.15, h: 0.07, pos: [0.89, -0.53, 0.44], color: "#ffd24a", ...GOLD, emit: 0.18 },
      { t: "cyl", rt: 0.15, rb: 0.15, h: 0.07, pos: [0.91, -0.46, 0.42], color: "#ffe07a", ...GOLD, emit: 0.22 },
      { t: "star", R: 0.07, points: 5, depth: 0.025, bevel: 0.01, rot: [-90, 0, 0], pos: [0.91, -0.42, 0.42], color: "#fff6c8", emit: 0.5, metal: 0.5, rough: 0.1 },
      { t: "cyl", rt: 0.14, rb: 0.14, h: 0.06, pos: [-0.7, -0.56, 0.64], rot: [72, 0, -10], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "star", R: 0.07, points: 5, depth: 0.025, bevel: 0.01, pos: [-0.7, -0.56, 0.7], color: "#fff6c8", emit: 0.5, metal: 0.5, rough: 0.1 },
      // искры
      { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 0.8, 0.34], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.56, 0.4, 0.065, "#fff2b0", 1.7], [-0.9, 0.62, 0.36, 0.06, "#fffbe0", 1.6], [-0.94, 0.1, 0.4, 0.05, "#ffe07a", 1.5], [0.98, 0.1, 0.38, 0.05, "#fffbe0", 1.5], [0.66, 0.9, 0.2, 0.05, "#ffe07a", 1.6], [-0.74, 0.92, 0.22, 0.045, "#fffbe0", 1.5], [0.12, 0.98, 0.16, 0.045, "#fffbe0", 1.5], [-0.16, 0.94, 0.2, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  scepter: {
    yaw: -22,
    parts: [
      { t: "cyl", rt: 0.075, rb: 0.095, h: 1.55, pos: [0, -0.25, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.13, h: 0.26, pos: [0, -1.12, 0], rot: [180, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.1, r: 0.035, pos: [0, -0.98, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.1, rb: 0.1, h: 0.44, pos: [0, -0.42, 0], color: "#7c2d5b", metal: 0.1, rough: 0.55 },
      { t: "torus", R: 0.11, r: 0.028, pos: [0, -0.2, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.11, r: 0.028, pos: [0, -0.64, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.075, pos: [0, -0.42, 0.105], color: "#e0245e", emit: 0.5, metal: 0.35, rough: 0.06 },
      { t: "lathe", profile: [[0.06, 0], [0.26, 0.02], [0.36, 0.12], [0.38, 0.24], [0.3, 0.3], [0.16, 0.32]], seg: 36, pos: [0, 0.48, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.36, r: 0.055, pos: [0, 0.8, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "ring", count: 5, radius: 0.36, plane: "xz", start: 36, y: 0.82, parts: [
        { t: "cone", r: 0.07, h: 0.36, pos: [0, 0.18, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.065, pos: [0, 0.38, 0], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.45 },
      ] },
      { t: "sphere", r: 0.33, pos: [0, 1.02, 0], color: "#38bdf8", metal: 0.38, rough: 0.04, clear: 1, emit: 0.8 },
      { t: "sphere", r: 0.15, pos: [0, 1.1, 0.25], color: "#e0f7ff", emit: 1.3, opacity: 0.8, metal: 0, rough: 0.05 },
      { t: "petal", len: 0.48, wid: 0.2, depth: 0.07, pos: [0.34, 0.86, 0.04], rot: [0, 0, -62], color: "#ffe07a", ...GOLD, emit: 0.3, sym: true },
      { t: "star", R: 0.18, points: 5, depth: 0.05, bevel: 0.018, pos: [0, 1.52, 0.04], color: "#fff2b0", emit: 0.9, metal: 0.6, rough: 0.1 },
      { t: "sphere", r: 0.08, pos: [0, 0.32, 0.11], color: "#38bdf8", emit: 0.5, metal: 0.35, rough: 0.06 },
      ...stars([[0.78, 0.98, 0.3, 0.06, "#e0f7ff", 1.6], [-0.78, 0.92, 0.3, 0.05, "#fffbe0", 1.5], [0.6, 0.34, 0.42, 0.045, "#e0f7ff", 1.3], [-0.6, 0.26, 0.42, 0.04, "#fffbe0", 1.2], [0.1, 1.76, 0.1, 0.04, "#fffbe0", 1.4], [0.42, 1.42, 0.24, 0.04, "#e0f7ff", 1.3]]),
    ],
  },

  shield: {
    yaw: -22,
    parts: [
      { t: "extrude", shape: "shield", depth: 0.26, bevel: 0.1, scale: [1.02, 1.02, 1], pos: [0, 0.0, -0.06], color: "#f5c542", ...GOLD },
      { t: "extrude", shape: "shield", depth: 0.24, bevel: 0.08, scale: [0.9, 0.9, 1], pos: [0, 0.0, 0.1], color: "#1e40af", metal: 0.38, rough: 0.2, clear: 0.95 },
      { t: "extrude", shape: "shield", depth: 0.06, bevel: 0.03, scale: [0.78, 0.78, 1], pos: [0, 0.0, 0.27], color: "#2b52c9", metal: 0.35, rough: 0.18, clear: 0.95 },
      { t: "star", R: 0.34, points: 5, depth: 0.1, bevel: 0.035, pos: [0, 0.06, 0.38], color: "#ffd23f", ...GOLD, emit: 0.42 },
      { t: "star", R: 0.2, points: 5, depth: 0.06, bevel: 0.02, pos: [0, 0.06, 0.45], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.55 },
      { t: "sphere", r: 0.09, pos: [0, 0.06, 0.5], color: "#e0245e", metal: 0.35, rough: 0.06, emit: 0.55 },
      { t: "extrude", shape: "crown", w: 0.52, h: 0.3, spikes: 3, depth: 0.1, bevel: 0.035, pos: [0, 0.74, 0.34], color: "#ffd23f", ...GOLD, emit: 0.35 },
      { t: "sphere", r: 0.07, pos: [0, 0.77, 0.42], color: "#38bdf8", emit: 0.6, metal: 0.35, rough: 0.06 },
      ...stars([[0.7, 0.56, 0.3, 0.055, "#fffbe0", 1.6], [-0.7, 0.56, 0.3, 0.055, "#fffbe0", 1.6], [0.62, -0.66, 0.34, 0.05, "#ffe9b0", 1.4], [-0.62, -0.66, 0.34, 0.05, "#ffe9b0", 1.4], [0.82, 0.02, 0.32, 0.045, "#fffbe0", 1.4], [-0.82, 0.02, 0.32, 0.045, "#fffbe0", 1.4]]),
      { t: "sphere", r: 0.07, pos: [0.68, 0.36, 0.3], color: "#ffd23f", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.07, pos: [-0.68, 0.36, 0.3], color: "#ffd23f", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.07, pos: [0.58, -0.42, 0.32], color: "#ffd23f", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.07, pos: [-0.58, -0.42, 0.32], color: "#ffd23f", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.08, pos: [0, 0.88, 0.24], color: "#ffd23f", ...GOLD, emit: 0.25 },
    ],
  },

  sword: {
    yaw: -24,
    parts: [
      { t: "rbox", w: 0.2, h: 1.55, d: 0.07, rad: 0.04, bevel: 0.03, pos: [0, 0.55, 0], color: "#dfe7f5", ...SILVER },
      { t: "rbox", w: 0.07, h: 1.2, d: 0.025, rad: 0.02, bevel: 0.01, pos: [0, 0.58, 0.045], color: "#f8fbff", metal: 0.6, rough: 0.08, emit: 0.25 },
      { t: "cone", r: 0.13, h: 0.34, pos: [0, 1.48, 0], color: "#eef3ff", ...SILVER },
      { t: "rbox", w: 0.86, h: 0.16, d: 0.16, rad: 0.06, bevel: 0.03, pos: [0, -0.28, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.09, pos: [0.47, -0.28, 0], color: "#f5c542", ...GOLD, sym: true },
      { t: "sphere", r: 0.12, pos: [0, -0.28, 0.14], color: "#e0245e", metal: 0.35, rough: 0.06, emit: 0.5 },
      { t: "torus", R: 0.1, r: 0.022, pos: [0, -0.46, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.09, rb: 0.1, h: 0.62, pos: [0, -0.68, 0], color: "#5b3a22", metal: 0.05, rough: 0.55 },
      { t: "torus", R: 0.1, r: 0.022, pos: [0, -0.58, 0], rot: [90, 0, 0], color: "#4a2c1a", metal: 0.05, rough: 0.5 },
      { t: "torus", R: 0.1, r: 0.022, pos: [0, -0.72, 0], rot: [90, 0, 0], color: "#4a2c1a", metal: 0.05, rough: 0.5 },
      { t: "sphere", r: 0.15, pos: [0, -1.05, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.07, pos: [0, -1.05, 0.14], color: "#38bdf8", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [0.24, 1.3, 0.16], color: "#ffffff", emit: 1.8, metal: 0, rough: 0.05 },
      ...stars([[0.72, 0.86, 0.28, 0.055, "#fffbe0", 1.6], [-0.68, 0.7, 0.3, 0.05, "#e0f2ff", 1.4], [0.54, -0.62, 0.44, 0.045, "#e0f2ff", 1.3], [-0.58, -0.56, 0.4, 0.04, "#fffbe0", 1.2], [0.06, 1.72, 0.08, 0.04, "#fffbe0", 1.4]]),
    ],
  },

  bow: {
    yaw: -24,
    parts: [
      { t: "group", pos: [0.08, 0, 0], rot: [0, 0, -16], parts: [
        { t: "torus", R: 0.82, r: 0.085, arc: 150, rot: [0, 0, -75], pos: [0, 0.02, 0], color: "#b9773f", metal: 0.25, rough: 0.32, clear: 0.8 },
        { t: "torus", R: 0.82, r: 0.035, arc: 150, rot: [0, 0, -75], pos: [0, 0.02, 0.06], color: "#ffd23f", ...GOLD },
        { t: "sphere", r: 0.11, pos: [0.21, 0.82, 0.0], color: "#ffd23f", ...GOLD, emit: 0.35 },
        { t: "sphere", r: 0.11, pos: [0.21, -0.78, 0.0], color: "#ffd23f", ...GOLD, emit: 0.35 },
        { t: "rbox", w: 0.16, h: 0.38, d: 0.17, rad: 0.07, bevel: 0.03, pos: [0.82, 0.02, 0], rot: [0, 0, -6], color: "#7c2d5b", metal: 0.1, rough: 0.55 },
        { t: "rbox", w: 0.2, h: 0.07, d: 0.19, rad: 0.03, bevel: 0.02, pos: [0.82, 0.22, 0], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.2, h: 0.07, d: 0.19, rad: 0.03, bevel: 0.02, pos: [0.82, -0.18, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.08, pos: [0.87, 0.02, 0.11], color: "#38bdf8", emit: 0.55, metal: 0.35, rough: 0.06 },
        // стрела
        { t: "rod", from: [-0.68, 0.04, 0.16], to: [0.66, 0.04, 0.16], r: 0.036, color: "#f6e7c8", metal: 0.12, rough: 0.4 },
        { t: "cone", r: 0.115, h: 0.34, pos: [-0.84, 0.04, 0.16], rot: [0, 0, 90], color: "#ffd23f", ...GOLD, emit: 0.35 },
        { t: "sphere", r: 0.07, pos: [-0.66, 0.04, 0.16], color: "#fff2b0", ...GOLD, emit: 0.25 },
        { t: "petal", len: 0.36, wid: 0.16, depth: 0.04, pos: [0.46, 0.04, 0.16], rot: [0, 0, -104], color: "#e0245e", metal: 0.1, rough: 0.35, emit: 0.2 },
        { t: "petal", len: 0.36, wid: 0.16, depth: 0.04, pos: [0.46, 0.04, 0.16], rot: [0, 0, -76], color: "#e0245e", metal: 0.1, rough: 0.35, emit: 0.2 },
        { t: "petal", len: 0.28, wid: 0.13, depth: 0.04, pos: [0.46, 0.04, 0.14], rot: [0, 0, -90], color: "#ffd23f", metal: 0.2, rough: 0.3, emit: 0.25 },
        { t: "sphere", r: 0.055, pos: [0.66, 0.04, 0.16], color: "#f5c542", ...GOLD, emit: 0.35 },
        // тетива (натянута к хвостовику)
        { t: "rod", from: [0.21, 0.84, 0.04], to: [0.58, 0.04, 0.1], r: 0.02, color: "#f6e7c8", metal: 0.1, rough: 0.4 },
        { t: "rod", from: [0.21, -0.78, 0.04], to: [0.58, 0.04, 0.1], r: 0.02, color: "#f6e7c8", metal: 0.1, rough: 0.4 },
      ] },
      ...stars([[0.92, 0.82, 0.3, 0.06, "#fffbe0", 1.6], [-0.64, 0.86, 0.3, 0.05, "#ffe9b0", 1.4], [0.9, -0.56, 0.34, 0.05, "#fffbe0", 1.4], [-0.6, -0.72, 0.32, 0.045, "#ffd6ec", 1.3], [-0.34, 0.98, 0.14, 0.04, "#fffbe0", 1.2]]),
    ],
  },

  dart: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0, -0.02, 0], rot: [0, 0, -7], parts: [
        { t: "torus", R: 0.93, r: 0.08, pos: [0, 0, 0.04], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.9, rb: 0.9, h: 0.12, pos: [0, 0, -0.05], rot: [90, 0, 0], color: "#1e1b3a", metal: 0.3, rough: 0.3 },
        { t: "cyl", rt: 0.82, rb: 0.82, h: 0.06, pos: [0, 0, 0.02], rot: [90, 0, 0], color: "#f8f4e8", metal: 0.05, rough: 0.35 },
        { t: "cyl", rt: 0.66, rb: 0.66, h: 0.06, pos: [0, 0, 0.05], rot: [90, 0, 0], color: "#e11d48", metal: 0.1, rough: 0.3 },
        { t: "cyl", rt: 0.52, rb: 0.52, h: 0.06, pos: [0, 0, 0.08], rot: [90, 0, 0], color: "#f8f4e8", metal: 0.05, rough: 0.35 },
        { t: "cyl", rt: 0.38, rb: 0.38, h: 0.06, pos: [0, 0, 0.11], rot: [90, 0, 0], color: "#e11d48", metal: 0.1, rough: 0.3 },
        { t: "cyl", rt: 0.24, rb: 0.24, h: 0.06, pos: [0, 0, 0.14], rot: [90, 0, 0], color: "#f8f4e8", metal: 0.05, rough: 0.35 },
        { t: "cyl", rt: 0.12, rb: 0.12, h: 0.06, pos: [0, 0, 0.17], rot: [90, 0, 0], color: "#e11d48", metal: 0.1, rough: 0.3 },
        { t: "cyl", rt: 0.06, rb: 0.06, h: 0.07, pos: [0, 0, 0.2], rot: [90, 0, 0], color: "#1a1626", metal: 0.2, rough: 0.2 },
        { t: "ring", count: 8, radius: 0.88, plane: "xy", z: 0.1, parts: [
          { t: "sphere", r: 0.035, pos: [0, 0, 0], color: "#fff2b0", ...GOLD, emit: 0.4 },
        ] },
        // дротик в «яблочке»
        { t: "cone", r: 0.05, h: 0.2, pos: [0.02, -0.02, 0.26], rot: [-90, 0, 0], color: "#dfe7f5", ...SILVER },
        { t: "rod", from: [0.02, -0.02, 0.34], to: [0.18, 0.2, 0.86], r: 0.028, color: "#2a2140", metal: 0.3, rough: 0.25 },
        { t: "torus", R: 0.05, r: 0.018, pos: [0.1, 0.09, 0.6], rot: [46, 0, 0], color: "#f5c542", ...GOLD },
        { t: "petal", len: 0.3, wid: 0.14, depth: 0.04, pos: [0.18, 0.2, 0.88], rot: [0, 0, -104], color: "#38bdf8", metal: 0.12, rough: 0.3 },
        { t: "petal", len: 0.3, wid: 0.14, depth: 0.04, pos: [0.18, 0.2, 0.88], rot: [0, 0, -76], color: "#38bdf8", metal: 0.12, rough: 0.3 },
        { t: "petal", len: 0.26, wid: 0.13, depth: 0.04, pos: [0.18, 0.2, 0.86], rot: [0, 0, -90], color: "#ffd23f", metal: 0.2, rough: 0.28 },
        // второй дротик — в верхнем секторе
        { t: "cone", r: 0.045, h: 0.18, pos: [-0.52, 0.5, 0.26], rot: [-90, 0, 0], color: "#dfe7f5", ...SILVER },
        { t: "rod", from: [-0.52, 0.5, 0.32], to: [-0.4, 0.68, 0.82], r: 0.026, color: "#2a2140", metal: 0.3, rough: 0.25 },
        { t: "petal", len: 0.28, wid: 0.13, depth: 0.04, pos: [-0.4, 0.68, 0.84], rot: [0, 0, -108], color: "#e0245e", metal: 0.12, rough: 0.3 },
        { t: "petal", len: 0.28, wid: 0.13, depth: 0.04, pos: [-0.4, 0.68, 0.84], rot: [0, 0, -72], color: "#e0245e", metal: 0.12, rough: 0.3 },
        { t: "petal", len: 0.24, wid: 0.12, depth: 0.04, pos: [-0.4, 0.68, 0.82], rot: [0, 0, -90], color: "#fff2b0", metal: 0.25, rough: 0.28 },
      ] },
      ...stars([[0.94, 0.6, 0.42, 0.06, "#fffbe0", 1.6], [-0.92, 0.34, 0.42, 0.05, "#ffe9b0", 1.5], [0.74, -0.74, 0.46, 0.05, "#fffbe0", 1.4], [-0.78, -0.62, 0.44, 0.045, "#ffd6ec", 1.3], [0.06, 0.98, 0.3, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  hammer: {
    yaw: -24,
    parts: [
      { t: "group", pos: [0, 0.02, 0], rot: [0, 0, -12], parts: [
        { t: "rbox", w: 1.16, h: 0.76, d: 0.72, rad: 0.13, bevel: 0.08, pos: [0, 0.58, 0], color: "#c3cfe6", metal: 0.92, rough: 0.16, clear: 0.9 },
        { t: "rbox", w: 0.17, h: 0.84, d: 0.78, rad: 0.06, bevel: 0.04, pos: [0.6, 0.58, 0], color: "#e8a51c", ...GOLD },
        { t: "rbox", w: 0.17, h: 0.84, d: 0.78, rad: 0.06, bevel: 0.04, pos: [-0.6, 0.58, 0], color: "#e8a51c", ...GOLD },
        { t: "rbox", w: 0.86, h: 0.12, d: 0.76, rad: 0.05, bevel: 0.03, pos: [0, 0.97, 0], color: "#e8a51c", ...GOLD },
        { t: "rbox", w: 0.86, h: 0.1, d: 0.76, rad: 0.05, bevel: 0.03, pos: [0, 0.19, 0], color: "#e8a51c", ...GOLD },
        { t: "extrude", shape: "bolt", depth: 0.09, bevel: 0.025, scale: [0.36, 0.36, 1], pos: [0, 0.58, 0.42], color: "#7dd3fc", emit: 1.3, metal: 0.2, rough: 0.1 },
        { t: "sphere", r: 0.085, pos: [0.62, 0.9, 0.26], color: "#7dd3fc", emit: 0.95, metal: 0.3, rough: 0.08 },
        { t: "sphere", r: 0.085, pos: [-0.62, 0.9, 0.26], color: "#7dd3fc", emit: 0.95, metal: 0.3, rough: 0.08 },
        { t: "cyl", rt: 0.12, rb: 0.145, h: 1.15, pos: [0, -0.3, 0], color: "#6d4428", metal: 0.05, rough: 0.55 },
        { t: "cyl", rt: 0.135, rb: 0.15, h: 0.46, pos: [0, -0.36, 0], color: "#4a2c1a", metal: 0.05, rough: 0.6 },
        { t: "torus", R: 0.14, r: 0.035, pos: [0, 0.12, 0], rot: [90, 0, 0], color: "#e8a51c", ...GOLD },
        { t: "torus", R: 0.15, r: 0.035, pos: [0, -0.74, 0], rot: [90, 0, 0], color: "#e8a51c", ...GOLD },
        { t: "torus", R: 0.14, r: 0.03, pos: [0, -0.5, 0], rot: [90, 0, 0], color: "#2e1b10", metal: 0.05, rough: 0.55 },
        { t: "torus", R: 0.145, r: 0.03, pos: [0, -0.24, 0], rot: [90, 0, 0], color: "#2e1b10", metal: 0.05, rough: 0.55 },
        { t: "sphere", r: 0.18, pos: [0, -0.94, 0], color: "#e8a51c", ...GOLD },
        { t: "sphere", r: 0.08, pos: [0, -0.94, 0.16], color: "#7dd3fc", emit: 0.75, metal: 0.35, rough: 0.06 },
        { t: "torus", R: 0.22, r: 0.028, arc: 150, rot: [0, 0, 40], pos: [-0.62, 0.34, 0.38], color: "#93c5fd", emit: 1.2, metal: 0.2, rough: 0.1 },
        { t: "torus", R: 0.19, r: 0.025, arc: 140, rot: [0, 0, 200], pos: [0.62, 0.3, 0.4], color: "#c4b5fd", emit: 1.2, metal: 0.2, rough: 0.1 },
      ] },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.94, 0.96, 0.34], color: "#e0f2ff", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.44, 0.4, 0.06, "#fffbe0", 1.6], [-0.92, 0.9, 0.32, 0.055, "#e0f2ff", 1.5], [0.86, -0.44, 0.42, 0.05, "#e0f2ff", 1.4], [-0.86, -0.52, 0.4, 0.045, "#fffbe0", 1.3], [0.16, 1.16, 0.14, 0.045, "#fffbe0", 1.5], [-0.3, -1.1, 0.3, 0.04, "#c4b5fd", 1.4]]),
    ],
  },

  artifactkey: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0, 0.04, 0], rot: [0, 0, -26], parts: [
        // головка-кольцо
        { t: "torus", R: 0.36, r: 0.105, pos: [0, 0.74, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.2, r: 0.045, pos: [0, 0.74, 0.07], color: "#ffe07a", ...GOLD, emit: 0.4 },
        { t: "star", R: 0.23, points: 8, inner: 0.5, depth: 0.06, bevel: 0.02, pos: [0, 0.74, 0.1], color: "#fff2b0", emit: 0.8, metal: 0.55, rough: 0.1 },
        { t: "sphere", r: 0.12, pos: [0, 0.74, 0.15], color: "#a855f7", emit: 0.9, metal: 0.35, rough: 0.05 },
        { t: "torus", R: 0.16, r: 0.05, pos: [0.42, 0.58, 0], rot: [0, 0, -30], color: "#f5c542", ...GOLD, sym: true },
        { t: "sphere", r: 0.075, pos: [0.58, 0.72, 0.02], color: "#c084fc", emit: 0.85, metal: 0.35, rough: 0.05, sym: true },
        { t: "cone", r: 0.09, h: 0.24, pos: [0, 1.14, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.075, pos: [0, 1.28, 0], color: "#fff2b0", ...GOLD, emit: 0.5 },
        // стержень
        { t: "cyl", rt: 0.075, rb: 0.095, h: 1.42, pos: [0, -0.1, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.11, r: 0.035, pos: [0, 0.34, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
        { t: "torus", R: 0.115, r: 0.035, pos: [0, 0.06, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
        { t: "torus", R: 0.12, r: 0.035, pos: [0, -0.36, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
        { t: "sphere", r: 0.07, pos: [0, 0.22, 0.11], color: "#c084fc", emit: 0.8, metal: 0.35, rough: 0.05 },
        { t: "sphere", r: 0.06, pos: [0, -0.22, 0.11], color: "#7dd3fc", emit: 0.8, metal: 0.35, rough: 0.05 },
        // бородка
        { t: "rbox", w: 0.36, h: 0.16, d: 0.14, rad: 0.05, bevel: 0.03, pos: [0.22, -0.5, 0], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.26, h: 0.15, d: 0.14, rad: 0.05, bevel: 0.03, pos: [0.17, -0.7, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.09, pos: [0.42, -0.5, 0.02], color: "#fff2b0", ...GOLD, emit: 0.45 },
        { t: "sphere", r: 0.08, pos: [0.32, -0.7, 0.02], color: "#fff2b0", ...GOLD, emit: 0.45 },
        { t: "cone", r: 0.11, h: 0.26, pos: [0, -0.94, 0], rot: [180, 0, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.1, pos: [0, -1.1, 0], color: "#fff2b0", ...GOLD, emit: 0.5 },
      ] },
      ...stars([[0.82, 0.9, 0.3, 0.06, "#fffbe0", 1.6], [-0.68, 0.76, 0.34, 0.05, "#e9d5ff", 1.5], [0.84, 0.1, 0.36, 0.05, "#fffbe0", 1.4], [-0.72, -0.2, 0.38, 0.045, "#c4b5fd", 1.4], [0.58, -0.9, 0.36, 0.045, "#e9d5ff", 1.3], [-0.6, -0.86, 0.34, 0.04, "#fffbe0", 1.2], [0.12, -1.32, 0.24, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  grimoire: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0, 0.02, 0], rot: [4, -10, -5], parts: [
        { t: "rbox", w: 1.06, h: 1.38, d: 0.1, rad: 0.07, bevel: 0.04, pos: [0, 0, -0.26], color: "#24143c", metal: 0.3, rough: 0.3 },
        { t: "rbox", w: 0.98, h: 1.28, d: 0.42, rad: 0.04, bevel: 0.03, pos: [0.03, 0, 0], color: "#f3e7c9", metal: 0.05, rough: 0.5 },
        { t: "rbox", w: 0.14, h: 1.22, d: 0.38, rad: 0.03, bevel: 0.02, pos: [0.5, 0, 0], color: "#efe2c4", metal: 0.05, rough: 0.55 },
        { t: "rbox", w: 1.04, h: 1.38, d: 0.11, rad: 0.08, bevel: 0.05, pos: [0, 0, 0.28], color: "#2e1a47", metal: 0.32, rough: 0.26, clear: 0.9 },
        { t: "rbox", w: 0.13, h: 1.38, d: 0.52, rad: 0.05, bevel: 0.03, pos: [-0.5, 0, 0.02], color: "#1f1033", metal: 0.25, rough: 0.35 },
        { t: "rbox", w: 0.16, h: 0.1, d: 0.54, rad: 0.03, bevel: 0.02, pos: [-0.5, 0.36, 0.02], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.16, h: 0.1, d: 0.54, rad: 0.03, bevel: 0.02, pos: [-0.5, -0.36, 0.02], color: "#f5c542", ...GOLD },
        // золотая рамка и уголки
        { t: "rbox", w: 0.74, h: 0.05, d: 0.04, rad: 0.02, bevel: 0.015, pos: [0, 0.62, 0.35], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.74, h: 0.05, d: 0.04, rad: 0.02, bevel: 0.015, pos: [0, -0.62, 0.35], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.05, h: 1.02, d: 0.04, rad: 0.02, bevel: 0.015, pos: [0.44, 0, 0.35], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.05, h: 1.02, d: 0.04, rad: 0.02, bevel: 0.015, pos: [-0.44, 0, 0.35], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.18, h: 0.18, d: 0.06, rad: 0.05, bevel: 0.02, pos: [0.38, 0.55, 0.36], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.18, h: 0.18, d: 0.06, rad: 0.05, bevel: 0.02, pos: [-0.38, 0.55, 0.36], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.18, h: 0.18, d: 0.06, rad: 0.05, bevel: 0.02, pos: [0.38, -0.55, 0.36], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.18, h: 0.18, d: 0.06, rad: 0.05, bevel: 0.02, pos: [-0.38, -0.55, 0.36], color: "#f5c542", ...GOLD },
        // всевидящее око
        { t: "torus", R: 0.25, r: 0.06, pos: [0, 0.2, 0.37], color: "#f5c542", ...GOLD },
        { t: "sphere", r: [0.25, 0.16, 0.07], pos: [0, 0.2, 0.4], color: "#d8f3ff", metal: 0.2, rough: 0.08, emit: 0.75 },
        { t: "sphere", r: [0.115, 0.115, 0.06], pos: [0, 0.2, 0.45], color: "#7c3aed", metal: 0.35, rough: 0.05, emit: 0.95 },
        { t: "sphere", r: 0.055, pos: [0, 0.2, 0.48], color: "#12081f", metal: 0.2, rough: 0.08 },
        { t: "sphere", r: 0.028, pos: [0.05, 0.25, 0.5], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
        { t: "ring", count: 8, radius: 0.34, plane: "xy", pos: [0, 0.2, 0.36], parts: [
          { t: "cone", r: 0.04, h: 0.16, pos: [0, 0.09, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
        ] },
        // руны
        { t: "rbox", w: 0.26, h: 0.04, d: 0.02, rad: 0.015, bevel: 0.008, pos: [0, -0.34, 0.365], color: "#c084fc", emit: 1.2, metal: 0.2, rough: 0.12 },
        { t: "rbox", w: 0.16, h: 0.04, d: 0.02, rad: 0.015, bevel: 0.008, pos: [-0.05, -0.43, 0.365], color: "#a78bfa", emit: 1.2, metal: 0.2, rough: 0.12 },
        { t: "rbox", w: 0.22, h: 0.04, d: 0.02, rad: 0.015, bevel: 0.008, pos: [0.02, -0.52, 0.365], color: "#c084fc", emit: 1.2, metal: 0.2, rough: 0.12 },
        { t: "sphere", r: 0.045, pos: [-0.17, -0.34, 0.38], color: "#ffe07a", ...GOLD, emit: 0.5 },
        { t: "sphere", r: 0.045, pos: [-0.17, -0.52, 0.38], color: "#ffe07a", ...GOLD, emit: 0.5 },
        // застёжка и закладка
        { t: "rbox", w: 0.42, h: 0.16, d: 0.08, rad: 0.05, bevel: 0.02, pos: [0.26, -0.8, 0.32], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.075, pos: [0.34, -0.8, 0.38], color: "#e0245e", emit: 0.55, metal: 0.35, rough: 0.06 },
        { t: "rbox", w: 0.13, h: 0.44, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.14, -0.82, 0.24], rot: [0, 0, 4], color: "#c81e3a", metal: 0.05, rough: 0.5 },
        { t: "rbox", w: 0.15, h: 0.07, d: 0.035, rad: 0.02, bevel: 0.01, pos: [0.14, -1.03, 0.24], color: "#f5c542", ...GOLD },
        { t: "star", R: 0.12, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [0.24, 0.52, 0.42], color: "#e9d5ff", emit: 1.5, metal: 0.2, rough: 0.08 },
        { t: "star", R: 0.1, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [-0.24, 0.56, 0.42], color: "#fff6c8", emit: 1.3, metal: 0.2, rough: 0.08 },
      ] },
      ...stars([[0.72, 0.86, 0.34, 0.065, "#e9d5ff", 1.6], [-0.68, 0.9, 0.3, 0.055, "#fffbe0", 1.5], [0.8, 0.2, 0.42, 0.05, "#c4b5fd", 1.4], [-0.76, 0.16, 0.4, 0.045, "#fffbe0", 1.3], [0.66, -0.66, 0.44, 0.05, "#e9d5ff", 1.4], [-0.7, -0.6, 0.4, 0.045, "#fffbe0", 1.3], [0.04, 1.06, 0.2, 0.045, "#fff6c8", 1.4]]),
    ],
  },

  potion: {
    yaw: -22,
    parts: [
      // зелье
      { t: "sphere", r: [0.6, 0.58, 0.6], pos: [0, -0.24, 0], color: "#34d399", metal: 0.28, rough: 0.07, clear: 1, emit: 0.4 },
      { t: "sphere", r: [0.44, 0.42, 0.44], pos: [0, -0.32, 0.06], color: "#a7f3d0", emit: 0.6, metal: 0.2, rough: 0.06, opacity: 0.7 },
      // стекло
      { t: "sphere", r: [0.66, 0.64, 0.66], pos: [0, -0.24, 0], color: "#d1fae5", metal: 0.45, rough: 0.03, clear: 1, opacity: 0.24, emit: 0.06 },
      { t: "cyl", rt: 0.2, rb: 0.28, h: 0.46, pos: [0, 0.5, 0], color: "#b8f5d8", metal: 0.5, rough: 0.05, clear: 1, opacity: 0.45, emit: 0.1 },
      { t: "torus", R: 0.25, r: 0.06, pos: [0, 0.68, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.17, rb: 0.2, h: 0.26, pos: [0, 0.86, 0], color: "#b9773f", metal: 0.05, rough: 0.55 },
      { t: "sphere", r: [0.2, 0.11, 0.2], pos: [0, 1.0, 0], color: "#c98a4b", metal: 0.05, rough: 0.55 },
      { t: "cyl", rt: 0.36, rb: 0.46, h: 0.13, pos: [0, -0.84, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.51, r: 0.06, pos: [0, -0.78, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // пузырьки
      { t: "sphere", r: 0.065, pos: [0.2, -0.28, 0.44], color: "#eafff5", emit: 1.2, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.045, pos: [0.32, -0.04, 0.4], color: "#eafff5", emit: 1.2, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.05, pos: [-0.14, -0.48, 0.47], color: "#eafff5", emit: 1.1, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.038, pos: [0.08, 0.12, 0.45], color: "#eafff5", emit: 1.1, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.035, pos: [-0.26, -0.12, 0.45], color: "#eafff5", emit: 1.0, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.04, pos: [-0.05, 0.42, 0.24], color: "#eafff5", emit: 1.0, metal: 0, rough: 0.06 },
      // этикетка
      { t: "rbox", w: 0.44, h: 0.38, d: 0.04, rad: 0.06, bevel: 0.02, pos: [0, -0.28, 0.57], rot: [0, 0, -6], color: "#fff4dc", metal: 0.05, rough: 0.45 },
      { t: "leaf", len: 0.22, wid: 0.14, depth: 0.03, pos: [0, -0.28, 0.6], rot: [0, 0, 24], color: "#16a34a", metal: 0.1, rough: 0.35, double: true },
      { t: "sphere", r: 0.035, pos: [0, -0.28, 0.61], color: "#f5c542", ...GOLD, emit: 0.4 },
      // блик
      { t: "sphere", r: 0.09, pos: [0.34, 0.06, 0.48], color: "#ffffff", emit: 1.3, metal: 0, rough: 0.04 },
      { t: "sphere", r: 0.045, pos: [0.44, -0.1, 0.42], color: "#ffffff", emit: 1.0, metal: 0, rough: 0.04 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.66, 0.72, 0.32], color: "#d1fae5", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.44, 0.36, 0.06, "#eafff5", 1.6], [-0.82, 0.56, 0.34, 0.05, "#fffbe0", 1.5], [0.78, -0.56, 0.44, 0.05, "#a7f3d0", 1.4], [-0.76, -0.54, 0.42, 0.045, "#fffbe0", 1.3], [0.14, 1.24, 0.18, 0.045, "#d1fae5", 1.4], [-0.5, 0.94, 0.26, 0.04, "#fffbe0", 1.2]]),
    ],
  },

  scroll: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0, 0.02, 0], rot: [0, -8, -6], parts: [
        { t: "rbox", w: 1.5, h: 0.98, d: 0.07, rad: 0.06, bevel: 0.03, pos: [0, 0, 0], color: "#f3e3b8", metal: 0.04, rough: 0.5, clear: 0.3 },
        { t: "rbox", w: 1.48, h: 0.1, d: 0.09, rad: 0.04, bevel: 0.02, pos: [0, 0.48, 0.01], color: "#e2c98f", metal: 0.05, rough: 0.5 },
        { t: "rbox", w: 1.48, h: 0.1, d: 0.09, rad: 0.04, bevel: 0.02, pos: [0, -0.48, 0.01], color: "#e2c98f", metal: 0.05, rough: 0.5 },
        // валики по краям
        { t: "cyl", rt: 0.19, rb: 0.19, h: 1.14, pos: [-0.84, 0, 0.02], color: "#e8d3a4", metal: 0.08, rough: 0.45 },
        { t: "cyl", rt: 0.19, rb: 0.19, h: 1.14, pos: [0.84, 0, 0.02], color: "#e8d3a4", metal: 0.08, rough: 0.45 },
        { t: "torus", R: 0.16, r: 0.035, pos: [-0.84, 0.58, 0.02], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.16, r: 0.035, pos: [-0.84, -0.58, 0.02], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.16, r: 0.035, pos: [0.84, 0.58, 0.02], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.16, r: 0.035, pos: [0.84, -0.58, 0.02], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.075, rb: 0.1, h: 0.26, pos: [-0.84, 0.72, 0.02], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.075, rb: 0.1, h: 0.26, pos: [-0.84, -0.72, 0.02], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.075, rb: 0.1, h: 0.26, pos: [0.84, 0.72, 0.02], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.075, rb: 0.1, h: 0.26, pos: [0.84, -0.72, 0.02], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.11, pos: [-0.84, 0.86, 0.02], color: "#ffe07a", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.11, pos: [-0.84, -0.86, 0.02], color: "#ffe07a", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.11, pos: [0.84, 0.86, 0.02], color: "#ffe07a", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.11, pos: [0.84, -0.86, 0.02], color: "#ffe07a", ...GOLD, emit: 0.3 },
        // строки «письма»
        { t: "rbox", w: 0.9, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.1, 0.3, 0.06], color: "#3b2a5e", metal: 0.2, rough: 0.3, emit: 0.25 },
        { t: "rbox", w: 0.72, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.19, 0.17, 0.06], color: "#3b2a5e", metal: 0.2, rough: 0.3, emit: 0.25 },
        { t: "rbox", w: 0.84, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.13, 0.04, 0.06], color: "#4c1d95", metal: 0.2, rough: 0.3, emit: 0.4 },
        { t: "rbox", w: 0.6, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.25, -0.09, 0.06], color: "#3b2a5e", metal: 0.2, rough: 0.3, emit: 0.25 },
        { t: "rbox", w: 0.76, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.17, -0.22, 0.06], color: "#4c1d95", metal: 0.2, rough: 0.3, emit: 0.4 },
        { t: "rbox", w: 0.46, h: 0.045, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.32, -0.35, 0.06], color: "#3b2a5e", metal: 0.2, rough: 0.3, emit: 0.25 },
        { t: "sphere", r: 0.045, pos: [-0.58, 0.3, 0.07], color: "#f5c542", ...GOLD, emit: 0.35 },
        { t: "sphere", r: 0.045, pos: [-0.58, 0.17, 0.07], color: "#f5c542", ...GOLD, emit: 0.35 },
        { t: "sphere", r: 0.045, pos: [-0.58, 0.04, 0.07], color: "#f5c542", ...GOLD, emit: 0.35 },
        { t: "star", R: 0.13, points: 5, depth: 0.035, bevel: 0.012, pos: [0.52, 0.34, 0.07], color: "#c084fc", emit: 1.0, metal: 0.25, rough: 0.1 },
        { t: "torus", R: 0.14, r: 0.025, pos: [0.52, 0.34, 0.06], color: "#f5c542", ...GOLD, emit: 0.3 },
        // восковая печать с лентой
        { t: "sphere", r: [0.21, 0.21, 0.08], pos: [0.42, -0.3, 0.1], color: "#c81e3a", metal: 0.15, rough: 0.3, emit: 0.15 },
        { t: "ring", count: 10, radius: 0.17, plane: "xy", z: 0.09, pos: [0.42, -0.3, 0], parts: [
          { t: "sphere", r: 0.075, pos: [0, 0, 0], color: "#c81e3a", metal: 0.15, rough: 0.3, emit: 0.12 },
        ] },
        { t: "star", R: 0.1, points: 5, depth: 0.035, bevel: 0.012, pos: [0.42, -0.3, 0.18], color: "#ffe07a", ...GOLD, emit: 0.45 },
        { t: "rbox", w: 0.11, h: 0.46, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0.5, -0.6, 0.03], rot: [0, 0, -10], color: "#c81e3a", metal: 0.08, rough: 0.45 },
        { t: "rbox", w: 0.11, h: 0.42, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0.34, -0.58, 0.03], rot: [0, 0, 10], color: "#e0245e", metal: 0.08, rough: 0.45 },
        { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [0.64, 0.6, 0.28], color: "#fff6c8", emit: 1.6, metal: 0.2, rough: 0.08 },
      ] },
      ...stars([[0.94, 0.72, 0.34, 0.06, "#fffbe0", 1.6], [-0.9, 0.78, 0.3, 0.05, "#ffe9b0", 1.5], [0.84, -0.7, 0.4, 0.05, "#fffbe0", 1.4], [-0.86, -0.62, 0.36, 0.045, "#ffe9b0", 1.3], [0.14, 1.06, 0.2, 0.045, "#fffbe0", 1.4], [-0.5, 0.98, 0.24, 0.04, "#e9d5ff", 1.3]]),
    ],
  },

  seerball: {
    yaw: -22,
    parts: [
      // подставка
      { t: "lathe", profile: [[0.06, -1.0], [0.62, -1.0], [0.66, -0.88], [0.34, -0.78], [0.28, -0.58], [0.42, -0.46], [0.62, -0.38], [0.66, -0.28]], seg: 40, pos: [0, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.6, r: 0.055, pos: [0, -0.84, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.09, pos: [0, -0.44, 0.56], color: "#e0245e", emit: 0.55, metal: 0.35, rough: 0.06 },
      { t: "torus", R: 0.13, r: 0.035, pos: [0, -0.44, 0.48], color: "#ffe07a", ...GOLD },
      // шар
      { t: "sphere", r: 0.44, pos: [0, 0.19, 0], color: "#6d28d9", metal: 0.35, rough: 0.1, emit: 0.9 },
      { t: "sphere", r: 0.27, pos: [0, 0.23, 0.06], color: "#e9d5ff", emit: 1.3, metal: 0.2, rough: 0.08 },
      { t: "sphere", r: 0.11, pos: [0.22, 0.1, 0.26], color: "#38bdf8", emit: 1.2, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.09, pos: [-0.2, 0.34, 0.24], color: "#f0abfc", emit: 1.2, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.07, pos: [-0.12, 0.05, 0.34], color: "#fff6c8", emit: 1.5, metal: 0, rough: 0.08 },
      { t: "sphere", r: 0.63, pos: [0, 0.19, 0], color: "#c4b5fd", metal: 0.4, rough: 0.03, clear: 1, opacity: 0.36, emit: 0.15 },
      { t: "sphere", r: 0.085, pos: [0.28, 0.46, 0.48], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
      { t: "sphere", r: 0.045, pos: [0.38, 0.32, 0.44], color: "#ffffff", emit: 1.2, metal: 0, rough: 0.04 },
      // лапки-держатели
      { t: "ring", count: 3, radius: 0.44, plane: "xz", start: 60, y: -0.36, parts: [
        { t: "rod", from: [0, 0, 0], to: [0, 0.52, 0.24], r: 0.065, color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.075, pos: [0, 0.54, 0.25], color: "#ffe07a", ...GOLD, emit: 0.35 },
      ] },
      // дымка и звёзды
      { t: "torus", R: 0.84, r: 0.045, arc: 290, rot: [72, 0, 12], pos: [0, 0.22, 0], color: "#c4b5fd", metal: 0.3, rough: 0.2, opacity: 0.65, emit: 0.9 },
      { t: "torus", R: 0.9, r: 0.035, arc: 240, rot: [64, 0, -24], pos: [0, 0.22, 0], color: "#7dd3fc", metal: 0.3, rough: 0.2, opacity: 0.6, emit: 0.9 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.88, 0.3], color: "#e9d5ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.92, 0.56, 0.32, 0.06, "#fffbe0", 1.6], [-0.9, 0.64, 0.3, 0.055, "#e9d5ff", 1.5], [0.8, -0.36, 0.46, 0.05, "#c4b5fd", 1.4], [-0.78, -0.32, 0.44, 0.045, "#fffbe0", 1.3], [0.16, 1.02, 0.24, 0.045, "#fffbe0", 1.4], [-0.34, 0.98, 0.28, 0.04, "#e9d5ff", 1.3], [0.64, 0.04, 0.56, 0.045, "#93c5fd", 1.3]]),
    ],
  },

  tiara2: {
    yaw: -22,
    parts: [
      // дуга-обод в два слоя
      { t: "torus", R: 0.74, r: 0.085, arc: 170, rot: [0, 0, 5], pos: [0, -0.32, 0], color: "#eef3ff", ...SILVER },
      { t: "torus", R: 0.74, r: 0.03, arc: 170, rot: [0, 0, 5], pos: [0, -0.32, 0.07], color: "#ffe07a", ...GOLD, emit: 0.3 },
      { t: "torus", R: 0.74, r: 0.03, arc: 170, rot: [0, 0, 5], pos: [0, -0.32, -0.07], color: "#ffe07a", ...GOLD, emit: 0.3 },
      // камни на ободе
      { t: "ring", count: 9, radius: 0.74, plane: "xy", start: 10, arc: 160, z: 0.1, pos: [0, -0.32, 0], parts: [
        { t: "sphere", r: 0.07, pos: [0, 0.02, 0], color: "#7dd3fc", metal: 0.4, rough: 0.05, clear: 1, emit: 0.7 },
        { t: "torus", R: 0.085, r: 0.02, pos: [0, 0.02, 0], color: "#ffe07a", ...GOLD },
      ] },
      { t: "ring", count: 8, radius: 0.74, plane: "xy", start: 20, arc: 140, z: 0.1, pos: [0, -0.32, 0], parts: [
        { t: "sphere", r: 0.045, pos: [0, 0.02, 0], color: "#fff4f7", metal: 0.35, rough: 0.05, emit: 0.6 },
      ] },
      // центральный гребень
      { t: "petal", len: 0.5, wid: 0.26, depth: 0.09, pos: [0.04, 0.3, 0.04], rot: [0, 0, -30], color: "#eef3ff", ...SILVER, sym: true },
      { t: "petal", len: 0.62, wid: 0.2, depth: 0.08, pos: [0.02, 0.42, 0.02], rot: [0, 0, -12], color: "#f8fbff", ...SILVER, sym: true },
      { t: "gem", R: 0.3, h: 0.44, pos: [0, 0.64, 0.08], color: "#38bdf8", metal: 0.45, rough: 0.04, clear: 1, flat: true, emit: 0.5 },
      { t: "torus", R: 0.33, r: 0.06, pos: [0, 0.66, 0.07], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.065, pos: [0.32, 0.56, 0.14], color: "#fff4f7", emit: 0.6, metal: 0.35, rough: 0.05, sym: true },
      { t: "sphere", r: 0.055, pos: [0.42, 0.4, 0.12], color: "#c084fc", emit: 0.55, metal: 0.35, rough: 0.05, sym: true },
      // завитки по бокам
      { t: "torus", R: 0.16, r: 0.045, arc: 250, rot: [0, 0, -40], pos: [0.56, 0.1, 0.06], color: "#eef3ff", ...SILVER, sym: true },
      { t: "sphere", r: 0.07, pos: [0.74, 0.2, 0.08], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // подвески на концах
      { t: "sphere", r: 0.09, pos: [0.78, -0.26, 0.08], color: "#fff4f7", metal: 0.35, rough: 0.05, emit: 0.35, sym: true },
      { t: "drop", r: 0.08, h: 0.28, pos: [0.78, -0.48, 0.08], color: "#7dd3fc", metal: 0.45, rough: 0.05, emit: 0.6, sym: true },
      // верхняя звезда
      { t: "star", R: 0.16, points: 5, depth: 0.05, bevel: 0.016, pos: [0, 1.04, 0.06], color: "#fff2b0", emit: 0.9, metal: 0.55, rough: 0.1 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.62, 0.82, 0.26], color: "#e0f2ff", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.88, 0.62, 0.28, 0.06, "#fffbe0", 1.6], [-0.86, 0.54, 0.3, 0.05, "#e0f2ff", 1.5], [0.7, -0.62, 0.36, 0.05, "#fffbe0", 1.4], [-0.72, -0.58, 0.34, 0.045, "#e0f2ff", 1.3], [0.26, 1.12, 0.16, 0.04, "#fffbe0", 1.4], [-0.2, 1.08, 0.18, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  ring: {
    yaw: -22,
    parts: [
      { t: "torus", R: 0.56, r: 0.14, pos: [0, -0.18, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.56, r: 0.045, pos: [0, -0.18, 0.12], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "ring", count: 12, radius: 0.56, plane: "xy", z: 0.12, pos: [0, -0.18, 0], parts: [
        { t: "sphere", r: 0.035, pos: [0, 0, 0], color: "#fff2b0", ...GOLD, emit: 0.35 },
      ] },
      // каст с камнем
      { t: "torus", R: 0.34, r: 0.075, pos: [0, 0.58, 0.06], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.27, r: 0.05, pos: [0, 0.58, 0.14], color: "#ffe07a", ...GOLD },
      { t: "gem", R: 0.36, h: 0.52, pos: [0, 0.66, 0.12], color: "#e11d48", metal: 0.42, rough: 0.04, clear: 1, flat: true, emit: 0.45 },
      { t: "gem", R: 0.2, h: 0.28, pos: [0, 0.83, 0.22], color: "#ff6b86", metal: 0.34, rough: 0.04, clear: 1, flat: true, emit: 0.5 },
      { t: "ring", count: 4, radius: 0.3, plane: "xz", start: 45, y: 0.56, parts: [
        { t: "sphere", r: 0.07, pos: [0, 0.03, 0.06], color: "#f5c542", ...GOLD },
      ] },
      // бриллианты на плечах
      { t: "sphere", r: 0.11, pos: [0.42, 0.32, 0.2], color: "#ffffff", metal: 0.35, rough: 0.04, clear: 1, emit: 0.75, sym: true },
      { t: "torus", R: 0.14, r: 0.035, pos: [0.42, 0.32, 0.15], color: "#f5c542", ...GOLD, sym: true },
      { t: "sphere", r: 0.075, pos: [0.64, 0.06, 0.16], color: "#e0f7ff", metal: 0.35, rough: 0.04, emit: 0.65, sym: true },
      { t: "sphere", r: 0.075, pos: [0.67, -0.04, 0.14], color: "#ffe07a", ...GOLD, emit: 0.3, sym: true },
      { t: "sphere", r: 0.065, pos: [0.66, -0.46, 0.14], color: "#e0f7ff", metal: 0.35, rough: 0.04, emit: 0.65, sym: true },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.2, 0.94, 0.42], color: "#fff6e0", emit: 1.8, metal: 0, rough: 0.05 },
      ...stars([[0.84, 0.72, 0.34, 0.06, "#fffbe0", 1.6], [-0.82, 0.66, 0.34, 0.05, "#ffe0e5", 1.5], [0.74, -0.6, 0.42, 0.05, "#fffbe0", 1.4], [-0.74, -0.56, 0.4, 0.045, "#ffe0e5", 1.3], [0.08, 1.22, 0.24, 0.045, "#fffbe0", 1.4], [-0.56, 0.84, 0.26, 0.04, "#ffe0e5", 1.3]]),
    ],
  },

  necklace: {
    yaw: -22,
    parts: [
      // задняя часть ожерелья
      { t: "torus", R: 0.74, r: 0.04, arc: 180, pos: [0, 0.26, -0.06], color: "#f5c542", ...GOLD },
      // передняя дуга: золотые бусины + жемчужины
      { t: "ring", count: 13, radius: 0.74, plane: "xy", start: 180, arc: 180, z: 0.02, pos: [0, 0.26, 0], parts: [
        { t: "sphere", r: 0.078, pos: [0, 0, 0], color: "#f5c542", ...GOLD },
      ] },
      { t: "ring", count: 12, radius: 0.74, plane: "xy", start: 187.5, arc: 165, z: 0.06, pos: [0, 0.26, 0], parts: [
        { t: "sphere", r: 0.105, pos: [0, 0, 0], color: "#fff4f7", metal: 0.38, rough: 0.04, clear: 1, emit: 0.28 },
      ] },
      { t: "sphere", r: 0.13, pos: [0, -0.48, 0.12], color: "#fff4f7", metal: 0.38, rough: 0.04, clear: 1, emit: 0.35 },
      // подвеска
      { t: "torus", R: 0.1, r: 0.04, pos: [0, -0.6, 0.06], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.13, r: 0.045, pos: [0, -0.72, 0.06], color: "#f5c542", ...GOLD },
      { t: "drop", r: 0.21, h: 0.5, pos: [0, -0.94, 0.1], color: "#1d4ed8", metal: 0.45, rough: 0.04, clear: 1, emit: 0.55 },
      { t: "sphere", r: 0.09, pos: [0, -0.94, 0.18], color: "#93c5fd", emit: 0.9, metal: 0.3, rough: 0.05, opacity: 0.85 },
      { t: "sphere", r: 0.07, pos: [0.24, -0.82, 0.16], color: "#fff4f7", emit: 0.6, metal: 0.35, rough: 0.05, sym: true },
      { t: "sphere", r: 0.055, pos: [0.29, -1.02, 0.12], color: "#e0f7ff", emit: 0.55, metal: 0.35, rough: 0.05, sym: true },
      { t: "sphere", r: 0.08, pos: [0.52, -0.28, 0.16], color: "#38bdf8", emit: 0.55, metal: 0.38, rough: 0.05, sym: true },
      { t: "torus", R: 0.11, r: 0.03, pos: [0.52, -0.28, 0.1], color: "#f5c542", ...GOLD, sym: true },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.04, -1.14, 0.34], color: "#dbeafe", emit: 1.7, metal: 0, rough: 0.05 },
      ...stars([[0.88, 0.88, 0.3, 0.06, "#fffbe0", 1.6], [-0.88, 0.84, 0.3, 0.05, "#e0f2ff", 1.5], [0.84, 0.14, 0.38, 0.05, "#fffbe0", 1.4], [-0.82, 0.12, 0.36, 0.045, "#e0f2ff", 1.3], [0.64, -0.72, 0.42, 0.05, "#fffbe0", 1.4], [-0.62, -0.7, 0.4, 0.045, "#e0f2ff", 1.3], [0.08, 1.08, 0.18, 0.045, "#fff6c8", 1.4]]),
    ],
  },

  brooch: {
    yaw: -22,
    parts: [
      { t: "ring", count: 10, radius: 0.36, plane: "xy", pos: [0, 0.14, 0.04], parts: [
        { t: "petal", len: 0.56, wid: 0.34, depth: 0.1, color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.065, pos: [0, 0.58, 0.02], color: "#ffe07a", ...GOLD, emit: 0.35 },
      ] },
      { t: "ring", count: 10, radius: 0.28, plane: "xy", start: 18, pos: [0, 0.14, 0.12], parts: [
        { t: "petal", len: 0.44, wid: 0.28, depth: 0.1, color: "#ffe07a", ...GOLD },
      ] },
      { t: "ring", count: 10, radius: 0.84, plane: "xy", start: 18, z: 0.08, pos: [0, 0.14, 0], parts: [
        { t: "sphere", r: 0.075, pos: [0, 0, 0], color: "#fff4f7", metal: 0.38, rough: 0.05, emit: 0.5 },
      ] },
      { t: "torus", R: 0.3, r: 0.075, pos: [0, 0.14, 0.2], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.24, r: 0.04, pos: [0, 0.14, 0.27], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.27, pos: [0, 0.14, 0.2], color: "#e11d48", metal: 0.42, rough: 0.04, clear: 1, emit: 0.5 },
      { t: "sphere", r: 0.14, pos: [0, 0.16, 0.4], color: "#ff6b86", metal: 0.32, rough: 0.04, clear: 1, emit: 0.65 },
      { t: "sphere", r: 0.055, pos: [0.07, 0.24, 0.46], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
      // ленты
      { t: "sphere", r: 0.11, pos: [0, -0.42, 0.14], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.22, h: 0.62, d: 0.06, rad: 0.05, bevel: 0.02, pos: [0.17, -0.74, 0.08], rot: [0, 0, 12], color: "#b91c1c", metal: 0.1, rough: 0.45 },
      { t: "rbox", w: 0.22, h: 0.62, d: 0.06, rad: 0.05, bevel: 0.02, pos: [-0.17, -0.74, 0.08], rot: [0, 0, -12], color: "#b91c1c", metal: 0.1, rough: 0.45 },
      { t: "rbox", w: 0.24, h: 0.08, d: 0.07, rad: 0.03, bevel: 0.015, pos: [0.24, -1.02, 0.09], rot: [0, 0, 12], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.24, h: 0.08, d: 0.07, rad: 0.03, bevel: 0.015, pos: [-0.24, -1.02, 0.09], rot: [0, 0, -12], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.68, 0.82, 0.32], color: "#fff6e0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.5, 0.34, 0.06, "#fffbe0", 1.6], [-0.94, 0.44, 0.34, 0.05, "#ffe0e5", 1.5], [0.86, -0.32, 0.42, 0.05, "#fffbe0", 1.4], [-0.84, -0.3, 0.4, 0.045, "#ffe0e5", 1.3], [0.4, 1.04, 0.22, 0.045, "#fffbe0", 1.4], [-0.36, 1.0, 0.22, 0.04, "#ffe0e5", 1.3]]),
    ],
  },

  medal: {
    yaw: -22,
    parts: [
      // лента
      { t: "rbox", w: 0.36, h: 1.0, d: 0.07, rad: 0.04, bevel: 0.02, pos: [-0.21, 0.86, -0.08], rot: [0, 0, -26], color: "#2563eb", metal: 0.12, rough: 0.35 },
      { t: "rbox", w: 0.36, h: 1.0, d: 0.07, rad: 0.04, bevel: 0.02, pos: [0.21, 0.86, -0.08], rot: [0, 0, 26], color: "#e11d48", metal: 0.12, rough: 0.35 },
      { t: "rbox", w: 0.09, h: 0.98, d: 0.075, rad: 0.02, bevel: 0.01, pos: [-0.21, 0.86, -0.05], rot: [0, 0, -26], color: "#fff4f7", metal: 0.08, rough: 0.35 },
      { t: "rbox", w: 0.09, h: 0.98, d: 0.075, rad: 0.02, bevel: 0.01, pos: [0.21, 0.86, -0.05], rot: [0, 0, 26], color: "#fff4f7", metal: 0.08, rough: 0.35 },
      { t: "torus", R: 0.13, r: 0.042, pos: [0, 1.36, -0.06], color: "#e8a51c", ...GOLD },
      // медальон
      { t: "torus", R: 0.14, r: 0.045, pos: [0, 0.96, -0.02], color: "#ffd24a", ...GOLD },
      { t: "cyl", rt: 0.66, rb: 0.66, h: 0.16, pos: [0, 0.12, 0], rot: [90, 0, 0], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.66, r: 0.085, pos: [0, 0.12, 0.02], color: "#ffd24a", ...GOLD },
      { t: "cyl", rt: 0.55, rb: 0.55, h: 0.07, pos: [0, 0.12, 0.12], rot: [90, 0, 0], color: "#ffcf3f", metal: 0.84, rough: 0.12, clear: 0.9, emit: 0.1 },
      { t: "torus", R: 0.48, r: 0.03, pos: [0, 0.12, 0.17], color: "#b97a12", metal: 0.85, rough: 0.18 },
      { t: "ring", count: 20, radius: 0.62, plane: "xy", z: 0.12, pos: [0, 0.12, 0], parts: [
        { t: "sphere", r: 0.032, pos: [0, 0, 0], color: "#fff2b0", ...GOLD, emit: 0.35 },
      ] },
      // звезда и лавр
      { t: "star", R: 0.34, points: 5, depth: 0.1, bevel: 0.035, pos: [0, 0.14, 0.2], color: "#ffcf3f", ...GOLD, emit: 0.35 },
      { t: "star", R: 0.2, points: 5, depth: 0.06, bevel: 0.02, pos: [0, 0.14, 0.27], color: "#fff6c8", metal: 0.5, rough: 0.1, emit: 0.45 },
      { t: "leaf", len: 0.34, wid: 0.16, depth: 0.05, pos: [0.34, -0.24, 0.2], rot: [0, 0, 58], color: "#1f8f52", metal: 0.15, rough: 0.35, double: true, sym: true },
      { t: "leaf", len: 0.28, wid: 0.14, depth: 0.05, pos: [0.48, -0.06, 0.2], rot: [0, 0, 32], color: "#2aa862", metal: 0.15, rough: 0.35, double: true, sym: true },
      { t: "sphere", r: 0.065, pos: [0.46, 0.52, 0.19], color: "#e0245e", emit: 0.55, metal: 0.35, rough: 0.06, sym: true },
      { t: "sphere", r: 0.06, pos: [0.24, 0.64, 0.19], color: "#38bdf8", emit: 0.55, metal: 0.35, rough: 0.06, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.64, 0.78, 0.3], color: "#fff6e0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.9, 0.56, 0.34, 0.06, "#fffbe0", 1.6], [-0.88, 0.52, 0.34, 0.05, "#fff6c8", 1.5], [0.76, -0.4, 0.42, 0.05, "#fffbe0", 1.4], [-0.74, -0.38, 0.4, 0.045, "#ffe9b0", 1.3], [0.06, -0.54, 0.4, 0.045, "#fffbe0", 1.3], [0.14, 1.46, 0.14, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  cup: {
    yaw: -22,
    parts: [
      // чаша
      { t: "lathe", profile: [[0.06, -0.26], [0.24, -0.24], [0.44, -0.06], [0.62, 0.2], [0.74, 0.5], [0.78, 0.62], [0.74, 0.66]], seg: 44, pos: [0, 0.22, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.78, r: 0.07, pos: [0, 0.88, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.44, r: 0.055, pos: [0, 0.4, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // ручки
      { t: "torus", R: 0.24, r: 0.065, arc: 250, rot: [0, 0, -125], pos: [0.92, 0.5, 0], color: "#f5c542", ...GOLD, sym: true },
      { t: "torus", R: 0.2, r: 0.025, arc: 230, rot: [0, 0, -125], pos: [0.92, 0.5, 0.06], color: "#ffe07a", ...GOLD, emit: 0.25, sym: true },
      { t: "sphere", r: 0.08, pos: [0.78, 0.72, 0], color: "#ffe07a", ...GOLD, emit: 0.3, sym: true },
      // ножка и основание
      { t: "sphere", r: 0.2, pos: [0, -0.12, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.16, r: 0.045, pos: [0, -0.04, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.12, rb: 0.22, h: 0.46, pos: [0, -0.34, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.46, rb: 0.56, h: 0.16, pos: [0, -0.72, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.56, r: 0.055, pos: [0, -0.68, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.58, rb: 0.66, h: 0.18, pos: [0, -0.88, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      // эмблема и камни
      { t: "star", R: 0.23, points: 5, depth: 0.07, bevel: 0.025, pos: [0, 0.42, 0.7], color: "#fff2b0", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.07, pos: [0, 0.42, 0.78], color: "#e0245e", emit: 0.55, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.08, pos: [0, 0.7, 0.72], color: "#38bdf8", emit: 0.5, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.07, pos: [0.46, 0.62, 0.62], color: "#e0245e", emit: 0.5, metal: 0.35, rough: 0.06, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.98, 0.32], color: "#fff6e0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.74, 0.34, 0.065, "#fffbe0", 1.7], [-0.96, 0.7, 0.34, 0.055, "#fff6c8", 1.6], [0.82, 0.06, 0.48, 0.05, "#fffbe0", 1.4], [-0.8, 0.04, 0.46, 0.045, "#fff6c8", 1.3], [0.2, 1.06, 0.24, 0.045, "#fffbe0", 1.4], [-0.26, 1.02, 0.26, 0.04, "#fff6c8", 1.3]]),
    ],
  },

  flag: {
    yaw: -22,
    parts: [
      // древко и основание
      { t: "cyl", rt: 0.065, rb: 0.085, h: 1.9, pos: [-0.62, 0.02, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.09, r: 0.03, pos: [-0.62, -0.32, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.09, r: 0.03, pos: [-0.62, 0.42, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.12, pos: [-0.62, 0.94, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "star", R: 0.17, points: 5, depth: 0.05, bevel: 0.018, pos: [-0.62, 1.14, 0.02], color: "#fff2b0", emit: 0.8, metal: 0.6, rough: 0.1 },
      { t: "cyl", rt: 0.4, rb: 0.46, h: 0.12, pos: [-0.62, -0.84, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.46, r: 0.055, pos: [-0.62, -0.8, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.48, rb: 0.56, h: 0.16, pos: [-0.62, -0.96, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      // полотнище
      { t: "extrude", pts: flagPts(1.34, 0.82, 0.09), depth: 0.09, bevel: 0.035, pos: [-0.56, 0.42, 0.04], color: "#dc2626", metal: 0.18, rough: 0.3, clear: 0.85 },
      { t: "extrude", pts: flagPts(1.22, 0.66, 0.085), depth: 0.04, bevel: 0.02, pos: [-0.56, 0.42, 0.12], color: "#ef4444", metal: 0.15, rough: 0.32, clear: 0.8 },
      { t: "extrude", pts: flagPts(1.22, 0.16, 0.05), depth: 0.03, bevel: 0.012, pos: [-0.56, 0.42, 0.16], color: "#f5c542", ...GOLD, emit: 0.2 },
      { t: "torus", R: 0.36, r: 0.04, pos: [0.14, 0.42, 0.14], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.28, points: 5, depth: 0.06, bevel: 0.02, pos: [0.14, 0.42, 0.18], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "star", R: 0.16, points: 5, depth: 0.04, bevel: 0.014, pos: [0.14, 0.42, 0.24], color: "#fff6c8", metal: 0.5, rough: 0.1, emit: 0.6 },
      { t: "ring", count: 3, radius: 0.07, plane: "xy", pos: [-0.56, 0.76, 0.06], parts: [
        { t: "torus", R: 0.075, r: 0.025, pos: [0, 0, 0], color: "#f5c542", ...GOLD },
      ] },
      { t: "ring", count: 3, radius: 0.07, plane: "xy", pos: [-0.56, 0.1, 0.06], parts: [
        { t: "torus", R: 0.075, r: 0.025, pos: [0, 0, 0], color: "#f5c542", ...GOLD },
      ] },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.84, 0.86, 0.34], color: "#ffe9b0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.54, 0.34, 0.06, "#fffbe0", 1.6], [-0.86, 0.56, 0.32, 0.05, "#fff6c8", 1.5], [0.92, -0.42, 0.38, 0.05, "#fffbe0", 1.4], [-0.9, -0.5, 0.34, 0.045, "#fff6c8", 1.3], [0.46, 1.0, 0.2, 0.045, "#fffbe0", 1.4], [-0.96, 0.02, 0.3, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  wreath: {
    yaw: -22,
    parts: [
      // лавровые листья
      { t: "ring", count: 18, radius: 0.68, plane: "xy", pos: [0, 0.04, 0.02], parts: [
        { t: "leaf", len: 0.48, wid: 0.25, depth: 0.06, rot: [0, 0, 64], color: "#1f9d5a", metal: 0.12, rough: 0.34, clear: 0.7, double: true },
        { t: "leaf", len: 0.4, wid: 0.21, depth: 0.055, rot: [0, 0, 116], pos: [0, 0.03, 0.03], color: "#2fbf6b", metal: 0.12, rough: 0.32, clear: 0.7, double: true },
      ] },
      { t: "ring", count: 18, radius: 0.74, plane: "xy", start: 10, z: 0.06, pos: [0, 0.04, 0], parts: [
        { t: "sphere", r: 0.065, pos: [0, 0.06, 0], color: "#f5c542", ...GOLD, emit: 0.35 },
      ] },
      // центральная звезда
      { t: "torus", R: 0.52, r: 0.04, arc: 300, rot: [0, 0, 120], pos: [0, 0.04, -0.08], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "star", R: 0.46, points: 5, depth: 0.14, bevel: 0.045, pos: [0, 0.04, 0.08], color: "#f5c542", ...GOLD, emit: 0.35 },
      { t: "star", R: 0.28, points: 5, depth: 0.08, bevel: 0.025, pos: [0, 0.04, 0.18], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.55 },
      { t: "sphere", r: 0.11, pos: [0, 0.04, 0.25], color: "#e0245e", metal: 0.4, rough: 0.05, emit: 0.65 },
      // бант
      { t: "torus", R: 0.19, r: 0.075, pos: [0.22, -0.72, 0.14], rot: [68, 0, -24], color: "#e0245e", metal: 0.12, rough: 0.3, clear: 0.8, sym: true },
      { t: "torus", R: 0.12, r: 0.05, pos: [0.13, -0.73, 0.2], rot: [68, 0, -16], color: "#ff4d7d", metal: 0.12, rough: 0.3, clear: 0.8, sym: true },
      { t: "sphere", r: 0.11, pos: [0, -0.72, 0.22], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.2, h: 0.46, d: 0.06, rad: 0.04, bevel: 0.02, pos: [0.15, -1.0, 0.14], rot: [0, 0, 14], color: "#e0245e", metal: 0.12, rough: 0.32, clear: 0.8 },
      { t: "rbox", w: 0.2, h: 0.46, d: 0.06, rad: 0.04, bevel: 0.02, pos: [-0.15, -1.0, 0.14], rot: [0, 0, -14], color: "#e0245e", metal: 0.12, rough: 0.32, clear: 0.8 },
      { t: "rbox", w: 0.21, h: 0.075, d: 0.07, rad: 0.03, bevel: 0.015, pos: [0.21, -1.26, 0.14], rot: [0, 0, 14], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.21, h: 0.075, d: 0.07, rad: 0.03, bevel: 0.015, pos: [-0.21, -1.26, 0.14], rot: [0, 0, -14], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.82, 0.32], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.44, 0.36, 0.06, "#fffbe0", 1.6], [-0.94, 0.4, 0.36, 0.05, "#fff6c8", 1.5], [0.84, -0.44, 0.42, 0.05, "#fffbe0", 1.4], [-0.82, -0.42, 0.4, 0.045, "#fff6c8", 1.3], [0.24, 0.96, 0.24, 0.045, "#fffbe0", 1.4], [-0.24, 0.94, 0.24, 0.04, "#fff6c8", 1.3]]),
    ],
  },

  amulet: {
    yaw: -20,
    parts: [
      // основа-медальон
      { t: "sphere", r: [0.68, 0.74, 0.18], pos: [0, 0.02, -0.04], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.64, r: 0.09, pos: [0, 0.02, 0.02], color: "#ffe07a", ...GOLD },
      // глаз
      { t: "cyl", rt: 0.56, rb: 0.56, h: 0.08, pos: [0, 0.02, 0.1], rot: [90, 0, 0], color: "#1e3a8a", metal: 0.35, rough: 0.18 },
      { t: "cyl", rt: 0.43, rb: 0.43, h: 0.07, pos: [0, 0.02, 0.15], rot: [90, 0, 0], color: "#38bdf8", metal: 0.35, rough: 0.12 },
      { t: "cyl", rt: 0.3, rb: 0.3, h: 0.07, pos: [0, 0.02, 0.2], rot: [90, 0, 0], color: "#f8fafc", metal: 0.2, rough: 0.12 },
      { t: "cyl", rt: 0.19, rb: 0.19, h: 0.07, pos: [0, 0.02, 0.25], rot: [90, 0, 0], color: "#0ea5e9", metal: 0.4, rough: 0.08, emit: 0.4 },
      { t: "cyl", rt: 0.1, rb: 0.1, h: 0.07, pos: [0, 0.02, 0.3], rot: [90, 0, 0], color: "#0b1020", metal: 0.25, rough: 0.12 },
      { t: "sphere", r: 0.05, pos: [0.08, 0.09, 0.34], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
      { t: "sphere", r: 0.026, pos: [-0.07, -0.03, 0.34], color: "#ffffff", emit: 1.2, metal: 0, rough: 0.04 },
      // лучи
      { t: "ring", count: 12, radius: 0.76, plane: "xy", z: 0.0, pos: [0, 0.02, 0], parts: [
        { t: "cone", r: 0.07, h: 0.24, pos: [0, 0.12, 0], color: "#f5c542", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.045, pos: [0, 0.26, 0], color: "#fff2b0", ...GOLD, emit: 0.5 },
      ] },
      // дужка и шнур
      { t: "torus", R: 0.12, r: 0.04, pos: [0, 0.88, 0.02], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.26, r: 0.04, arc: 280, rot: [0, 0, 130], pos: [0, 0.98, 0.0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.1, r: 0.035, pos: [0.24, 1.22, 0.0], rot: [0, 0, 30], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.1, r: 0.035, pos: [-0.24, 1.22, 0.0], rot: [0, 0, -30], color: "#ffe07a", ...GOLD },
      // кисточка
      { t: "cone", r: 0.12, h: 0.22, pos: [0, -0.86, 0.04], rot: [180, 0, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.08, pos: [0, -0.94, 0.04], color: "#38bdf8", emit: 0.6, metal: 0.4, rough: 0.06 },
      { t: "rod", from: [0, -0.98, 0.04], to: [0.1, -1.28, 0.08], r: 0.028, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0, -0.98, 0.04], to: [-0.1, -1.28, 0.08], r: 0.028, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0, -0.98, 0.04], to: [0, -1.32, 0.1], r: 0.028, color: "#2563eb", metal: 0.2, rough: 0.35 },
      { t: "sphere", r: 0.045, pos: [0.1, -1.3, 0.08], color: "#fff2b0", ...GOLD, emit: 0.4 },
      { t: "sphere", r: 0.045, pos: [-0.1, -1.3, 0.08], color: "#fff2b0", ...GOLD, emit: 0.4 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.7, 0.96, 0.32], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.62, 0.34, 0.06, "#fffbe0", 1.6], [-0.94, 0.58, 0.34, 0.05, "#e0f2ff", 1.5], [0.9, -0.36, 0.4, 0.05, "#fffbe0", 1.4], [-0.88, -0.34, 0.38, 0.045, "#e0f2ff", 1.3], [0.06, 1.44, 0.14, 0.04, "#fffbe0", 1.4], [-0.5, 1.28, 0.2, 0.04, "#fff6c8", 1.3]]),
    ],
  },

  totem: {
    yaw: -22,
    parts: [
      // основание
      { t: "cyl", rt: 0.44, rb: 0.58, h: 0.18, pos: [0, -0.94, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      { t: "cyl", rt: 0.46, rb: 0.52, h: 0.14, pos: [0, -0.82, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.5, r: 0.06, pos: [0, -0.74, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // стержень
      { t: "cyl", rt: 0.07, rb: 0.1, h: 1.36, pos: [0, -0.1, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.1, rb: 0.11, h: 0.38, pos: [0, -0.38, 0], color: "#2e2a6b", metal: 0.25, rough: 0.45 },
      { t: "torus", R: 0.11, r: 0.032, pos: [0, -0.2, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.115, r: 0.032, pos: [0, -0.56, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.095, r: 0.03, pos: [0, 0.24, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.065, pos: [0, 0.08, 0.11], color: "#38bdf8", emit: 0.9, metal: 0.35, rough: 0.05 },
      { t: "sphere", r: 0.055, pos: [0, -0.72, 0.1], color: "#c084fc", emit: 0.85, metal: 0.35, rough: 0.05 },
      // головка-трезубец
      { t: "torus", R: 0.44, r: 0.065, arc: 180, pos: [0, 0.52, 0], color: "#f5c542", ...GOLD },
      { t: "petal", len: 0.92, wid: 0.3, depth: 0.1, pos: [0, 0.46, 0.02], color: "#ffd23f", ...GOLD, emit: 0.4 },
      { t: "petal", len: 0.68, wid: 0.24, depth: 0.09, pos: [0.44, 0.54, 0.02], rot: [0, 0, -14], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "sphere", r: 0.08, pos: [0, 1.4, 0.0], color: "#fff2b0", ...GOLD, emit: 0.55 },
      { t: "cone", r: 0.07, h: 0.22, pos: [0, 1.56, 0.0], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.075, pos: [0.54, 1.24, 0.0], color: "#ffe07a", ...GOLD, emit: 0.45, sym: true },
      { t: "cone", r: 0.06, h: 0.2, pos: [0.56, 1.38, 0.0], color: "#ffe07a", ...GOLD, emit: 0.45, sym: true },
      // светящийся самоцвет в центре
      { t: "torus", R: 0.23, r: 0.05, pos: [0, 0.6, 0.12], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.19, pos: [0, 0.6, 0.12], color: "#38bdf8", metal: 0.42, rough: 0.04, clear: 1, emit: 1.0 },
      { t: "sphere", r: 0.09, pos: [0, 0.62, 0.27], color: "#e0f7ff", emit: 1.4, metal: 0, rough: 0.04, opacity: 0.85 },
      { t: "ring", count: 4, radius: 0.72, plane: "xy", start: 45, z: 0.0, pos: [0, 0.6, 0], parts: [
        { t: "cone", r: 0.055, h: 0.2, pos: [0, 0.1, 0], color: "#ffe07a", ...GOLD, emit: 0.45 },
      ] },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.78, 1.0, 0.3], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.56, 0.36, 0.06, "#e0f7ff", 1.6], [-0.86, 0.62, 0.34, 0.05, "#fffbe0", 1.5], [0.74, -0.44, 0.44, 0.05, "#c4b5fd", 1.4], [-0.74, -0.48, 0.42, 0.045, "#fffbe0", 1.3], [0.1, 1.78, 0.14, 0.045, "#fffbe0", 1.5], [-0.44, -1.04, 0.36, 0.04, "#c4b5fd", 1.3]]),
    ],
  },

  seal: {
    yaw: -22,
    parts: [
      // пергамент
      { t: "rbox", w: 1.68, h: 0.9, d: 0.07, rad: 0.06, bevel: 0.03, pos: [0, -0.62, -0.02], rot: [0, 0, -4], color: "#f3e3b8", metal: 0.04, rough: 0.5, clear: 0.3 },
      { t: "rbox", w: 1.66, h: 0.09, d: 0.09, rad: 0.04, bevel: 0.02, pos: [0, -0.2, -0.01], rot: [0, 0, -4], color: "#e2c98f", metal: 0.05, rough: 0.5 },
      { t: "rbox", w: 1.66, h: 0.09, d: 0.09, rad: 0.04, bevel: 0.02, pos: [0, -1.04, -0.01], rot: [0, 0, -4], color: "#e2c98f", metal: 0.05, rough: 0.5 },
      // сургучная печать
      { t: "ring", count: 12, radius: 0.56, plane: "xy", z: 0.06, pos: [0, -0.04, 0], parts: [
        { t: "sphere", r: 0.17, pos: [0, 0, 0], color: "#c81e3a", metal: 0.18, rough: 0.28, emit: 0.15 },
      ] },
      { t: "sphere", r: [0.64, 0.66, 0.22], pos: [0, -0.04, 0.08], color: "#c81e3a", metal: 0.18, rough: 0.26, emit: 0.15 },
      { t: "sphere", r: [0.48, 0.5, 0.12], pos: [0, -0.04, 0.24], color: "#e0245e", metal: 0.2, rough: 0.24, emit: 0.22 },
      { t: "torus", R: 0.48, r: 0.04, pos: [0, -0.04, 0.3], color: "#f5c542", ...GOLD, emit: 0.35 },
      // корона на печати
      { t: "extrude", shape: "crown", w: 0.62, h: 0.4, spikes: 3, depth: 0.12, bevel: 0.04, pos: [0, -0.02, 0.36], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.065, pos: [0, -0.14, 0.44], color: "#e0245e", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.055, pos: [0.22, -0.16, 0.43], color: "#38bdf8", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.055, pos: [-0.22, -0.16, 0.43], color: "#34d399", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.05, pos: [0, 0.2, 0.43], color: "#fff2b0", emit: 0.6, metal: 0.35, rough: 0.06 },
      // лента и хвосты
      { t: "rbox", w: 1.5, h: 0.28, d: 0.06, rad: 0.05, bevel: 0.02, pos: [0, -0.58, 0.14], rot: [0, 0, -3], color: "#b91c1c", metal: 0.1, rough: 0.42 },
      { t: "rbox", w: 1.5, h: 0.07, d: 0.07, rad: 0.03, bevel: 0.012, pos: [0, -0.44, 0.16], rot: [0, 0, -3], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.22, h: 0.56, d: 0.06, rad: 0.04, bevel: 0.02, pos: [0.24, -0.98, 0.16], rot: [0, 0, 12], color: "#b91c1c", metal: 0.1, rough: 0.42 },
      { t: "rbox", w: 0.22, h: 0.56, d: 0.06, rad: 0.04, bevel: 0.02, pos: [-0.24, -0.98, 0.16], rot: [0, 0, -12], color: "#b91c1c", metal: 0.1, rough: 0.42 },
      // лавровые ветви по бокам
      { t: "leaf", len: 0.36, wid: 0.17, depth: 0.05, pos: [0.74, 0.02, 0.1], rot: [0, 0, -52], color: "#f5c542", ...GOLD, double: true, sym: true },
      { t: "leaf", len: 0.34, wid: 0.16, depth: 0.05, pos: [0.82, -0.2, 0.1], rot: [0, 0, -84], color: "#ffe07a", ...GOLD, double: true, sym: true },
      { t: "leaf", len: 0.3, wid: 0.15, depth: 0.05, pos: [0.74, 0.26, 0.08], rot: [0, 0, -26], color: "#ffe07a", ...GOLD, double: true, sym: true },
      { t: "sphere", r: 0.06, pos: [0.92, -0.08, 0.12], color: "#f5c542", ...GOLD, emit: 0.4, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.84, 0.32], color: "#fff6e0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.56, 0.34, 0.06, "#fffbe0", 1.6], [-0.92, 0.52, 0.34, 0.05, "#fff6c8", 1.5], [0.92, -0.42, 0.42, 0.05, "#fffbe0", 1.4], [-0.9, -0.38, 0.4, 0.045, "#ffe0e5", 1.3], [0.06, 0.46, 0.44, 0.04, "#fffbe0", 1.3], [-0.2, 1.02, 0.2, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  sphere: {
    yaw: -22,
    parts: [
      // сфера
      { t: "sphere", r: 0.52, pos: [0, 0.06, 0], color: "#bae6fd", metal: 0.42, rough: 0.04, clear: 1, emit: 0.65 },
      { t: "sphere", r: 0.35, pos: [0, 0.06, 0], color: "#ffffff", emit: 1.1, metal: 0.1, rough: 0.06, opacity: 0.8 },
      { t: "sphere", r: 0.12, pos: [0.22, 0.14, 0.34], color: "#f0abfc", emit: 1.2, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.1, pos: [-0.2, -0.06, 0.38], color: "#38bdf8", emit: 1.2, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.08, pos: [0.3, 0.42, 0.32], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
      // армиллярные кольца
      { t: "torus", R: 0.82, r: 0.045, rot: [72, 0, 12], pos: [0, 0.06, 0], color: "#f5c542", ...GOLD, emit: 0.25 },
      { t: "torus", R: 0.87, r: 0.04, rot: [0, 0, 0], pos: [0, 0.06, 0], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "torus", R: 0.84, r: 0.04, rot: [50, 42, -32], pos: [0, 0.06, 0], color: "#f5c542", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.075, pos: [0.76, 0.52, 0.36], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.065, pos: [-0.7, -0.42, 0.38], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.07, pos: [0.16, 0.88, -0.26], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // ось
      { t: "rod", from: [0, -1.04, 0], to: [0, 1.12, 0], r: 0.045, color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.1, pos: [0, 1.14, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "star", R: 0.15, points: 5, depth: 0.05, bevel: 0.016, pos: [0, 1.32, 0.0], color: "#fff2b0", emit: 0.9, metal: 0.55, rough: 0.1 },
      // подставка
      { t: "cyl", rt: 0.3, rb: 0.4, h: 0.22, pos: [0, -0.86, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.5, rb: 0.58, h: 0.14, pos: [0, -1.0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.58, r: 0.055, pos: [0, -0.96, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.6, rb: 0.68, h: 0.16, pos: [0, -1.14, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.9, 0.32], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.5, 0.36, 0.06, "#e0f7ff", 1.6], [-0.94, 0.44, 0.34, 0.05, "#fffbe0", 1.5], [0.86, -0.44, 0.42, 0.05, "#bae6fd", 1.4], [-0.84, -0.4, 0.4, 0.045, "#fffbe0", 1.3], [0.1, 1.52, 0.12, 0.04, "#fffbe0", 1.4], [-0.56, 1.02, 0.24, 0.04, "#e0f7ff", 1.3]]),
    ],
  },

  blade: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0.02, 0.06, 0], rot: [0, 0, -24], parts: [
        { t: "extrude", pts: [[-0.16, 0], [-0.22, 0.28], [-0.22, 0.56], [-0.14, 0.82], [0, 1.04], [0.2, 1.2], [0.38, 1.3], [0.26, 1.12], [0.12, 0.92], [0.02, 0.68], [-0.02, 0.44], [-0.02, 0.2], [0.04, 0]], depth: 0.1, bevel: 0.03, pos: [0, 0, -0.06], scale: [1.08, 1.05, 1], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
        { t: "extrude", pts: [[-0.16, 0], [-0.22, 0.28], [-0.22, 0.56], [-0.14, 0.82], [0, 1.04], [0.2, 1.2], [0.38, 1.3], [0.26, 1.12], [0.12, 0.92], [0.02, 0.68], [-0.02, 0.44], [-0.02, 0.2], [0.04, 0]], depth: 0.13, bevel: 0.035, pos: [0, 0, 0.02], color: "#dfe7f5", ...SILVER },
        { t: "extrude", pts: [[-0.1, 0.04], [-0.14, 0.3], [-0.14, 0.56], [-0.07, 0.8], [0.03, 0.98], [0.12, 1.08], [0.09, 0.94], [0.0, 0.74], [-0.06, 0.5], [-0.06, 0.26], [-0.02, 0.04]], depth: 0.03, bevel: 0.012, pos: [0, 0, 0.09], color: "#f8fbff", metal: 0.55, rough: 0.08, clear: 1, emit: 0.25 },
        { t: "sphere", r: 0.055, pos: [0.04, 0.46, 0.11], color: "#7dd3fc", emit: 1.3, metal: 0.3, rough: 0.06 },
        { t: "sphere", r: 0.05, pos: [0.09, 0.68, 0.11], color: "#e0f7ff", emit: 1.3, metal: 0.3, rough: 0.06 },
        { t: "sphere", r: 0.045, pos: [0.17, 0.9, 0.11], color: "#7dd3fc", emit: 1.3, metal: 0.3, rough: 0.06 },
        // гарда
        { t: "rbox", w: 0.74, h: 0.17, d: 0.2, rad: 0.07, bevel: 0.035, pos: [0, -0.06, 0], rot: [0, 0, -6], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.1, pos: [0.38, -0.04, 0], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
        { t: "cone", r: 0.07, h: 0.24, pos: [0.48, 0.05, 0], rot: [0, 0, -52], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
        { t: "sphere", r: 0.095, pos: [0, -0.06, 0.13], color: "#e0245e", metal: 0.38, rough: 0.05, emit: 0.55 },
        { t: "torus", R: 0.12, r: 0.035, pos: [0, -0.1, 0.1], color: "#ffe07a", ...GOLD },
        // рукоять
        { t: "cyl", rt: 0.095, rb: 0.11, h: 0.52, pos: [0, -0.38, 0], color: "#3b2a5e", metal: 0.2, rough: 0.5 },
        { t: "torus", R: 0.105, r: 0.026, pos: [0, -0.24, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.11, r: 0.026, pos: [0, -0.38, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.115, r: 0.026, pos: [0, -0.52, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.15, pos: [0, -0.7, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.075, pos: [0, -0.7, 0.14], color: "#38bdf8", emit: 0.8, metal: 0.35, rough: 0.05 },
        { t: "torus", R: 0.1, r: 0.03, pos: [0, -0.88, 0], color: "#ffe07a", ...GOLD },
        { t: "star", R: 0.19, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.42, 1.32, 0.16], color: "#e0f7ff", emit: 1.8, metal: 0, rough: 0.05 },
      ] },
      ...stars([[0.94, 0.74, 0.32, 0.065, "#e0f7ff", 1.7], [-0.72, 0.86, 0.32, 0.055, "#fffbe0", 1.6], [0.86, -0.42, 0.4, 0.05, "#e0f7ff", 1.5], [-0.8, -0.5, 0.38, 0.045, "#fffbe0", 1.4], [-0.24, 1.2, 0.2, 0.045, "#fffbe0", 1.5], [0.4, -0.98, 0.36, 0.04, "#c4b5fd", 1.3], [-0.3, 0.1, 0.44, 0.04, "#e0f7ff", 1.3]]),
    ],
  },

  spear: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0.02, 0.02, 0], rot: [0, 0, -26], parts: [
        // древко
        { t: "cyl", rt: 0.06, rb: 0.085, h: 1.9, pos: [0, -0.3, 0], color: "#312a6e", metal: 0.35, rough: 0.3, clear: 0.7 },
        { t: "cyl", rt: 0.1, rb: 0.105, h: 0.36, pos: [0, -0.82, 0], color: "#7c2d5b", metal: 0.1, rough: 0.55 },
        { t: "torus", R: 0.1, r: 0.03, pos: [0, -0.62, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.105, r: 0.03, pos: [0, -1.0, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.095, r: 0.03, pos: [0, 0.06, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "torus", R: 0.1, r: 0.03, pos: [0, 0.34, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.09, pos: [0, 0.2, 0.11], color: "#38bdf8", emit: 0.85, metal: 0.35, rough: 0.05 },
        { t: "sphere", r: 0.07, pos: [0, -0.2, 0.1], color: "#c084fc", emit: 0.8, metal: 0.35, rough: 0.05 },
        // наконечник
        { t: "extrude", pts: [[0, 1.72], [0.15, 1.4], [0.2, 1.16], [0.42, 1.04], [0.26, 0.92], [0.23, 0.72], [0.1, 0.56], [0, 0.5], [-0.1, 0.56], [-0.23, 0.72], [-0.26, 0.92], [-0.42, 1.04], [-0.2, 1.16], [-0.15, 1.4]], depth: 0.09, bevel: 0.03, pos: [0, 0, -0.05], scale: [1.08, 1.04, 1], color: "#ffd23f", ...GOLD, emit: 0.5 },
        { t: "extrude", pts: [[0, 1.72], [0.15, 1.4], [0.2, 1.16], [0.42, 1.04], [0.26, 0.92], [0.23, 0.72], [0.1, 0.56], [0, 0.5], [-0.1, 0.56], [-0.23, 0.72], [-0.26, 0.92], [-0.42, 1.04], [-0.2, 1.16], [-0.15, 1.4]], depth: 0.13, bevel: 0.04, pos: [0, 0, 0.03], color: "#eef3ff", ...SILVER },
        { t: "extrude", pts: [[0, 1.6], [0.08, 1.32], [0.1, 1.12], [0.16, 0.98], [0.06, 0.88], [0.05, 0.7], [0, 0.58], [-0.05, 0.7], [-0.06, 0.88], [-0.16, 0.98], [-0.1, 1.12], [-0.08, 1.32]], depth: 0.04, bevel: 0.014, pos: [0, 0, 0.11], color: "#f8fbff", metal: 0.55, rough: 0.08, emit: 0.25 },
        { t: "torus", R: 0.18, r: 0.05, pos: [0, 0.94, 0.13], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.12, pos: [0, 0.94, 0.14], color: "#38bdf8", metal: 0.42, rough: 0.04, clear: 1, emit: 1.0 },
        { t: "sphere", r: 0.06, pos: [0, 0.96, 0.25], color: "#e0f7ff", emit: 1.4, metal: 0, rough: 0.04 },
        // крючья-крылья
        { t: "torus", R: 0.15, r: 0.05, arc: 220, rot: [0, 0, -40], pos: [0.42, 0.58, 0.02], color: "#f5c542", ...GOLD, sym: true },
        { t: "sphere", r: 0.075, pos: [0.56, 0.68, 0.02], color: "#ffe07a", ...GOLD, emit: 0.4, sym: true },
        { t: "cone", r: 0.06, h: 0.22, pos: [0.18, 0.52, 0.04], rot: [0, 0, -30], color: "#e0245e", metal: 0.15, rough: 0.35, emit: 0.3, sym: true },
        // ленты
        { t: "rbox", w: 0.1, h: 0.4, d: 0.04, rad: 0.03, bevel: 0.015, pos: [0.2, 0.24, 0.1], rot: [0, 0, 14], color: "#e0245e", metal: 0.1, rough: 0.4 },
        { t: "rbox", w: 0.1, h: 0.36, d: 0.04, rad: 0.03, bevel: 0.015, pos: [-0.2, 0.26, 0.1], rot: [0, 0, -14], color: "#e0245e", metal: 0.1, rough: 0.4 },
        // пятка
        { t: "sphere", r: 0.11, pos: [0, -1.24, 0], color: "#f5c542", ...GOLD },
        { t: "cone", r: 0.09, h: 0.26, pos: [0, -1.4, 0], rot: [180, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
        { t: "star", R: 0.19, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0, 1.84, 0.16], color: "#e0f7ff", emit: 1.8, metal: 0, rough: 0.05 },
      ] },
      ...stars([[0.74, 1.06, 0.34, 0.065, "#e0f7ff", 1.7], [-0.74, 0.92, 0.34, 0.055, "#fffbe0", 1.6], [0.78, -0.36, 0.42, 0.05, "#e0f7ff", 1.5], [-0.74, -0.5, 0.4, 0.045, "#fffbe0", 1.4], [-0.66, 1.16, 0.26, 0.045, "#fffbe0", 1.5], [0.5, -1.06, 0.38, 0.04, "#c4b5fd", 1.3], [-0.16, 0.22, 0.46, 0.04, "#e0f7ff", 1.3]]),
    ],
  },

  helmet: {
    yaw: -22,
    parts: [
      // купол и личина
      { t: "sphere", r: [0.62, 0.66, 0.62], pos: [0, 0.22, 0], color: "#c7d2e8", metal: 0.92, rough: 0.18, clear: 0.9 },
      { t: "sphere", r: [0.52, 0.48, 0.52], pos: [0, -0.02, 0.22], color: "#aebbd8", metal: 0.9, rough: 0.2 },
      { t: "rbox", w: 0.92, h: 0.17, d: 0.3, rad: 0.08, bevel: 0.035, pos: [0, 0.3, 0.55], color: "#dfe7f5", ...SILVER },
      { t: "rbox", w: 0.64, h: 0.13, d: 0.12, rad: 0.055, bevel: 0.025, pos: [0, 0.2, 0.68], color: "#151222", metal: 0.25, rough: 0.2 },
      { t: "rbox", w: 0.13, h: 0.05, d: 0.05, rad: 0.02, bevel: 0.01, pos: [0.18, 0.2, 0.73], color: "#7dd3fc", emit: 1.8, metal: 0, rough: 0.08, sym: true },
      { t: "rbox", w: 0.08, h: 0.26, d: 0.12, rad: 0.03, bevel: 0.02, pos: [0, 0.17, 0.74], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.28, h: 0.035, d: 0.03, rad: 0.015, bevel: 0.008, pos: [0, -0.1, 0.71], color: "#151222", metal: 0.2, rough: 0.25 },
      { t: "rbox", w: 0.22, h: 0.035, d: 0.03, rad: 0.015, bevel: 0.008, pos: [0, -0.17, 0.69], color: "#151222", metal: 0.2, rough: 0.25 },
      { t: "sphere", r: 0.035, pos: [0, -0.12, 0.71], color: "#151222", metal: 0.2, rough: 0.25 },
      { t: "sphere", r: 0.035, pos: [0.12, -0.14, 0.7], color: "#151222", metal: 0.2, rough: 0.25, sym: true },
      // щёки и назатыльник
      { t: "sphere", r: [0.15, 0.3, 0.22], pos: [0.46, -0.06, 0.36], color: "#aebbd8", metal: 0.9, rough: 0.22, sym: true },
      { t: "cyl", rt: 0.56, rb: 0.72, h: 0.24, pos: [0, -0.42, 0], color: "#aebbd8", metal: 0.9, rough: 0.22 },
      { t: "torus", R: 0.68, r: 0.055, pos: [0, -0.52, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // гребень и плюмаж
      { t: "torus", R: 0.68, r: 0.075, arc: 180, rot: [0, 90, 0], pos: [0, 0.24, 0], color: "#f5c542", ...GOLD },
      { t: "petal", len: 0.9, wid: 0.34, depth: 0.09, pos: [0, 0.86, -0.08], rot: [-76, 0, 0], color: "#e0245e", metal: 0.15, rough: 0.35, emit: 0.3 },
      { t: "petal", len: 0.76, wid: 0.3, depth: 0.085, pos: [0.12, 0.84, -0.06], rot: [-70, 0, -22], color: "#ff4d7d", metal: 0.15, rough: 0.35, emit: 0.3, sym: true },
      { t: "petal", len: 0.6, wid: 0.26, depth: 0.075, pos: [0.06, 0.9, -0.02], rot: [-84, 0, -8], color: "#ff7a9c", metal: 0.15, rough: 0.35, emit: 0.35 },
      { t: "sphere", r: 0.1, pos: [0, 0.94, 0.04], color: "#f5c542", ...GOLD },
      // золотые «крылья» и звезда на лбу
      { t: "petal", len: 0.32, wid: 0.14, depth: 0.06, pos: [0.6, 0.34, 0.02], rot: [0, 0, -56], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "petal", len: 0.26, wid: 0.12, depth: 0.055, pos: [0.64, 0.2, 0.04], rot: [0, 0, -86], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "star", R: 0.13, points: 5, depth: 0.045, bevel: 0.015, pos: [0, 0.44, 0.64], color: "#ffe07a", ...GOLD, emit: 0.55 },
      { t: "sphere", r: 0.055, pos: [0, 0.44, 0.7], color: "#38bdf8", emit: 0.8, metal: 0.35, rough: 0.05 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.78, 0.98, 0.32], color: "#fffbe0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.62, 0.34, 0.06, "#e0f2ff", 1.6], [-0.98, 0.58, 0.34, 0.05, "#fffbe0", 1.5], [0.88, -0.42, 0.42, 0.05, "#e0f2ff", 1.4], [-0.86, -0.4, 0.4, 0.045, "#fffbe0", 1.3], [0.06, -0.76, 0.42, 0.04, "#e0f2ff", 1.3], [-0.4, 0.84, 0.36, 0.045, "#fffbe0", 1.3]]),
    ],
  },

  breastplate: {
    yaw: -22,
    parts: [
      // плащ
      { t: "rbox", w: 0.5, h: 0.86, d: 0.08, rad: 0.08, bevel: 0.03, pos: [-0.4, -0.12, -0.34], rot: [0, 0, 10], color: "#9f1239", metal: 0.08, rough: 0.55 },
      { t: "rbox", w: 0.5, h: 0.86, d: 0.08, rad: 0.08, bevel: 0.03, pos: [0.4, -0.12, -0.34], rot: [0, 0, -10], color: "#9f1239", metal: 0.08, rough: 0.55 },
      // кираса
      { t: "extrude", pts: [[-0.66, 0.62], [-0.68, 0.3], [-0.56, -0.08], [-0.4, -0.58], [0, -0.74], [0.4, -0.58], [0.56, -0.08], [0.68, 0.3], [0.66, 0.62], [0.4, 0.72], [0.2, 0.64], [0, 0.5], [-0.2, 0.64], [-0.4, 0.72]], depth: 0.48, bevel: 0.1, pos: [0, 0, 0], color: "#c7d2e8", metal: 0.88, rough: 0.2, clear: 0.9 },
      { t: "extrude", pts: [[-0.66, 0.62], [-0.68, 0.3], [-0.56, -0.08], [-0.4, -0.58], [0, -0.74], [0.4, -0.58], [0.56, -0.08], [0.68, 0.3], [0.66, 0.62], [0.4, 0.72], [0.2, 0.64], [0, 0.5], [-0.2, 0.64], [-0.4, 0.72]], depth: 0.14, bevel: 0.06, pos: [0, 0.02, 0.28], scale: [0.86, 0.86, 1], color: "#e3eaf7", metal: 0.88, rough: 0.16, clear: 0.95 },
      // наплечники
      { t: "sphere", r: [0.31, 0.27, 0.33], pos: [0.64, 0.56, 0.0], color: "#dfe7f5", ...SILVER, sym: true },
      { t: "sphere", r: [0.15, 0.13, 0.17], pos: [0.66, 0.8, 0.02], color: "#f5c542", ...GOLD, emit: 0.35, sym: true },
      { t: "torus", R: 0.3, r: 0.05, pos: [0.64, 0.56, 0.0], rot: [0, 0, 0], color: "#f5c542", ...GOLD, sym: true },
      { t: "petal", len: 0.3, wid: 0.14, depth: 0.06, pos: [0.8, 0.72, 0.02], rot: [0, 0, -42], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // ворот
      { t: "torus", R: 0.24, r: 0.055, arc: 180, rot: [0, 0, 180], pos: [0, 0.6, 0.3], color: "#f5c542", ...GOLD },
      // центральный гребень, эмблема и крылья
      { t: "rbox", w: 0.1, h: 1.1, d: 0.08, rad: 0.04, bevel: 0.025, pos: [0, 0.0, 0.34], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.29, points: 5, depth: 0.1, bevel: 0.035, pos: [0, 0.04, 0.38], color: "#ffd23f", ...GOLD, emit: 0.42 },
      { t: "star", R: 0.17, points: 5, depth: 0.06, bevel: 0.02, pos: [0, 0.04, 0.46], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.55 },
      { t: "sphere", r: 0.1, pos: [0, 0.04, 0.52], color: "#38bdf8", metal: 0.42, rough: 0.04, clear: 1, emit: 1.0 },
      { t: "petal", len: 0.46, wid: 0.17, depth: 0.07, pos: [0.2, 0.08, 0.36], rot: [0, 0, -68], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "petal", len: 0.36, wid: 0.14, depth: 0.06, pos: [0.24, -0.12, 0.36], rot: [0, 0, -98], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // сегменты живота и пояс
      { t: "rbox", w: 0.86, h: 0.16, d: 0.1, rad: 0.06, bevel: 0.03, pos: [0, -0.38, 0.33], color: "#b7c4dd", metal: 0.8, rough: 0.25 },
      { t: "rbox", w: 0.68, h: 0.14, d: 0.1, rad: 0.06, bevel: 0.03, pos: [0, -0.53, 0.34], color: "#aebbd8", metal: 0.8, rough: 0.25 },
      { t: "rbox", w: 1.04, h: 0.16, d: 0.12, rad: 0.06, bevel: 0.035, pos: [0, -0.65, 0.32], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.085, pos: [0, -0.65, 0.4], color: "#e0245e", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.05, pos: [0.34, 0.34, 0.38], color: "#7dd3fc", emit: 0.9, metal: 0.35, rough: 0.05, sym: true },
      { t: "sphere", r: 0.045, pos: [0.3, -0.16, 0.38], color: "#7dd3fc", emit: 0.85, metal: 0.35, rough: 0.05, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.72, 0.94, 0.34], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.74, 0.36, 0.06, "#e0f2ff", 1.6], [-0.94, 0.7, 0.36, 0.05, "#fffbe0", 1.5], [0.82, -0.48, 0.44, 0.05, "#e0f2ff", 1.4], [-0.8, -0.46, 0.42, 0.045, "#fffbe0", 1.3], [0.06, 1.02, 0.22, 0.045, "#fffbe0", 1.4], [-0.56, 0.9, 0.28, 0.04, "#e0f2ff", 1.3]]),
    ],
  },

  scepter2: {
    yaw: -22,
    parts: [
      // жезл
      { t: "cyl", rt: 0.06, rb: 0.085, h: 1.5, pos: [0, -0.35, 0], color: "#3b2a6e", metal: 0.35, rough: 0.28 },
      { t: "cyl", rt: 0.09, rb: 0.1, h: 0.36, pos: [0, -0.45, 0], color: "#7c2d5b", metal: 0.1, rough: 0.55 },
      { t: "torus", R: 0.085, r: 0.028, pos: [0, -0.68, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.1, r: 0.03, pos: [0, -0.26, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.09, r: 0.03, pos: [0, 0.02, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.08, r: 0.028, pos: [0, 0.3, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.07, pos: [0, 0.16, 0.1], color: "#38bdf8", emit: 0.85, metal: 0.35, rough: 0.05 },
      { t: "sphere", r: 0.06, pos: [0, -0.16, 0.1], color: "#c084fc", emit: 0.85, metal: 0.35, rough: 0.05 },
      { t: "sphere", r: 0.1, pos: [0, -1.02, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.085, h: 0.24, pos: [0, -1.18, 0], rot: [180, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "sphere", r: 0.06, pos: [0, -0.72, 0.1], color: "#c084fc", emit: 0.8, metal: 0.35, rough: 0.05 },
      // колыбель-полумесяц
      { t: "torus", R: 0.34, r: 0.06, arc: 220, rot: [0, 0, 160], pos: [0, 0.5, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.075, pos: [0.32, 0.62, 0], color: "#ffe07a", ...GOLD, emit: 0.4, sym: true },
      // кристалл
      { t: "crystal", r: 0.3, tall: 2.4, pos: [0, 0.96, 0], flat: true, color: "#7dd3fc", metal: 0.4, rough: 0.04, clear: 1, emit: 0.8 },
      { t: "crystal", r: 0.17, tall: 1.8, pos: [0, 1.0, 0.08], flat: true, color: "#e0f7ff", metal: 0.3, rough: 0.04, clear: 1, emit: 1.2 },
      { t: "crystal", r: 0.11, tall: 1.5, pos: [0.52, 0.96, 0.12], rot: [0, 0, -22], flat: true, color: "#c4b5fd", metal: 0.35, rough: 0.05, emit: 0.9 },
      { t: "crystal", r: 0.1, tall: 1.4, pos: [-0.5, 1.0, 0.12], rot: [0, 0, 20], flat: true, color: "#93c5fd", metal: 0.35, rough: 0.05, emit: 0.9 },
      // орбиты и звёзды
      { t: "torus", R: 0.46, r: 0.03, arc: 280, rot: [70, 20, 10], pos: [0, 1.0, 0], color: "#ffe07a", ...GOLD, emit: 0.75 },
      { t: "torus", R: 0.38, r: 0.025, arc: 240, rot: [60, -34, -22], pos: [0, 1.0, 0], color: "#c4b5fd", metal: 0.3, rough: 0.15, emit: 1.0 },
      { t: "petal", len: 0.46, wid: 0.16, depth: 0.06, pos: [0.34, 0.44, 0.04], rot: [0, 0, -72], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.72, 1.28, 0.22], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.66, 1.38, 0.22], color: "#fff6c8", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.9, 0.74, 0.34, 0.06, "#e0f7ff", 1.7], [-0.88, 0.64, 0.34, 0.055, "#fffbe0", 1.6], [0.82, 0.2, 0.42, 0.05, "#c4b5fd", 1.5], [-0.8, 0.14, 0.42, 0.045, "#e0f7ff", 1.4], [0.1, 1.86, 0.12, 0.05, "#fffbe0", 1.6], [-0.42, 1.68, 0.18, 0.04, "#fffbe0", 1.4], [0.18, 0.66, 0.46, 0.04, "#e0f7ff", 1.3]]),
    ],
  },

  bookofspells: {
    yaw: -20,
    parts: [
      // переплёт и корешок
      { t: "rbox", w: 0.18, h: 1.2, d: 0.3, rad: 0.06, bevel: 0.03, pos: [0, -0.05, -0.1], color: "#0b5f58", metal: 0.35, rough: 0.28 },
      { t: "rbox", w: 0.2, h: 0.1, d: 0.32, rad: 0.03, bevel: 0.02, pos: [0, 0.44, -0.1], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.2, h: 0.1, d: 0.32, rad: 0.03, bevel: 0.02, pos: [0, -0.54, -0.1], color: "#f5c542", ...GOLD },
      // левая страница
      { t: "group", pos: [-0.45, -0.05, 0.02], rot: [0, -26, 4], parts: [
        { t: "rbox", w: 0.88, h: 1.14, d: 0.09, rad: 0.05, bevel: 0.03, pos: [0, 0, -0.09], color: "#0f766e", metal: 0.35, rough: 0.24, clear: 0.85 },
        { t: "rbox", w: 0.8, h: 1.06, d: 0.09, rad: 0.04, bevel: 0.025, pos: [0, 0, 0], color: "#fff4d6", metal: 0.04, rough: 0.45, clear: 0.3 },
        { t: "rbox", w: 0.52, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.04, 0.36, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "rbox", w: 0.4, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.1, 0.24, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "rbox", w: 0.46, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [-0.07, 0.12, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "torus", R: 0.15, r: 0.025, pos: [0, -0.24, 0.07], color: "#f5c542", ...GOLD, emit: 0.6 },
        { t: "star", R: 0.12, points: 5, depth: 0.035, bevel: 0.012, pos: [0, -0.24, 0.08], color: "#ffe07a", ...GOLD, emit: 0.9 },
        { t: "sphere", r: 0.035, pos: [0.24, -0.4, 0.07], color: "#38bdf8", emit: 1.0, metal: 0.3, rough: 0.06 },
        { t: "sphere", r: 0.03, pos: [0.16, -0.48, 0.07], color: "#c084fc", emit: 1.0, metal: 0.3, rough: 0.06 },
        { t: "sphere", r: 0.028, pos: [-0.3, 0.44, 0.06], color: "#ffe07a", ...GOLD, emit: 0.6 },
        { t: "rbox", w: 0.17, h: 0.17, d: 0.06, rad: 0.04, bevel: 0.02, pos: [0.37, 0.55, 0.03], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.17, h: 0.17, d: 0.06, rad: 0.04, bevel: 0.02, pos: [0.37, -0.55, 0.03], color: "#f5c542", ...GOLD },
      ] },
      // правая страница
      { t: "group", pos: [0.45, -0.05, 0.02], rot: [0, 26, -4], parts: [
        { t: "rbox", w: 0.88, h: 1.14, d: 0.09, rad: 0.05, bevel: 0.03, pos: [0, 0, -0.09], color: "#0f766e", metal: 0.35, rough: 0.24, clear: 0.85 },
        { t: "rbox", w: 0.8, h: 1.06, d: 0.09, rad: 0.04, bevel: 0.025, pos: [0, 0, 0], color: "#fff4d6", metal: 0.04, rough: 0.45, clear: 0.3 },
        { t: "rbox", w: 0.5, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [0.04, 0.36, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "rbox", w: 0.4, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [0.1, 0.24, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "rbox", w: 0.44, h: 0.04, d: 0.02, rad: 0.02, bevel: 0.008, pos: [0.08, 0.12, 0.06], color: "#0f766e", metal: 0.15, rough: 0.35, emit: 0.2 },
        { t: "torus", R: 0.17, r: 0.028, pos: [0, -0.26, 0.07], color: "#c084fc", metal: 0.3, rough: 0.15, emit: 1.0 },
        { t: "star", R: 0.15, points: 5, depth: 0.04, bevel: 0.014, pos: [0, -0.26, 0.08], color: "#38bdf8", emit: 1.2, metal: 0.35, rough: 0.06 },
        { t: "ring", count: 5, radius: 0.2, plane: "xy", z: 0.07, pos: [0, -0.26, 0], parts: [
          { t: "sphere", r: 0.03, pos: [0, 0, 0], color: "#fff6c8", emit: 1.3, metal: 0, rough: 0.06 },
        ] },
        { t: "sphere", r: 0.035, pos: [-0.26, -0.42, 0.07], color: "#e0245e", emit: 1.0, metal: 0.3, rough: 0.06 },
        { t: "sphere", r: 0.03, pos: [0.28, 0.44, 0.07], color: "#ffe07a", ...GOLD, emit: 0.7 },
        { t: "rbox", w: 0.17, h: 0.17, d: 0.06, rad: 0.04, bevel: 0.02, pos: [-0.37, 0.55, 0.03], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.17, h: 0.17, d: 0.06, rad: 0.04, bevel: 0.02, pos: [-0.37, -0.55, 0.03], color: "#f5c542", ...GOLD },
      ] },
      // закладка
      { t: "rbox", w: 0.13, h: 0.48, d: 0.04, rad: 0.03, bevel: 0.015, pos: [0.22, -0.72, 0.2], rot: [0, 0, 6], color: "#e0245e", metal: 0.08, rough: 0.45 },
      { t: "star", R: 0.07, points: 5, depth: 0.03, bevel: 0.01, pos: [0.24, -0.98, 0.22], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // магия над книгой
      { t: "sphere", r: [0.46, 0.38, 0.3], pos: [0, 0.42, 0.08], color: "#a7f3d0", opacity: 0.2, emit: 0.8, metal: 0, rough: 0.2, clear: 0.2 },
      { t: "torus", R: 0.34, r: 0.03, arc: 300, rot: [74, 0, 14], pos: [0, 0.58, 0.1], color: "#ffe07a", ...GOLD, emit: 0.9, opacity: 0.9 },
      { t: "torus", R: 0.44, r: 0.025, arc: 260, rot: [62, 0, -22], pos: [0, 0.58, 0.1], color: "#7dd3fc", metal: 0.3, rough: 0.15, emit: 1.1 },
      { t: "star", R: 0.29, points: 5, depth: 0.09, bevel: 0.03, pos: [0, 0.62, 0.24], color: "#ffe07a", ...GOLD, emit: 1.0 },
      { t: "star", R: 0.17, points: 5, depth: 0.05, bevel: 0.018, pos: [0, 0.62, 0.31], color: "#fff6c8", metal: 0.45, rough: 0.1, emit: 1.2 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.44, 0.52, 0.32], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.12, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.42, 0.46, 0.32], color: "#e9d5ff", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.24, 0.94, 0.2, 0.05, "#fffbe0", 1.7], [-0.2, 0.96, 0.2, 0.045, "#e9d5ff", 1.6], [0.62, 0.84, 0.26, 0.045, "#e0f7ff", 1.5], [-0.6, 0.8, 0.26, 0.04, "#fffbe0", 1.4], [0.86, 0.34, 0.34, 0.055, "#fffbe0", 1.6], [-0.86, 0.28, 0.34, 0.05, "#e0f7ff", 1.5], [0.76, -0.5, 0.42, 0.045, "#ffe07a", 1.4], [-0.76, -0.46, 0.4, 0.04, "#e9d5ff", 1.3]]),
    ],
  },

  hourglass: {
    yaw: -22,
    parts: [
      // стекло
      { t: "lathe", profile: [[0.05, -0.46], [0.12, -0.43], [0.3, -0.34], [0.45, -0.18], [0.49, 0.04], [0.45, 0.26], [0.37, 0.4], [0.31, 0.46]], seg: 36, pos: [0, 0.48, 0], color: "#bfe9ff", metal: 0.35, rough: 0.02, clear: 1, opacity: 0.3, emit: 0.1 },
      { t: "lathe", profile: [[0.31, -0.46], [0.37, -0.4], [0.45, -0.26], [0.49, -0.04], [0.45, 0.18], [0.3, 0.34], [0.12, 0.43], [0.05, 0.46]], seg: 36, pos: [0, -0.48, 0], color: "#bfe9ff", metal: 0.35, rough: 0.02, clear: 1, opacity: 0.3, emit: 0.1 },
      // песок
      { t: "sphere", r: [0.3, 0.16, 0.3], pos: [0, 0.64, 0], color: "#ffb020", metal: 0.25, rough: 0.25, emit: 0.55 },
      { t: "sphere", r: [0.34, 0.24, 0.34], pos: [0, -0.62, 0], color: "#ffb020", metal: 0.25, rough: 0.25, emit: 0.6 },
      { t: "cone", r: 0.26, h: 0.22, pos: [0, -0.5, 0], color: "#ffc44d", metal: 0.25, rough: 0.25, emit: 0.7 },
      { t: "cyl", rt: 0.022, rb: 0.03, h: 0.5, pos: [0, -0.08, 0], color: "#ffe07a", emit: 1.6, metal: 0, rough: 0.1 },
      ...stars([[0, 0.04, 0.06, 0.035, "#fff2b0", 1.8], [0, -0.16, 0.06, 0.03, "#fff2b0", 1.8], [0.14, 0.62, 0.14, 0.028, "#ffe07a", 1.4], [-0.12, 0.56, 0.16, 0.025, "#ffe07a", 1.3], [0.1, -0.6, 0.2, 0.028, "#ffe07a", 1.4], [-0.14, -0.66, 0.16, 0.024, "#ffe07a", 1.3]]),
      // крышки
      { t: "cyl", rt: 0.56, rb: 0.62, h: 0.18, pos: [0, 1.0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.6, r: 0.06, pos: [0, 0.94, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.5, rb: 0.56, h: 0.08, pos: [0, 1.12, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      { t: "sphere", r: 0.1, pos: [0, 1.22, 0], color: "#ffe07a", ...GOLD },
      { t: "star", R: 0.14, points: 5, depth: 0.045, bevel: 0.015, pos: [0, 1.38, 0], color: "#fff2b0", emit: 0.85, metal: 0.55, rough: 0.1 },
      { t: "cyl", rt: 0.62, rb: 0.56, h: 0.18, pos: [0, -1.0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.6, r: 0.06, pos: [0, -0.94, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "cyl", rt: 0.7, rb: 0.76, h: 0.16, pos: [0, -1.14, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      // стойки
      { t: "ring", count: 4, radius: 0.62, plane: "xz", start: 45, parts: [
        { t: "rod", from: [0, -0.94, 0], to: [0, 0.94, 0], r: 0.05, color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.07, pos: [0, 0.96, 0], color: "#ffe07a", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.07, pos: [0, -0.96, 0], color: "#ffe07a", ...GOLD, emit: 0.3 },
      ] },
      // камни на крышках
      { t: "sphere", r: 0.075, pos: [0, 1.0, 0.62], color: "#e0245e", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "sphere", r: 0.075, pos: [0, -1.0, 0.62], color: "#38bdf8", emit: 0.6, metal: 0.35, rough: 0.06 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 1.14, 0.3], color: "#fff6d6", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.88, 0.7, 0.34, 0.06, "#fffbe0", 1.6], [-0.86, 0.68, 0.34, 0.055, "#fff6c8", 1.5], [0.84, -0.6, 0.42, 0.05, "#fffbe0", 1.4], [-0.82, -0.58, 0.4, 0.045, "#ffe9b0", 1.3], [0.1, 1.54, 0.18, 0.045, "#fffbe0", 1.5], [-0.44, 1.28, 0.24, 0.04, "#fff6c8", 1.3]]),
    ],
  },

  lantern: {
    yaw: -22,
    parts: [
      // светящееся нутро
      { t: "sphere", r: 0.4, pos: [0, 0, 0], color: "#ff9a2e", metal: 0.15, rough: 0.2, emit: 1.15 },
      { t: "sphere", r: 0.22, pos: [0, 0.02, 0.08], color: "#fff2b0", emit: 1.6, metal: 0, rough: 0.1 },
      { t: "drop", r: 0.11, h: 0.34, pos: [0, 0.2, 0.02], color: "#7dd3fc", emit: 1.4, metal: 0, rough: 0.1 },
      { t: "drop", r: 0.07, h: 0.22, pos: [0.16, 0.08, 0.14], rot: [0, 0, -24], color: "#bae6fd", emit: 1.5, metal: 0, rough: 0.1 },
      { t: "drop", r: 0.065, h: 0.2, pos: [-0.15, 0.12, 0.12], rot: [0, 0, 22], color: "#e0f7ff", emit: 1.5, metal: 0, rough: 0.1 },
      // стеклянные панели-грани
      { t: "cyl", rt: 0.42, rb: 0.46, h: 0.82, seg: 6, pos: [0, 0, 0], color: "#ff9a2e", metal: 0.25, rough: 0.14, clear: 0.9, opacity: 0.42, emit: 0.7 },
      // каркас
      { t: "ring", count: 6, radius: 0.45, plane: "xz", parts: [
        { t: "rod", from: [0, -0.44, 0], to: [0, 0.44, 0], r: 0.038, color: "#f5c542", ...GOLD },
      ] },
      { t: "torus", R: 0.45, r: 0.05, pos: [0, 0.44, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.45, r: 0.05, pos: [0, -0.44, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // крыша
      { t: "lathe", profile: [[0.56, 0], [0.54, 0.08], [0.42, 0.2], [0.26, 0.3], [0.12, 0.38], [0.07, 0.44]], seg: 36, pos: [0, 0.44, 0], color: "#f5c542", ...GOLD },
      { t: "ring", count: 6, radius: 0.56, plane: "xz", y: 0.46, parts: [
        { t: "sphere", r: 0.07, pos: [0, 0.06, 0], color: "#ffe07a", ...GOLD, emit: 0.45 },
      ] },
      { t: "cyl", rt: 0.045, rb: 0.06, h: 0.16, pos: [0, 0.94, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.17, r: 0.045, pos: [0, 1.14, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.1, r: 0.032, arc: 300, rot: [0, 0, 40], pos: [0, 1.38, 0], color: "#f5c542", ...GOLD, emit: 0.35 },
      // основание, кисть
      { t: "cyl", rt: 0.5, rb: 0.44, h: 0.13, pos: [0, -0.5, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.5, r: 0.055, pos: [0, -0.46, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.13, pos: [0, -0.64, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.075, pos: [0, -0.76, 0.06], color: "#e0245e", metal: 0.35, rough: 0.06, emit: 0.6 },
      { t: "rod", from: [0, -0.82, 0.02], to: [0.1, -1.12, 0.08], r: 0.028, color: "#c81e3a", metal: 0.08, rough: 0.5 },
      { t: "rod", from: [0, -0.82, 0.02], to: [-0.1, -1.12, 0.08], r: 0.028, color: "#c81e3a", metal: 0.08, rough: 0.5 },
      { t: "rod", from: [0, -0.82, 0.02], to: [0, -1.18, 0.06], r: 0.03, color: "#e0245e", metal: 0.08, rough: 0.5 },
      { t: "sphere", r: 0.045, pos: [0.1, -1.15, 0.08], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.045, pos: [-0.1, -1.15, 0.08], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.045, pos: [0, -1.21, 0.06], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.76, 1.02, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.9, 0.62, 0.36, 0.065, "#fff6c8", 1.7], [-0.88, 0.6, 0.36, 0.055, "#e0f7ff", 1.6], [0.82, -0.36, 0.44, 0.05, "#fffbe0", 1.5], [-0.8, -0.34, 0.42, 0.045, "#bae6fd", 1.4], [0.14, 1.56, 0.16, 0.045, "#e0f7ff", 1.5], [-0.56, 1.08, 0.28, 0.045, "#fffbe0", 1.4], [0.64, 0.1, 0.5, 0.045, "#e0f7ff", 1.4], [-0.62, 0.04, 0.48, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  crown2: {
    yaw: -22,
    parts: [
      // бархат и мех
      { t: "torus", R: 0.8, r: 0.11, pos: [0, -0.6, 0], rot: [90, 0, 0], color: "#9f1239", metal: 0.06, rough: 0.65, clear: 0.2 },
      { t: "sphere", r: [0.58, 0.44, 0.58], pos: [0, 0.28, 0], color: "#a4132f", metal: 0.05, rough: 0.7, clear: 0.15 },
      // обод
      { t: "cyl", rt: 0.72, rb: 0.8, h: 0.42, pos: [0, -0.34, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.82, r: 0.09, pos: [0, -0.54, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.72, r: 0.07, pos: [0, -0.14, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // камни на ободе
      { t: "ring", count: 4, radius: 0.8, plane: "xz", start: 0, y: -0.32, parts: [
        { t: "sphere", r: 0.115, pos: [0, 0, 0.03], color: "#e0245e", metal: 0.4, rough: 0.05, clear: 1, emit: 0.55 },
      ] },
      { t: "ring", count: 4, radius: 0.8, plane: "xz", start: 45, y: -0.32, parts: [
        { t: "sphere", r: 0.105, pos: [0, 0, 0.03], color: "#38bdf8", metal: 0.4, rough: 0.05, clear: 1, emit: 0.55 },
      ] },
      { t: "ring", count: 8, radius: 0.8, plane: "xz", start: 22.5, y: -0.32, parts: [
        { t: "sphere", r: 0.065, pos: [0, 0, 0.03], color: "#fff4f7", metal: 0.38, rough: 0.05, emit: 0.6 },
      ] },
      // дуги
      { t: "torus", R: 0.71, r: 0.065, arc: 180, pos: [0, 0.18, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.71, r: 0.065, arc: 180, rot: [0, 90, 0], pos: [0, 0.18, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.73, r: 0.03, arc: 180, rot: [0, 45, 0], pos: [0, 0.18, 0], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "torus", R: 0.73, r: 0.03, arc: 180, rot: [0, -45, 0], pos: [0, 0.18, 0], color: "#ffe07a", ...GOLD, emit: 0.25 },
      // зубцы-короны по кругу
      { t: "ring", count: 8, radius: 0.72, plane: "xz", start: 22.5, y: -0.14, parts: [
        { t: "cone", r: 0.1, h: 0.34, pos: [0, 0.16, 0], color: "#f5b81e", ...GOLD, emit: 0.3 },
        { t: "sphere", r: 0.055, pos: [0, 0.36, 0], color: "#fff2b0", ...GOLD, emit: 0.45 },
      ] },
      // держава и звезда
      { t: "sphere", r: 0.21, pos: [0, 1.0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.2, r: 0.045, pos: [0, 0.94, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "star", R: 0.18, points: 5, depth: 0.055, bevel: 0.018, pos: [0, 1.3, 0], color: "#fff2b0", emit: 0.95, metal: 0.55, rough: 0.1 },
      // передний медальон
      { t: "torus", R: 0.22, r: 0.055, pos: [0, -0.18, 0.74], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.14, pos: [0, -0.18, 0.8], color: "#e0245e", metal: 0.42, rough: 0.05, emit: 0.65 },
      { t: "star", R: 0.1, points: 4, inner: 0.3, depth: 0.03, bevel: 0.01, pos: [0, -0.18, 0.92], color: "#fff6c8", emit: 1.3, metal: 0.2, rough: 0.08 },
      // жемчуг по низу
      { t: "ring", count: 8, radius: 0.82, plane: "xz", start: 22.5, y: -0.66, parts: [
        { t: "sphere", r: 0.06, pos: [0, 0, 0], color: "#fff4f7", metal: 0.38, rough: 0.05, emit: 0.35 },
      ] },
      { t: "torus", R: 0.31, r: 0.035, arc: 180, rot: [0, 0, 180], pos: [0, 0.92, 0.1], color: "#f5c542", ...GOLD },
      // золотые «крылья» у основания дуг
      { t: "petal", len: 0.36, wid: 0.16, depth: 0.06, pos: [0.6, 0.28, 0.26], rot: [0, 0, -56], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.76, 1.02, 0.32], color: "#fff6e0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.66, 0.36, 0.065, "#fffbe0", 1.7], [-0.94, 0.62, 0.36, 0.055, "#fff6c8", 1.6], [0.88, -0.42, 0.44, 0.05, "#fffbe0", 1.5], [-0.86, -0.4, 0.42, 0.045, "#fff6c8", 1.4], [0.08, 1.52, 0.16, 0.045, "#fffbe0", 1.5], [-0.5, 1.14, 0.28, 0.04, "#e0f7ff", 1.4]]),
    ],
  },

  owl2: {
    yaw: -20,
    parts: [
      // книги-подставка
      { t: "rbox", w: 1.24, h: 0.2, d: 0.8, rad: 0.05, bevel: 0.03, pos: [0, -0.9, 0], color: "#0f766e", metal: 0.3, rough: 0.3, clear: 0.7 },
      { t: "rbox", w: 1.14, h: 0.13, d: 0.82, rad: 0.04, bevel: 0.02, pos: [0.05, -0.9, 0.02], color: "#fff4d6", metal: 0.04, rough: 0.5 },
      { t: "rbox", w: 0.1, h: 0.22, d: 0.84, rad: 0.03, bevel: 0.02, pos: [0.56, -0.9, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.1, h: 0.22, d: 0.84, rad: 0.03, bevel: 0.02, pos: [-0.56, -0.9, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.02, h: 0.18, d: 0.66, rad: 0.05, bevel: 0.03, pos: [0, -0.72, 0.0], rot: [0, 0, -4], color: "#9f1239", metal: 0.25, rough: 0.32 },
      { t: "rbox", w: 0.92, h: 0.11, d: 0.68, rad: 0.04, bevel: 0.02, pos: [0.03, -0.72, 0.02], rot: [0, 0, -4], color: "#fff4d6", metal: 0.04, rough: 0.5 },
      { t: "star", R: 0.11, points: 5, depth: 0.035, bevel: 0.012, pos: [0, -0.72, 0.36], color: "#ffe07a", ...GOLD, emit: 0.55 },
      // тело и грудка
      { t: "sphere", r: [0.62, 0.66, 0.56], pos: [0, 0.02, 0], color: "#a9744b", metal: 0.08, rough: 0.36 },
      { t: "sphere", r: [0.47, 0.53, 0.28], pos: [0, -0.02, 0.34], color: "#f5e3c2", metal: 0.06, rough: 0.46 },
      { t: "sphere", r: [0.18, 0.09, 0.06], pos: [0, -0.26, 0.54], color: "#d9bf94", metal: 0.05, rough: 0.5 },
      { t: "sphere", r: [0.16, 0.08, 0.06], pos: [0.17, -0.12, 0.54], color: "#d9bf94", metal: 0.05, rough: 0.5, sym: true },
      { t: "sphere", r: [0.13, 0.07, 0.05], pos: [0, 0.02, 0.56], color: "#e6d2b0", metal: 0.05, rough: 0.5 },
      // голова
      { t: "sphere", r: [0.56, 0.5, 0.5], pos: [0, 0.58, 0.04], color: "#a9744b", metal: 0.08, rough: 0.36 },
      { t: "petal", len: 0.36, wid: 0.2, depth: 0.09, pos: [0.36, 0.9, -0.04], rot: [0, 0, -22], color: "#8a5a35", metal: 0.08, rough: 0.4, sym: true },
      { t: "petal", len: 0.24, wid: 0.13, depth: 0.07, pos: [0.36, 0.9, 0.02], rot: [0, 0, -22], color: "#d9a271", metal: 0.06, rough: 0.42, sym: true },
      // лицевые диски и глаза
      { t: "sphere", r: [0.24, 0.26, 0.1], pos: [0.24, 0.6, 0.47], color: "#f8ead4", metal: 0.04, rough: 0.45, sym: true },
      { t: "sphere", r: 0.135, pos: [0.24, 0.6, 0.55], color: "#ffb020", metal: 0.35, rough: 0.06, emit: 0.6, sym: true },
      { t: "sphere", r: 0.08, pos: [0.24, 0.6, 0.63], color: "#1c1410", metal: 0.2, rough: 0.08, sym: true },
      { t: "sphere", r: 0.036, pos: [0.28, 0.66, 0.68], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04, sym: true },
      { t: "sphere", r: 0.018, pos: [0.2, 0.56, 0.7], color: "#ffffff", emit: 1.2, metal: 0, rough: 0.04, sym: true },
      // очки
      { t: "torus", R: 0.19, r: 0.036, pos: [0.24, 0.6, 0.65], color: "#f5c542", ...GOLD, emit: 0.3, sym: true },
      { t: "rod", from: [-0.06, 0.6, 0.66], to: [0.06, 0.6, 0.66], r: 0.028, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.43, 0.6, 0.64], to: [0.56, 0.6, 0.22], r: 0.026, color: "#f5c542", ...GOLD, sym: true },
      // клюв
      { t: "cone", r: 0.095, h: 0.24, pos: [0, 0.46, 0.62], rot: [82, 0, 0], color: "#f59e0b", metal: 0.3, rough: 0.2, emit: 0.2 },
      // крылья
      { t: "leaf", len: 0.62, wid: 0.34, depth: 0.12, pos: [0.64, 0.04, -0.06], rot: [0, 0, -20], color: "#8a5a35", metal: 0.08, rough: 0.4, sym: true },
      { t: "leaf", len: 0.48, wid: 0.26, depth: 0.1, pos: [0.72, -0.12, 0.02], rot: [0, 0, -40], color: "#b9855a", metal: 0.08, rough: 0.4, sym: true },
      { t: "petal", len: 0.34, wid: 0.16, depth: 0.06, pos: [0.7, 0.16, 0.0], rot: [0, 0, -8], color: "#d9a271", metal: 0.06, rough: 0.42, sym: true },
      // лапы
      { t: "sphere", r: 0.09, pos: [0.2, -0.58, 0.24], color: "#f59e0b", metal: 0.25, rough: 0.25, sym: true },
      { t: "cone", r: 0.045, h: 0.16, pos: [0.26, -0.62, 0.36], rot: [82, 0, 0], color: "#f5c542", ...GOLD, sym: true },
      { t: "cone", r: 0.045, h: 0.16, pos: [0.14, -0.62, 0.36], rot: [82, 0, 0], color: "#f5c542", ...GOLD, sym: true },
      // мудрость: звёзды
      { t: "star", R: 0.16, points: 5, depth: 0.05, bevel: 0.016, pos: [0.78, 0.98, 0.28], color: "#ffe07a", ...GOLD, emit: 0.9 },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.72, 0.9, 0.3], color: "#e0f7ff", emit: 1.6, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.66, 0.34, 0.06, "#fffbe0", 1.6], [-0.92, 0.6, 0.34, 0.05, "#e0f2ff", 1.5], [0.86, -0.34, 0.44, 0.05, "#fffbe0", 1.4], [-0.84, -0.32, 0.42, 0.045, "#e0f2ff", 1.3], [0.06, 0.98, 0.36, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  phoenix2: {
    yaw: -22,
    parts: [
      { t: "group", pos: [0.02, 0.02, 0], rot: [0, 0, -26], parts: [
        // стержень
        { t: "rod", from: [-0.06, -1.06, 0.02], to: [0.02, -0.3, 0.04], r: 0.035, color: "#f5c542", ...GOLD },
        { t: "rod", from: [0.02, -0.3, 0.04], to: [0.12, 0.56, 0.04], r: 0.03, color: "#ffe07a", ...GOLD, emit: 0.2 },
        { t: "rod", from: [0.12, 0.56, 0.04], to: [0.2, 1.08, 0.02], r: 0.022, color: "#fff2b0", ...GOLD, emit: 0.3 },
        { t: "cone", r: 0.06, h: 0.22, pos: [-0.08, -1.16, 0.02], rot: [180, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
        // опахало: коричневый → золотистый → белый кончик
        { t: "leaf", len: 1.76, wid: 0.84, depth: 0.1, pos: [0.06, 0.1, 0], rot: [0, 0, -10], color: "#9c6234", metal: 0.14, rough: 0.38, clear: 0.7 },
        { t: "leaf", len: 1.62, wid: 0.66, depth: 0.09, pos: [0.07, 0.12, 0.06], rot: [0, 0, -10], color: "#c98a45", metal: 0.16, rough: 0.36, clear: 0.75 },
        { t: "leaf", len: 0.86, wid: 0.52, depth: 0.08, pos: [0.15, 0.62, 0.1], rot: [0, 0, -12], color: "#f6ecd6", metal: 0.12, rough: 0.36, clear: 0.75, emit: 0.12 },
        { t: "leaf", len: 0.5, wid: 0.3, depth: 0.06, pos: [0.16, 0.78, 0.13], rot: [0, 0, -12], color: "#fff8ea", metal: 0.1, rough: 0.34, emit: 0.2 },
        // пух у основания
        { t: "petal", len: 0.38, wid: 0.2, depth: 0.06, pos: [0.02, -0.86, 0.06], rot: [0, 0, 34], color: "#e8d9bd", metal: 0.08, rough: 0.45, sym: true },
        { t: "petal", len: 0.3, wid: 0.16, depth: 0.055, pos: [0.02, -0.92, 0.08], rot: [0, 0, 12], color: "#d9c29a", metal: 0.08, rough: 0.45 },
        // золотая обойма
        { t: "rbox", w: 0.18, h: 0.2, d: 0.16, rad: 0.06, bevel: 0.025, pos: [-0.02, -0.72, 0.03], rot: [0, 0, 12], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.06, pos: [0.02, -0.72, 0.13], color: "#38bdf8", emit: 0.8, metal: 0.35, rough: 0.05 },
        { t: "torus", R: 0.11, r: 0.03, pos: [0, 0.3, 0.06], rot: [0, 0, -10], color: "#ffe07a", ...GOLD, emit: 0.3 },
        { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.56, 0.82, 0.32], color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.08 },
        { t: "star", R: 0.12, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.44, 0.6, 0.34], color: "#fff6c8", emit: 1.5, metal: 0.2, rough: 0.08 },
      ] },
      ...stars([[0.82, 0.86, 0.34, 0.065, "#fffbe0", 1.7], [-0.66, 0.92, 0.32, 0.055, "#e0f2ff", 1.6], [0.86, -0.36, 0.42, 0.05, "#e0f7ff", 1.5], [-0.78, -0.5, 0.4, 0.045, "#fffbe0", 1.4], [-0.26, 1.16, 0.22, 0.045, "#fffbe0", 1.5], [0.44, -0.94, 0.38, 0.04, "#ffe9b0", 1.3], [-0.5, -0.92, 0.36, 0.04, "#fffbe0", 1.3]]),
    ],
  },

  phoenixfeather: {
    yaw: -22,
    parts: [
      { t: "group", pos: [-0.02, 0.02, 0], rot: [0, 0, 24], parts: [
        // стержень
        { t: "rod", from: [0.02, -1.06, 0.02], to: [-0.02, -0.3, 0.04], r: 0.036, color: "#f5c542", ...GOLD, emit: 0.25 },
        { t: "rod", from: [-0.02, -0.3, 0.04], to: [-0.1, 0.56, 0.04], r: 0.03, color: "#ffe07a", ...GOLD, emit: 0.35 },
        { t: "rod", from: [-0.1, 0.56, 0.04], to: [-0.16, 1.0, 0.02], r: 0.022, color: "#fff2b0", ...GOLD, emit: 0.5 },
        { t: "cone", r: 0.06, h: 0.22, pos: [0.04, -1.16, 0.02], rot: [180, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.45 },
        // огненное опахало
        { t: "leaf", len: 1.74, wid: 0.82, depth: 0.1, pos: [-0.04, 0.1, 0], rot: [0, 0, 10], color: "#e0245e", metal: 0.22, rough: 0.24, clear: 0.85, emit: 0.45 },
        { t: "leaf", len: 1.6, wid: 0.64, depth: 0.09, pos: [-0.05, 0.12, 0.06], rot: [0, 0, 10], color: "#ff7a1a", metal: 0.24, rough: 0.22, clear: 0.85, emit: 0.6 },
        { t: "leaf", len: 1.22, wid: 0.42, depth: 0.08, pos: [-0.06, 0.16, 0.11], rot: [0, 0, 10], color: "#ffd23f", metal: 0.28, rough: 0.2, clear: 0.9, emit: 0.78 },
        { t: "leaf", len: 0.72, wid: 0.26, depth: 0.06, pos: [-0.07, 0.24, 0.15], rot: [0, 0, 10], color: "#fff2b0", metal: 0.3, rough: 0.18, emit: 0.95 },
        // пламенные перья на конце
        { t: "drop", r: 0.13, h: 0.46, pos: [-0.16, 1.0, 0.06], rot: [0, 0, 12], color: "#ff8a1e", metal: 0.25, rough: 0.2, emit: 1.1 },
        { t: "drop", r: 0.08, h: 0.32, pos: [-0.12, 1.24, 0.06], rot: [0, 0, 8], color: "#ffe07a", metal: 0.25, rough: 0.18, emit: 1.4 },
        { t: "drop", r: 0.09, h: 0.34, pos: [0.32, 0.84, 0.06], rot: [0, 0, -36], color: "#ff7a1a", emit: 1.0, metal: 0.2, rough: 0.22 },
        { t: "drop", r: 0.07, h: 0.28, pos: [-0.52, 0.76, 0.06], rot: [0, 0, 42], color: "#ffd23f", emit: 1.05, metal: 0.2, rough: 0.22 },
        // пух у основания
        { t: "petal", len: 0.4, wid: 0.2, depth: 0.06, pos: [0.0, -0.86, 0.06], rot: [0, 0, -32], color: "#ffb020", metal: 0.2, rough: 0.3, emit: 0.6, sym: true },
        { t: "petal", len: 0.3, wid: 0.16, depth: 0.055, pos: [0.0, -0.92, 0.08], rot: [0, 0, -12], color: "#ffe07a", metal: 0.2, rough: 0.3, emit: 0.7 },
        // золотая обойма с камнем
        { t: "rbox", w: 0.18, h: 0.2, d: 0.16, rad: 0.06, bevel: 0.025, pos: [0.02, -0.72, 0.03], rot: [0, 0, -12], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.06, pos: [-0.02, -0.72, 0.13], color: "#e0245e", emit: 0.9, metal: 0.35, rough: 0.05 },
        { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.58, 0.86, 0.32], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ] },
      ...stars([[0.84, 0.62, 0.34, 0.065, "#ffe07a", 1.8], [-0.78, 0.84, 0.32, 0.055, "#fffbe0", 1.7], [0.86, -0.42, 0.42, 0.05, "#ffd23f", 1.6], [-0.84, -0.34, 0.4, 0.045, "#ff8a1e", 1.6], [0.36, 1.16, 0.2, 0.05, "#ffe07a", 1.8], [-0.68, -0.74, 0.38, 0.045, "#ffb020", 1.5], [0.66, -0.8, 0.38, 0.04, "#ffe07a", 1.4], [-0.96, 0.24, 0.3, 0.045, "#fff2b0", 1.5]]),
    ],
  },

  /* ================= ЛЕГЕНДАРНЫЕ (151–170) ================= */

  rocket: {
    yaw: -22,
    parts: [
      // пламя
      { t: "drop", r: 0.4, h: 1.2, pos: [0, -1.24, 0], color: "#ff5a1f", metal: 0.15, rough: 0.2, emit: 0.85, clear: 0.4 },
      { t: "drop", r: 0.27, h: 0.92, pos: [0, -1.2, 0.03], color: "#ffb020", metal: 0.1, rough: 0.15, emit: 1.0, clear: 0.4 },
      { t: "drop", r: 0.16, h: 0.62, pos: [0, -1.12, 0.08], color: "#fff2b0", emit: 1.4, metal: 0, rough: 0.08 },
      { t: "drop", r: 0.15, h: 0.72, pos: [0.32, -1.08, 0.06], rot: [0, 0, -26], color: "#ff7a1a", emit: 0.95, metal: 0.1, rough: 0.2 },
      { t: "drop", r: 0.15, h: 0.72, pos: [-0.32, -1.08, 0.06], rot: [0, 0, 26], color: "#ff7a1a", emit: 0.95, metal: 0.1, rough: 0.2 },
      // сопло
      { t: "cyl", rt: 0.28, rb: 0.34, h: 0.22, pos: [0, -0.72, 0], color: "#3a3352", metal: 0.6, rough: 0.3 },
      { t: "torus", R: 0.34, r: 0.055, pos: [0, -0.83, 0], rot: [90, 0, 0], color: "#4a4268", metal: 0.6, rough: 0.25 },
      // корпус
      { t: "lathe", profile: [[0.02, -0.7], [0.36, -0.7], [0.44, -0.58], [0.46, -0.25], [0.46, 0.3], [0.42, 0.52], [0.36, 0.62]], seg: 44, pos: [0, 0.1, 0], color: "#f4f7ff", metal: 0.35, rough: 0.16, clear: 1 },
      { t: "cone", r: 0.42, h: 0.75, pos: [0, 0.98, 0], color: "#e0245e", metal: 0.35, rough: 0.16, clear: 1 },
      { t: "torus", R: 0.48, r: 0.08, pos: [0, -0.46, 0], color: "#e0245e", metal: 0.35, rough: 0.18, clear: 0.9 },
      { t: "torus", R: 0.48, r: 0.05, pos: [0, 0.28, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.1, pos: [0, 1.36, 0], color: "#ff6b86", emit: 0.55, metal: 0.3, rough: 0.1 },
      // иллюминатор и звезда
      { t: "torus", R: 0.19, r: 0.055, pos: [0, 0.34, 0.46], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.16, pos: [0, 0.34, 0.44], color: "#38bdf8", metal: 0.42, rough: 0.05, clear: 1, emit: 0.85 },
      { t: "sphere", r: 0.055, pos: [0.06, 0.4, 0.56], color: "#ffffff", emit: 1.6, metal: 0, rough: 0.04 },
      { t: "star", R: 0.14, points: 5, depth: 0.04, bevel: 0.014, pos: [0, 0.02, 0.49], color: "#ffd23f", ...GOLD, emit: 0.5 },
      // стабилизаторы
      { t: "ring", count: 4, radius: 0.38, plane: "xz", start: 45, y: -0.56, parts: [
        { t: "rbox", w: 0.09, h: 0.66, d: 0.5, rad: 0.045, bevel: 0.03, pos: [0, -0.06, 0.26], rot: [12, 0, 0], color: "#e0245e", metal: 0.32, rough: 0.2, clear: 0.9 },
        { t: "sphere", r: 0.075, pos: [0, -0.38, 0.46], color: "#ffd23f", ...GOLD },
      ] },
      { t: "torus", R: 0.37, r: 0.045, pos: [0, -0.68, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.72, 0.98, 0.32], color: "#fffbe0", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.84, 0.74, 0.34, 0.06, "#fffbe0", 1.6], [-0.82, 0.68, 0.34, 0.05, "#e0f2ff", 1.5], [0.86, -0.5, 0.4, 0.05, "#ffe07a", 1.5], [-0.84, -0.54, 0.38, 0.045, "#fffbe0", 1.4], [0.2, 1.56, 0.14, 0.045, "#fffbe0", 1.5], [-0.68, 1.1, 0.26, 0.04, "#ffe07a", 1.4], [0.5, -1.5, 0.34, 0.04, "#ffe07a", 1.4], [-0.42, -1.54, 0.34, 0.035, "#fffbe0", 1.3]]),
    ],
  },

  car: {
    yaw: -26,
    parts: [
      // дальние колёса
      { t: "cyl", rt: 0.27, rb: 0.27, h: 0.16, pos: [-0.62, -0.22, -0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.27, rb: 0.27, h: 0.16, pos: [0.62, -0.22, -0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.15, rb: 0.15, h: 0.17, pos: [-0.62, -0.22, -0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.15, rb: 0.15, h: 0.17, pos: [0.62, -0.22, -0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // кузов
      { t: "extrude", pts: [[-1.02, -0.1], [-1.04, 0.14], [-0.86, 0.26], [-0.42, 0.32], [0.1, 0.32], [0.55, 0.28], [0.9, 0.16], [1.06, 0.04], [1.04, -0.12], [0.82, -0.22], [0.3, -0.26], [-0.3, -0.26], [-0.82, -0.22]], depth: 0.86, bevel: 0.07, pos: [0, 0, 0], color: "#e0245e", metal: 0.48, rough: 0.13, clear: 1 },
      // кабина
      { t: "extrude", pts: [[-0.58, 0.3], [-0.36, 0.62], [-0.04, 0.68], [0.24, 0.62], [0.5, 0.34], [0.42, 0.3], [-0.42, 0.28]], depth: 0.66, bevel: 0.07, pos: [0, 0, 0.02], color: "#1f2a44", metal: 0.4, rough: 0.08, clear: 1 },
      { t: "rbox", w: 0.5, h: 0.05, d: 0.72, rad: 0.02, bevel: 0.012, pos: [-0.08, 0.68, 0.02], color: "#e0245e", metal: 0.35, rough: 0.16 },
      { t: "rbox", w: 0.07, h: 0.34, d: 0.74, rad: 0.02, bevel: 0.012, pos: [0.35, 0.47, 0.02], rot: [0, 0, -42], color: "#93c5fd", metal: 0.3, rough: 0.1, opacity: 0.7, emit: 0.45 },
      // спойлер
      { t: "rbox", w: 0.42, h: 0.07, d: 0.88, rad: 0.04, bevel: 0.025, pos: [-1.02, 0.46, 0], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.07, h: 0.24, d: 0.06, rad: 0.02, bevel: 0.012, pos: [-0.94, 0.34, 0.32], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.07, h: 0.24, d: 0.06, rad: 0.02, bevel: 0.012, pos: [-0.94, 0.34, -0.32], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      // сплиттер и диффузор
      { t: "rbox", w: 0.16, h: 0.08, d: 0.82, rad: 0.03, bevel: 0.015, pos: [1.02, -0.22, 0], color: "#2a2140", metal: 0.35, rough: 0.3 },
      { t: "rbox", w: 0.14, h: 0.1, d: 0.8, rad: 0.03, bevel: 0.015, pos: [-1.0, -0.2, 0], color: "#2a2140", metal: 0.35, rough: 0.3 },
      // золотые полосы и звезда
      { t: "rbox", w: 1.42, h: 0.06, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.04, 0.06, 0.53], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.42, h: 0.06, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.04, 0.06, -0.53], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.13, points: 5, depth: 0.04, bevel: 0.014, pos: [0.3, 0.1, 0.55], color: "#ffe07a", ...GOLD, emit: 0.4 },
      // фары и задние огни
      { t: "sphere", r: 0.075, pos: [1.12, 0.06, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.06, sym: true },
      { t: "sphere", r: 0.065, pos: [-1.13, 0.12, 0.32], color: "#ff3d6e", emit: 1.8, metal: 0.2, rough: 0.06, sym: true },
      // ближние колёса
      { t: "cyl", rt: 0.28, rb: 0.28, h: 0.18, pos: [-0.62, -0.22, 0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.28, rb: 0.28, h: 0.18, pos: [0.62, -0.22, 0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.16, rb: 0.16, h: 0.19, pos: [-0.62, -0.22, 0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.16, rb: 0.16, h: 0.19, pos: [0.62, -0.22, 0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.16, r: 0.035, pos: [-0.62, -0.22, 0.7], color: "#ffe07a", ...GOLD, emit: 0.3 },
      { t: "torus", R: 0.16, r: 0.035, pos: [0.62, -0.22, 0.7], color: "#ffe07a", ...GOLD, emit: 0.3 },
      { t: "sphere", r: 0.075, pos: [-0.62, -0.22, 0.72], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.35 },
      { t: "sphere", r: 0.075, pos: [0.62, -0.22, 0.72], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.35 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.88, 0.72, 0.34], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[1.04, 0.52, 0.36, 0.06, "#fffbe0", 1.7], [-1.04, 0.62, 0.34, 0.055, "#ffe9b0", 1.6], [0.94, -0.58, 0.44, 0.05, "#fffbe0", 1.5], [-0.94, -0.54, 0.42, 0.045, "#ffe9b0", 1.4], [0.1, 1.0, 0.2, 0.045, "#fffbe0", 1.5], [-0.6, 0.84, 0.26, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  dragon: {
    yaw: -22,
    parts: [
      // крылья
      { t: "extrude", pts: wingPts(), depth: 0.1, bevel: 0.035, pos: [0.24, 0.26, -0.22], rot: [6, -8, -6], scale: [0.84, 0.84, 1], color: "#0f7a52", metal: 0.2, rough: 0.34, clear: 0.7, emit: 0.12, sym: true },
      { t: "extrude", pts: wingPts(), depth: 0.06, bevel: 0.025, pos: [0.26, 0.24, -0.15], rot: [6, -8, -6], scale: [0.66, 0.66, 1], color: "#1f9d6b", metal: 0.2, rough: 0.32, emit: 0.18, sym: true },
      { t: "rod", from: [0.3, 0.34, -0.2], to: [0.58, 0.9, -0.2], r: 0.05, color: "#f5c542", ...GOLD, sym: true },
      { t: "rod", from: [0.58, 0.9, -0.2], to: [1.02, 0.94, -0.2], r: 0.04, color: "#f5c542", ...GOLD, sym: true },
      { t: "rod", from: [0.6, 0.86, -0.2], to: [1.2, 0.66, -0.2], r: 0.035, color: "#ffe07a", ...GOLD, sym: true },
      { t: "sphere", r: 0.07, pos: [1.02, 0.94, -0.2], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "sphere", r: 0.065, pos: [1.2, 0.66, -0.2], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // хвост
      { t: "rod", from: [-0.5, -0.28, -0.12], to: [-0.86, -0.46, 0.0], r: 0.13, color: "#1f9d6b", metal: 0.22, rough: 0.3, clear: 0.8 },
      { t: "rod", from: [-0.86, -0.46, 0.0], to: [-1.14, -0.34, 0.12], r: 0.1, color: "#1f9d6b", metal: 0.22, rough: 0.3, clear: 0.8 },
      { t: "rod", from: [-1.14, -0.34, 0.12], to: [-1.26, -0.08, 0.2], r: 0.07, color: "#1f9d6b", metal: 0.22, rough: 0.3, clear: 0.8 },
      { t: "extrude", pts: [[0, 0.3], [0.2, 0.06], [0.04, -0.06], [-0.02, -0.26], [-0.14, -0.06], [-0.3, 0.04]], depth: 0.08, bevel: 0.03, pos: [-1.26, 0.06, 0.2], rot: [0, 0, -24], color: "#ffd23f", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.07, pos: [-1.1, -0.12, 0.36], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // спинные шипы
      { t: "cone", r: 0.08, h: 0.2, pos: [0, 0.42, -0.4], rot: [-28, 0, 0], color: "#ffd23f", ...GOLD, emit: 0.35 },
      { t: "cone", r: 0.07, h: 0.18, pos: [0, 0.16, -0.45], rot: [-24, 0, 0], color: "#ffd23f", ...GOLD, emit: 0.35 },
      { t: "cone", r: 0.06, h: 0.16, pos: [0, -0.1, -0.46], rot: [-20, 0, 0], color: "#ffd23f", ...GOLD, emit: 0.35 },
      // тело
      { t: "sphere", r: [0.48, 0.52, 0.44], pos: [0, -0.12, 0], color: "#1f9d6b", metal: 0.24, rough: 0.28, clear: 0.88, emit: 0.1 },
      { t: "sphere", r: [0.34, 0.42, 0.2], pos: [0, -0.18, 0.32], color: "#f5d67a", metal: 0.28, rough: 0.28, clear: 0.8 },
      { t: "sphere", r: [0.2, 0.1, 0.07], pos: [0, -0.34, 0.46], color: "#fff2c8", metal: 0.15, rough: 0.35 },
      { t: "sphere", r: [0.18, 0.09, 0.07], pos: [0, -0.2, 0.5], color: "#fff2c8", metal: 0.15, rough: 0.35 },
      // ноги
      { t: "sphere", r: [0.15, 0.1, 0.2], pos: [0.34, -0.58, 0.28], color: "#1f9d6b", metal: 0.24, rough: 0.3, sym: true },
      { t: "sphere", r: 0.055, pos: [0.4, -0.62, 0.46], color: "#f5c542", ...GOLD, sym: true },
      { t: "sphere", r: 0.055, pos: [0.28, -0.64, 0.46], color: "#f5c542", ...GOLD, sym: true },
      // лапы
      { t: "capsule", r: 0.1, h: 0.26, pos: [0.36, -0.16, 0.36], rot: [24, 0, -22], color: "#1f9d6b", metal: 0.24, rough: 0.3, sym: true },
      { t: "sphere", r: 0.08, pos: [0.46, -0.34, 0.52], color: "#1f9d6b", metal: 0.24, rough: 0.3, sym: true },
      { t: "cone", r: 0.04, h: 0.14, pos: [0.52, -0.38, 0.56], rot: [70, 0, -20], color: "#fff2c8", metal: 0.15, rough: 0.3, sym: true },
      // шея и голова
      { t: "sphere", r: [0.3, 0.4, 0.3], pos: [0.06, 0.34, 0.1], color: "#1f9d6b", metal: 0.24, rough: 0.28, clear: 0.85 },
      { t: "sphere", r: [0.36, 0.34, 0.36], pos: [0.1, 0.76, 0.24], color: "#1f9d6b", metal: 0.24, rough: 0.28, clear: 0.9 },
      { t: "sphere", r: [0.28, 0.22, 0.3], pos: [0.14, 0.66, 0.54], color: "#229f6d", metal: 0.24, rough: 0.28, clear: 0.9 },
      { t: "sphere", r: [0.24, 0.12, 0.25], pos: [0.14, 0.52, 0.56], color: "#f5d67a", metal: 0.2, rough: 0.34 },
      { t: "sphere", r: 0.035, pos: [0.22, 0.72, 0.81], color: "#1c3a2e", metal: 0.2, rough: 0.2 },
      { t: "sphere", r: 0.035, pos: [0.02, 0.72, 0.81], color: "#1c3a2e", metal: 0.2, rough: 0.2 },
      { t: "sphere", r: 0.08, pos: [0.34, 0.84, 0.5], color: "#ffe07a", metal: 0.35, rough: 0.08, clear: 1, emit: 1.3 },
      { t: "sphere", r: 0.08, pos: [-0.12, 0.84, 0.5], color: "#ffe07a", metal: 0.35, rough: 0.08, clear: 1, emit: 1.3 },
      { t: "sphere", r: 0.038, pos: [0.35, 0.85, 0.58], color: "#1c1410", metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.038, pos: [-0.11, 0.85, 0.58], color: "#1c1410", metal: 0.2, rough: 0.1 },
      { t: "sphere", r: 0.018, pos: [0.38, 0.88, 0.6], color: "#ffffff", emit: 1.6, metal: 0, rough: 0.04 },
      { t: "sphere", r: 0.018, pos: [-0.08, 0.88, 0.6], color: "#ffffff", emit: 1.6, metal: 0, rough: 0.04 },
      { t: "cone", r: 0.075, h: 0.32, pos: [0.3, 0.99, 0.18], rot: [-22, 0, -16], color: "#ffd23f", ...GOLD, emit: 0.35 },
      { t: "cone", r: 0.075, h: 0.32, pos: [-0.08, 0.99, 0.18], rot: [-22, 0, 16], color: "#ffd23f", ...GOLD, emit: 0.35 },
      { t: "petal", len: 0.28, wid: 0.14, depth: 0.06, pos: [0.1, 0.94, 0.26], rot: [0, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      // огонёк из пасти
      { t: "drop", r: 0.09, h: 0.28, pos: [0.14, 0.5, 0.86], rot: [88, 0, 0], color: "#ffb020", emit: 1.4, metal: 0.1, rough: 0.2 },
      { t: "sphere", r: 0.045, pos: [0.14, 0.47, 1.02], color: "#fff2b0", emit: 1.8, metal: 0, rough: 0.08 },
      // сокровища
      { t: "cyl", rt: 0.13, rb: 0.13, h: 0.05, pos: [0.54, -0.68, 0.46], rot: [76, 0, 10], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "cyl", rt: 0.11, rb: 0.11, h: 0.05, pos: [-0.56, -0.68, 0.42], rot: [76, 0, -8], color: "#ffe07a", ...GOLD, emit: 0.25 },
      { t: "sphere", r: 0.08, pos: [-0.34, -0.66, 0.52], color: "#e0245e", metal: 0.35, rough: 0.06, emit: 0.6 },
      { t: "sphere", r: 0.06, pos: [0.16, -0.68, 0.56], color: "#38bdf8", metal: 0.35, rough: 0.06, emit: 0.6 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.9, 1.16, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.78, 0.36, 0.06, "#fffbe0", 1.7], [-0.92, 0.72, 0.36, 0.055, "#e0f7ff", 1.6], [0.88, -0.5, 0.46, 0.05, "#ffe07a", 1.5], [-0.86, -0.46, 0.44, 0.045, "#fffbe0", 1.4], [0.2, 1.24, 0.3, 0.045, "#fffbe0", 1.5], [-0.48, 1.08, 0.3, 0.04, "#e0f7ff", 1.4]]),
    ],
  },

  castle: {
    yaw: -24,
    parts: [
      // холм
      { t: "sphere", r: [1.1, 0.24, 0.88], pos: [0, -0.82, 0], color: "#3f9d5a", metal: 0.1, rough: 0.45 },
      { t: "sphere", r: [0.98, 0.2, 0.78], pos: [0, -0.9, -0.04], color: "#2e7d4a", metal: 0.1, rough: 0.5 },
      // задние башни
      { t: "cyl", rt: 0.17, rb: 0.2, h: 0.95, pos: [-0.54, -0.14, -0.3], color: "#e8ddc8", metal: 0.08, rough: 0.44 },
      { t: "cone", r: 0.27, h: 0.4, pos: [-0.54, 0.54, -0.3], color: "#e0245e", metal: 0.25, rough: 0.26 },
      { t: "cyl", rt: 0.17, rb: 0.2, h: 0.95, pos: [0.54, -0.14, -0.3], color: "#e8ddc8", metal: 0.08, rough: 0.44 },
      { t: "cone", r: 0.27, h: 0.4, pos: [0.54, 0.54, -0.3], color: "#2563eb", metal: 0.25, rough: 0.26 },
      // стены и донжон
      { t: "rbox", w: 1.04, h: 0.66, d: 0.74, rad: 0.06, bevel: 0.04, pos: [0, -0.38, 0], color: "#e8ddc8", metal: 0.08, rough: 0.44 },
      { t: "rbox", w: 0.84, h: 0.52, d: 0.6, rad: 0.06, bevel: 0.04, pos: [0, -0.02, 0], color: "#f0e6d2", metal: 0.08, rough: 0.44 },
      { t: "rbox", w: 1.08, h: 0.08, d: 0.78, rad: 0.03, bevel: 0.02, pos: [0, -0.68, 0], color: "#9aa5bb", metal: 0.25, rough: 0.4 },
      // зубцы
      { t: "row", count: 4, dx: 0.24, parts: [
        { t: "rbox", w: 0.14, h: 0.16, d: 0.84, rad: 0.03, bevel: 0.02, pos: [-0.36, 0.32, 0], color: "#f0e6d2", metal: 0.08, rough: 0.44 },
      ] },
      // центральная башня
      { t: "cyl", rt: 0.28, rb: 0.34, h: 0.92, pos: [0, 0.46, 0], color: "#f0e6d2", metal: 0.08, rough: 0.44 },
      { t: "torus", R: 0.33, r: 0.05, pos: [0, 0.78, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.44, h: 0.62, pos: [0, 1.22, 0], color: "#e0245e", metal: 0.28, rough: 0.24, clear: 0.85 },
      { t: "sphere", r: 0.09, pos: [0, 1.55, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "rod", from: [0, 1.56, 0], to: [0, 1.9, 0], r: 0.03, color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.36, h: 0.22, d: 0.03, rad: 0.03, bevel: 0.012, pos: [0.2, 1.78, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
      { t: "star", R: 0.1, points: 5, depth: 0.03, bevel: 0.01, pos: [0.18, 1.78, 0.04], color: "#ffe07a", ...GOLD, emit: 0.55 },
      // передние башни
      { t: "cyl", rt: 0.19, rb: 0.23, h: 1.06, pos: [-0.56, -0.1, 0.36], color: "#f0e6d2", metal: 0.08, rough: 0.44 },
      { t: "torus", R: 0.22, r: 0.04, pos: [-0.56, -0.34, 0.36], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.3, h: 0.48, pos: [-0.56, 0.66, 0.36], color: "#2563eb", metal: 0.3, rough: 0.24, clear: 0.85 },
      { t: "sphere", r: 0.065, pos: [-0.56, 0.94, 0.36], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "rod", from: [-0.56, 0.95, 0.36], to: [-0.56, 1.22, 0.36], r: 0.025, color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.26, h: 0.16, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.43, 1.13, 0.36], color: "#e0245e", metal: 0.2, rough: 0.3 },
      { t: "rbox", w: 0.16, h: 0.28, d: 0.04, rad: 0.03, bevel: 0.012, pos: [-0.56, 0.1, 0.6], color: "#e0245e", metal: 0.15, rough: 0.35 },
      { t: "star", R: 0.06, points: 5, depth: 0.02, bevel: 0.008, pos: [-0.56, 0.1, 0.63], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "cyl", rt: 0.19, rb: 0.23, h: 1.06, pos: [0.56, -0.1, 0.36], color: "#f0e6d2", metal: 0.08, rough: 0.44 },
      { t: "torus", R: 0.22, r: 0.04, pos: [0.56, -0.34, 0.36], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.3, h: 0.48, pos: [0.56, 0.66, 0.36], color: "#e0245e", metal: 0.3, rough: 0.24, clear: 0.85 },
      { t: "sphere", r: 0.065, pos: [0.56, 0.94, 0.36], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "rod", from: [0.56, 0.95, 0.36], to: [0.56, 1.22, 0.36], r: 0.025, color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.26, h: 0.16, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.43, 1.13, 0.36], color: "#ffe07a", metal: 0.4, rough: 0.2, emit: 0.25 },
      { t: "rbox", w: 0.16, h: 0.28, d: 0.04, rad: 0.03, bevel: 0.012, pos: [0.56, 0.1, 0.6], color: "#e0245e", metal: 0.15, rough: 0.35 },
      { t: "star", R: 0.06, points: 5, depth: 0.02, bevel: 0.008, pos: [0.56, 0.1, 0.63], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // ворота
      { t: "rbox", w: 0.36, h: 0.46, d: 0.1, rad: 0.16, bevel: 0.03, pos: [0, -0.4, 0.42], color: "#3a2418", metal: 0.15, rough: 0.45 },
      { t: "torus", R: 0.18, r: 0.04, arc: 180, pos: [0, -0.2, 0.46], color: "#f5c542", ...GOLD },
      { t: "rod", from: [-0.08, -0.6, 0.5], to: [-0.08, -0.22, 0.5], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0, -0.62, 0.5], to: [0, -0.2, 0.5], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.08, -0.6, 0.5], to: [0.08, -0.22, 0.5], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.055, pos: [-0.32, -0.34, 0.44], color: "#ffb020", emit: 1.7, metal: 0, rough: 0.1 },
      { t: "sphere", r: 0.055, pos: [0.32, -0.34, 0.44], color: "#ffb020", emit: 1.7, metal: 0, rough: 0.1 },
      // окна
      { t: "rbox", w: 0.1, h: 0.16, d: 0.04, rad: 0.035, bevel: 0.015, pos: [0, 0.5, 0.32], color: "#ffe07a", emit: 1.2, metal: 0.3, rough: 0.15 },
      { t: "rbox", w: 0.09, h: 0.14, d: 0.04, rad: 0.03, bevel: 0.012, pos: [0, 0.72, 0.3], color: "#ffe07a", emit: 1.0, metal: 0.3, rough: 0.15 },
      { t: "rbox", w: 0.1, h: 0.14, d: 0.04, rad: 0.03, bevel: 0.012, pos: [-0.36, -0.26, 0.43], color: "#ffe07a", emit: 1.0, metal: 0.3, rough: 0.15 },
      { t: "rbox", w: 0.1, h: 0.14, d: 0.04, rad: 0.03, bevel: 0.012, pos: [0.36, -0.26, 0.43], color: "#ffe07a", emit: 1.0, metal: 0.3, rough: 0.15 },
      // ступени и деревья
      { t: "rbox", w: 0.6, h: 0.08, d: 0.24, rad: 0.03, bevel: 0.02, pos: [0, -0.72, 0.56], color: "#cbd5e1", metal: 0.2, rough: 0.42 },
      { t: "rbox", w: 0.74, h: 0.08, d: 0.24, rad: 0.03, bevel: 0.02, pos: [0, -0.78, 0.72], color: "#b7c2d6", metal: 0.2, rough: 0.42 },
      { t: "cone", r: 0.16, h: 0.42, pos: [-0.94, -0.52, 0.42], color: "#1f9d5a", metal: 0.1, rough: 0.42 },
      { t: "cone", r: 0.13, h: 0.34, pos: [-0.94, -0.32, 0.42], color: "#2fbf6b", metal: 0.1, rough: 0.42 },
      { t: "cone", r: 0.15, h: 0.4, pos: [0.92, -0.54, 0.28], color: "#1f9d5a", metal: 0.1, rough: 0.42 },
      { t: "cone", r: 0.12, h: 0.32, pos: [0.92, -0.34, 0.28], color: "#2fbf6b", metal: 0.1, rough: 0.42 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.84, 1.14, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.76, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 0.82, 0.36, 0.055, "#e0f2ff", 1.6], [0.9, -0.6, 0.48, 0.05, "#ffe07a", 1.5], [-0.88, -0.58, 0.46, 0.045, "#fffbe0", 1.4], [0.16, 2.02, 0.12, 0.045, "#fffbe0", 1.5], [-0.64, 1.2, 0.3, 0.04, "#e0f2ff", 1.4]]),
    ],
  },

  yacht: {
    yaw: -24,
    parts: [
      // вода
      { t: "sphere", r: [1.18, 0.15, 0.66], pos: [0, -0.56, 0], color: "#38bdf8", metal: 0.2, rough: 0.2, clear: 0.85 },
      { t: "sphere", r: [0.94, 0.13, 0.52], pos: [0.06, -0.5, 0], color: "#0ea5e9", metal: 0.2, rough: 0.22 },
      { t: "sphere", r: [0.34, 0.08, 0.2], pos: [0.92, -0.5, 0.36], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      { t: "sphere", r: [0.28, 0.08, 0.18], pos: [-0.66, -0.52, 0.4], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      // корпус
      { t: "extrude", pts: [[-1.1, -0.12], [-1.04, -0.36], [-0.74, -0.46], [0.5, -0.46], [1.04, -0.26], [1.24, -0.04], [0.94, 0.12], [0.32, 0.16], [-0.62, 0.16], [-1.08, 0.06]], depth: 0.58, bevel: 0.08, pos: [0, 0.02, 0], color: "#f8fbff", metal: 0.38, rough: 0.13, clear: 1 },
      // золотые полосы
      { t: "rbox", w: 1.94, h: 0.07, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0, -0.26, 0.385], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.7, h: 0.06, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0, 0.0, 0.385], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.94, h: 0.07, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0, -0.26, -0.385], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.7, h: 0.06, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0, 0.0, -0.385], color: "#f5c542", ...GOLD },
      // надстройка
      { t: "rbox", w: 0.96, h: 0.36, d: 0.5, rad: 0.09, bevel: 0.05, pos: [-0.12, 0.38, 0], color: "#f8fbff", metal: 0.35, rough: 0.15, clear: 1 },
      { t: "rbox", w: 0.68, h: 0.28, d: 0.42, rad: 0.08, bevel: 0.04, pos: [-0.16, 0.66, 0], color: "#eef4ff", metal: 0.35, rough: 0.15, clear: 1 },
      { t: "rbox", w: 0.84, h: 0.13, d: 0.64, rad: 0.05, bevel: 0.025, pos: [-0.12, 0.44, 0], color: "#1e3a8a", metal: 0.45, rough: 0.08, clear: 1, emit: 0.25 },
      { t: "rbox", w: 0.56, h: 0.11, d: 0.56, rad: 0.045, bevel: 0.02, pos: [-0.16, 0.68, 0], color: "#1e3a8a", metal: 0.45, rough: 0.08, clear: 1, emit: 0.25 },
      { t: "rbox", w: 0.05, h: 0.16, d: 0.64, rad: 0.02, bevel: 0.01, pos: [-0.34, 0.44, 0], color: "#f8fbff", metal: 0.3, rough: 0.2 },
      { t: "rbox", w: 0.05, h: 0.16, d: 0.64, rad: 0.02, bevel: 0.01, pos: [0.1, 0.44, 0], color: "#f8fbff", metal: 0.3, rough: 0.2 },
      // мачта, радар, флаг
      { t: "rod", from: [-0.12, 0.8, 0], to: [-0.12, 1.12, 0], r: 0.03, color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.18, r: 0.035, arc: 180, pos: [-0.16, 0.88, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.06, pos: [-0.12, 1.14, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "rbox", w: 0.28, h: 0.17, d: 0.03, rad: 0.03, bevel: 0.012, pos: [0.03, 1.04, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
      { t: "star", R: 0.075, points: 5, depth: 0.02, bevel: 0.008, pos: [0.03, 1.04, 0.03], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // иллюминаторы
      { t: "row", count: 4, dx: 0.24, parts: [
        { t: "torus", R: 0.075, r: 0.028, pos: [-0.74, -0.08, 0.375], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.055, pos: [-0.74, -0.08, 0.385], color: "#7dd3fc", metal: 0.35, rough: 0.06, emit: 0.9 },
      ] },
      // леера на носу
      { t: "rod", from: [0.34, 0.22, 0.28], to: [0.96, 0.12, 0.16], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.34, 0.22, -0.28], to: [0.96, 0.12, -0.16], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.42, 0.16, 0.28], to: [0.42, 0.3, 0.28], r: 0.02, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.42, 0.16, -0.28], to: [0.42, 0.3, -0.28], r: 0.02, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.72, 0.14, 0.22], to: [0.72, 0.28, 0.22], r: 0.02, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.72, 0.14, -0.22], to: [0.72, 0.28, -0.22], r: 0.02, color: "#f5c542", ...GOLD },
      // звезда на носу
      { t: "star", R: 0.13, points: 5, depth: 0.04, bevel: 0.014, pos: [0.66, 0.06, 0.39], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.76, 0.98, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.9, 0.88, 0.34, 0.06, "#fffbe0", 1.7], [-0.9, 0.82, 0.32, 0.055, "#e0f2ff", 1.6], [0.86, -0.58, 0.44, 0.05, "#fffbe0", 1.5], [-0.88, -0.56, 0.42, 0.045, "#ffe9b0", 1.4], [0.14, 1.36, 0.16, 0.045, "#fffbe0", 1.5], [-0.52, 0.92, 0.28, 0.04, "#e0f2ff", 1.4]]),
    ],
  },

  helicopter: {
    yaw: -24,
    parts: [
      // хвостовая балка
      { t: "cyl", rt: 0.1, rb: 0.17, h: 0.94, pos: [-1.02, 0.08, 0], rot: [0, 0, 90], color: "#e0245e", metal: 0.35, rough: 0.18, clear: 0.9 },
      { t: "torus", R: 0.15, r: 0.035, pos: [-0.66, 0.08, 0], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      // киль
      { t: "extrude", pts: [[0, 0], [-0.08, 0.38], [-0.25, 0.48], [-0.4, 0.64], [-0.37, 0.3], [-0.25, 0.02]], depth: 0.1, bevel: 0.035, pos: [-1.42, 0.1, 0], color: "#e0245e", metal: 0.35, rough: 0.2, clear: 0.9 },
      { t: "sphere", r: 0.07, pos: [-1.76, 0.68, 0], color: "#ff3d6e", emit: 1.8, metal: 0.2, rough: 0.08 },
      // хвостовой винт
      { t: "torus", R: 0.21, r: 0.032, pos: [-1.46, 0.26, 0.14], color: "#dfe7f5", ...SILVER, emit: 0.15 },
      { t: "rbox", w: 0.06, h: 0.34, d: 0.04, rad: 0.02, bevel: 0.01, pos: [-1.46, 0.26, 0.14], rot: [0, 0, 24], color: "#2a2140", metal: 0.35, rough: 0.25 },
      { t: "rbox", w: 0.06, h: 0.34, d: 0.04, rad: 0.02, bevel: 0.01, pos: [-1.46, 0.26, 0.14], rot: [0, 0, -66], color: "#2a2140", metal: 0.35, rough: 0.25 },
      { t: "sphere", r: 0.055, pos: [-1.46, 0.26, 0.15], color: "#f5c542", ...GOLD },
      // корпус
      { t: "sphere", r: [0.6, 0.52, 0.52], pos: [-0.12, -0.04, 0], color: "#e0245e", metal: 0.38, rough: 0.15, clear: 1 },
      { t: "torus", R: 0.54, r: 0.05, pos: [-0.12, -0.04, 0], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: [0.44, 0.42, 0.44], pos: [0.38, 0.1, 0], color: "#7dd3fc", metal: 0.45, rough: 0.04, clear: 1, emit: 0.35, opacity: 0.88 },
      { t: "sphere", r: [0.47, 0.45, 0.47], pos: [0.38, 0.1, 0], color: "#e0f7ff", metal: 0.35, rough: 0.03, clear: 1, opacity: 0.16 },
      { t: "rbox", w: 0.045, h: 0.68, d: 0.68, rad: 0.02, bevel: 0.012, pos: [0.42, 0.08, 0], color: "#1f2a44", metal: 0.35, rough: 0.25 },
      { t: "rbox", w: 0.64, h: 0.045, d: 0.68, rad: 0.02, bevel: 0.012, pos: [0.46, 0.06, 0], color: "#1f2a44", metal: 0.35, rough: 0.25 },
      { t: "sphere", r: 0.075, pos: [0.5, 0.3, 0.34], color: "#ffffff", emit: 1.5, metal: 0, rough: 0.04 },
      // звезда на борту
      { t: "star", R: 0.15, points: 5, depth: 0.045, bevel: 0.015, pos: [0.02, 0.06, 0.52], color: "#ffe07a", ...GOLD, emit: 0.45 },
      // несущий винт
      { t: "cyl", rt: 0.07, rb: 0.1, h: 0.26, pos: [-0.1, 0.6, 0], color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "sphere", r: 0.12, pos: [-0.1, 0.76, 0], color: "#f5c542", ...GOLD },
      { t: "ring", count: 4, radius: 0.14, plane: "xz", y: 0.78, parts: [
        { t: "rbox", w: 0.14, h: 0.04, d: 0.86, rad: 0.03, bevel: 0.015, pos: [0, 0, 0.5], rot: [5, 0, 0], color: "#334155", metal: 0.3, rough: 0.3 },
        { t: "rbox", w: 0.15, h: 0.045, d: 0.14, rad: 0.03, bevel: 0.015, pos: [0, 0, 0.92], rot: [5, 0, 0], color: "#f5c542", ...GOLD },
      ] },
      { t: "sphere", r: 0.07, pos: [-0.1, 0.84, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      // полозья
      { t: "rod", from: [-0.62, -0.66, 0.34], to: [0.64, -0.66, 0.34], r: 0.045, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.64, -0.66, 0.34], to: [0.86, -0.56, 0.34], r: 0.04, color: "#f5c542", ...GOLD },
      { t: "rod", from: [-0.62, -0.66, -0.34], to: [0.64, -0.66, -0.34], r: 0.045, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.64, -0.66, -0.34], to: [0.86, -0.56, -0.34], r: 0.04, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.34, -0.42, 0.2], to: [0.44, -0.66, 0.34], r: 0.035, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [-0.3, -0.42, 0.2], to: [-0.34, -0.66, 0.34], r: 0.035, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [0.34, -0.42, -0.2], to: [0.44, -0.66, -0.34], r: 0.035, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [-0.3, -0.42, -0.2], to: [-0.34, -0.66, -0.34], r: 0.035, color: "#3a3352", metal: 0.5, rough: 0.3 },
      // облака
      { t: "sphere", r: [0.36, 0.14, 0.22], pos: [0.66, -0.9, 0.24], color: "#f1f6ff", metal: 0.02, rough: 0.5, opacity: 0.85, emit: 0.1 },
      { t: "sphere", r: [0.24, 0.11, 0.16], pos: [0.9, -0.86, 0.1], color: "#e6efff", metal: 0.02, rough: 0.5, opacity: 0.8, emit: 0.1 },
      { t: "sphere", r: [0.3, 0.12, 0.18], pos: [-0.78, -0.9, -0.1], color: "#f1f6ff", metal: 0.02, rough: 0.5, opacity: 0.8, emit: 0.1 },
      // огни
      { t: "sphere", r: 0.06, pos: [0.76, 0.06, 0.16], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.06 },
      { t: "sphere", r: 0.055, pos: [-1.46, 0.08, 0.15], color: "#ff3d6e", emit: 1.7, metal: 0.2, rough: 0.06 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.94, 0.3], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.7, 0.36, 0.06, "#fffbe0", 1.7], [-0.96, 0.76, 0.34, 0.055, "#e0f2ff", 1.6], [0.72, -0.34, 0.48, 0.05, "#fffbe0", 1.5], [-0.9, -0.36, 0.44, 0.045, "#ffe9b0", 1.4], [0.16, 1.24, 0.2, 0.045, "#fffbe0", 1.5], [-0.6, 0.84, 0.3, 0.04, "#e0f2ff", 1.4]]),
    ],
  },

  racer: {
    yaw: -26,
    parts: [
      // задние колёса
      { t: "cyl", rt: 0.29, rb: 0.29, h: 0.2, pos: [-0.62, -0.16, -0.62], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.29, rb: 0.29, h: 0.2, pos: [-0.62, -0.16, 0.62], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.16, rb: 0.16, h: 0.21, pos: [-0.62, -0.16, 0.63], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.16, rb: 0.16, h: 0.21, pos: [-0.62, -0.16, -0.63], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // передние колёса
      { t: "cyl", rt: 0.25, rb: 0.25, h: 0.18, pos: [0.72, -0.2, -0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.25, rb: 0.25, h: 0.18, pos: [0.72, -0.2, 0.58], rot: [90, 0, 0], color: "#15151f", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.14, rb: 0.14, h: 0.19, pos: [0.72, -0.2, 0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.14, rb: 0.14, h: 0.19, pos: [0.72, -0.2, -0.59], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // подвеска
      { t: "rod", from: [0.22, -0.02, 0.3], to: [0.72, -0.2, 0.56], r: 0.04, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [0.22, -0.02, -0.3], to: [0.72, -0.2, -0.56], r: 0.04, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [-0.22, -0.02, 0.3], to: [-0.62, -0.16, 0.6], r: 0.045, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "rod", from: [-0.22, -0.02, -0.3], to: [-0.62, -0.16, -0.6], r: 0.045, color: "#3a3352", metal: 0.5, rough: 0.3 },
      // корпус
      { t: "extrude", pts: [[-0.98, -0.12], [-0.94, 0.14], [-0.7, 0.22], [-0.36, 0.24], [-0.06, 0.3], [0.14, 0.44], [0.34, 0.5], [0.56, 0.46], [0.72, 0.34], [0.94, 0.26], [1.18, 0.12], [1.26, 0.0], [1.22, -0.1], [0.98, -0.16], [0.6, -0.14], [0.2, -0.14], [-0.42, -0.16], [-0.8, -0.16]], depth: 0.46, bevel: 0.07, pos: [0, 0, 0], color: "#e0245e", metal: 0.45, rough: 0.14, clear: 1 },
      // боковые понтоны
      { t: "rbox", w: 0.96, h: 0.28, d: 0.22, rad: 0.1, bevel: 0.05, pos: [-0.08, -0.02, 0.4], color: "#c81e3a", metal: 0.4, rough: 0.16, clear: 0.95, sym: true },
      { t: "rbox", w: 0.9, h: 0.06, d: 0.23, rad: 0.03, bevel: 0.015, pos: [-0.08, 0.06, 0.4], color: "#f5c542", ...GOLD, sym: true },
      // кокпит и пилот
      { t: "rbox", w: 0.46, h: 0.18, d: 0.4, rad: 0.08, bevel: 0.03, pos: [0.06, 0.42, 0], color: "#1f2a44", metal: 0.35, rough: 0.25 },
      { t: "sphere", r: 0.15, pos: [0.1, 0.56, 0], color: "#ffe07a", metal: 0.35, rough: 0.16, emit: 0.15 },
      { t: "sphere", r: [0.13, 0.09, 0.12], pos: [0.2, 0.56, 0.04], color: "#1f2a44", metal: 0.45, rough: 0.08, clear: 1 },
      { t: "torus", R: 0.16, r: 0.028, arc: 210, rot: [0, 0, 150], pos: [0.08, 0.6, 0], color: "#f5c542", ...GOLD },
      // полосы и звёзды
      { t: "rbox", w: 0.5, h: 0.07, d: 0.36, rad: 0.03, bevel: 0.015, pos: [0.9, 0.18, 0], rot: [0, 0, -6], color: "#f5c542", ...GOLD },
      { t: "star", R: 0.12, points: 5, depth: 0.04, bevel: 0.014, rot: [-70, 0, 0], pos: [0.8, 0.28, 0.12], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "star", R: 0.13, points: 5, depth: 0.04, bevel: 0.014, pos: [-0.08, 0.04, 0.565], color: "#ffe07a", ...GOLD, emit: 0.4 },
      // переднее крыло
      { t: "rbox", w: 0.34, h: 0.07, d: 1.08, rad: 0.04, bevel: 0.025, pos: [1.24, -0.16, 0], color: "#e0245e", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.4, h: 0.16, d: 0.06, rad: 0.03, bevel: 0.015, pos: [1.24, -0.08, 0.54], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.4, h: 0.16, d: 0.06, rad: 0.03, bevel: 0.015, pos: [1.24, -0.08, -0.54], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.3, h: 0.05, d: 1.0, rad: 0.02, bevel: 0.012, pos: [1.42, -0.12, 0], color: "#ffe07a", ...GOLD },
      // заднее крыло
      { t: "rbox", w: 0.42, h: 0.08, d: 1.0, rad: 0.04, bevel: 0.025, pos: [-1.02, 0.58, 0], color: "#c81e3a", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.46, h: 0.34, d: 0.06, rad: 0.03, bevel: 0.015, pos: [-1.02, 0.54, 0.5], color: "#e0245e", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.46, h: 0.34, d: 0.06, rad: 0.03, bevel: 0.015, pos: [-1.02, 0.54, -0.5], color: "#e0245e", metal: 0.35, rough: 0.2 },
      { t: "rbox", w: 0.06, h: 0.34, d: 0.06, rad: 0.02, bevel: 0.012, pos: [-0.9, 0.38, 0.28], color: "#3a3352", metal: 0.45, rough: 0.28 },
      { t: "rbox", w: 0.06, h: 0.34, d: 0.06, rad: 0.02, bevel: 0.012, pos: [-0.9, 0.38, -0.28], color: "#3a3352", metal: 0.45, rough: 0.28 },
      { t: "rbox", w: 0.44, h: 0.05, d: 0.96, rad: 0.02, bevel: 0.012, pos: [-1.02, 0.68, 0], color: "#ffe07a", ...GOLD },
      // выхлоп и фары
      { t: "cyl", rt: 0.07, rb: 0.09, h: 0.26, pos: [-1.12, 0.24, 0], rot: [0, 0, 90], color: "#3a3352", metal: 0.6, rough: 0.3 },
      { t: "sphere", r: 0.08, pos: [-1.28, 0.24, 0], color: "#ffb020", emit: 1.4, metal: 0, rough: 0.1 },
      { t: "sphere", r: 0.055, pos: [1.42, 0.02, 0.34], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.06 },
      { t: "sphere", r: 0.055, pos: [1.42, 0.02, -0.34], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.06 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.9, 1.0, 0.3], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[1.06, 0.72, 0.36, 0.06, "#fffbe0", 1.7], [-1.06, 0.86, 0.34, 0.055, "#ffe9b0", 1.6], [0.94, -0.62, 0.46, 0.05, "#fffbe0", 1.5], [-0.92, -0.56, 0.44, 0.045, "#ffe9b0", 1.4], [0.16, 1.16, 0.2, 0.045, "#fffbe0", 1.5], [-0.56, 0.98, 0.28, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  submarine: {
    yaw: -24,
    parts: [
      // вода
      { t: "sphere", r: [1.14, 0.14, 0.66], pos: [0, -0.62, 0], color: "#38bdf8", metal: 0.2, rough: 0.2, clear: 0.85 },
      { t: "sphere", r: [0.94, 0.12, 0.54], pos: [0, -0.56, 0], color: "#0ea5e9", metal: 0.2, rough: 0.22 },
      { t: "sphere", r: [0.3, 0.08, 0.2], pos: [0.7, -0.56, 0.36], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      { t: "sphere", r: [0.26, 0.08, 0.18], pos: [-0.72, -0.58, 0.34], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      // корпус
      { t: "capsule", r: 0.46, h: 1.12, pos: [0, 0, 0], rot: [0, 0, 90], color: "#f5b81e", metal: 0.5, rough: 0.15, clear: 1 },
      { t: "torus", R: 0.475, r: 0.05, pos: [0.62, 0, 0], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.475, r: 0.05, pos: [-0.62, 0, 0], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      // рубка
      { t: "rbox", w: 0.58, h: 0.42, d: 0.42, rad: 0.12, bevel: 0.05, pos: [0.12, 0.58, 0], color: "#e8a516", metal: 0.45, rough: 0.18, clear: 0.95 },
      { t: "cyl", rt: 0.21, rb: 0.23, h: 0.12, pos: [0.12, 0.84, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.36, h: 0.13, d: 0.04, rad: 0.05, bevel: 0.02, pos: [0.12, 0.6, 0.245], color: "#7dd3fc", metal: 0.4, rough: 0.06, clear: 1, emit: 0.85 },
      { t: "torus", R: 0.19, r: 0.03, pos: [0.12, 0.6, 0.25], color: "#f5c542", ...GOLD },
      // перископ
      { t: "rod", from: [0.2, 0.88, 0], to: [0.2, 1.2, 0], r: 0.038, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.2, 1.2, 0], to: [0.38, 1.2, 0], r: 0.032, color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.06, pos: [0.4, 1.2, 0], color: "#38bdf8", emit: 0.9, metal: 0.35, rough: 0.06 },
      { t: "rod", from: [0.02, 0.88, 0], to: [0.02, 1.08, 0], r: 0.028, color: "#3a3352", metal: 0.5, rough: 0.3 },
      { t: "sphere", r: 0.045, pos: [0.02, 1.1, 0], color: "#ff3d6e", emit: 1.6, metal: 0.2, rough: 0.06 },
      { t: "rbox", w: 0.16, h: 0.11, d: 0.025, rad: 0.02, bevel: 0.01, pos: [0.35, 1.32, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
      // иллюминаторы
      { t: "row", count: 4, dx: 0.28, parts: [
        { t: "torus", R: 0.1, r: 0.032, pos: [-0.48, 0.02, 0.445], color: "#f5c542", ...GOLD },
        { t: "sphere", r: 0.078, pos: [-0.48, 0.02, 0.455], color: "#7dd3fc", metal: 0.35, rough: 0.06, emit: 0.9 },
      ] },
      // носовой иллюминатор
      { t: "torus", R: 0.17, r: 0.045, pos: [0.94, 0.04, 0.08], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.14, pos: [0.95, 0.04, 0.08], color: "#7dd3fc", metal: 0.4, rough: 0.05, clear: 1, emit: 0.9 },
      { t: "sphere", r: 0.05, pos: [1.02, 0.1, 0.16], color: "#ffffff", emit: 1.6, metal: 0, rough: 0.04 },
      // киль и рули
      { t: "extrude", pts: [[0, 0], [-0.08, 0.36], [-0.24, 0.46], [-0.42, 0.62], [-0.38, 0.28], [-0.24, 0.02]], depth: 0.1, bevel: 0.035, pos: [-0.86, 0.4, 0], color: "#e8a516", metal: 0.45, rough: 0.2, clear: 0.9 },
      { t: "sphere", r: 0.055, pos: [-1.27, 1.0, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "rbox", w: 0.42, h: 0.07, d: 0.32, rad: 0.03, bevel: 0.015, pos: [-0.88, 0.02, 0.42], color: "#f5b81e", metal: 0.45, rough: 0.2 },
      { t: "rbox", w: 0.42, h: 0.07, d: 0.32, rad: 0.03, bevel: 0.015, pos: [-0.88, 0.02, -0.42], color: "#f5b81e", metal: 0.45, rough: 0.2 },
      // винт
      { t: "sphere", r: 0.1, pos: [-1.08, 0, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.08, h: 0.66, d: 0.14, rad: 0.04, bevel: 0.02, pos: [-1.12, 0, 0], color: "#dfe7f5", ...SILVER },
      { t: "rbox", w: 0.08, h: 0.14, d: 0.66, rad: 0.04, bevel: 0.02, pos: [-1.12, 0, 0], color: "#dfe7f5", ...SILVER },
      { t: "sphere", r: 0.07, pos: [-1.12, 0.34, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.07, pos: [-1.12, -0.34, 0], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.07, pos: [-1.12, 0, 0.34], color: "#ffe07a", ...GOLD },
      { t: "sphere", r: 0.07, pos: [-1.12, 0, -0.34], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.38, r: 0.045, pos: [-1.16, 0, 0], rot: [0, 90, 0], color: "#f5c542", ...GOLD },
      // звёздочка на борту
      { t: "star", R: 0.13, points: 5, depth: 0.04, bevel: 0.014, pos: [-0.24, 0.2, 0.43], color: "#ffe07a", ...GOLD, emit: 0.45 },
      // пузырьки
      { t: "sphere", r: 0.09, pos: [0.62, 0.84, 0.2], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.07, pos: [0.84, 1.02, 0.1], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.06, pos: [0.54, 1.06, 0.3], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.055, pos: [0.94, 1.24, 0.0], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.045, pos: [0.72, 1.4, 0.22], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.05, pos: [-1.34, 0.2, 0.2], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.04, pos: [-1.42, 0.38, 0.1], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "sphere", r: 0.04, pos: [-1.36, -0.06, 0.24], color: "#e0f7ff", metal: 0.1, rough: 0.1, opacity: 0.78, emit: 0.6 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 1.08, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.92, 0.66, 0.36, 0.06, "#e0f7ff", 1.7], [-0.92, 0.6, 0.34, 0.055, "#fffbe0", 1.6], [0.86, -0.6, 0.46, 0.05, "#e0f7ff", 1.5], [-0.88, -0.56, 0.44, 0.045, "#fffbe0", 1.4], [0.16, 1.54, 0.16, 0.045, "#fffbe0", 1.5], [-0.52, 1.0, 0.3, 0.04, "#e0f7ff", 1.4]]),
    ],
  },

  island: {
    yaw: -22,
    parts: [
      // вода
      { t: "sphere", r: [1.14, 0.15, 0.86], pos: [0, -0.6, 0], color: "#38bdf8", metal: 0.18, rough: 0.2, clear: 0.85 },
      { t: "sphere", r: [0.94, 0.13, 0.7], pos: [0, -0.54, 0], color: "#0ea5e9", metal: 0.18, rough: 0.22 },
      { t: "ring", count: 14, radius: 0.98, plane: "xz", y: -0.52, parts: [
        { t: "sphere", r: [0.14, 0.05, 0.09], pos: [0, 0, 0], color: "#e0f7ff", metal: 0.08, rough: 0.3, opacity: 0.9, emit: 0.2 },
      ] },
      // песок
      { t: "sphere", r: [0.86, 0.3, 0.68], pos: [0, -0.4, 0], color: "#f6d98a", metal: 0.06, rough: 0.5 },
      { t: "sphere", r: [0.7, 0.2, 0.55], pos: [0.05, -0.3, 0], color: "#fbe7b0", metal: 0.05, rough: 0.5 },
      // пальма
      { t: "rod", from: [0, -0.32, 0], to: [0.08, -0.02, 0], r: 0.12, color: "#a9713f", metal: 0.05, rough: 0.55 },
      { t: "rod", from: [0.08, -0.02, 0], to: [0.22, 0.28, 0], r: 0.11, color: "#b9773f", metal: 0.05, rough: 0.55 },
      { t: "rod", from: [0.22, 0.28, 0], to: [0.38, 0.56, 0], r: 0.095, color: "#a9713f", metal: 0.05, rough: 0.55 },
      { t: "torus", R: 0.115, r: 0.025, pos: [0.07, 0.0, 0], rot: [70, 0, -10], color: "#ffe07a", metal: 0.5, rough: 0.3, emit: 0.15 },
      { t: "torus", R: 0.105, r: 0.022, pos: [0.24, 0.32, 0], rot: [70, 0, -10], color: "#ffe07a", metal: 0.5, rough: 0.3, emit: 0.15 },
      { t: "ring", count: 8, radius: 0.04, plane: "xz", pos: [0.38, 0.58, 0], parts: [
        { t: "petal", len: 0.92, wid: 0.34, depth: 0.07, rot: [0, 0, 68], color: "#22c55e", metal: 0.1, rough: 0.32, clear: 0.7, emit: 0.1 },
      ] },
      { t: "ring", count: 5, radius: 0.03, plane: "xz", start: 22.5, pos: [0.38, 0.58, 0], parts: [
        { t: "petal", len: 0.68, wid: 0.27, depth: 0.06, rot: [0, 0, 44], color: "#4ade80", metal: 0.1, rough: 0.32, clear: 0.7 },
      ] },
      { t: "sphere", r: 0.1, pos: [0.34, 0.56, 0.12], color: "#7a4c2c", metal: 0.05, rough: 0.55 },
      { t: "sphere", r: 0.09, pos: [0.42, 0.58, -0.08], color: "#6d4428", metal: 0.05, rough: 0.55 },
      // вторая пальма
      { t: "rod", from: [-0.56, -0.34, 0.06], to: [-0.5, 0.02, 0.1], r: 0.07, color: "#a9713f", metal: 0.05, rough: 0.55 },
      { t: "rod", from: [-0.5, 0.02, 0.1], to: [-0.42, 0.3, 0.12], r: 0.06, color: "#b9773f", metal: 0.05, rough: 0.55 },
      { t: "ring", count: 6, radius: 0.03, plane: "xz", pos: [-0.42, 0.32, 0.12], parts: [
        { t: "petal", len: 0.62, wid: 0.24, depth: 0.055, rot: [0, 0, 58], color: "#2fbf6b", metal: 0.1, rough: 0.34, clear: 0.7 },
      ] },
      { t: "sphere", r: 0.08, pos: [-0.44, 0.3, 0.2], color: "#fff6e0", metal: 0.1, rough: 0.35 },
      // морская звезда и ракушки
      { t: "star", R: 0.17, points: 5, inner: 0.48, depth: 0.06, bevel: 0.03, pos: [0.46, -0.47, 0.52], rot: [62, 0, -18], color: "#ff7a59", metal: 0.1, rough: 0.36, emit: 0.1 },
      { t: "sphere", r: 0.08, pos: [-0.36, -0.46, 0.46], color: "#fff0d6", metal: 0.15, rough: 0.35 },
      { t: "sphere", r: 0.06, pos: [-0.28, -0.42, 0.54], color: "#ffe0c2", metal: 0.15, rough: 0.35 },
      // солнце и облака
      { t: "sphere", r: 0.27, pos: [0.82, 0.86, -0.34], color: "#ffe07a", metal: 0.25, rough: 0.2, emit: 1.0 },
      { t: "sphere", r: 0.4, pos: [0.82, 0.86, -0.38], color: "#ffe9b0", opacity: 0.22, emit: 1.2, metal: 0, rough: 0.3 },
      { t: "sphere", r: [0.3, 0.13, 0.18], pos: [-0.74, 0.64, -0.22], color: "#e6efff", metal: 0.02, rough: 0.5, opacity: 0.85, emit: 0.12 },
      { t: "sphere", r: [0.22, 0.1, 0.15], pos: [-0.5, 0.7, -0.26], color: "#f1f6ff", metal: 0.02, rough: 0.5, opacity: 0.85, emit: 0.12 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.66, 1.08, 0.26], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.84, 0.34, 0.06, "#fffbe0", 1.7], [-0.94, 0.88, 0.3, 0.055, "#e0f7ff", 1.6], [0.86, -0.6, 0.46, 0.05, "#fffbe0", 1.5], [-0.86, -0.58, 0.44, 0.045, "#e0f2ff", 1.4], [0.12, 1.2, 0.2, 0.045, "#fffbe0", 1.5], [-0.68, 0.36, 0.36, 0.04, "#e0f7ff", 1.4]]),
    ],
  },

  volcano: {
    yaw: -22,
    parts: [
      { t: "icosa", r: 0.52, detail: 1, pos: [0, -0.78, 0], flat: true, color: "#3a3340", metal: 0.15, rough: 0.55, clear: 0.2 },
      { t: "icosa", r: 0.32, detail: 1, pos: [0.88, -0.66, 0.3], flat: true, color: "#4a4150", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.3, detail: 1, pos: [-0.84, -0.64, 0.34], flat: true, color: "#4a4150", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.24, detail: 1, pos: [0.64, -0.74, 0.58], flat: true, color: "#3a3340", metal: 0.15, rough: 0.55 },
      // конус
      { t: "lathe", profile: [[0.04, -0.74], [1.0, -0.74], [0.96, -0.58], [0.8, -0.24], [0.6, 0.12], [0.44, 0.42], [0.36, 0.6], [0.32, 0.68]], seg: 14, flat: true, pos: [0, 0, 0], color: "#5b4a48", metal: 0.15, rough: 0.55, clear: 0.25 },
      { t: "torus", R: 0.32, r: 0.075, pos: [0, 0.68, 0], rot: [90, 0, 0], color: "#2e2630", metal: 0.2, rough: 0.5 },
      // лава в кратере
      { t: "sphere", r: [0.3, 0.1, 0.3], pos: [0, 0.71, 0], color: "#ff4a12", metal: 0.15, rough: 0.22, emit: 1.15 },
      { t: "sphere", r: 0.17, pos: [0, 0.76, 0.04], color: "#ffb020", emit: 1.6, metal: 0, rough: 0.1 },
      { t: "sphere", r: 0.09, pos: [0.15, 0.74, 0.14], color: "#ffe07a", emit: 1.7, metal: 0, rough: 0.12 },
      // потоки лавы
      { t: "rod", from: [0.06, 0.62, 0.28], to: [0.18, 0.3, 0.54], r: 0.1, color: "#ff4a12", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "rod", from: [0.18, 0.3, 0.54], to: [0.3, -0.06, 0.64], r: 0.088, color: "#ff5a1f", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "rod", from: [0.3, -0.06, 0.64], to: [0.44, -0.38, 0.72], r: 0.075, color: "#ff6a1a", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "sphere", r: [0.24, 0.08, 0.18], pos: [0.48, -0.44, 0.74], color: "#ff4a12", metal: 0.12, rough: 0.22, emit: 1.0 },
      { t: "rod", from: [0.08, 0.62, 0.3], to: [0.2, 0.32, 0.58], r: 0.035, color: "#ffe07a", emit: 1.5, metal: 0, rough: 0.1 },
      { t: "rod", from: [0.2, 0.32, 0.58], to: [0.32, -0.04, 0.68], r: 0.03, color: "#ffe07a", emit: 1.5, metal: 0, rough: 0.1 },
      { t: "rod", from: [-0.08, 0.6, 0.3], to: [-0.3, 0.26, 0.54], r: 0.09, color: "#ff4a12", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "rod", from: [-0.3, 0.26, 0.54], to: [-0.48, -0.12, 0.62], r: 0.075, color: "#ff5a1f", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "rod", from: [-0.48, -0.12, 0.62], to: [-0.6, -0.42, 0.64], r: 0.06, color: "#ff6a1a", metal: 0.12, rough: 0.25, emit: 0.85 },
      { t: "sphere", r: [0.2, 0.07, 0.15], pos: [-0.62, -0.48, 0.64], color: "#ff4a12", metal: 0.12, rough: 0.22, emit: 1.0 },
      { t: "rod", from: [-0.1, 0.6, 0.32], to: [-0.32, 0.28, 0.58], r: 0.032, color: "#ffe07a", emit: 1.5, metal: 0, rough: 0.1 },
      { t: "rod", from: [0.0, 0.64, 0.34], to: [0.04, 0.32, 0.62], r: 0.06, color: "#ff5a1f", metal: 0.12, rough: 0.25, emit: 0.9 },
      { t: "sphere", r: [0.16, 0.06, 0.12], pos: [0.05, 0.24, 0.68], color: "#ff4a12", metal: 0.12, rough: 0.22, emit: 1.0 },
      // дым (позади и выше)
      { t: "sphere", r: [0.34, 0.26, 0.3], pos: [0.08, 1.06, -0.26], color: "#6b6478", metal: 0.02, rough: 0.55, opacity: 0.85, clear: 0.2 },
      { t: "sphere", r: [0.28, 0.22, 0.26], pos: [0.34, 1.28, -0.32], color: "#7a7388", metal: 0.02, rough: 0.55, opacity: 0.8, clear: 0.2 },
      { t: "sphere", r: [0.26, 0.21, 0.24], pos: [-0.2, 1.34, -0.3], color: "#8a8398", metal: 0.02, rough: 0.55, opacity: 0.78, clear: 0.2 },
      { t: "sphere", r: [0.22, 0.18, 0.2], pos: [0.12, 1.56, -0.36], color: "#9a93a8", metal: 0.02, rough: 0.55, opacity: 0.72, clear: 0.2 },
      { t: "sphere", r: [0.15, 0.13, 0.14], pos: [-0.06, 1.78, -0.34], color: "#aaa3b8", metal: 0.02, rough: 0.55, opacity: 0.62, clear: 0.2 },
      { t: "sphere", r: 0.2, pos: [0, 0.86, 0.14], color: "#ff8a1e", emit: 0.7, metal: 0, rough: 0.3, opacity: 0.5 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 1.06, 0.34], color: "#ffe07a", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.84, 0.84, 0.36, 0.06, "#ffe07a", 1.8], [-0.82, 0.9, 0.36, 0.055, "#ff8a1e", 1.7], [0.66, -0.44, 0.52, 0.06, "#ffe07a", 1.7], [-0.74, -0.4, 0.52, 0.055, "#ff8a1e", 1.7], [0.2, 1.96, 0.14, 0.05, "#ffb020", 1.7], [-0.44, 1.62, 0.24, 0.05, "#ffe07a", 1.7], [0.48, 1.48, 0.28, 0.045, "#ff8a1e", 1.6], [0.2, 0.96, 0.46, 0.055, "#ffd23f", 1.8], [-0.2, 0.92, 0.44, 0.05, "#ffb020", 1.7], [0.42, 0.28, 0.72, 0.045, "#ffe07a", 1.6], [-0.36, 0.32, 0.7, 0.045, "#ffb020", 1.6]]),
    ],
  },

  circus: {
    yaw: -22,
    parts: [
      // стены
      { t: "cyl", rt: 0.96, rb: 1.0, h: 0.46, pos: [0, 0.12, 0], color: "#f6ecd8", metal: 0.1, rough: 0.35, clear: 0.6 },
      { t: "ring", count: 10, radius: 0.99, plane: "xz", parts: [
        { t: "rbox", w: 0.3, h: 0.46, d: 0.05, rad: 0.04, bevel: 0.02, pos: [0, 0, 0.02], color: "#e0245e", metal: 0.2, rough: 0.28 },
      ] },
      { t: "torus", R: 1.0, r: 0.07, pos: [0, -0.14, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.98, r: 0.04, pos: [0, 0.36, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // купол
      { t: "cone", r: 1.05, h: 0.86, pos: [0, 0.8, 0], color: "#e0245e", metal: 0.28, rough: 0.22, clear: 0.9 },
      { t: "ring", count: 10, radius: 0.99, plane: "xz", y: 0.4, parts: [
        { t: "rod", from: [0, 0.02, 0.03], to: [0, 0.83, -0.97], r: 0.048, color: "#fff8ea", metal: 0.18, rough: 0.28, emit: 0.1 },
      ] },
      // фестоны
      { t: "ring", count: 7, radius: 1.02, plane: "xz", y: 0.38, parts: [
        { t: "cone", r: 0.13, h: 0.26, pos: [0, -0.06, 0], rot: [180, 0, 0], color: "#e0245e", metal: 0.2, rough: 0.28, clear: 0.8 },
      ] },
      { t: "ring", count: 7, radius: 1.02, plane: "xz", start: 25.7, y: 0.38, parts: [
        { t: "cone", r: 0.13, h: 0.26, pos: [0, -0.06, 0], rot: [180, 0, 0], color: "#fff8ea", metal: 0.2, rough: 0.28, clear: 0.8 },
      ] },
      // огоньки
      { t: "ring", count: 14, radius: 1.01, plane: "xz", start: 12.8, y: 0.46, parts: [
        { t: "sphere", r: 0.052, pos: [0, 0.0, 0.02], color: "#fff6c8", emit: 1.6, metal: 0.2, rough: 0.1 },
      ] },
      // вход
      { t: "rbox", w: 0.46, h: 0.52, d: 0.14, rad: 0.2, bevel: 0.04, pos: [0, 0.08, 0.98], color: "#3a1428", metal: 0.2, rough: 0.4 },
      { t: "torus", R: 0.26, r: 0.05, arc: 180, pos: [0, 0.32, 1.03], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.2, h: 0.44, d: 0.06, rad: 0.08, bevel: 0.025, pos: [0.2, 0.06, 1.06], color: "#e0245e", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 0.2, h: 0.44, d: 0.06, rad: 0.08, bevel: 0.025, pos: [-0.2, 0.06, 1.06], color: "#e0245e", metal: 0.15, rough: 0.35 },
      { t: "sphere", r: 0.075, pos: [0.17, 0.2, 1.1], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.075, pos: [-0.17, 0.2, 1.1], color: "#ffe07a", ...GOLD, emit: 0.45 },
      { t: "rbox", w: 0.64, h: 0.09, d: 0.24, rad: 0.04, bevel: 0.02, pos: [0, -0.2, 1.12], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.82, h: 0.09, d: 0.26, rad: 0.04, bevel: 0.02, pos: [0, -0.28, 1.24], color: "#ffe07a", ...GOLD },
      { t: "rbox", w: 0.34, h: 0.05, d: 0.52, rad: 0.02, bevel: 0.01, pos: [0, -0.15, 1.24], color: "#c81e3a", metal: 0.1, rough: 0.4 },
      // верхушка
      { t: "sphere", r: 0.14, pos: [0, 1.25, 0], color: "#f5c542", ...GOLD },
      { t: "rod", from: [0, 1.26, 0], to: [0, 1.72, 0], r: 0.032, color: "#f5c542", ...GOLD },
      { t: "star", R: 0.17, points: 5, depth: 0.05, bevel: 0.016, pos: [0, 1.44, 0.02], color: "#fff2b0", emit: 0.9, metal: 0.55, rough: 0.1 },
      { t: "rbox", w: 0.36, h: 0.22, d: 0.03, rad: 0.03, bevel: 0.012, pos: [0.19, 1.64, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
      { t: "star", R: 0.09, points: 5, depth: 0.025, bevel: 0.01, pos: [0.19, 1.64, 0.03], color: "#ffe07a", ...GOLD, emit: 0.6 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 1.14, 0.34], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.86, 0.36, 0.06, "#fffbe0", 1.7], [-0.96, 0.88, 0.36, 0.055, "#ffe9b0", 1.6], [0.92, -0.5, 0.46, 0.05, "#fffbe0", 1.5], [-0.9, -0.48, 0.44, 0.045, "#ffe9b0", 1.4], [0.16, 1.9, 0.14, 0.045, "#fffbe0", 1.5], [-0.6, 1.24, 0.3, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  stadium: {
    yaw: -24,
    parts: [
      { t: "group", pos: [0, 0, 0], rot: [16, 0, 0], parts: [
        { t: "cyl", rt: 1.0, rb: 0.9, h: 0.42, pos: [0, -0.26, 0], color: "#3b4f8f", metal: 0.4, rough: 0.26, clear: 0.8 },
        { t: "torus", R: 1.0, r: 0.08, pos: [0, 0.0, 0], rot: [90, 0, 0], color: "#e8a51c", ...GOLD, emit: 0.3 },
        { t: "ring", count: 14, radius: 1.01, plane: "xz", y: -0.26, parts: [
          { t: "sphere", r: 0.055, pos: [0, 0, 0.01], color: "#ffd24a", ...GOLD, emit: 0.4 },
        ] },
        { t: "torus", R: 0.96, r: 0.13, pos: [0, 0.1, 0], rot: [90, 0, 0], color: "#e2e8f0", metal: 0.3, rough: 0.32 },
        { t: "torus", R: 0.86, r: 0.13, pos: [0, 0.11, 0], rot: [90, 0, 0], color: "#cbd5e1", metal: 0.25, rough: 0.35 },
        { t: "torus", R: 0.77, r: 0.12, pos: [0, 0.14, 0], rot: [90, 0, 0], color: "#e2e8f0", metal: 0.25, rough: 0.35 },
        { t: "torus", R: 0.7, r: 0.07, pos: [0, 0.2, 0], rot: [90, 0, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
        { t: "cyl", rt: 0.64, rb: 0.64, h: 0.1, pos: [0, 0.26, 0], color: "#22c55e", metal: 0.08, rough: 0.4 },
        { t: "rbox", w: 0.03, h: 0.02, d: 1.2, rad: 0.01, pos: [0, 0.315, 0], color: "#ffffff", metal: 0.05, rough: 0.3 },
        { t: "torus", R: 0.2, r: 0.018, pos: [0, 0.315, 0], rot: [90, 0, 0], color: "#ffffff", metal: 0.05, rough: 0.3 },
        { t: "rbox", w: 0.03, h: 0.02, d: 0.34, rad: 0.01, pos: [0.46, 0.315, 0], color: "#ffffff", metal: 0.05, rough: 0.3 },
        { t: "rbox", w: 0.03, h: 0.02, d: 0.34, rad: 0.01, pos: [-0.46, 0.315, 0], color: "#ffffff", metal: 0.05, rough: 0.3 },
        { t: "rbox", w: 0.05, h: 0.18, d: 0.28, rad: 0.02, bevel: 0.01, pos: [0.6, 0.38, 0], color: "#f8fafc", metal: 0.1, rough: 0.3 },
        { t: "rbox", w: 0.05, h: 0.18, d: 0.28, rad: 0.02, bevel: 0.01, pos: [-0.6, 0.38, 0], color: "#f8fafc", metal: 0.1, rough: 0.3 },
        { t: "star", R: 0.14, points: 5, depth: 0.035, bevel: 0.012, rot: [-90, 0, 0], pos: [0, 0.335, 0], color: "#ffe07a", ...GOLD, emit: 0.8 },
        { t: "ring", count: 4, radius: 1.04, plane: "xz", start: 45, y: 0, parts: [
          { t: "rod", from: [0, 0.06, 0], to: [0, 1.04, 0], r: 0.038, color: "#64748b", metal: 0.5, rough: 0.3 },
          { t: "rbox", w: 0.32, h: 0.2, d: 0.1, rad: 0.04, bevel: 0.02, pos: [0, 1.1, 0.01], color: "#fff2b0", emit: 1.1, metal: 0.2, rough: 0.1 },
          { t: "rbox", w: 0.38, h: 0.09, d: 0.12, rad: 0.03, bevel: 0.015, pos: [0, 0.98, 0], color: "#e8a51c", ...GOLD },
          { t: "rbox", w: 0.36, h: 0.06, d: 0.12, rad: 0.03, bevel: 0.015, pos: [0, 1.22, 0], color: "#e8a51c", ...GOLD },
        ] },
        { t: "ring", count: 8, radius: 0.99, plane: "xz", start: 22.5, y: 0.0, parts: [
          { t: "rod", from: [0, 0, 0], to: [0, 0.32, 0], r: 0.018, color: "#e8a51c", ...GOLD },
          { t: "rbox", w: 0.16, h: 0.1, d: 0.02, rad: 0.01, bevel: 0.008, pos: [0.08, 0.3, 0], color: "#e0245e", metal: 0.15, rough: 0.35 },
        ] },
        { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.78, 1.28, 0.32], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
        ...stars([[0.98, 0.96, 0.36, 0.06, "#fffbe0", 1.7], [-0.96, 0.98, 0.36, 0.055, "#e0f2ff", 1.6], [0.9, -0.6, 0.46, 0.05, "#fffbe0", 1.5], [-0.88, -0.58, 0.44, 0.045, "#e0f2ff", 1.4], [0.16, 1.38, 0.18, 0.045, "#fffbe0", 1.5], [-0.56, 1.18, 0.3, 0.04, "#ffe07a", 1.4]]),
      ] },
    ],
  },

  skyscraper: {
    yaw: -22,
    parts: [
      // соседние здания
      { t: "rbox", w: 0.34, h: 0.74, d: 0.42, rad: 0.05, bevel: 0.03, pos: [-0.78, -0.62, 0.08], color: "#3b4a7a", metal: 0.38, rough: 0.25 },
      { t: "rbox", w: 0.32, h: 0.52, d: 0.38, rad: 0.05, bevel: 0.03, pos: [0.82, -0.72, 0.06], color: "#4c3a8a", metal: 0.38, rough: 0.25 },
      { t: "rbox", w: 0.28, h: 0.9, d: 0.36, rad: 0.05, bevel: 0.03, pos: [-1.02, -0.52, -0.18], color: "#2f3a66", metal: 0.38, rough: 0.25 },
      // окна соседей
      { t: "row", count: 3, dy: 0.2, parts: [
        { t: "rbox", w: 0.1, h: 0.1, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.86, -0.76, 0.31], color: "#7dd3fc", emit: 0.9, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.1, h: 0.1, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.7, -0.76, 0.31], color: "#a5f3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
      ] },
      { t: "row", count: 2, dy: 0.2, parts: [
        { t: "rbox", w: 0.09, h: 0.09, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.82, -0.78, 0.27], color: "#c4b5fd", emit: 1.0, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.09, h: 0.09, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.82, -0.62, 0.27], color: "#c4b5fd", emit: 0.9, metal: 0.3, rough: 0.1 },
      ] },
      // башня
      { t: "rbox", w: 0.68, h: 0.96, d: 0.68, rad: 0.07, bevel: 0.04, pos: [0, -0.42, 0], color: "#3b4a7a", metal: 0.45, rough: 0.2, clear: 0.9 },
      { t: "rbox", w: 0.58, h: 0.88, d: 0.58, rad: 0.07, bevel: 0.04, pos: [0, 0.42, 0], color: "#44568c", metal: 0.45, rough: 0.18, clear: 0.9 },
      { t: "rbox", w: 0.46, h: 0.62, d: 0.46, rad: 0.07, bevel: 0.04, pos: [0, 1.14, 0], color: "#4c6099", metal: 0.45, rough: 0.16, clear: 0.9 },
      // золотые пояса
      { t: "rbox", w: 0.74, h: 0.07, d: 0.74, rad: 0.04, bevel: 0.025, pos: [0, 0.06, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.62, h: 0.07, d: 0.62, rad: 0.04, bevel: 0.025, pos: [0, 0.86, 0], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.5, h: 0.06, d: 0.5, rad: 0.03, bevel: 0.02, pos: [0, 1.46, 0], color: "#f5c542", ...GOLD },
      // окна: фронт
      { t: "row", count: 2, dy: 0.2, parts: [
        { t: "rbox", w: 0.12, h: 0.11, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.19, -0.38, 0.4], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.12, h: 0.11, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0, -0.38, 0.4], color: "#a5f3fc", emit: 1.15, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.12, h: 0.11, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.19, -0.38, 0.4], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
      ] },
      { t: "row", count: 4, dy: 0.18, parts: [
        { t: "rbox", w: 0.1, h: 0.1, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.15, 0.14, 0.35], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.1, h: 0.1, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0, 0.14, 0.35], color: "#a5f3fc", emit: 1.15, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.1, h: 0.1, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.15, 0.14, 0.35], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
      ] },
      { t: "row", count: 2, dy: 0.17, parts: [
        { t: "rbox", w: 0.09, h: 0.09, d: 0.03, rad: 0.02, bevel: 0.01, pos: [-0.1, 1.0, 0.29], color: "#a5f3fc", emit: 1.15, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.09, h: 0.09, d: 0.03, rad: 0.02, bevel: 0.01, pos: [0.1, 1.0, 0.29], color: "#7dd3fc", emit: 1.0, metal: 0.3, rough: 0.1 },
      ] },
      // окна: бок
      { t: "row", count: 2, dy: 0.2, parts: [
        { t: "rbox", w: 0.03, h: 0.11, d: 0.12, rad: 0.02, bevel: 0.01, pos: [0.4, -0.38, -0.1], color: "#7dd3fc", emit: 0.95, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.03, h: 0.11, d: 0.12, rad: 0.02, bevel: 0.01, pos: [0.4, -0.38, 0.12], color: "#a5f3fc", emit: 1.1, metal: 0.3, rough: 0.1 },
      ] },
      { t: "row", count: 4, dy: 0.18, parts: [
        { t: "rbox", w: 0.03, h: 0.1, d: 0.1, rad: 0.02, bevel: 0.01, pos: [0.35, 0.14, -0.08], color: "#7dd3fc", emit: 0.95, metal: 0.3, rough: 0.1 },
        { t: "rbox", w: 0.03, h: 0.1, d: 0.1, rad: 0.02, bevel: 0.01, pos: [0.35, 0.14, 0.1], color: "#a5f3fc", emit: 1.1, metal: 0.3, rough: 0.1 },
      ] },
      // вход и ступени
      { t: "rbox", w: 0.3, h: 0.36, d: 0.06, rad: 0.14, bevel: 0.025, pos: [0, -0.68, 0.42], color: "#ffe07a", emit: 0.85, metal: 0.3, rough: 0.15 },
      { t: "rbox", w: 0.38, h: 0.08, d: 0.08, rad: 0.03, bevel: 0.015, pos: [0, -0.47, 0.43], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.54, h: 0.08, d: 0.28, rad: 0.03, bevel: 0.015, pos: [0, -0.88, 0.5], color: "#b7c2d6", metal: 0.25, rough: 0.4 },
      { t: "rbox", w: 0.66, h: 0.08, d: 0.3, rad: 0.03, bevel: 0.015, pos: [0, -0.94, 0.58], color: "#cbd5e1", metal: 0.25, rough: 0.4 },
      // шпиль
      { t: "cyl", rt: 0.05, rb: 0.11, h: 0.5, pos: [0, 1.74, 0], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.085, pos: [0, 1.5, 0], color: "#ffe07a", ...GOLD, emit: 0.4 },
      { t: "star", R: 0.18, points: 5, depth: 0.055, bevel: 0.018, pos: [0, 1.96, 0], color: "#fff2b0", emit: 1.1, metal: 0.55, rough: 0.1 },
      { t: "sphere", r: 0.065, pos: [0, 2.2, 0], color: "#ff3d6e", emit: 1.9, metal: 0.2, rough: 0.06 },
      { t: "sphere", r: 0.055, pos: [0.35, 1.46, 0.12], color: "#ff3d6e", emit: 1.7, metal: 0.2, rough: 0.06, sym: true },
      // облака
      { t: "sphere", r: [0.3, 0.11, 0.18], pos: [0.62, 0.36, 0.32], color: "#e6efff", metal: 0.02, rough: 0.5, opacity: 0.82, emit: 0.12 },
      { t: "sphere", r: [0.22, 0.09, 0.14], pos: [0.84, 0.42, 0.28], color: "#f1f6ff", metal: 0.02, rough: 0.5, opacity: 0.78, emit: 0.12 },
      { t: "sphere", r: [0.28, 0.1, 0.16], pos: [-0.66, 0.1, 0.3], color: "#e6efff", metal: 0.02, rough: 0.5, opacity: 0.78, emit: 0.12 },
      { t: "sphere", r: [0.26, 0.1, 0.16], pos: [0.62, 1.06, -0.32], color: "#e6efff", metal: 0.02, rough: 0.5, opacity: 0.7, emit: 0.12 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 1.2, 0.32], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.86, 0.36, 0.06, "#fffbe0", 1.7], [-0.96, 0.92, 0.34, 0.055, "#e0f2ff", 1.6], [0.9, -0.62, 0.46, 0.05, "#fffbe0", 1.5], [-0.9, -0.58, 0.44, 0.045, "#e0f2ff", 1.4], [0.16, 2.34, 0.12, 0.045, "#fffbe0", 1.5], [-0.6, 1.6, 0.28, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  bridge: {
    yaw: -24,
    parts: [
      ...bridgeParts(),
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.64, 1.48, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 1.16, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 1.18, 0.36, 0.055, "#ffe9b0", 1.6], [0.88, -0.42, 0.48, 0.05, "#fffbe0", 1.5], [-0.88, -0.4, 0.48, 0.045, "#ffe9b0", 1.4], [0.06, 1.42, 0.22, 0.045, "#fffbe0", 1.5], [-0.56, 1.3, 0.28, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  pyramid: {
    yaw: -24,
    parts: [
      // песок
      { t: "sphere", r: [1.02, 0.2, 0.82], pos: [0, -0.7, 0], color: "#f0d28f", metal: 0.08, rough: 0.5 },
      { t: "sphere", r: [0.86, 0.17, 0.68], pos: [0, -0.62, 0.06], color: "#f7e0a8", metal: 0.06, rough: 0.5 },
      // малая пирамида
      { t: "cone", r: 0.52, h: 0.82, seg: 4, rot: [0, 45, 0], pos: [-0.72, -0.34, -0.34], flat: true, color: "#d9b46a", metal: 0.15, rough: 0.5, clear: 0.3 },
      { t: "cone", r: 0.14, h: 0.2, seg: 4, rot: [0, 45, 0], pos: [-0.72, 0.14, -0.34], flat: true, color: "#ffd23f", ...GOLD, emit: 0.5 },
      // главная пирамида
      { t: "cone", r: 1.08, h: 1.6, seg: 4, rot: [0, 45, 0], pos: [0.08, 0.05, 0.06], flat: true, color: "#e6c37a", metal: 0.16, rough: 0.48, clear: 0.35 },
      { t: "cone", r: 0.3, h: 0.38, seg: 4, rot: [0, 45, 0], pos: [0.08, 0.9, 0.06], flat: true, color: "#ffd23f", ...GOLD, emit: 0.7 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.08, 1.18, 0.06], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      // вход
      { t: "rbox", w: 0.26, h: 0.4, d: 0.1, rad: 0.12, bevel: 0.03, pos: [0.08, -0.42, 0.68], color: "#3a2a1e", metal: 0.15, rough: 0.5 },
      { t: "torus", R: 0.17, r: 0.045, arc: 180, pos: [0.08, -0.24, 0.74], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.075, pos: [0.08, -0.14, 0.76], color: "#ffe07a", emit: 1.6, metal: 0.2, rough: 0.1 },
      { t: "sphere", r: [0.3, 0.26, 0.08], pos: [0.08, -0.3, 0.72], color: "#ffd23f", opacity: 0.28, emit: 1.0, metal: 0, rough: 0.3 },
      // обелиски
      { t: "cyl", rt: 0.07, rb: 0.12, h: 0.62, pos: [-1.0, -0.32, 0.36], color: "#e6c37a", metal: 0.2, rough: 0.45 },
      { t: "cone", r: 0.1, h: 0.22, pos: [-1.0, 0.06, 0.36], color: "#ffd23f", ...GOLD, emit: 0.5 },
      { t: "cyl", rt: 0.06, rb: 0.1, h: 0.5, pos: [0.94, -0.38, 0.32], color: "#e6c37a", metal: 0.2, rough: 0.45 },
      { t: "cone", r: 0.08, h: 0.18, pos: [0.94, -0.06, 0.32], color: "#ffd23f", ...GOLD, emit: 0.5 },
      // пальма
      { t: "rod", from: [0.9, -0.52, -0.34], to: [0.84, -0.14, -0.36], r: 0.07, color: "#a9713f", metal: 0.05, rough: 0.55 },
      { t: "rod", from: [0.84, -0.14, -0.36], to: [0.78, 0.16, -0.38], r: 0.06, color: "#b9773f", metal: 0.05, rough: 0.55 },
      { t: "ring", count: 6, radius: 0.03, plane: "xz", pos: [0.78, 0.18, -0.38], parts: [
        { t: "petal", len: 0.58, wid: 0.23, depth: 0.055, rot: [0, 0, 60], color: "#2fbf6b", metal: 0.1, rough: 0.34, clear: 0.7 },
      ] },
      // солнце
      { t: "sphere", r: 0.26, pos: [-0.42, 0.92, -0.42], color: "#ffe07a", metal: 0.25, rough: 0.2, emit: 1.0 },
      { t: "sphere", r: 0.4, pos: [-0.42, 0.93, -0.46], color: "#ffe9b0", opacity: 0.2, emit: 1.2, metal: 0, rough: 0.3 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.92, 0.9, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.66, 0.36, 0.06, "#fffbe0", 1.7], [-0.96, 0.72, 0.34, 0.055, "#ffe9b0", 1.6], [0.8, -0.5, 0.5, 0.05, "#fffbe0", 1.5], [-0.8, -0.46, 0.48, 0.045, "#ffe9b0", 1.4], [0.14, 1.38, 0.16, 0.045, "#fffbe0", 1.5], [-0.56, 1.2, 0.24, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  lighthouse: {
    yaw: -22,
    parts: [
      // вода и скалы
      { t: "sphere", r: [0.98, 0.11, 0.62], pos: [0, -1.04, 0.1], color: "#38bdf8", metal: 0.2, rough: 0.2, clear: 0.85 },
      { t: "icosa", r: 0.44, detail: 1, pos: [0, -0.84, 0], flat: true, color: "#4b5563", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.3, detail: 1, pos: [0.5, -0.9, 0.22], flat: true, color: "#5b6478", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.32, detail: 1, pos: [-0.52, -0.88, 0.16], flat: true, color: "#5b6478", metal: 0.15, rough: 0.55 },
      { t: "sphere", r: [0.32, 0.08, 0.2], pos: [0.62, -1.0, 0.36], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      { t: "sphere", r: [0.28, 0.08, 0.18], pos: [-0.64, -1.0, 0.34], color: "#e0f7ff", metal: 0.1, rough: 0.25, opacity: 0.85, emit: 0.15 },
      // башня
      { t: "lathe", profile: [[0.06, -0.72], [0.56, -0.72], [0.54, -0.56], [0.44, -0.1], [0.36, 0.25], [0.3, 0.55], [0.36, 0.64]], seg: 36, pos: [0, 0, 0], color: "#fff6ea", metal: 0.15, rough: 0.28, clear: 0.8 },
      // красные полосы
      { t: "cyl", rt: 0.5, rb: 0.54, h: 0.22, pos: [0, -0.34, 0], color: "#e0245e", metal: 0.2, rough: 0.26, clear: 0.85 },
      { t: "cyl", rt: 0.385, rb: 0.41, h: 0.2, pos: [0, 0.14, 0], color: "#e0245e", metal: 0.2, rough: 0.26, clear: 0.85 },
      { t: "cyl", rt: 0.32, rb: 0.34, h: 0.15, pos: [0, 0.46, 0], color: "#e0245e", metal: 0.2, rough: 0.26, clear: 0.85 },
      // галерея
      { t: "cyl", rt: 0.46, rb: 0.36, h: 0.12, pos: [0, 0.68, 0], color: "#2b2f45", metal: 0.4, rough: 0.3 },
      { t: "torus", R: 0.46, r: 0.045, pos: [0, 0.74, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "ring", count: 8, radius: 0.44, plane: "xz", y: 0.78, parts: [
        { t: "rod", from: [0, 0, 0], to: [0, 0.2, 0], r: 0.022, color: "#f5c542", ...GOLD },
      ] },
      { t: "torus", R: 0.44, r: 0.028, pos: [0, 0.98, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // фонарная
      { t: "cyl", rt: 0.22, rb: 0.24, h: 0.4, pos: [0, 1.0, 0], color: "#ffe07a", metal: 0.25, rough: 0.1, clear: 1, emit: 1.25, opacity: 0.9 },
      { t: "ring", count: 6, radius: 0.245, plane: "xz", y: 1.0, parts: [
        { t: "rod", from: [0, -0.22, 0], to: [0, 0.22, 0], r: 0.028, color: "#f5c542", ...GOLD },
      ] },
      { t: "cyl", rt: 0.28, rb: 0.3, h: 0.08, pos: [0, 1.22, 0], color: "#f5c542", ...GOLD },
      { t: "cone", r: 0.34, h: 0.32, pos: [0, 1.42, 0], color: "#e0245e", metal: 0.3, rough: 0.24, clear: 0.85 },
      { t: "sphere", r: 0.07, pos: [0, 1.62, 0], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "rod", from: [0, 1.62, 0], to: [0, 1.88, 0], r: 0.022, color: "#f5c542", ...GOLD },
      { t: "star", R: 0.13, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [0, 1.96, 0], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      // лучи света
      { t: "cone", r: 0.24, h: 0.78, pos: [0.78, 1.0, 0], rot: [0, 0, -90], color: "#fff3b0", opacity: 0.22, emit: 1.2, metal: 0, rough: 0.2, clear: 0.1, double: true },
      { t: "cone", r: 0.24, h: 0.78, pos: [-0.78, 1.0, 0], rot: [0, 0, 90], color: "#fff3b0", opacity: 0.22, emit: 1.2, metal: 0, rough: 0.2, clear: 0.1, double: true },
      // дверь и окна
      { t: "rbox", w: 0.2, h: 0.32, d: 0.08, rad: 0.1, bevel: 0.025, pos: [0, -0.44, 0.56], color: "#3a2a1e", metal: 0.2, rough: 0.4 },
      { t: "torus", R: 0.13, r: 0.035, arc: 180, pos: [0, -0.3, 0.59], color: "#f5c542", ...GOLD },
      { t: "sphere", r: 0.05, pos: [0, -0.46, 0.62], color: "#ffe07a", emit: 1.4, metal: 0.2, rough: 0.1 },
      { t: "rbox", w: 0.11, h: 0.16, d: 0.04, rad: 0.04, bevel: 0.015, pos: [0, 0.08, 0.44], color: "#ffe07a", emit: 1.2, metal: 0.3, rough: 0.15 },
      { t: "rbox", w: 0.1, h: 0.14, d: 0.5, rad: 0.04, bevel: 0.015, pos: [0, -0.16, 0.5], color: "#ffe07a", emit: 1.0, metal: 0.3, rough: 0.15 },
      { t: "star", R: 0.15, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.68, 1.54, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.82, 0.36, 0.06, "#fffbe0", 1.7], [-0.84, 0.86, 0.36, 0.055, "#fff3b0", 1.6], [0.8, -0.68, 0.46, 0.05, "#e0f7ff", 1.5], [-0.82, -0.64, 0.44, 0.045, "#fffbe0", 1.4], [0.16, 2.12, 0.14, 0.045, "#fffbe0", 1.5], [-0.5, 1.28, 0.32, 0.04, "#fff3b0", 1.4]]),
    ],
  },

  carousel: {
    yaw: -22,
    parts: [
      // основание
      { t: "cyl", rt: 0.98, rb: 1.04, h: 0.14, pos: [0, -0.74, 0], color: "#9f1239", metal: 0.18, rough: 0.35 },
      { t: "torus", R: 1.02, r: 0.06, pos: [0, -0.68, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.94, rb: 0.98, h: 0.14, pos: [0, -0.56, 0], color: "#fff4e0", metal: 0.15, rough: 0.3, clear: 0.7 },
      { t: "torus", R: 0.95, r: 0.05, pos: [0, -0.48, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.56, rb: 0.62, h: 0.1, pos: [0, -0.44, 0], color: "#e0245e", metal: 0.2, rough: 0.32 },
      // центральная колонна
      { t: "cyl", rt: 0.12, rb: 0.15, h: 1.2, pos: [0, 0.06, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.15, r: 0.05, pos: [0, -0.28, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "torus", R: 0.14, r: 0.045, pos: [0, 0.36, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      // лошадки и столбики
      { t: "rod", from: [-0.34, -0.5, 0.58], to: [-0.34, 0.62, 0.58], r: 0.035, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.34, -0.5, 0.58], to: [0.34, 0.62, 0.58], r: 0.035, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.0, -0.5, -0.58], to: [0.0, 0.62, -0.58], r: 0.035, color: "#f5c542", ...GOLD },
      carouselHorse(-0.34, -0.1, 0.58, -34, "#fff4e0", "#e0245e"),
      carouselHorse(0.34, 0.1, 0.58, 34, "#eaf6ff", "#38bdf8"),
      carouselHorse(0.0, -0.06, -0.58, 170, "#fff4e0", "#10b981"),
      // навес
      { t: "cone", r: 1.06, h: 0.56, pos: [0, 0.9, 0], color: "#e0245e", metal: 0.28, rough: 0.22, clear: 0.9 },
      { t: "ring", count: 10, radius: 1.0, plane: "xz", y: 0.64, parts: [
        { t: "rod", from: [0, 0.02, 0.02], to: [0, 0.52, -0.98], r: 0.045, color: "#fff8ea", metal: 0.2, rough: 0.28, emit: 0.12 },
      ] },
      { t: "torus", R: 1.04, r: 0.065, pos: [0, 0.62, 0], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      // фестоны
      { t: "ring", count: 7, radius: 1.02, plane: "xz", y: 0.6, parts: [
        { t: "cone", r: 0.13, h: 0.26, pos: [0, -0.08, 0], rot: [180, 0, 0], color: "#e0245e", metal: 0.2, rough: 0.28, clear: 0.8 },
      ] },
      { t: "ring", count: 7, radius: 1.02, plane: "xz", start: 25.7, y: 0.6, parts: [
        { t: "cone", r: 0.13, h: 0.26, pos: [0, -0.08, 0], rot: [180, 0, 0], color: "#fff8ea", metal: 0.2, rough: 0.28, clear: 0.8 },
      ] },
      // лампочки
      { t: "ring", count: 14, radius: 1.02, plane: "xz", start: 12.8, y: 0.66, parts: [
        { t: "sphere", r: 0.05, pos: [0, 0.0, 0], color: "#fff6c8", emit: 1.5, metal: 0.2, rough: 0.1 },
      ] },
      // верхушка
      { t: "sphere", r: 0.13, pos: [0, 1.2, 0], color: "#f5c542", ...GOLD },
      { t: "rod", from: [0, 1.22, 0], to: [0, 1.64, 0], r: 0.03, color: "#f5c542", ...GOLD },
      { t: "star", R: 0.16, points: 5, depth: 0.05, bevel: 0.016, pos: [0, 1.44, 0.02], color: "#fff2b0", emit: 0.9, metal: 0.55, rough: 0.1 },
      { t: "rbox", w: 0.32, h: 0.2, d: 0.03, rad: 0.03, bevel: 0.012, pos: [0.17, 1.56, 0], color: "#e0245e", metal: 0.2, rough: 0.3 },
      { t: "star", R: 0.08, points: 5, depth: 0.025, bevel: 0.01, pos: [0.17, 1.56, 0.03], color: "#ffe07a", ...GOLD, emit: 0.55 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.82, 1.08, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.86, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 0.84, 0.36, 0.055, "#ffe9b0", 1.6], [0.9, -0.5, 0.46, 0.05, "#fffbe0", 1.5], [-0.88, -0.48, 0.44, 0.045, "#ffe9b0", 1.4], [0.16, 1.86, 0.14, 0.045, "#fffbe0", 1.5], [-0.6, 1.2, 0.3, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  stage: {
    yaw: -22,
    parts: [
      // сцена
      { t: "rbox", w: 1.9, h: 0.22, d: 1.02, rad: 0.06, bevel: 0.04, pos: [0, -0.62, 0.08], color: "#5b3a22", metal: 0.15, rough: 0.45 },
      { t: "rbox", w: 1.74, h: 0.06, d: 0.84, rad: 0.03, bevel: 0.02, pos: [0, -0.49, 0.14], color: "#c98a45", metal: 0.15, rough: 0.4 },
      { t: "rbox", w: 1.8, h: 0.04, d: 0.04, rad: 0.015, bevel: 0.008, pos: [-0.2, -0.46, 0.3], color: "#a9713f", metal: 0.1, rough: 0.45 },
      { t: "rbox", w: 1.8, h: 0.04, d: 0.04, rad: 0.015, bevel: 0.008, pos: [0.2, -0.46, 0.3], color: "#a9713f", metal: 0.1, rough: 0.45 },
      { t: "rbox", w: 1.92, h: 0.09, d: 0.08, rad: 0.04, bevel: 0.02, pos: [0, -0.42, 0.54], color: "#f5c542", ...GOLD },
      // задник
      { t: "rbox", w: 1.7, h: 1.15, d: 0.12, rad: 0.06, bevel: 0.04, pos: [0, 0.14, -0.36], color: "#2e1a47", metal: 0.25, rough: 0.35 },
      { t: "sphere", r: [0.62, 0.42, 0.08], pos: [0, 0.18, -0.27], color: "#4c1d95", opacity: 0.5, emit: 0.45, metal: 0, rough: 0.3 },
      // арка
      { t: "rbox", w: 0.18, h: 1.34, d: 0.2, rad: 0.06, bevel: 0.04, pos: [-0.86, 0.2, -0.22], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.18, h: 1.34, d: 0.2, rad: 0.06, bevel: 0.04, pos: [0.86, 0.2, -0.22], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.96, h: 0.26, d: 0.26, rad: 0.08, bevel: 0.05, pos: [0, 0.92, -0.22], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 1.7, h: 0.08, d: 0.28, rad: 0.04, bevel: 0.02, pos: [0, 0.77, -0.22], color: "#ffe07a", ...GOLD, emit: 0.25 },
      // лампочки
      { t: "row", count: 7, dx: 0.25, parts: [
        { t: "sphere", r: 0.07, pos: [-0.75, 0.94, 0.02], color: "#fff6c8", emit: 1.5, metal: 0.2, rough: 0.1 },
      ] },
      { t: "row", count: 5, dy: 0.2, parts: [
        { t: "sphere", r: 0.055, pos: [-0.86, 0.3, -0.08], color: "#fff6c8", emit: 1.5, metal: 0.2, rough: 0.1 },
      ] },
      { t: "row", count: 5, dy: 0.2, parts: [
        { t: "sphere", r: 0.055, pos: [0.86, 0.3, -0.08], color: "#fff6c8", emit: 1.5, metal: 0.2, rough: 0.1 },
      ] },
      // занавес
      { t: "rbox", w: 1.68, h: 0.24, d: 0.08, rad: 0.06, bevel: 0.03, pos: [0, 0.72, -0.1], color: "#b91c1c", metal: 0.08, rough: 0.55 },
      { t: "rbox", w: 1.68, h: 0.06, d: 0.09, rad: 0.03, bevel: 0.015, pos: [0, 0.59, -0.1], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.2, h: 1.06, d: 0.11, rad: 0.08, bevel: 0.03, pos: [0.68, 0.1, -0.06], color: "#b91c1c", metal: 0.08, rough: 0.55, sym: true },
      { t: "rbox", w: 0.17, h: 1.0, d: 0.1, rad: 0.07, bevel: 0.03, pos: [0.54, 0.08, -0.02], color: "#dc2626", metal: 0.08, rough: 0.55, sym: true },
      { t: "torus", R: 0.13, r: 0.045, arc: 220, pos: [0.62, -0.18, 0.04], rot: [0, 0, -30], color: "#f5c542", ...GOLD, sym: true },
      { t: "sphere", r: 0.06, pos: [0.62, -0.18, 0.1], color: "#ffe07a", ...GOLD, emit: 0.4, sym: true },
      // маски на стойках
      { t: "rod", from: [-0.32, -0.46, 0.2], to: [-0.32, -0.26, 0.2], r: 0.025, color: "#f5c542", ...GOLD },
      { t: "rod", from: [0.32, -0.46, 0.2], to: [0.32, -0.26, 0.2], r: 0.025, color: "#f5c542", ...GOLD },
      { t: "group", pos: [-0.32, 0.02, 0.22], rot: [0, -8, -10], parts: [
        { t: "sphere", r: [0.23, 0.27, 0.09], pos: [0, 0, 0], color: "#ffd23f", metal: 0.35, rough: 0.2, clear: 0.9, emit: 0.2 },
        { t: "torus", R: 0.05, r: 0.016, arc: 180, rot: [0, 0, 180], pos: [0.09, 0.08, 0.09], color: "#3a2a1e", metal: 0.1, rough: 0.4 },
        { t: "torus", R: 0.05, r: 0.016, arc: 180, rot: [0, 0, 180], pos: [-0.09, 0.08, 0.09], color: "#3a2a1e", metal: 0.1, rough: 0.4 },
        { t: "torus", R: 0.1, r: 0.022, arc: 140, rot: [0, 0, 200], pos: [0, -0.08, 0.1], color: "#3a2a1e", metal: 0.1, rough: 0.4 },
        { t: "sphere", r: 0.04, pos: [0.15, -0.04, 0.07], color: "#ff6b86", metal: 0, rough: 0.4, opacity: 0.8 },
        { t: "sphere", r: 0.04, pos: [-0.15, -0.04, 0.07], color: "#ff6b86", metal: 0, rough: 0.4, opacity: 0.8 },
      ] },
      { t: "group", pos: [0.32, 0.02, 0.22], rot: [0, 8, 10], parts: [
        { t: "sphere", r: [0.23, 0.27, 0.09], pos: [0, 0, 0], color: "#8b5cf6", metal: 0.35, rough: 0.2, clear: 0.9, emit: 0.2 },
        { t: "torus", R: 0.05, r: 0.016, arc: 180, rot: [0, 0, 0], pos: [0.09, 0.06, 0.09], color: "#2a1e3e", metal: 0.1, rough: 0.4 },
        { t: "torus", R: 0.05, r: 0.016, arc: 180, rot: [0, 0, 0], pos: [-0.09, 0.06, 0.09], color: "#2a1e3e", metal: 0.1, rough: 0.4 },
        { t: "torus", R: 0.1, r: 0.022, arc: 140, rot: [0, 0, 20], pos: [0, -0.12, 0.1], color: "#2a1e3e", metal: 0.1, rough: 0.4 },
        { t: "sphere", r: 0.04, pos: [0.15, -0.05, 0.07], color: "#c084fc", metal: 0, rough: 0.4, opacity: 0.8 },
        { t: "sphere", r: 0.04, pos: [-0.15, -0.05, 0.07], color: "#c084fc", metal: 0, rough: 0.4, opacity: 0.8 },
      ] },
      // прожекторы
      { t: "cone", r: 0.32, h: 1.0, pos: [0.38, 0.34, 0.22], rot: [14, 0, 148], color: "#fff2b0", opacity: 0.16, emit: 1.0, metal: 0, rough: 0.2, clear: 0.1, double: true, sym: true },
      // звезда и блёстки
      { t: "star", R: 0.17, points: 5, depth: 0.05, bevel: 0.016, pos: [0, 1.16, 0.06], color: "#fff2b0", emit: 0.9, metal: 0.55, rough: 0.1 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.78, 1.04, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.84, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 0.86, 0.36, 0.055, "#ffe9b0", 1.6], [0.9, -0.5, 0.46, 0.05, "#fffbe0", 1.5], [-0.88, -0.52, 0.44, 0.045, "#ffe9b0", 1.4], [0.16, 1.38, 0.16, 0.045, "#fffbe0", 1.5], [-0.62, 1.2, 0.3, 0.04, "#fff6c8", 1.4]]),
    ],
  },

  factory: {
    yaw: -22,
    parts: [
      // корпус
      { t: "rbox", w: 1.5, h: 0.78, d: 0.82, rad: 0.05, bevel: 0.04, pos: [0, -0.38, 0], color: "#b4532a", metal: 0.12, rough: 0.5, clear: 0.3 },
      { t: "rbox", w: 1.54, h: 0.1, d: 0.86, rad: 0.03, bevel: 0.02, pos: [0, -0.74, 0], color: "#8a3f2a", metal: 0.12, rough: 0.5 },
      { t: "rbox", w: 1.54, h: 0.08, d: 0.86, rad: 0.03, bevel: 0.02, pos: [0, 0.0, 0], color: "#f5c542", ...GOLD },
      // пилообразная крыша
      { t: "row", count: 3, dx: 0.48, parts: [
        { t: "extrude", pts: [[-0.24, 0], [0.24, 0], [0.24, 0.08], [-0.08, 0.36], [-0.24, 0.36]], depth: 0.82, bevel: 0.035, pos: [-0.48, 0.0, 0], color: "#64748b", metal: 0.5, rough: 0.26, clear: 0.7 },
        { t: "rbox", w: 0.12, h: 0.16, d: 0.84, rad: 0.03, bevel: 0.015, pos: [-0.61, 0.22, 0], color: "#7dd3fc", metal: 0.35, rough: 0.1, emit: 0.7 },
      ] },
      // трубы
      { t: "cyl", rt: 0.13, rb: 0.17, h: 1.0, pos: [-0.56, 0.42, -0.12], color: "#8a3f2a", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.16, rb: 0.2, h: 0.14, pos: [-0.56, 0.94, -0.12], color: "#4a3a3a", metal: 0.3, rough: 0.4 },
      { t: "torus", R: 0.16, r: 0.04, pos: [-0.56, 0.68, -0.12], rot: [90, 0, 0], color: "#f5c542", ...GOLD },
      { t: "cyl", rt: 0.11, rb: 0.14, h: 0.8, pos: [-0.26, 0.32, -0.2], color: "#9a4a30", metal: 0.15, rough: 0.5 },
      { t: "cyl", rt: 0.14, rb: 0.17, h: 0.12, pos: [-0.26, 0.74, -0.2], color: "#4a3a3a", metal: 0.3, rough: 0.4 },
      // дым
      { t: "sphere", r: [0.24, 0.2, 0.22], pos: [-0.56, 1.14, -0.12], color: "#d9d4e8", metal: 0.02, rough: 0.55, opacity: 0.84, emit: 0.12, clear: 0.2 },
      { t: "sphere", r: [0.21, 0.18, 0.19], pos: [-0.76, 1.36, -0.14], color: "#e6e1f2", metal: 0.02, rough: 0.55, opacity: 0.8, emit: 0.12, clear: 0.2 },
      { t: "sphere", r: [0.18, 0.15, 0.16], pos: [-0.5, 1.56, -0.1], color: "#f0ecfa", metal: 0.02, rough: 0.55, opacity: 0.74, emit: 0.12, clear: 0.2 },
      { t: "sphere", r: [0.16, 0.14, 0.15], pos: [-0.26, 0.94, -0.2], color: "#d9d4e8", metal: 0.02, rough: 0.55, opacity: 0.82, emit: 0.12, clear: 0.2 },
      { t: "sphere", r: [0.13, 0.12, 0.12], pos: [-0.08, 1.12, -0.2], color: "#e6e1f2", metal: 0.02, rough: 0.55, opacity: 0.76, emit: 0.12, clear: 0.2 },
      { t: "sphere", r: [0.13, 0.11, 0.12], pos: [-0.56, 1.74, -0.08], color: "#f6f3fc", metal: 0.02, rough: 0.55, opacity: 0.66, emit: 0.12, clear: 0.2 },
      // окна
      { t: "row", count: 3, dx: 0.32, parts: [
        { t: "rbox", w: 0.17, h: 0.22, d: 0.04, rad: 0.03, bevel: 0.015, pos: [-0.58, -0.34, 0.46], color: "#ffe07a", emit: 1.15, metal: 0.25, rough: 0.15 },
      ] },
      { t: "row", count: 3, dx: 0.32, parts: [
        { t: "rbox", w: 0.17, h: 0.2, d: 0.04, rad: 0.03, bevel: 0.015, pos: [-0.58, -0.08, 0.46], color: "#ffe07a", emit: 1.0, metal: 0.25, rough: 0.15 },
      ] },
      // ворота
      { t: "rbox", w: 0.36, h: 0.42, d: 0.06, rad: 0.12, bevel: 0.03, pos: [0.54, -0.56, 0.43], color: "#2e1b3a", metal: 0.3, rough: 0.35 },
      { t: "rbox", w: 0.44, h: 0.07, d: 0.06, rad: 0.03, bevel: 0.015, pos: [0.54, -0.3, 0.44], color: "#f5c542", ...GOLD },
      { t: "rbox", w: 0.05, h: 0.4, d: 0.06, rad: 0.02, bevel: 0.01, pos: [0.54, -0.56, 0.46], color: "#f5c542", ...GOLD },
      // шестерёнка-эмблема
      { t: "torus", R: 0.27, r: 0.075, pos: [0.46, 0.16, 0.46], color: "#f5c542", ...GOLD, emit: 0.3 },
      { t: "ring", count: 8, radius: 0.35, plane: "xy", z: 0.46, pos: [0.46, 0.16, 0], parts: [
        { t: "rbox", w: 0.11, h: 0.13, d: 0.08, rad: 0.025, bevel: 0.012, pos: [0, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.25 },
      ] },
      { t: "sphere", r: 0.13, pos: [0.46, 0.16, 0.48], color: "#24143c", metal: 0.3, rough: 0.3 },
      { t: "star", R: 0.11, points: 5, depth: 0.04, bevel: 0.014, pos: [0.46, 0.16, 0.55], color: "#ffe07a", ...GOLD, emit: 1.0 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.84, 1.02, 0.32], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.92, 0.76, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 0.84, 0.36, 0.055, "#ffe9b0", 1.6], [0.9, -0.56, 0.46, 0.05, "#fffbe0", 1.5], [-0.88, -0.54, 0.44, 0.045, "#ffe9b0", 1.4], [0.06, 1.94, 0.12, 0.045, "#fffbe0", 1.5], [-0.42, 1.76, 0.2, 0.04, "#ffe07a", 1.4]]),
    ],
  },

  dam: {
    yaw: -24,
    parts: [
      // вода внизу
      { t: "sphere", r: [1.08, 0.13, 0.6], pos: [0, -0.64, 0.2], color: "#38bdf8", metal: 0.2, rough: 0.2, clear: 0.85 },
      { t: "sphere", r: [0.9, 0.11, 0.48], pos: [0, -0.58, 0.22], color: "#0ea5e9", metal: 0.2, rough: 0.22 },
      // скалы
      { t: "icosa", r: 0.42, detail: 1, pos: [-0.86, -0.28, -0.02], flat: true, color: "#5b6478", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.34, detail: 1, pos: [-0.94, 0.12, -0.08], flat: true, color: "#6b7488", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.42, detail: 1, pos: [0.86, -0.28, -0.02], flat: true, color: "#5b6478", metal: 0.15, rough: 0.55 },
      { t: "icosa", r: 0.34, detail: 1, pos: [0.94, 0.12, -0.08], flat: true, color: "#6b7488", metal: 0.15, rough: 0.55 },
      // водохранилище
      { t: "sphere", r: [0.8, 0.11, 0.54], pos: [0, 0.48, -0.28], color: "#38bdf8", metal: 0.25, rough: 0.15, emit: 0.12 },
      // плотина
      { t: "rbox", w: 0.82, h: 0.9, d: 0.34, rad: 0.06, bevel: 0.04, pos: [0, -0.08, 0.04], color: "#d6dce8", metal: 0.22, rough: 0.42 },
      { t: "rbox", w: 0.62, h: 0.86, d: 0.34, rad: 0.06, bevel: 0.04, pos: [0.66, -0.08, -0.08], rot: [0, 16, 0], color: "#cbd5e1", metal: 0.22, rough: 0.42 },
      { t: "rbox", w: 0.62, h: 0.86, d: 0.34, rad: 0.06, bevel: 0.04, pos: [-0.66, -0.08, -0.08], rot: [0, -16, 0], color: "#cbd5e1", metal: 0.22, rough: 0.42 },
      { t: "rbox", w: 1.86, h: 0.14, d: 0.46, rad: 0.05, bevel: 0.03, pos: [0, 0.38, -0.02], color: "#9aa5bb", metal: 0.3, rough: 0.35 },
      { t: "rbox", w: 1.9, h: 0.055, d: 0.12, rad: 0.02, bevel: 0.01, pos: [0, 0.46, 0.16], color: "#f5c542", ...GOLD },
      // перила
      { t: "row", count: 8, dx: 0.24, parts: [
        { t: "rbox", w: 0.04, h: 0.16, d: 0.04, rad: 0.015, bevel: 0.008, pos: [-0.84, 0.52, 0.16], color: "#f5c542", ...GOLD },
      ] },
      { t: "rbox", w: 1.86, h: 0.04, d: 0.04, rad: 0.02, bevel: 0.01, pos: [0, 0.59, 0.16], color: "#ffe07a", ...GOLD },
      // водосбросы
      { t: "rbox", w: 0.2, h: 0.64, d: 0.1, rad: 0.06, bevel: 0.025, pos: [-0.28, -0.06, 0.2], color: "#7dd3fc", metal: 0.25, rough: 0.12, clear: 1, emit: 0.85 },
      { t: "rbox", w: 0.08, h: 0.58, d: 0.06, rad: 0.03, bevel: 0.015, pos: [-0.28, -0.06, 0.26], color: "#ffffff", emit: 1.4, metal: 0, rough: 0.1 },
      { t: "rbox", w: 0.2, h: 0.64, d: 0.1, rad: 0.06, bevel: 0.025, pos: [0, -0.06, 0.2], color: "#7dd3fc", metal: 0.25, rough: 0.12, clear: 1, emit: 0.85 },
      { t: "rbox", w: 0.08, h: 0.58, d: 0.06, rad: 0.03, bevel: 0.015, pos: [0, -0.06, 0.26], color: "#ffffff", emit: 1.4, metal: 0, rough: 0.1 },
      { t: "rbox", w: 0.2, h: 0.64, d: 0.1, rad: 0.06, bevel: 0.025, pos: [0.28, -0.06, 0.2], color: "#7dd3fc", metal: 0.25, rough: 0.12, clear: 1, emit: 0.85 },
      { t: "rbox", w: 0.08, h: 0.58, d: 0.06, rad: 0.03, bevel: 0.015, pos: [0.28, -0.06, 0.26], color: "#ffffff", emit: 1.4, metal: 0, rough: 0.1 },
      // пена
      { t: "sphere", r: [0.2, 0.09, 0.13], pos: [-0.28, -0.42, 0.34], color: "#f1f6ff", metal: 0.05, rough: 0.3, opacity: 0.9, emit: 0.25 },
      { t: "sphere", r: [0.2, 0.09, 0.13], pos: [0, -0.42, 0.34], color: "#f1f6ff", metal: 0.05, rough: 0.3, opacity: 0.9, emit: 0.25 },
      { t: "sphere", r: [0.2, 0.09, 0.13], pos: [0.28, -0.42, 0.34], color: "#f1f6ff", metal: 0.05, rough: 0.3, opacity: 0.9, emit: 0.25 },
      { t: "sphere", r: [0.26, 0.1, 0.16], pos: [0.56, -0.46, 0.4], color: "#e0f7ff", metal: 0.05, rough: 0.3, opacity: 0.85, emit: 0.2 },
      { t: "sphere", r: [0.24, 0.09, 0.14], pos: [-0.58, -0.46, 0.38], color: "#e0f7ff", metal: 0.05, rough: 0.3, opacity: 0.85, emit: 0.2 },
      // домик на гребне
      { t: "rbox", w: 0.42, h: 0.34, d: 0.36, rad: 0.06, bevel: 0.03, pos: [0.46, 0.62, -0.04], color: "#f5ead3", metal: 0.15, rough: 0.4 },
      { t: "cone", r: 0.33, h: 0.3, pos: [0.46, 0.94, -0.04], color: "#e0245e", metal: 0.25, rough: 0.25, clear: 0.85 },
      { t: "rbox", w: 0.14, h: 0.14, d: 0.04, rad: 0.03, bevel: 0.015, pos: [0.46, 0.62, 0.18], color: "#ffe07a", emit: 1.1, metal: 0.3, rough: 0.15 },
      { t: "sphere", r: 0.07, pos: [0.46, 1.14, -0.04], color: "#ffe07a", ...GOLD, emit: 0.4 },
      // эмблема
      { t: "star", R: 0.2, points: 5, depth: 0.07, bevel: 0.025, pos: [0, -0.14, 0.24], color: "#ffe07a", ...GOLD, emit: 0.45 },
      // деревья
      { t: "cone", r: 0.16, h: 0.4, pos: [-0.84, 0.56, 0.1], color: "#1f9d5a", metal: 0.1, rough: 0.42 },
      { t: "cone", r: 0.13, h: 0.32, pos: [-0.84, 0.76, 0.1], color: "#2fbf6b", metal: 0.1, rough: 0.42 },
      { t: "cone", r: 0.14, h: 0.36, pos: [0.9, 0.46, -0.1], color: "#1f9d5a", metal: 0.1, rough: 0.42 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.84, 1.14, 0.32], color: "#fffbe0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.82, 0.36, 0.06, "#fffbe0", 1.7], [-0.94, 0.88, 0.36, 0.055, "#e0f2ff", 1.6], [0.86, -0.62, 0.46, 0.05, "#fffbe0", 1.5], [-0.84, -0.6, 0.44, 0.045, "#e0f2ff", 1.4], [0.12, 1.3, 0.16, 0.045, "#fffbe0", 1.5], [-0.56, 1.14, 0.3, 0.04, "#fffbe0", 1.4]]),
    ],
  },

  /* ================= HEIRLOOM (171–180) ================= */

  planet: {
    yaw: -22,
    parts: [
      // планета и полосы
      { t: "sphere", r: 0.66, pos: [0, 0, 0], color: "#f59e0b", metal: 0.25, rough: 0.22, clear: 0.8, emit: 0.25 },
      { t: "torus", R: 0.61, r: 0.055, pos: [0, 0.24, 0], rot: [90, 0, 0], color: "#fb923c", metal: 0.25, rough: 0.24, emit: 0.25 },
      { t: "torus", R: 0.66, r: 0.055, pos: [0, -0.02, 0], rot: [90, 0, 0], color: "#f472b6", metal: 0.25, rough: 0.24, emit: 0.25 },
      { t: "torus", R: 0.49, r: 0.05, pos: [0, 0.44, 0], rot: [90, 0, 0], color: "#fde68a", metal: 0.25, rough: 0.24, emit: 0.3 },
      { t: "torus", R: 0.59, r: 0.05, pos: [0, -0.3, 0], rot: [90, 0, 0], color: "#c084fc", metal: 0.25, rough: 0.24, emit: 0.25 },
      // кольца
      { t: "torus", R: 0.92, r: 0.05, rot: [72, 0, 14], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "torus", R: 1.06, r: 0.06, rot: [72, 0, 14], color: "#a78bfa", metal: 0.35, rough: 0.18, emit: 0.45 },
      { t: "torus", R: 1.18, r: 0.035, rot: [72, 0, 14], color: "#7dd3fc", metal: 0.35, rough: 0.18, emit: 0.5 },
      { t: "torus", R: 1.28, r: 0.022, rot: [72, 0, 14], color: "#f0abfc", emit: 0.6, metal: 0.2, rough: 0.2 },
      // луны
      { t: "sphere", r: 0.13, pos: [0.92, 0.52, 0.42], color: "#e0f7ff", metal: 0.3, rough: 0.12, emit: 0.35 },
      { t: "sphere", r: 0.09, pos: [1.08, 0.44, 0.46], color: "#fbcfe8", metal: 0.3, rough: 0.14, emit: 0.3 },
      { t: "sphere", r: 0.08, pos: [-0.86, -0.62, 0.5], color: "#fff2b0", metal: 0.3, rough: 0.12, emit: 0.4 },
      // блик
      { t: "sphere", r: 0.09, pos: [0.3, 0.42, 0.46], color: "#ffffff", emit: 1.3, metal: 0, rough: 0.04 },
      { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.86, 0.94, 0.32], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.56, 0.38, 0.065, "#fffbe0", 1.8], [-0.98, 0.6, 0.36, 0.06, "#e0f7ff", 1.7], [0.94, -0.52, 0.42, 0.055, "#fffbe0", 1.7], [-0.96, -0.5, 0.4, 0.05, "#ffe9b0", 1.6], [0.16, 1.24, 0.18, 0.05, "#fffbe0", 1.7], [-0.52, 1.08, 0.26, 0.045, "#c4b5fd", 1.6], [0.06, -1.04, 0.36, 0.05, "#e0f7ff", 1.6]]),
    ],
  },

  galaxy: {
    yaw: -22,
    parts: [
      // тёмный диск-подложка
      { t: "sphere", r: [1.12, 0.14, 1.02], pos: [0, 0, -0.06], color: "#241a5e", metal: 0.15, rough: 0.35, opacity: 0.72, emit: 0.12, clear: 0.3 },
      { t: "sphere", r: [0.82, 0.1, 0.76], pos: [0, 0, -0.02], color: "#3b2a8a", metal: 0.15, rough: 0.35, opacity: 0.6, emit: 0.2, clear: 0.3 },
      // ядро
      { t: "sphere", r: 0.4, pos: [0, 0, 0.02], color: "#ffe7a3", metal: 0.25, rough: 0.16, emit: 0.9 },
      { t: "sphere", r: 0.24, pos: [0, 0, 0.08], color: "#ffffff", emit: 1.4, metal: 0.1, rough: 0.08 },
      { t: "sphere", r: 0.58, pos: [0, 0, 0], color: "#f59e0b", opacity: 0.38, emit: 0.6, metal: 0, rough: 0.25, clear: 0.2 },
      // спиральные рукава: 3 × 3
      ...[0, 120, 240].flatMap((st) => [
        { t: "ring", count: 7, radius: 0.56, plane: "xz", start: st, arc: 62, parts: [
          { t: "sphere", r: 0.09, pos: [0, 0.02, 0], color: "#ffe07a", metal: 0.25, rough: 0.2, emit: 0.8 },
        ] },
        { t: "ring", count: 6, radius: 0.76, plane: "xz", start: st + 46, arc: 52, parts: [
          { t: "sphere", r: 0.075, pos: [0, 0, 0], color: "#c084fc", metal: 0.25, rough: 0.2, emit: 0.75 },
        ] },
        { t: "ring", count: 5, radius: 0.94, plane: "xz", start: st + 72, arc: 42, parts: [
          { t: "sphere", r: 0.06, pos: [0, 0, 0], color: "#7dd3fc", metal: 0.25, rough: 0.2, emit: 0.75 },
        ] },
      ]),
      // дуги рукавов
      { t: "torus", R: 0.68, r: 0.045, arc: 300, rot: [72, 0, 12], color: "#8b5cf6", metal: 0.35, rough: 0.2, opacity: 0.85, emit: 0.6 },
      { t: "torus", R: 0.88, r: 0.04, arc: 275, rot: [68, 0, 62], color: "#ec4899", metal: 0.35, rough: 0.2, opacity: 0.85, emit: 0.6 },
      { t: "torus", R: 1.06, r: 0.032, arc: 245, rot: [64, 0, -44], color: "#38bdf8", metal: 0.35, rough: 0.2, opacity: 0.8, emit: 0.7 },
      // звёзды
      ...stars([[0.84, 0.46, 0.36, 0.11, "#fff6c8", 1.7], [-0.8, 0.52, 0.38, 0.095, "#ffe07a", 1.6], [0.1, 0.6, 0.42, 0.1, "#e0f7ff", 1.7], [-0.38, -0.74, 0.42, 0.09, "#f0abfc", 1.6], [0.58, -0.6, 0.44, 0.08, "#fffbe0", 1.6], [-0.96, -0.24, 0.34, 0.075, "#bae6fd", 1.6], [0.9, 0.02, 0.36, 0.07, "#fbcfe8", 1.6], [-0.62, 0.26, 0.4, 0.065, "#fffbe0", 1.5], [0.32, 0.14, 0.5, 0.08, "#ffffff", 1.7], [-0.12, 0.26, 0.5, 0.055, "#fff6c8", 1.6], [-0.7, -0.5, 0.42, 0.07, "#a78bfa", 1.6], [0.46, 0.62, 0.4, 0.06, "#f0abfc", 1.5]]),
      { t: "star", R: 0.22, points: 4, inner: 0.28, depth: 0.04, bevel: 0.012, pos: [0.74, 0.86, 0.34], color: "#fffbe0", emit: 1.9, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.17, points: 4, inner: 0.28, depth: 0.04, bevel: 0.012, pos: [-0.8, -0.64, 0.32], color: "#e9d5ff", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.98, 0.72, 0.36, 0.055, "#fffbe0", 1.7], [-0.98, 0.86, 0.34, 0.05, "#e0f7ff", 1.6], [0.86, -0.76, 0.44, 0.045, "#fbcfe8", 1.6], [-0.86, -0.8, 0.42, 0.045, "#fffbe0", 1.5], [0.2, 1.16, 0.18, 0.045, "#fffbe0", 1.6], [-0.36, 1.04, 0.26, 0.04, "#c4b5fd", 1.5]]),
    ],
  },

  comet: {
    yaw: -22,
    parts: [
      // хвост
      { t: "petal", len: 1.85, wid: 0.44, depth: 0.08, pos: [0.46, 0.18, -0.06], rot: [0, 0, 114], color: "#6d28d9", metal: 0.28, rough: 0.2, opacity: 0.72, emit: 0.35, clear: 0.5 },
      { t: "petal", len: 1.7, wid: 0.36, depth: 0.08, pos: [0.46, 0.2, 0.0], rot: [0, 0, 108], color: "#2563eb", metal: 0.3, rough: 0.18, opacity: 0.78, emit: 0.4, clear: 0.5 },
      { t: "petal", len: 1.5, wid: 0.32, depth: 0.08, pos: [0.46, 0.2, 0.06], rot: [0, 0, 102], color: "#0ea5e9", metal: 0.32, rough: 0.16, opacity: 0.82, emit: 0.45, clear: 0.5 },
      { t: "petal", len: 1.3, wid: 0.28, depth: 0.08, pos: [0.48, 0.22, 0.12], rot: [0, 0, 98], color: "#7dd3fc", metal: 0.32, rough: 0.14, opacity: 0.85, emit: 0.5, clear: 0.5 },
      { t: "petal", len: 1.08, wid: 0.24, depth: 0.07, pos: [0.48, 0.22, 0.16], rot: [0, 0, 94], color: "#e0f7ff", metal: 0.25, rough: 0.12, opacity: 0.9, emit: 0.6, clear: 0.5 },
      { t: "petal", len: 1.2, wid: 0.3, depth: 0.08, pos: [0.46, 0.14, 0.04], rot: [0, 0, 122], color: "#db2777", metal: 0.28, rough: 0.2, opacity: 0.68, emit: 0.38, clear: 0.5 },
      { t: "petal", len: 0.95, wid: 0.24, depth: 0.07, pos: [0.46, 0.16, 0.1], rot: [0, 0, 132], color: "#f472b6", metal: 0.28, rough: 0.2, opacity: 0.62, emit: 0.38, clear: 0.5 },
      // ядро
      { t: "sphere", r: 0.36, pos: [0.66, 0.24, 0.14], color: "#38bdf8", metal: 0.4, rough: 0.06, clear: 1, emit: 0.55 },
      { t: "sphere", r: 0.24, pos: [0.7, 0.26, 0.2], color: "#e0f7ff", emit: 1.0, metal: 0.1, rough: 0.05 },
      { t: "sphere", r: 0.11, pos: [0.74, 0.28, 0.26], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.05 },
      { t: "sphere", r: 0.46, pos: [0.66, 0.24, 0.14], color: "#38bdf8", opacity: 0.28, emit: 0.6, metal: 0, rough: 0.2, clear: 0.2 },
      // ледяные осколки
      { t: "crystal", r: 0.11, tall: 1.6, pos: [0.88, 0.46, 0.2], rot: [0, 0, -24], flat: true, color: "#bae6fd", emit: 0.8, metal: 0.35, rough: 0.06 },
      { t: "crystal", r: 0.09, tall: 1.5, pos: [0.42, 0.04, 0.22], rot: [0, 0, 40], flat: true, color: "#a78bfa", emit: 0.75, metal: 0.35, rough: 0.06 },
      { t: "crystal", r: 0.07, tall: 1.4, pos: [0.98, 0.14, 0.24], rot: [0, 0, -44], flat: true, color: "#e0f7ff", emit: 0.8, metal: 0.35, rough: 0.06 },
      { t: "icosa", r: 0.14, detail: 0, pos: [0.52, 0.54, 0.22], flat: true, color: "#bae6fd", metal: 0.35, rough: 0.2, emit: 0.35 },
      { t: "icosa", r: 0.11, detail: 0, pos: [0.96, 0.02, 0.24], flat: true, color: "#a5b4fc", metal: 0.35, rough: 0.2, emit: 0.35 },
      // пыль вдоль хвоста
      ...stars([[-0.06, 0.02, 0.3, 0.07, "#e0f7ff", 1.5], [-0.34, -0.04, 0.26, 0.06, "#a78bfa", 1.4], [-0.62, -0.1, 0.22, 0.05, "#f472b6", 1.4], [-0.9, -0.14, 0.18, 0.045, "#38bdf8", 1.4], [-1.16, -0.16, 0.14, 0.04, "#fff6c8", 1.4], [0.42, -0.12, 0.34, 0.05, "#fffbe0", 1.5], [0.34, 0.58, 0.28, 0.045, "#e0f7ff", 1.4], [0.82, 0.66, 0.28, 0.055, "#fffbe0", 1.5], [1.1, 0.46, 0.26, 0.045, "#e0f7ff", 1.4]]),
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [1.0, 0.68, 0.32], color: "#e0f7ff", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.9, 0.32, 0.065, "#fffbe0", 1.7], [-0.4, 0.74, 0.3, 0.055, "#e0f2ff", 1.6], [0.52, -0.6, 0.38, 0.055, "#a78bfa", 1.5], [-0.72, -0.6, 0.34, 0.045, "#fffbe0", 1.4], [0.16, 1.14, 0.2, 0.045, "#fffbe0", 1.5]]),
    ],
  },

  nebula: {
    yaw: -22,
    parts: [
      // тёмная подложка
      { t: "sphere", r: [0.86, 0.7, 0.42], pos: [-0.1, 0.06, -0.26], color: "#1e1145", metal: 0.05, rough: 0.6, opacity: 0.55, emit: 0.08, clear: 0.2 },
      { t: "sphere", r: [0.62, 0.52, 0.36], pos: [-0.46, 0.16, -0.2], color: "#1b0f3d", metal: 0.05, rough: 0.6, opacity: 0.5, emit: 0.06, clear: 0.2 },
      { t: "sphere", r: [0.6, 0.48, 0.34], pos: [0.42, 0.2, -0.22], color: "#22124a", metal: 0.05, rough: 0.6, opacity: 0.5, emit: 0.06, clear: 0.2 },
      // цветные облака
      { t: "sphere", r: [0.64, 0.54, 0.46], pos: [-0.3, 0.14, 0.0], color: "#6d28d9", metal: 0.05, rough: 0.55, opacity: 0.62, emit: 0.35, clear: 0.2 },
      { t: "sphere", r: [0.58, 0.48, 0.42], pos: [0.36, 0.28, 0.02], color: "#be185d", metal: 0.05, rough: 0.55, opacity: 0.6, emit: 0.35, clear: 0.2 },
      { t: "sphere", r: [0.54, 0.42, 0.4], pos: [0.12, -0.34, 0.1], color: "#0e7490", metal: 0.05, rough: 0.55, opacity: 0.62, emit: 0.38, clear: 0.2 },
      { t: "sphere", r: [0.48, 0.4, 0.38], pos: [-0.52, -0.28, 0.06], color: "#3730a3", metal: 0.05, rough: 0.55, opacity: 0.66, emit: 0.32, clear: 0.2 },
      { t: "sphere", r: [0.44, 0.38, 0.34], pos: [0.6, -0.14, 0.08], color: "#db2777", metal: 0.05, rough: 0.55, opacity: 0.52, emit: 0.35, clear: 0.2 },
      { t: "sphere", r: [0.4, 0.38, 0.34], pos: [-0.06, 0.52, 0.02], color: "#0284c7", metal: 0.05, rough: 0.55, opacity: 0.52, emit: 0.35, clear: 0.2 },
      { t: "sphere", r: [0.36, 0.32, 0.3], pos: [0.08, 0.04, 0.28], color: "#f472b6", metal: 0.05, rough: 0.5, opacity: 0.55, emit: 0.45, clear: 0.2 },
      // ядро
      { t: "sphere", r: 0.26, pos: [0.06, 0.12, 0.3], color: "#ffe7a3", emit: 1.1, metal: 0.15, rough: 0.16 },
      { t: "sphere", r: 0.42, pos: [0.06, 0.1, 0.24], color: "#f472b6", opacity: 0.42, emit: 0.7, metal: 0, rough: 0.2, clear: 0.2 },
      // завихрения
      { t: "torus", R: 0.8, r: 0.045, arc: 280, rot: [72, 0, 14], pos: [0, 0.06, 0], color: "#a855f7", metal: 0.25, rough: 0.25, opacity: 0.8, emit: 0.6 },
      { t: "torus", R: 0.96, r: 0.035, arc: 240, rot: [62, 0, -22], pos: [0, 0.06, 0], color: "#38bdf8", metal: 0.25, rough: 0.25, opacity: 0.75, emit: 0.6 },
      { t: "torus", R: 0.64, r: 0.03, arc: 260, rot: [78, 0, 30], pos: [0, 0.06, 0], color: "#f472b6", metal: 0.25, rough: 0.25, opacity: 0.8, emit: 0.7 },
      // звёзды
      { t: "star", R: 0.24, points: 4, inner: 0.28, depth: 0.05, bevel: 0.015, pos: [0.06, 0.16, 0.54], color: "#fff6d6", emit: 1.8, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.74, 0.54, 0.34], color: "#bae6fd", emit: 1.8, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.74, 0.44, 0.32], color: "#f0abfc", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.14, 0.38, 0.07, "#fffbe0", 1.8], [-0.86, -0.1, 0.36, 0.065, "#e0f2ff", 1.7], [0.6, -0.62, 0.38, 0.06, "#fbcfe8", 1.7], [-0.6, -0.56, 0.38, 0.055, "#c4b5fd", 1.6], [0.34, 0.8, 0.28, 0.055, "#e0f7ff", 1.6], [-0.38, 0.84, 0.26, 0.05, "#f0abfc", 1.6], [0.96, -0.36, 0.3, 0.05, "#fffbe0", 1.6], [-0.94, 0.18, 0.3, 0.05, "#fffbe0", 1.6], [0.14, -0.84, 0.32, 0.05, "#e0f2ff", 1.6], [-0.16, 1.02, 0.16, 0.045, "#fffbe0", 1.5], [0.5, 0.1, 0.5, 0.05, "#fffbe0", 1.7], [-0.36, 0.2, 0.48, 0.045, "#fbcfe8", 1.6]]),
    ],
  },

  constellation: {
    yaw: -22,
    parts: [
      { t: "cyl", rt: 1.0, rb: 1.0, h: 0.06, pos: [0, 0, -0.16], rot: [90, 0, 0], color: "#141235", metal: 0.25, rough: 0.28, opacity: 0.68, clear: 0.3, emit: 0.1 },
      { t: "torus", R: 1.0, r: 0.05, pos: [0, 0, -0.14], color: "#e8a51c", ...GOLD, emit: 0.3 },
      { t: "torus", R: 0.9, r: 0.025, pos: [0, 0, -0.14], color: "#ffd24a", ...GOLD, emit: 0.35 },
      { t: "ring", count: 24, radius: 0.94, plane: "xy", z: -0.12, parts: [
        { t: "rbox", w: 0.025, h: 0.1, d: 0.03, rad: 0.01, bevel: 0.006, color: "#ffd24a", ...GOLD, emit: 0.35 },
      ] },
      { t: "ring", count: 12, radius: 0.99, plane: "xy", z: -0.12, start: 15, parts: [
        { t: "sphere", r: 0.05, pos: [0, 0, 0], color: "#ffe07a", emit: 1.3, metal: 0.35, rough: 0.08 },
      ] },
      // созвездие-корона: звёзды
      { t: "sphere", r: 0.17, pos: [-0.62, -0.28, 0.22], color: "#ffe07a", emit: 1.5, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.13, pos: [-0.56, 0.28, 0.22], color: "#ffe07a", emit: 1.4, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.11, pos: [-0.28, 0.06, 0.22], color: "#7dd3fc", emit: 1.4, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.2, pos: [0, 0.64, 0.24], color: "#fff2b0", emit: 1.6, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.11, pos: [0.28, 0.06, 0.22], color: "#7dd3fc", emit: 1.4, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.13, pos: [0.56, 0.28, 0.22], color: "#ffe07a", emit: 1.4, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.17, pos: [0.62, -0.28, 0.22], color: "#ffe07a", emit: 1.5, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.1, pos: [-0.2, -0.36, 0.2], color: "#7dd3fc", emit: 1.35, metal: 0.4, rough: 0.08 },
      { t: "sphere", r: 0.1, pos: [0.2, -0.36, 0.2], color: "#7dd3fc", emit: 1.35, metal: 0.4, rough: 0.08 },
      // линии
      { t: "rod", from: [-0.62, -0.28, 0.15], to: [-0.56, 0.28, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [-0.56, 0.28, 0.15], to: [-0.28, 0.06, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [-0.28, 0.06, 0.15], to: [0, 0.64, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [0, 0.64, 0.15], to: [0.28, 0.06, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [0.28, 0.06, 0.15], to: [0.56, 0.28, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [0.56, 0.28, 0.15], to: [0.62, -0.28, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [-0.62, -0.28, 0.15], to: [-0.2, -0.36, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [-0.2, -0.36, 0.15], to: [0.2, -0.36, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      { t: "rod", from: [0.2, -0.36, 0.15], to: [0.62, -0.28, 0.15], r: 0.022, color: "#ffd24a", ...GOLD, emit: 0.75 },
      // ореолы
      { t: "sphere", r: 0.32, pos: [0, 0.64, 0.16], color: "#ffe07a", opacity: 0.34, emit: 0.9, metal: 0, rough: 0.25, clear: 0.2 },
      { t: "sphere", r: 0.27, pos: [-0.62, -0.28, 0.16], color: "#7dd3fc", opacity: 0.32, emit: 0.9, metal: 0, rough: 0.25, clear: 0.2 },
      { t: "sphere", r: 0.27, pos: [0.62, -0.28, 0.16], color: "#7dd3fc", opacity: 0.32, emit: 0.9, metal: 0, rough: 0.25, clear: 0.2 },
      // луна и свободные звёзды
      { t: "extrude", pts: crescentPts(0.26, 0.2, 0.12, 14), depth: 0.05, bevel: 0.018, pos: [-0.7, 0.7, 0.26], rot: [0, 0, -26], color: "#ffe07a", emit: 0.8, metal: 0.45, rough: 0.14 },
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.76, 0.78, 0.36], color: "#e0f7ff", emit: 1.9, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.44, 0.94, 0.3], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.08 },
      ...stars([[0.8, 0.14, 0.2, 0.07, "#ffe07a", 1.6], [-0.82, 0.02, 0.2, 0.06, "#7dd3fc", 1.5], [0.06, -0.74, 0.18, 0.07, "#ffe07a", 1.6], [-0.32, 0.76, 0.2, 0.055, "#fffbe0", 1.5], [0.88, -0.54, 0.24, 0.055, "#ffe07a", 1.5], [-0.9, -0.52, 0.24, 0.05, "#7dd3fc", 1.5], [0.32, 0.94, 0.22, 0.05, "#fffbe0", 1.5], [0.16, -0.9, 0.22, 0.045, "#7dd3fc", 1.4]]),
    ],
  },

  meteor: {
    yaw: -22,
    parts: [
      // дымный след
      { t: "sphere", r: [0.42, 0.34, 0.34], pos: [-0.72, 0.04, -0.08], color: "#4a4458", opacity: 0.42, emit: 0.08, metal: 0.05, rough: 0.6, clear: 0.2 },
      { t: "sphere", r: [0.32, 0.26, 0.26], pos: [-1.02, -0.1, -0.06], color: "#5b5568", opacity: 0.34, emit: 0.06, metal: 0.05, rough: 0.6, clear: 0.2 },
      { t: "sphere", r: [0.24, 0.2, 0.2], pos: [-1.28, -0.22, -0.04], color: "#6b6480", opacity: 0.26, emit: 0.05, metal: 0.05, rough: 0.6, clear: 0.2 },
      // пламя
      { t: "petal", len: 1.15, wid: 0.5, depth: 0.1, pos: [0.26, 0.22, 0.0], rot: [0, 0, 114], color: "#c81e3a", metal: 0.15, rough: 0.24, emit: 0.55, clear: 0.4 },
      { t: "petal", len: 1.0, wid: 0.44, depth: 0.09, pos: [0.28, 0.24, 0.08], rot: [0, 0, 106], color: "#f97316", metal: 0.15, rough: 0.24, emit: 0.65, clear: 0.4 },
      { t: "petal", len: 0.84, wid: 0.36, depth: 0.08, pos: [0.3, 0.24, 0.14], rot: [0, 0, 100], color: "#fbbf24", metal: 0.15, rough: 0.22, emit: 0.75, clear: 0.4 },
      { t: "petal", len: 0.86, wid: 0.36, depth: 0.09, pos: [0.3, 0.16, 0.04], rot: [0, 0, 128], color: "#f97316", metal: 0.15, rough: 0.24, emit: 0.6, clear: 0.4 },
      { t: "petal", len: 0.74, wid: 0.32, depth: 0.08, pos: [0.3, 0.12, 0.12], rot: [0, 0, 140], color: "#fbbf24", metal: 0.15, rough: 0.22, emit: 0.7, clear: 0.4 },
      // пламя вокруг камня
      { t: "petal", len: 0.5, wid: 0.3, depth: 0.08, pos: [0.42, 0.3, 0.1], rot: [0, 0, 36], color: "#f97316", metal: 0.15, rough: 0.24, emit: 0.6, clear: 0.4 },
      { t: "petal", len: 0.44, wid: 0.26, depth: 0.08, pos: [0.44, 0.26, 0.06], rot: [0, 0, 62], color: "#fbbf24", metal: 0.15, rough: 0.22, emit: 0.7, clear: 0.4 },
      { t: "petal", len: 0.46, wid: 0.28, depth: 0.08, pos: [0.42, 0.1, 0.1], rot: [0, 0, 150], color: "#f97316", metal: 0.15, rough: 0.24, emit: 0.6, clear: 0.4 },
      { t: "sphere", r: 0.4, pos: [0.44, 0.26, 0.08], color: "#f97316", opacity: 0.45, emit: 0.8, metal: 0, rough: 0.3, clear: 0.2 },
      // каменюка
      { t: "icosa", r: 0.48, detail: 1, pos: [0.44, 0.28, 0.16], flat: true, color: "#5a4a44", metal: 0.18, rough: 0.6, clear: 0.35, emit: 0.08 },
      { t: "icosa", r: 0.3, detail: 0, pos: [0.24, 0.46, 0.28], flat: true, color: "#7a6458", metal: 0.15, rough: 0.6, clear: 0.3 },
      { t: "icosa", r: 0.22, detail: 0, pos: [0.66, 0.08, 0.3], flat: true, color: "#7a6458", metal: 0.15, rough: 0.6, clear: 0.3 },
      // раскалённые трещины
      { t: "sphere", r: 0.14, pos: [0.38, 0.34, 0.54], color: "#ff8a1e", emit: 1.5, metal: 0, rough: 0.2 },
      { t: "sphere", r: 0.09, pos: [0.58, 0.22, 0.5], color: "#ffd23f", emit: 1.6, metal: 0, rough: 0.2 },
      { t: "sphere", r: 0.08, pos: [0.28, 0.14, 0.5], color: "#ff5a1f", emit: 1.5, metal: 0, rough: 0.2 },
      { t: "sphere", r: 0.07, pos: [0.52, 0.48, 0.4], color: "#ff8a1e", emit: 1.5, metal: 0, rough: 0.2 },
      { t: "rod", from: [0.34, 0.42, 0.48], to: [0.52, 0.28, 0.5], r: 0.026, color: "#ffe07a", emit: 1.7, metal: 0, rough: 0.1 },
      // искры
      { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.98, 0.76, 0.32], color: "#ffe07a", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[0.86, 0.64, 0.34, 0.065, "#ffe07a", 1.7], [-0.22, 0.64, 0.36, 0.06, "#ffb020", 1.7], [-0.64, 0.4, 0.34, 0.05, "#ff7a1a", 1.6], [0.38, -0.16, 0.52, 0.055, "#ffe07a", 1.7], [0.76, -0.28, 0.42, 0.045, "#ffb020", 1.6], [-0.44, 0.82, 0.28, 0.045, "#ffe07a", 1.6], [-0.92, 0.32, 0.28, 0.04, "#ff5a1f", 1.5], [0.1, 0.9, 0.24, 0.04, "#fff6c8", 1.6], [-0.78, -0.34, 0.28, 0.04, "#ffb020", 1.5], [1.08, 0.3, 0.3, 0.045, "#fff6c8", 1.6], [0.18, -0.05, 0.62, 0.045, "#ffd23f", 1.6]]),
    ],
  },

  supernova: {
    yaw: -20,
    parts: [
      // внешние лучи
      { t: "ring", count: 18, radius: 0.98, plane: "xy", start: 5, parts: [
        { t: "petal", len: 0.46, wid: 0.15, depth: 0.055, pos: [0, 0.06, 0], rot: [0, 0, 0], color: "#e11d48", metal: 0.22, rough: 0.24, emit: 0.45, clear: 0.4 },
      ] },
      { t: "ring", count: 14, radius: 0.72, plane: "xy", start: 0, parts: [
        { t: "petal", len: 0.58, wid: 0.18, depth: 0.06, pos: [0, 0.04, 0], rot: [0, 0, 0], color: "#f97316", metal: 0.25, rough: 0.22, emit: 0.55, clear: 0.5 },
      ] },
      { t: "ring", count: 16, radius: 0.44, plane: "xy", start: 11, parts: [
        { t: "cone", r: 0.07, h: 0.46, pos: [0, 0.26, 0], color: "#ffd23f", metal: 0.3, rough: 0.18, emit: 0.75, clear: 0.5 },
      ] },
      { t: "ring", count: 12, radius: 0.26, plane: "xy", start: 0, parts: [
        { t: "cone", r: 0.055, h: 0.34, pos: [0, 0.18, 0], color: "#fff6c8", metal: 0.25, rough: 0.16, emit: 1.0, clear: 0.5 },
      ] },
      // ударные кольца
      { t: "torus", R: 0.9, r: 0.055, rot: [70, 0, 10], pos: [0, 0, 0.04], color: "#f472b6", metal: 0.35, rough: 0.18, emit: 0.75, opacity: 0.9 },
      { t: "torus", R: 1.1, r: 0.042, rot: [62, 0, -18], pos: [0, 0, 0.02], color: "#38bdf8", metal: 0.35, rough: 0.18, emit: 0.75, opacity: 0.85 },
      { t: "torus", R: 0.72, r: 0.038, rot: [78, 0, 26], pos: [0, 0, 0.06], color: "#ffe07a", ...GOLD, emit: 0.9, opacity: 0.95 },
      // ядро
      { t: "sphere", r: 0.36, pos: [0, 0, 0.08], color: "#ffd23f", metal: 0.3, rough: 0.14, emit: 1.0 },
      { t: "sphere", r: 0.26, pos: [0, 0, 0.16], color: "#fff6c8", emit: 1.5, metal: 0.1, rough: 0.1 },
      { t: "sphere", r: 0.15, pos: [0, 0, 0.26], color: "#ffffff", emit: 1.9, metal: 0, rough: 0.08 },
      { t: "sphere", r: 0.56, pos: [0, 0, 0.02], color: "#f97316", opacity: 0.34, emit: 0.65, metal: 0, rough: 0.25, clear: 0.2 },
      // выбросы
      { t: "ring", count: 12, radius: 1.12, plane: "xy", start: 14, z: 0.08, parts: [
        { t: "sphere", r: 0.075, pos: [0, 0.02, 0], color: "#ffe07a", emit: 1.6, metal: 0.3, rough: 0.08 },
      ] },
      { t: "ring", count: 10, radius: 0.88, plane: "xy", start: 0, z: 0.12, parts: [
        { t: "sphere", r: 0.06, pos: [0, 0.02, 0], color: "#f0abfc", emit: 1.6, metal: 0.3, rough: 0.08 },
      ] },
      { t: "ring", count: 8, radius: 1.3, plane: "xy", start: 35, z: 0.04, parts: [
        { t: "sphere", r: 0.05, pos: [0, 0.02, 0], color: "#38bdf8", emit: 1.6, metal: 0.3, rough: 0.08 },
      ] },
      { t: "star", R: 0.2, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.86, 0.92, 0.32], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[0.94, 0.56, 0.38, 0.065, "#ffe07a", 1.8], [-0.92, 0.6, 0.38, 0.06, "#f0abfc", 1.7], [0.86, -0.6, 0.42, 0.055, "#ffb020", 1.7], [-0.88, -0.58, 0.4, 0.05, "#fffbe0", 1.6], [0.16, 1.34, 0.18, 0.05, "#fffbe0", 1.7], [-0.5, 1.16, 0.28, 0.045, "#e0f7ff", 1.6], [0.46, -1.1, 0.36, 0.045, "#ffe07a", 1.6], [-0.44, -1.14, 0.34, 0.04, "#f0abfc", 1.5], [0.04, 1.56, 0.14, 0.045, "#fff6c8", 1.6], [0.5, 0.2, 0.6, 0.05, "#fffbe0", 1.7], [-0.4, 0.16, 0.6, 0.045, "#ffe07a", 1.6]]),
    ],
  },

  orbit: {
    yaw: -22,
    parts: [
      // планета
      { t: "sphere", r: 0.5, pos: [-0.12, -0.08, 0], color: "#2563eb", metal: 0.35, rough: 0.22, clear: 0.85, emit: 0.25 },
      { t: "sphere", r: [0.24, 0.16, 0.12], pos: [-0.04, 0.08, 0.42], color: "#22c55e", metal: 0.2, rough: 0.35, emit: 0.15 },
      { t: "sphere", r: [0.16, 0.12, 0.1], pos: [-0.32, -0.2, 0.36], color: "#22c55e", metal: 0.2, rough: 0.35, emit: 0.15 },
      { t: "sphere", r: [0.12, 0.2, 0.1], pos: [0.2, -0.26, 0.36], color: "#4ade80", metal: 0.2, rough: 0.35, emit: 0.15 },
      { t: "sphere", r: [0.2, 0.12, 0.1], pos: [-0.24, 0.26, 0.34], color: "#e0f7ff", opacity: 0.7, metal: 0.1, rough: 0.3, emit: 0.3 },
      // орбиты
      { t: "torus", R: 0.94, r: 0.045, rot: [72, 0, 14], pos: [0, 0, 0], color: "#f5c542", ...GOLD, emit: 0.45 },
      { t: "torus", R: 1.08, r: 0.035, rot: [66, 0, -18], pos: [0, 0, 0], color: "#7dd3fc", metal: 0.35, rough: 0.18, emit: 0.6 },
      { t: "torus", R: 0.8, r: 0.028, rot: [80, 0, 26], pos: [0, 0, 0], color: "#c084fc", metal: 0.35, rough: 0.18, emit: 0.6 },
      // спутник
      { t: "group", pos: [0.74, 0.42, 0.38], rot: [0, -18, -10], parts: [
        { t: "rbox", w: 0.26, h: 0.28, d: 0.22, rad: 0.05, bevel: 0.03, pos: [0, 0, 0], color: "#f5c542", ...GOLD },
        { t: "cyl", rt: 0.09, rb: 0.09, h: 0.14, pos: [0, 0.16, 0], color: "#dfe7f5", ...SILVER },
        { t: "torus", R: 0.15, r: 0.035, pos: [0, 0.28, 0], rot: [64, 0, 0], color: "#dfe7f5", ...SILVER },
        { t: "sphere", r: 0.05, pos: [0, 0.3, 0.06], color: "#ff3d6e", emit: 1.8, metal: 0.2, rough: 0.06 },
        { t: "rbox", w: 0.46, h: 0.27, d: 0.04, rad: 0.03, bevel: 0.015, pos: [0.4, 0.0, 0], color: "#2563eb", metal: 0.4, rough: 0.14, emit: 0.35 },
        { t: "rbox", w: 0.46, h: 0.27, d: 0.04, rad: 0.03, bevel: 0.015, pos: [-0.4, 0.0, 0], color: "#2563eb", metal: 0.4, rough: 0.14, emit: 0.35 },
        { t: "rbox", w: 0.07, h: 0.29, d: 0.05, rad: 0.02, bevel: 0.01, pos: [0.4, 0, 0], color: "#f5c542", ...GOLD },
        { t: "rbox", w: 0.07, h: 0.29, d: 0.05, rad: 0.02, bevel: 0.01, pos: [-0.4, 0, 0], color: "#f5c542", ...GOLD },
        { t: "star", R: 0.08, points: 5, depth: 0.03, bevel: 0.01, pos: [0, 0.0, 0.13], color: "#fff6c8", emit: 0.7, metal: 0.4, rough: 0.12 },
      ] },
      // луны
      { t: "sphere", r: 0.13, pos: [-0.76, 0.56, -0.2], color: "#e0f7ff", metal: 0.3, rough: 0.14, emit: 0.35 },
      { t: "sphere", r: 0.08, pos: [0.44, -0.6, 0.34], color: "#f0abfc", metal: 0.3, rough: 0.14, emit: 0.4 },
      { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.94, 0.98, 0.32], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.02, 0.66, 0.36, 0.065, "#fffbe0", 1.8], [-0.98, 0.8, 0.34, 0.06, "#e0f7ff", 1.7], [0.92, -0.44, 0.44, 0.055, "#fffbe0", 1.7], [-0.92, -0.42, 0.42, 0.05, "#e0f7ff", 1.6], [0.16, 1.3, 0.18, 0.05, "#fffbe0", 1.7], [-0.54, 1.08, 0.28, 0.045, "#c4b5fd", 1.6], [0.06, -1.02, 0.36, 0.05, "#e0f7ff", 1.6], [-0.36, -0.92, 0.34, 0.045, "#fffbe0", 1.5]]),
    ],
  },

  blackmoon: {
    yaw: -22,
    parts: [
      // корона-сияние
      { t: "sphere", r: 0.78, pos: [0, 0, -0.14], color: "#7c3aed", metal: 0.2, rough: 0.25, emit: 1.0 },
      { t: "sphere", r: 0.72, pos: [0, 0, -0.08], color: "#c084fc", metal: 0.2, rough: 0.25, emit: 1.3 },
      // лучи
      { t: "ring", count: 16, radius: 0.76, plane: "xy", start: 0, parts: [
        { t: "petal", len: 0.42, wid: 0.14, depth: 0.05, pos: [0, 0.04, 0], rot: [0, 0, 0], color: "#c084fc", metal: 0.25, rough: 0.22, emit: 1.2, clear: 0.4 },
      ] },
      { t: "ring", count: 12, radius: 0.86, plane: "xy", start: 15, parts: [
        { t: "petal", len: 0.34, wid: 0.11, depth: 0.045, pos: [0, 0.04, 0], rot: [0, 0, 0], color: "#f0abfc", metal: 0.25, rough: 0.22, emit: 1.1, clear: 0.4 },
      ] },
      // тёмная луна
      { t: "sphere", r: 0.66, pos: [0, 0, 0.06], color: "#14121f", metal: 0.28, rough: 0.26, clear: 0.7, emit: 0.05 },
      // серп-блик
      { t: "extrude", pts: crescentPts(0.44, 0.36, 0.21, 14), depth: 0.07, bevel: 0.025, pos: [-0.18, 0.1, 0.72], rot: [0, 0, 28], color: "#e0f7ff", emit: 1.3, metal: 0.3, rough: 0.14 },
      // орбиты и пыль
      { t: "torus", R: 1.02, r: 0.035, rot: [72, 0, 12], color: "#f5c542", ...GOLD, emit: 0.5 },
      { t: "torus", R: 1.16, r: 0.025, rot: [66, 0, -20], color: "#c084fc", metal: 0.3, rough: 0.2, emit: 0.9, opacity: 0.8 },
      { t: "sphere", r: 0.1, pos: [0.84, 0.5, 0.38], color: "#e9d5ff", metal: 0.35, rough: 0.12, emit: 0.6 },
      { t: "sphere", r: 0.08, pos: [-0.86, -0.46, 0.38], color: "#bae6fd", metal: 0.35, rough: 0.12, emit: 0.6 },
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.94, 0.82, 0.3], color: "#e9d5ff", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[0.96, 0.5, 0.34, 0.065, "#fffbe0", 1.8], [-0.94, 0.56, 0.34, 0.06, "#e9d5ff", 1.7], [0.9, -0.56, 0.4, 0.05, "#c4b5fd", 1.6], [-0.92, -0.52, 0.38, 0.045, "#fffbe0", 1.5], [0.16, 1.32, 0.18, 0.05, "#e9d5ff", 1.7], [-0.3, 1.24, 0.24, 0.045, "#fffbe0", 1.6], [-0.2, -1.26, 0.26, 0.045, "#c4b5fd", 1.5], [0.74, 0.1, 0.5, 0.045, "#f0abfc", 1.6], [-0.86, 0.04, 0.46, 0.04, "#fffbe0", 1.5]]),
    ],
  },

  solstice: {
    yaw: -20,
    parts: [
      // лучи-короны
      { t: "ring", count: 8, radius: 0.7, plane: "xy", start: 22.5, parts: [
        { t: "petal", len: 0.68, wid: 0.22, depth: 0.07, pos: [0, 0.04, 0], rot: [0, 0, 0], color: "#f0b21e", metal: 0.45, rough: 0.18, emit: 0.45, clear: 0.5 },
      ] },
      { t: "ring", count: 16, radius: 0.64, plane: "xy", start: 0, parts: [
        { t: "cone", r: 0.085, h: 0.44, pos: [0, 0.26, 0], color: "#f59e0b", metal: 0.4, rough: 0.18, emit: 0.5, clear: 0.5 },
      ] },
      { t: "ring", count: 18, radius: 0.66, plane: "xy", start: 10, parts: [
        { t: "cone", r: 0.055, h: 0.3, pos: [0, 0.18, 0], color: "#fbbf24", metal: 0.45, rough: 0.16, emit: 0.6, clear: 0.5 },
      ] },
      // солнечный диск
      { t: "sphere", r: 0.68, pos: [0, 0, 0.06], color: "#f59e0b", metal: 0.5, rough: 0.16, clear: 1, emit: 0.5 },
      { t: "sphere", r: 0.58, pos: [0, 0, 0.18], color: "#ffcf3f", metal: 0.45, rough: 0.12, emit: 0.7 },
      { t: "sphere", r: 0.44, pos: [0, 0, 0.32], color: "#ffe07a", metal: 0.35, rough: 0.1, emit: 0.9 },
      { t: "sphere", r: 0.24, pos: [0, 0.02, 0.46], color: "#fff6c8", emit: 1.2, metal: 0.1, rough: 0.08 },
      // венец-обод
      { t: "torus", R: 0.7, r: 0.1, pos: [0, 0, 0.06], color: "#e8a51c", ...GOLD, emit: 0.3 },
      { t: "torus", R: 0.7, r: 0.035, pos: [0, 0, 0.18], color: "#ffd24a", ...GOLD, emit: 0.5 },
      // камни по ободу
      { t: "ring", count: 8, radius: 0.7, plane: "xy", start: 22.5, z: 0.22, parts: [
        { t: "sphere", r: 0.09, pos: [0, 0, 0], color: "#e11d48", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      { t: "ring", count: 8, radius: 0.7, plane: "xy", start: 0, z: 0.22, parts: [
        { t: "sphere", r: 0.08, pos: [0, 0, 0], color: "#2563eb", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      { t: "ring", count: 8, radius: 0.7, plane: "xy", start: 45, z: 0.22, parts: [
        { t: "sphere", r: 0.06, pos: [0, 0, 0], color: "#10b981", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      { t: "ring", count: 8, radius: 0.7, plane: "xy", start: 11, z: 0.24, parts: [
        { t: "sphere", r: 0.045, pos: [0, 0, 0], color: "#fff6c8", metal: 0.42, rough: 0.05, clear: 1, emit: 0.7 },
      ] },
      // корона-звезда сверху
      { t: "star", R: 0.22, points: 5, depth: 0.06, bevel: 0.02, pos: [0, 0.98, 0.16], color: "#ffcf3f", ...GOLD, emit: 0.8 },
      { t: "star", R: 0.12, points: 5, depth: 0.04, bevel: 0.014, pos: [0, 0.98, 0.24], color: "#fff6c8", metal: 0.5, rough: 0.1, emit: 0.9 },
      { t: "sphere", r: 0.075, pos: [0, 0.98, 0.3], color: "#e11d48", emit: 0.9, metal: 0.35, rough: 0.06 },
      // орбита
      { t: "torus", R: 1.16, r: 0.028, rot: [70, 0, 12], pos: [0, 0.1, 0], color: "#e8a51c", ...GOLD, emit: 0.45, opacity: 0.85 },
      // блёстки
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.86, 0.96, 0.34], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.0, 0.62, 0.36, 0.065, "#fff6c8", 1.8], [-0.98, 0.64, 0.36, 0.06, "#ffe9b0", 1.7], [0.92, -0.56, 0.42, 0.05, "#fffbe0", 1.6], [-0.92, -0.58, 0.4, 0.045, "#ffe9b0", 1.5], [0.16, 1.38, 0.18, 0.05, "#fffbe0", 1.7], [-0.5, 1.18, 0.26, 0.045, "#fff6c8", 1.6], [-0.2, -1.16, 0.28, 0.045, "#ffd23f", 1.5], [0.68, 0.1, 0.5, 0.045, "#fffbe0", 1.6]]),
    ],
  },

  /* ================= МИФИЧЕСКИЕ (181–188) ================= */

  firebird: {
    yaw: -20,
    parts: [
      // огненный ореол
      { t: "torus", R: 1.12, r: 0.05, arc: 320, rot: [0, 0, 115], pos: [0, 0.12, -0.62], color: "#e8a51c", ...GOLD, emit: 0.65 },
      { t: "torus", R: 1.3, r: 0.03, arc: 280, rot: [0, 0, 140], pos: [0, 0.12, -0.66], color: "#f97316", metal: 0.3, rough: 0.2, emit: 0.65, opacity: 0.85 },
      { t: "ring", count: 14, radius: 1.02, plane: "xy", pos: [0, 0.12, -0.58], parts: [
        { t: "petal", len: 0.36, wid: 0.14, depth: 0.05, rot: [0, 0, 0], color: "#f59e0b", metal: 0.25, rough: 0.22, emit: 0.5, clear: 0.4 },
      ] },
      // хвост: перья
      { t: "petal", len: 0.82, wid: 0.38, depth: 0.1, pos: [0, -0.28, -0.2], rot: [0, 0, 138], color: "#b91c3c", metal: 0.22, rough: 0.22, emit: 0.26, clear: 0.7 },
      { t: "petal", len: 0.82, wid: 0.38, depth: 0.1, pos: [0, -0.28, -0.2], rot: [0, 0, 222], color: "#b91c3c", metal: 0.22, rough: 0.22, emit: 0.26, clear: 0.7 },
      { t: "petal", len: 1.0, wid: 0.42, depth: 0.1, pos: [0, -0.3, -0.12], rot: [0, 0, 152], color: "#f97316", metal: 0.22, rough: 0.22, emit: 0.32, clear: 0.7 },
      { t: "petal", len: 1.0, wid: 0.42, depth: 0.1, pos: [0, -0.3, -0.12], rot: [0, 0, 208], color: "#f97316", metal: 0.22, rough: 0.22, emit: 0.32, clear: 0.7 },
      { t: "petal", len: 1.15, wid: 0.44, depth: 0.1, pos: [0, -0.32, -0.04], rot: [0, 0, 165], color: "#fb923c", metal: 0.25, rough: 0.2, emit: 0.36, clear: 0.7 },
      { t: "petal", len: 1.15, wid: 0.44, depth: 0.1, pos: [0, -0.32, -0.04], rot: [0, 0, 195], color: "#fb923c", metal: 0.25, rough: 0.2, emit: 0.36, clear: 0.7 },
      { t: "petal", len: 1.3, wid: 0.44, depth: 0.11, pos: [0, -0.34, 0.04], rot: [0, 0, 180], color: "#fbbf24", metal: 0.28, rough: 0.18, emit: 0.46, clear: 0.7 },
      // «глазки» на концах перьев
      { t: "sphere", r: 0.1, pos: [0, -1.66, 0.0], color: "#ffe07a", emit: 1.2, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.045, pos: [0, -1.68, 0.09], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.085, pos: [0.31, -1.46, -0.04], color: "#ffe07a", emit: 1.15, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.04, pos: [0.32, -1.48, 0.05], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.085, pos: [-0.31, -1.46, -0.04], color: "#ffe07a", emit: 1.15, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.04, pos: [-0.32, -1.48, 0.05], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.075, pos: [0.53, -1.22, -0.08], color: "#ffe07a", emit: 1.15, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.035, pos: [0.54, -1.24, 0.01], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.075, pos: [-0.53, -1.22, -0.08], color: "#ffe07a", emit: 1.15, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.035, pos: [-0.54, -1.24, 0.01], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.065, pos: [0.6, -0.94, -0.12], color: "#ffe07a", emit: 1.1, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.03, pos: [0.61, -0.96, -0.04], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      { t: "sphere", r: 0.065, pos: [-0.6, -0.94, -0.12], color: "#ffe07a", emit: 1.1, metal: 0.4, rough: 0.1 },
      { t: "sphere", r: 0.03, pos: [-0.61, -0.96, -0.04], color: "#38bdf8", emit: 1.6, metal: 0, rough: 0.06 },
      // крылья: 5 слоёв
      { t: "petal", len: 1.05, wid: 0.4, depth: 0.09, pos: [0.16, 0.26, -0.16], rot: [0, 0, -26], color: "#b91c3c", metal: 0.22, rough: 0.22, emit: 0.26, clear: 0.7, sym: true },
      { t: "petal", len: 1.32, wid: 0.46, depth: 0.1, pos: [0.2, 0.14, -0.1], rot: [0, 0, -50], color: "#f97316", metal: 0.22, rough: 0.22, emit: 0.32, clear: 0.7, sym: true },
      { t: "petal", len: 1.2, wid: 0.42, depth: 0.09, pos: [0.26, 0.04, -0.02], rot: [0, 0, -76], color: "#fb923c", metal: 0.25, rough: 0.2, emit: 0.36, clear: 0.7, sym: true },
      { t: "petal", len: 0.92, wid: 0.36, depth: 0.08, pos: [0.32, -0.06, 0.06], rot: [0, 0, -100], color: "#fbbf24", metal: 0.28, rough: 0.18, emit: 0.46, clear: 0.7, sym: true },
      { t: "petal", len: 0.6, wid: 0.26, depth: 0.07, pos: [0.38, -0.14, 0.12], rot: [0, 0, -122], color: "#fde68a", metal: 0.28, rough: 0.18, emit: 0.55, clear: 0.7, sym: true },
      // тело
      { t: "sphere", r: [0.44, 0.5, 0.38], pos: [0, 0.02, 0.02], color: "#ef4a1a", metal: 0.25, rough: 0.2, clear: 0.9, emit: 0.28 },
      { t: "sphere", r: [0.32, 0.36, 0.22], pos: [0, 0.0, 0.28], color: "#fbbf24", metal: 0.3, rough: 0.18, emit: 0.45 },
      { t: "sphere", r: [0.24, 0.32, 0.24], pos: [0, 0.5, 0.08], color: "#f97316", metal: 0.24, rough: 0.2, emit: 0.3 },
      { t: "sphere", r: [0.31, 0.29, 0.29], pos: [0, 0.84, 0.16], color: "#fb923c", metal: 0.24, rough: 0.2, clear: 0.95, emit: 0.32 },
      { t: "cone", r: 0.1, h: 0.34, pos: [0, 0.76, 0.48], rot: [96, 0, 0], color: "#f5c542", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.065, pos: [0.17, 0.9, 0.41], color: "#241a2e", metal: 0.25, rough: 0.08, sym: true },
      { t: "sphere", r: 0.026, pos: [0.19, 0.93, 0.45], color: "#ffffff", emit: 1.5, metal: 0, rough: 0.05, sym: true },
      // ошейник и хохолок
      { t: "torus", R: 0.3, r: 0.065, pos: [0, 0.58, 0.1], rot: [74, 0, 0], color: "#e8a51c", ...GOLD, emit: 0.3 },
      { t: "sphere", r: 0.09, pos: [0, 0.54, 0.4], color: "#e11d48", emit: 0.75, metal: 0.38, rough: 0.06 },
      { t: "petal", len: 0.62, wid: 0.2, depth: 0.07, pos: [0, 1.0, 0.04], rot: [0, 0, 0], color: "#fbbf24", metal: 0.3, rough: 0.2, emit: 0.5 },
      { t: "petal", len: 0.52, wid: 0.18, depth: 0.07, pos: [0.08, 0.98, 0.02], rot: [0, 0, -30], color: "#f97316", metal: 0.25, rough: 0.2, emit: 0.42, sym: true },
      { t: "petal", len: 0.4, wid: 0.16, depth: 0.06, pos: [0.14, 0.94, 0.06], rot: [0, 0, -56], color: "#fbbf24", metal: 0.28, rough: 0.2, emit: 0.46, sym: true },
      // лапки
      { t: "rod", from: [0.16, -0.36, 0.2], to: [0.16, -0.56, 0.26], r: 0.045, color: "#e8a51c", ...GOLD },
      { t: "sphere", r: 0.075, pos: [0.16, -0.6, 0.3], color: "#e8a51c", ...GOLD, emit: 0.3 },
      { t: "cone", r: 0.035, h: 0.14, pos: [0.2, -0.64, 0.38], rot: [70, 0, -16], color: "#ffe07a", ...GOLD },
      { t: "cone", r: 0.035, h: 0.14, pos: [0.12, -0.64, 0.38], rot: [70, 0, 16], color: "#ffe07a", ...GOLD },
      { t: "rod", from: [-0.16, -0.36, 0.2], to: [-0.16, -0.56, 0.26], r: 0.045, color: "#e8a51c", ...GOLD },
      { t: "sphere", r: 0.075, pos: [-0.16, -0.6, 0.3], color: "#e8a51c", ...GOLD, emit: 0.3 },
      { t: "cone", r: 0.035, h: 0.14, pos: [-0.2, -0.64, 0.38], rot: [70, 0, 16], color: "#ffe07a", ...GOLD },
      { t: "cone", r: 0.035, h: 0.14, pos: [-0.12, -0.64, 0.38], rot: [70, 0, -16], color: "#ffe07a", ...GOLD },
      // искры и пламя
      { t: "drop", r: 0.08, h: 0.26, pos: [0.72, 0.62, 0.38], rot: [0, 0, -30], color: "#f97316", emit: 1.0, metal: 0.1, rough: 0.2 },
      { t: "drop", r: 0.08, h: 0.26, pos: [-0.72, 0.62, 0.38], rot: [0, 0, 30], color: "#f97316", emit: 1.0, metal: 0.1, rough: 0.2 },
      { t: "drop", r: 0.07, h: 0.22, pos: [0.6, 0.94, 0.3], rot: [0, 0, -20], color: "#fbbf24", emit: 1.1, metal: 0.1, rough: 0.2 },
      { t: "drop", r: 0.07, h: 0.22, pos: [-0.6, 0.94, 0.3], rot: [0, 0, 20], color: "#fbbf24", emit: 1.1, metal: 0.1, rough: 0.2 },
      { t: "star", R: 0.2, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.92, 1.14, 0.34], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.02, 0.82, 0.38, 0.07, "#ffe07a", 1.8], [-1.02, 0.86, 0.38, 0.065, "#fffbe0", 1.7], [0.94, -0.52, 0.44, 0.06, "#ffd23f", 1.7], [-0.94, -0.56, 0.44, 0.055, "#ffe07a", 1.6], [0.2, 1.42, 0.2, 0.055, "#fff6c8", 1.7], [-0.34, 1.32, 0.24, 0.05, "#ffd23f", 1.6], [-0.72, -1.18, 0.34, 0.05, "#ffb020", 1.6], [0.72, -1.16, 0.34, 0.05, "#ffe07a", 1.6], [0.42, -1.36, 0.3, 0.045, "#ff7a1a", 1.5], [-0.42, -1.36, 0.3, 0.045, "#ff7a1a", 1.5], [0.24, 0.7, 0.56, 0.045, "#fffbe0", 1.7], [-0.24, 0.66, 0.56, 0.045, "#fffbe0", 1.7]]),
    ],
  },

  dragonheart: {
    yaw: -22,
    parts: [
      // крылья
      { t: "extrude", pts: wingPts(), depth: 0.1, bevel: 0.035, pos: [0.4, 0.2, -0.36], rot: [4, -10, -8], scale: [0.86, 0.86, 1], color: "#14532d", metal: 0.25, rough: 0.32, clear: 0.6, emit: 0.12, sym: true },
      { t: "extrude", pts: wingPts(), depth: 0.06, bevel: 0.025, pos: [0.42, 0.18, -0.28], rot: [4, -10, -8], scale: [0.64, 0.64, 1], color: "#1a7a50", metal: 0.25, rough: 0.3, emit: 0.18, sym: true },
      { t: "rod", from: [0.44, 0.28, -0.32], to: [0.86, 0.98, -0.28], r: 0.05, color: "#e8a51c", ...GOLD, sym: true },
      { t: "rod", from: [0.86, 0.98, -0.28], to: [1.28, 0.88, -0.26], r: 0.042, color: "#e8a51c", ...GOLD, sym: true },
      { t: "sphere", r: 0.07, pos: [1.28, 0.88, -0.26], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // огненная аура
      { t: "ring", count: 10, radius: 0.74, plane: "xy", pos: [0, 0.08, -0.36], parts: [
        { t: "petal", len: 0.5, wid: 0.22, depth: 0.06, rot: [0, 0, 0], color: "#e11d48", metal: 0.2, rough: 0.22, emit: 0.5, clear: 0.4 },
      ] },
      { t: "ring", count: 10, radius: 0.62, plane: "xy", start: 18, pos: [0, 0.08, -0.3], parts: [
        { t: "petal", len: 0.42, wid: 0.2, depth: 0.06, rot: [0, 0, 0], color: "#f59e0b", metal: 0.25, rough: 0.2, emit: 0.6, clear: 0.4 },
      ] },
      // сердце
      { t: "heart", size: 1.32, depth: 0.46, bevel: 0.05, pos: [0, 0.14, 0.06], color: "#b91c3c", metal: 0.42, rough: 0.1, clear: 1, emit: 0.28 },
      { t: "heart", size: 0.86, depth: 0.3, bevel: 0.04, pos: [0, 0.16, 0.32], color: "#e11d48", metal: 0.35, rough: 0.08, clear: 1, emit: 0.45 },
      { t: "heart", size: 0.44, depth: 0.18, bevel: 0.03, pos: [0, 0.16, 0.48], color: "#fbbf24", metal: 0.35, rough: 0.08, clear: 1, emit: 1.1 },
      // золотые прожилки
      { t: "rod", from: [0, 0.52, 0.55], to: [0.34, 0.36, 0.56], r: 0.03, color: "#ffd24a", ...GOLD, emit: 0.6, sym: true },
      { t: "rod", from: [0.34, 0.36, 0.56], to: [0.46, 0.06, 0.55], r: 0.028, color: "#ffd24a", ...GOLD, emit: 0.6, sym: true },
      // рога и пламя наверху
      { t: "cone", r: 0.095, h: 0.5, pos: [0.42, 0.66, 0.02], rot: [0, 0, -28], color: "#f0b21e", ...GOLD, emit: 0.35, sym: true },
      { t: "sphere", r: 0.06, pos: [0.54, 0.9, 0.02], color: "#ffe07a", ...GOLD, emit: 0.45, sym: true },
      { t: "drop", r: 0.14, h: 0.48, pos: [0, 0.72, 0.06], color: "#f97316", metal: 0.2, rough: 0.2, emit: 0.8, clear: 0.4 },
      { t: "drop", r: 0.08, h: 0.3, pos: [0, 0.76, 0.12], color: "#ffd23f", metal: 0.2, rough: 0.18, emit: 1.1, clear: 0.4 },
      { t: "star", R: 0.14, points: 4, inner: 0.3, depth: 0.035, bevel: 0.012, pos: [0, 0.96, 0.14], color: "#fff6c8", emit: 1.7, metal: 0.2, rough: 0.08 },
      // золотые когти-лапы
      { t: "torus", R: 0.2, r: 0.055, arc: 230, rot: [0, 0, -40], pos: [0.62, -0.46, 0.24], color: "#e8a51c", ...GOLD, emit: 0.25, sym: true },
      { t: "sphere", r: 0.08, pos: [0.74, -0.66, 0.3], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "cone", r: 0.05, h: 0.18, pos: [0.8, -0.76, 0.34], rot: [40, 0, -24], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      // основание
      { t: "cyl", rt: 0.6, rb: 0.72, h: 0.16, pos: [0, -0.92, 0], color: "#1a1426", metal: 0.35, rough: 0.3 },
      { t: "cyl", rt: 0.62, rb: 0.68, h: 0.12, pos: [0, -0.8, 0], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.68, r: 0.06, pos: [0, -0.74, 0], rot: [90, 0, 0], color: "#ffd24a", ...GOLD },
      { t: "sphere", r: 0.08, pos: [-0.56, -0.8, 0.34], color: "#e11d48", emit: 0.6, metal: 0.38, rough: 0.06 },
      { t: "sphere", r: 0.075, pos: [0.56, -0.8, 0.34], color: "#38bdf8", emit: 0.6, metal: 0.38, rough: 0.06 },
      { t: "star", R: 0.17, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.9, 1.12, 0.34], color: "#ffe9b0", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[1.0, 0.78, 0.38, 0.065, "#ffe07a", 1.7], [-1.0, 0.82, 0.38, 0.06, "#ffd23f", 1.6], [0.94, -0.44, 0.46, 0.06, "#ffe07a", 1.7], [-0.94, -0.44, 0.46, 0.055, "#ff7a1a", 1.6], [0.2, 1.36, 0.2, 0.055, "#fff6c8", 1.7], [-0.28, 1.26, 0.24, 0.05, "#ffe07a", 1.6], [-0.74, -0.62, 0.4, 0.045, "#ffb020", 1.5], [0.74, -0.62, 0.4, 0.045, "#ffb020", 1.5], [0.06, -1.08, 0.42, 0.05, "#fff6c8", 1.5]]),
      { t: "drop", r: 0.07, h: 0.22, pos: [-0.86, 0.32, 0.3], rot: [0, 0, 34], color: "#f97316", emit: 1.0, metal: 0.1, rough: 0.2 },
      { t: "drop", r: 0.07, h: 0.22, pos: [0.86, 0.32, 0.3], rot: [0, 0, -34], color: "#f97316", emit: 1.0, metal: 0.1, rough: 0.2 },
    ],
  },

  spacewhale: {
    yaw: -22,
    parts: [
      // туманность позади
      { t: "sphere", r: [0.62, 0.5, 0.4], pos: [-0.3, 0.1, -0.5], color: "#5b21b6", opacity: 0.4, emit: 0.35, metal: 0.05, rough: 0.5, clear: 0.2 },
      { t: "sphere", r: [0.54, 0.44, 0.36], pos: [0.46, 0.2, -0.52], color: "#9d174d", opacity: 0.36, emit: 0.35, metal: 0.05, rough: 0.5, clear: 0.2 },
      { t: "sphere", r: [0.44, 0.36, 0.3], pos: [0.1, -0.42, -0.46], color: "#0e7490", opacity: 0.36, emit: 0.35, metal: 0.05, rough: 0.5, clear: 0.2 },
      // хвост
      { t: "capsule", r: 0.24, h: 0.4, pos: [-0.86, 0, -0.02], rot: [0, 0, 78], color: "#1b3480", metal: 0.38, rough: 0.22, clear: 0.9, emit: 0.18 },
      { t: "petal", len: 0.68, wid: 0.38, depth: 0.1, pos: [-1.02, 0.06, 0.0], rot: [0, 0, 42], color: "#2b4fae", metal: 0.38, rough: 0.22, clear: 0.9, emit: 0.24 },
      { t: "petal", len: 0.68, wid: 0.38, depth: 0.1, pos: [-1.02, 0.06, 0.0], rot: [0, 0, 138], color: "#2b4fae", metal: 0.38, rough: 0.22, clear: 0.9, emit: 0.24 },
      { t: "sphere", r: 0.07, pos: [-1.4, 0.52, 0.02], color: "#e8a51c", ...GOLD, emit: 0.45 },
      { t: "sphere", r: 0.07, pos: [-1.4, -0.4, 0.02], color: "#e8a51c", ...GOLD, emit: 0.45 },
      // тело
      { t: "sphere", r: [0.86, 0.58, 0.56], pos: [0, 0, 0], color: "#1f3f96", metal: 0.38, rough: 0.22, clear: 0.9, emit: 0.18 },
      { t: "sphere", r: [0.5, 0.46, 0.46], pos: [0.6, 0.04, 0.02], color: "#2648a8", metal: 0.38, rough: 0.2, clear: 0.9, emit: 0.2 },
      { t: "sphere", r: [0.62, 0.32, 0.36], pos: [0.16, -0.36, 0.22], color: "#a5d8f5", metal: 0.3, rough: 0.26, clear: 0.85, emit: 0.22 },
      { t: "sphere", r: [0.42, 0.2, 0.26], pos: [0.72, -0.24, 0.16], color: "#a5d8f5", metal: 0.3, rough: 0.26, clear: 0.85, emit: 0.22 },
      // глаза и улыбка
      { t: "sphere", r: [0.1, 0.12, 0.07], pos: [0.65, 0.15, 0.46], color: "#0b1020", metal: 0.25, rough: 0.08, clear: 1 },
      { t: "sphere", r: 0.04, pos: [0.69, 0.2, 0.53], color: "#ffffff", emit: 1.6, metal: 0, rough: 0.04 },
      { t: "sphere", r: [0.07, 0.085, 0.06], pos: [0.65, 0.15, -0.48], color: "#0b1020", metal: 0.25, rough: 0.08 },
      { t: "sphere", r: [0.11, 0.065, 0.035], pos: [0.62, 0.0, 0.54], color: "#ff9ec4", metal: 0, rough: 0.3, opacity: 0.8 },
      { t: "torus", R: 0.15, r: 0.028, arc: 140, rot: [0, 0, 200], pos: [0.82, -0.12, 0.42], color: "#0b1020", metal: 0.2, rough: 0.2 },
      // плавники
      { t: "petal", len: 0.56, wid: 0.28, depth: 0.1, pos: [0.2, -0.32, 0.34], rot: [34, 0, 150], color: "#2b4fae", metal: 0.38, rough: 0.22, emit: 0.24 },
      { t: "petal", len: 0.48, wid: 0.24, depth: 0.09, pos: [0.2, -0.32, -0.32], rot: [-34, 0, 150], color: "#24409c", metal: 0.38, rough: 0.22, emit: 0.2 },
      // созвездие на боку
      { t: "rod", from: [-0.24, 0.24, 0.53], to: [0.06, 0.34, 0.55], r: 0.016, color: "#ffd24a", ...GOLD, emit: 0.8 },
      { t: "rod", from: [0.06, 0.34, 0.55], to: [0.34, 0.22, 0.55], r: 0.016, color: "#ffd24a", ...GOLD, emit: 0.8 },
      { t: "rod", from: [0.06, 0.34, 0.55], to: [0.1, 0.04, 0.57], r: 0.016, color: "#ffd24a", ...GOLD, emit: 0.8 },
      { t: "rod", from: [0.1, 0.04, 0.57], to: [0.4, -0.06, 0.53], r: 0.016, color: "#ffd24a", ...GOLD, emit: 0.8 },
      ...stars([[-0.24, 0.24, 0.56, 0.075, "#fff6c8", 1.6], [0.06, 0.34, 0.58, 0.085, "#fff6c8", 1.7], [0.34, 0.22, 0.58, 0.07, "#ffe07a", 1.6], [0.1, 0.04, 0.6, 0.065, "#e0f7ff", 1.5], [0.4, -0.06, 0.56, 0.07, "#fff6c8", 1.6]]),
      // орбиты
      { t: "torus", R: 1.22, r: 0.038, rot: [72, 0, -14], pos: [0, 0.08, 0], color: "#e8a51c", ...GOLD, emit: 0.45, opacity: 0.9 },
      { t: "torus", R: 1.38, r: 0.026, rot: [66, 0, 18], pos: [0, 0.08, 0], color: "#38bdf8", metal: 0.35, rough: 0.18, emit: 0.55 },
      // планеты
      { t: "sphere", r: 0.16, pos: [1.08, 0.62, 0.2], color: "#ec4899", metal: 0.3, rough: 0.22, emit: 0.3 },
      { t: "torus", R: 0.24, r: 0.035, rot: [70, 0, 20], pos: [1.08, 0.62, 0.2], color: "#ffd24a", ...GOLD, emit: 0.4 },
      { t: "sphere", r: 0.11, pos: [-0.94, -0.56, 0.42], color: "#ffe07a", metal: 0.35, rough: 0.2, emit: 0.45 },
      // фонтан звёзд из дыхала
      ...stars([[0.28, 0.62, 0.1, 0.065, "#e0f7ff", 1.7], [0.16, 0.82, 0.06, 0.055, "#fff6c8", 1.7], [0.4, 0.86, 0.04, 0.05, "#c4b5fd", 1.6], [0.06, 1.02, 0.02, 0.045, "#fffbe0", 1.6], [0.46, 1.06, 0.0, 0.04, "#e0f7ff", 1.6]]),
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [1.02, 0.98, 0.3], color: "#fff6c8", emit: 1.8, metal: 0.2, rough: 0.08 },
      ...stars([[1.1, 0.4, 0.4, 0.065, "#fffbe0", 1.7], [-1.06, 0.6, 0.36, 0.06, "#e0f7ff", 1.6], [0.86, -0.62, 0.46, 0.055, "#f0abfc", 1.6], [-0.9, -0.6, 0.42, 0.05, "#fffbe0", 1.5], [0.14, 1.24, 0.14, 0.05, "#fffbe0", 1.6], [-0.56, 0.94, 0.24, 0.045, "#e0f7ff", 1.5], [0.5, 1.16, 0.2, 0.045, "#c4b5fd", 1.5], [-1.28, -0.62, 0.3, 0.05, "#fff6c8", 1.5], [1.3, 0.16, 0.34, 0.045, "#ffe07a", 1.5]]),
    ],
  },

  portal: {
    yaw: -20,
    parts: [
      // платформа
      { t: "cyl", rt: 1.0, rb: 1.08, h: 0.16, pos: [0, -1.02, 0], color: "#24143c", metal: 0.35, rough: 0.3 },
      { t: "cyl", rt: 0.92, rb: 0.98, h: 0.1, pos: [0, -0.92, 0], color: "#f5c542", ...GOLD },
      { t: "torus", R: 0.98, r: 0.06, pos: [0, -0.88, 0], rot: [90, 0, 0], color: "#ffe07a", ...GOLD },
      { t: "ring", count: 8, radius: 0.86, plane: "xz", y: -0.84, parts: [
        { t: "sphere", r: 0.06, pos: [0, 0.04, 0.02], color: "#7dd3fc", emit: 1.5, metal: 0.3, rough: 0.08 },
      ] },
      // каменная арка
      { t: "torus", R: 0.96, r: 0.14, pos: [0, 0, -0.02], color: "#3b2f66", metal: 0.3, rough: 0.42, clear: 0.4 },
      { t: "torus", R: 0.96, r: 0.065, pos: [0, 0, 0.12], color: "#f5c542", ...GOLD, emit: 0.35 },
      { t: "torus", R: 1.06, r: 0.035, pos: [0, 0, 0.06], color: "#c084fc", metal: 0.35, rough: 0.15, emit: 0.9 },
      // руны по кольцу
      { t: "ring", count: 12, radius: 0.96, plane: "xy", z: 0.18, parts: [
        { t: "star", R: 0.085, points: 4, inner: 0.32, depth: 0.035, bevel: 0.012, color: "#e0f7ff", emit: 1.7, metal: 0.2, rough: 0.1 },
      ] },
      // вихрь
      { t: "torus", R: 0.72, r: 0.06, arc: 280, rot: [0, 0, 40], pos: [0, 0, 0.16], color: "#7dd3fc", metal: 0.35, rough: 0.14, emit: 1.1, opacity: 0.9 },
      { t: "torus", R: 0.56, r: 0.06, arc: 260, rot: [0, 0, 160], pos: [0, 0, 0.1], color: "#c084fc", metal: 0.35, rough: 0.14, emit: 1.2, opacity: 0.9 },
      { t: "torus", R: 0.4, r: 0.055, arc: 250, rot: [0, 0, 280], pos: [0, 0, 0.06], color: "#f0abfc", metal: 0.35, rough: 0.14, emit: 1.3, opacity: 0.9 },
      { t: "torus", R: 0.24, r: 0.05, arc: 230, rot: [0, 0, 60], pos: [0, 0, 0.04], color: "#ffe07a", metal: 0.4, rough: 0.12, emit: 1.4, opacity: 0.95 },
      // центр
      { t: "sphere", r: 0.3, pos: [0, 0, 0.06], color: "#e0f7ff", metal: 0.3, rough: 0.06, emit: 1.6 },
      { t: "sphere", r: 0.16, pos: [0, 0, 0.2], color: "#ffffff", emit: 2.0, metal: 0, rough: 0.05 },
      { t: "sphere", r: 0.5, pos: [0, 0, 0.02], color: "#7dd3fc", opacity: 0.22, emit: 1.2, metal: 0, rough: 0.2, clear: 0.2 },
      // частицы вихря
      { t: "ring", count: 16, radius: 0.64, plane: "xy", start: 10, z: 0.22, parts: [
        { t: "sphere", r: 0.05, pos: [0, 0, 0], color: "#e0f7ff", emit: 1.8, metal: 0.2, rough: 0.08 },
      ] },
      { t: "ring", count: 12, radius: 0.84, plane: "xy", start: 24, z: 0.16, parts: [
        { t: "sphere", r: 0.045, pos: [0, 0, 0], color: "#f0abfc", emit: 1.8, metal: 0.2, rough: 0.08 },
      ] },
      { t: "star", R: 0.2, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.9, 0.94, 0.32], color: "#e0f7ff", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.0, 0.56, 0.36, 0.065, "#fffbe0", 1.8], [-1.0, 0.62, 0.36, 0.06, "#e0f7ff", 1.7], [0.94, -0.5, 0.44, 0.055, "#f0abfc", 1.7], [-0.94, -0.54, 0.42, 0.05, "#fffbe0", 1.6], [0.16, 1.24, 0.18, 0.05, "#e0f7ff", 1.7], [-0.44, 1.1, 0.26, 0.045, "#c4b5fd", 1.6], [0.06, -1.22, 0.26, 0.045, "#7dd3fc", 1.5], [0.68, 0.14, 0.42, 0.045, "#fffbe0", 1.6]]),
    ],
  },

  blackhole: {
    yaw: -20,
    parts: [
      // свечение позади
      { t: "sphere", r: 0.78, pos: [0, 0, -0.14], color: "#f97316", metal: 0.2, rough: 0.25, emit: 0.75 },
      { t: "sphere", r: 0.94, pos: [0, 0, -0.2], color: "#fb923c", opacity: 0.38, emit: 0.8, metal: 0, rough: 0.25, clear: 0.2 },
      // аккреционный диск
      { t: "torus", R: 0.88, r: 0.07, rot: [66, 0, 10], pos: [0, 0, 0], color: "#ffe07a", ...GOLD, emit: 0.95 },
      { t: "torus", R: 1.02, r: 0.1, rot: [66, 0, 10], pos: [0, 0, 0], color: "#ff8a1e", metal: 0.35, rough: 0.16, emit: 0.85 },
      { t: "torus", R: 1.18, r: 0.08, rot: [66, 0, 10], pos: [0, 0, 0], color: "#f43f5e", metal: 0.35, rough: 0.16, emit: 0.75 },
      { t: "torus", R: 1.32, r: 0.05, rot: [66, 0, 10], pos: [0, 0, 0], color: "#a855f7", metal: 0.35, rough: 0.18, emit: 0.7, opacity: 0.92 },
      { t: "torus", R: 1.44, r: 0.03, rot: [66, 0, 10], pos: [0, 0, 0], color: "#38bdf8", metal: 0.3, rough: 0.2, emit: 0.75, opacity: 0.85 },
      // частицы диска
      ...stars([[1.04, 0.18, 0.34, 0.055, "#fff2b0", 1.7], [-1.02, -0.16, 0.38, 0.055, "#ffe07a", 1.7], [0.72, 0.38, 0.66, 0.05, "#ffd23f", 1.7], [-0.74, -0.36, -0.64, 0.05, "#ffb020", 1.7], [0.2, 0.44, 0.94, 0.045, "#fff6c8", 1.7], [-0.2, -0.44, -0.92, 0.045, "#ffe07a", 1.7], [0.9, 0.22, -0.52, 0.05, "#ffd23f", 1.6], [-0.88, -0.22, 0.58, 0.05, "#ffb020", 1.6], [0.46, 0.32, -0.84, 0.045, "#fff2b0", 1.6], [-0.48, -0.32, 0.86, 0.045, "#ffe07a", 1.6], [1.32, 0.1, 0.12, 0.045, "#ffb020", 1.6], [-1.3, -0.08, 0.16, 0.045, "#ffd23f", 1.6]]),
      // чёрная сфера
      { t: "sphere", r: 0.62, pos: [0, 0, 0.08], color: "#05040a", metal: 0.3, rough: 0.18, clear: 1 },
      // линзированное кольцо
      { t: "torus", R: 0.68, r: 0.05, pos: [0, 0, 0.14], color: "#ffe07a", ...GOLD, emit: 1.3 },
      { t: "torus", R: 0.76, r: 0.028, pos: [0, 0, 0.12], color: "#ffb020", metal: 0.35, rough: 0.16, emit: 1.1, opacity: 0.9 },
      { t: "sphere", r: [0.74, 0.08, 0.74], pos: [0, 0, 0.1], color: "#ffd23f", opacity: 0.32, emit: 0.9, metal: 0, rough: 0.2, clear: 0.2 },
      // дуги-линзы
      { t: "torus", R: 0.96, r: 0.035, arc: 250, rot: [0, 0, 50], pos: [0, 0, 0.16], color: "#f472b6", metal: 0.3, rough: 0.16, emit: 0.9 },
      { t: "torus", R: 1.12, r: 0.03, arc: 220, rot: [0, 0, 160], pos: [0, 0, 0.12], color: "#38bdf8", metal: 0.3, rough: 0.16, emit: 0.9 },
      // звёзды
      { t: "star", R: 0.18, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.94, 0.94, 0.32], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.04, 0.52, 0.38, 0.065, "#ffe07a", 1.7], [-1.04, 0.58, 0.36, 0.06, "#f0abfc", 1.7], [0.96, -0.52, 0.42, 0.055, "#fb923c", 1.7], [-0.98, -0.56, 0.4, 0.05, "#fffbe0", 1.6], [0.16, 1.32, 0.18, 0.05, "#e0f7ff", 1.7], [-0.48, 1.16, 0.26, 0.045, "#c4b5fd", 1.6], [0.5, -1.04, 0.36, 0.045, "#ffe07a", 1.6], [-0.4, -1.08, 0.34, 0.04, "#f0abfc", 1.5], [0.0, 1.54, 0.12, 0.045, "#fff6c8", 1.6]]),
    ],
  },

  starcrown: {
    yaw: -22,
    parts: [
      // сияние и лучи
      { t: "sphere", r: 1.0, pos: [0, 0.32, -0.36], color: "#7c3aed", opacity: 0.2, emit: 0.55, metal: 0, rough: 0.3, clear: 0.2 },
      { t: "ring", count: 12, radius: 0.78, plane: "xy", pos: [0, 0.32, -0.28], parts: [
        { t: "petal", len: 0.44, wid: 0.16, depth: 0.05, rot: [0, 0, 0], color: "#f59e0b", metal: 0.4, rough: 0.2, emit: 0.45, clear: 0.5 },
      ] },
      // корона
      { t: "cyl", rt: 0.64, rb: 0.74, h: 0.42, pos: [0, -0.38, 0], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.78, r: 0.09, pos: [0, -0.6, 0], rot: [90, 0, 0], color: "#f5b81e", ...GOLD, emit: 0.2 },
      { t: "torus", R: 0.66, r: 0.07, pos: [0, -0.17, 0], rot: [90, 0, 0], color: "#ffd24a", ...GOLD, emit: 0.25 },
      { t: "sphere", r: [0.6, 0.46, 0.6], pos: [0, 0.16, 0], color: "#1e3a8a", metal: 0.35, rough: 0.3, clear: 0.8, emit: 0.08 },
      // зубцы с звёздами
      { t: "ring", count: 5, radius: 0.6, plane: "xz", y: -0.17, parts: [
        { t: "cone", r: 0.17, h: 0.66, pos: [0, 0.34, 0], color: "#f0b21e", ...GOLD, emit: 0.25 },
        { t: "star", R: 0.15, points: 5, depth: 0.045, bevel: 0.015, pos: [0, 0.72, 0.02], color: "#ffe07a", emit: 0.8, metal: 0.55, rough: 0.1 },
      ] },
      // камни на ободе
      { t: "ring", count: 8, radius: 0.8, plane: "xz", start: 22.5, y: -0.38, parts: [
        { t: "sphere", r: 0.09, pos: [0, 0, 0.03], color: "#e11d48", metal: 0.42, rough: 0.05, clear: 1, emit: 0.55 },
      ] },
      { t: "ring", count: 8, radius: 0.8, plane: "xz", start: 0, y: -0.38, parts: [
        { t: "sphere", r: 0.08, pos: [0, 0, 0.03], color: "#2563eb", metal: 0.42, rough: 0.05, clear: 1, emit: 0.55 },
      ] },
      // большая звезда (с тёмно-золотой подложкой)
      { t: "star", R: 0.68, points: 5, depth: 0.14, bevel: 0.05, pos: [0, 0.78, 0.1], color: "#c97a12", metal: 0.85, rough: 0.2, emit: 0.2 },
      { t: "star", R: 0.62, points: 5, depth: 0.16, bevel: 0.05, pos: [0, 0.78, 0.13], color: "#ffcf3f", ...GOLD, emit: 0.55 },
      { t: "star", R: 0.38, points: 5, depth: 0.1, bevel: 0.035, pos: [0, 0.78, 0.26], color: "#fff2b0", metal: 0.5, rough: 0.1, emit: 0.85 },
      { t: "sphere", r: 0.14, pos: [0, 0.78, 0.38], color: "#38bdf8", metal: 0.42, rough: 0.04, clear: 1, emit: 0.9 },
      { t: "sphere", r: 0.055, pos: [0.08, 0.84, 0.43], color: "#ffffff", emit: 1.7, metal: 0, rough: 0.04 },
      // орбиты и звёзды
      { t: "torus", R: 1.08, r: 0.032, rot: [70, 0, 12], pos: [0, 0.44, 0], color: "#e8a51c", ...GOLD, emit: 0.45, opacity: 0.9 },
      { t: "torus", R: 1.22, r: 0.022, rot: [62, 0, -18], pos: [0, 0.44, 0], color: "#38bdf8", metal: 0.35, rough: 0.18, emit: 0.55 },
      { t: "ring", count: 10, radius: 1.08, plane: "xy", start: 12, z: 0.06, pos: [0, 0.44, 0], parts: [
        { t: "star", R: 0.085, points: 5, depth: 0.03, bevel: 0.01, color: "#ffe07a", emit: 1.4, metal: 0.45, rough: 0.1 },
      ] },
      // полумесяцы
      { t: "extrude", pts: crescentPts(0.3, 0.24, 0.14, 14), depth: 0.06, bevel: 0.02, pos: [0.86, 0.14, 0.06], rot: [0, 0, -26], color: "#f5b81e", emit: 0.75, metal: 0.5, rough: 0.14, sym: true },
      // звёздная пыль
      { t: "star", R: 0.2, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.92, 1.06, 0.32], color: "#fffbe0", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.04, 0.66, 0.38, 0.065, "#ffe07a", 1.7], [-1.02, 0.68, 0.38, 0.06, "#e0f7ff", 1.6], [0.96, -0.46, 0.44, 0.055, "#fffbe0", 1.6], [-0.94, -0.44, 0.42, 0.05, "#ffe9b0", 1.5], [0.16, 1.56, 0.16, 0.05, "#fffbe0", 1.7], [-0.52, 1.28, 0.28, 0.045, "#c4b5fd", 1.6], [0.08, -0.86, 0.42, 0.045, "#e0f7ff", 1.5], [0.78, 0.34, 0.4, 0.05, "#ffe07a", 1.6], [-0.74, 0.28, 0.42, 0.045, "#e0f7ff", 1.5]]),
    ],
  },

  empire: {
    yaw: -22,
    parts: [
      // облака снизу
      { t: "sphere", r: [0.46, 0.2, 0.32], pos: [-0.7, -1.1, 0.2], color: "#dbe6ff", opacity: 0.82, emit: 0.1, metal: 0.02, rough: 0.5 },
      { t: "sphere", r: [0.38, 0.17, 0.26], pos: [0.66, -1.14, 0.14], color: "#eaf1ff", opacity: 0.82, emit: 0.1, metal: 0.02, rough: 0.5 },
      { t: "sphere", r: [0.34, 0.16, 0.24], pos: [0.1, -1.22, -0.2], color: "#dbe6ff", opacity: 0.78, emit: 0.1, metal: 0.02, rough: 0.5 },
      // парящий остров
      { t: "icosa", r: 0.72, detail: 1, pos: [0, -0.8, 0], flat: true, color: "#33245c", metal: 0.25, rough: 0.5, clear: 0.2 },
      { t: "icosa", r: 0.32, detail: 1, pos: [0, -1.28, 0.02], flat: true, color: "#44306e", metal: 0.22, rough: 0.5 },
      { t: "icosa", r: 0.18, detail: 0, pos: [0.62, -1.0, 0.3], flat: true, color: "#3a2a68", metal: 0.25, rough: 0.5 },
      { t: "icosa", r: 0.16, detail: 0, pos: [-0.66, -0.96, 0.3], flat: true, color: "#3a2a68", metal: 0.25, rough: 0.5 },
      { t: "torus", R: 0.84, r: 0.075, pos: [0, -0.6, 0], rot: [90, 0, 0], color: "#e8a51c", ...GOLD, emit: 0.25 },
      // платформа
      { t: "cyl", rt: 0.86, rb: 0.92, h: 0.18, pos: [0, -0.52, 0], color: "#fff1d6", metal: 0.15, rough: 0.32, clear: 0.7 },
      { t: "cyl", rt: 0.78, rb: 0.86, h: 0.14, pos: [0, -0.4, 0], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.84, r: 0.05, pos: [0, -0.36, 0], rot: [90, 0, 0], color: "#ffd24a", ...GOLD },
      // ступени и ковёр
      { t: "rbox", w: 0.62, h: 0.1, d: 0.24, rad: 0.03, bevel: 0.02, pos: [0, -0.44, 0.94], color: "#f5ead3", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 0.78, h: 0.1, d: 0.24, rad: 0.03, bevel: 0.02, pos: [0, -0.52, 1.1], color: "#e2d5b8", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 0.3, h: 0.045, d: 0.5, rad: 0.02, bevel: 0.01, pos: [0, -0.37, 0.94], color: "#b3123f", metal: 0.1, rough: 0.45 },
      // дворец
      { t: "rbox", w: 1.0, h: 0.52, d: 0.62, rad: 0.05, bevel: 0.04, pos: [0, -0.12, 0], color: "#fff1d6", metal: 0.15, rough: 0.34, clear: 0.75 },
      { t: "rbox", w: 1.02, h: 0.1, d: 0.64, rad: 0.03, bevel: 0.02, pos: [0, 0.12, 0], color: "#e8a51c", ...GOLD },
      { t: "row", count: 5, dx: 0.2, parts: [
        { t: "cyl", rt: 0.055, rb: 0.065, h: 0.46, pos: [-0.4, -0.12, 0.36], color: "#fff1d6", metal: 0.2, rough: 0.3 },
        { t: "sphere", r: 0.065, pos: [-0.4, 0.12, 0.36], color: "#e8a51c", ...GOLD, emit: 0.2 },
      ] },
      { t: "rbox", w: 0.32, h: 0.44, d: 0.08, rad: 0.14, bevel: 0.03, pos: [0, -0.2, 0.36], color: "#3a2418", metal: 0.2, rough: 0.4 },
      { t: "torus", R: 0.2, r: 0.05, arc: 180, pos: [0, 0.0, 0.42], color: "#e8a51c", ...GOLD },
      { t: "sphere", r: [0.2, 0.3, 0.06], pos: [0, -0.2, 0.42], color: "#ffd23f", opacity: 0.55, emit: 1.0, metal: 0, rough: 0.3 },
      { t: "row", count: 2, dx: 0.4, parts: [
        { t: "rbox", w: 0.09, h: 0.16, d: 0.04, rad: 0.04, bevel: 0.015, pos: [-0.2, 0.02, 0.36], color: "#ffe07a", emit: 1.15, metal: 0.3, rough: 0.15 },
      ] },
      // купол и шпиль
      { t: "sphere", r: [0.5, 0.46, 0.5], pos: [0, 0.44, 0], color: "#e8a51c", metal: 0.9, rough: 0.14, clear: 0.9, emit: 0.25 },
      { t: "torus", R: 0.48, r: 0.06, pos: [0, 0.22, 0], rot: [90, 0, 0], color: "#ffd24a", ...GOLD, emit: 0.25 },
      { t: "cyl", rt: 0.12, rb: 0.2, h: 0.22, pos: [0, 0.9, 0], color: "#e8a51c", ...GOLD },
      { t: "sphere", r: 0.1, pos: [0, 1.04, 0], color: "#ffe07a", ...GOLD, emit: 0.35 },
      { t: "star", R: 0.2, points: 5, depth: 0.06, bevel: 0.02, pos: [0, 1.24, 0.02], color: "#ffcf3f", ...GOLD, emit: 0.8 },
      { t: "sphere", r: 0.065, pos: [0, 1.48, 0.02], color: "#e11d48", emit: 1.6, metal: 0.2, rough: 0.06 },
      // боковые крылья и купола
      { t: "rbox", w: 0.32, h: 0.42, d: 0.5, rad: 0.05, bevel: 0.035, pos: [0.68, -0.16, 0], color: "#fff1d6", metal: 0.15, rough: 0.34, clear: 0.75, sym: true },
      { t: "sphere", r: [0.26, 0.24, 0.26], pos: [0.68, 0.14, 0], color: "#e8a51c", metal: 0.9, rough: 0.14, emit: 0.22, sym: true },
      { t: "cone", r: 0.09, h: 0.24, pos: [0.68, 0.46, 0], color: "#ffcf3f", ...GOLD, emit: 0.25, sym: true },
      { t: "sphere", r: 0.07, pos: [0.68, 0.62, 0], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "star", R: 0.1, points: 5, depth: 0.03, bevel: 0.01, pos: [0.68, 0.78, 0.02], color: "#fff2b0", emit: 0.7, metal: 0.5, rough: 0.1, sym: true },
      { t: "rbox", w: 0.085, h: 0.14, d: 0.04, rad: 0.035, bevel: 0.015, pos: [0.62, -0.12, 0.3], color: "#ffe07a", emit: 1.1, metal: 0.3, rough: 0.15, sym: true },
      { t: "rbox", w: 0.085, h: 0.14, d: 0.04, rad: 0.035, bevel: 0.015, pos: [0.76, -0.12, 0.3], color: "#ffe07a", emit: 1.1, metal: 0.3, rough: 0.15, sym: true },
      // минареты
      { t: "cyl", rt: 0.1, rb: 0.14, h: 1.0, pos: [0.92, 0.18, -0.06], color: "#fff1d6", metal: 0.18, rough: 0.32, sym: true },
      { t: "torus", R: 0.14, r: 0.04, pos: [0.92, 0.5, -0.06], rot: [90, 0, 0], color: "#e8a51c", ...GOLD, sym: true },
      { t: "cone", r: 0.2, h: 0.34, pos: [0.92, 0.86, -0.06], color: "#2563eb", metal: 0.35, rough: 0.22, clear: 0.85, sym: true },
      { t: "sphere", r: 0.06, pos: [0.92, 1.06, -0.06], color: "#ffe07a", ...GOLD, emit: 0.35, sym: true },
      { t: "rod", from: [0.92, 1.06, -0.06], to: [0.92, 1.3, -0.06], r: 0.022, color: "#e8a51c", ...GOLD, sym: true },
      { t: "rbox", w: 0.2, h: 0.13, d: 0.025, rad: 0.02, bevel: 0.01, pos: [1.01, 1.24, -0.06], color: "#e11d48", metal: 0.2, rough: 0.3, sym: true },
      // сады
      { t: "cone", r: 0.13, h: 0.34, pos: [-0.74, -0.22, 0.34], color: "#1f8f52", metal: 0.12, rough: 0.4 },
      { t: "cone", r: 0.11, h: 0.28, pos: [-0.64, -0.18, 0.46], color: "#2aa862", metal: 0.12, rough: 0.4 },
      { t: "cone", r: 0.12, h: 0.3, pos: [0.74, -0.22, 0.34], color: "#1f8f52", metal: 0.12, rough: 0.4 },
      { t: "star", R: 0.12, points: 5, depth: 0.035, bevel: 0.012, pos: [0, -0.5, 0.56], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // ореол-кольца позади
      { t: "torus", R: 1.06, r: 0.03, pos: [0, 0.34, -0.44], color: "#e8a51c", ...GOLD, emit: 0.45 },
      { t: "torus", R: 1.24, r: 0.022, pos: [0, 0.34, -0.48], color: "#38bdf8", metal: 0.35, rough: 0.18, emit: 0.55 },
      { t: "ring", count: 8, radius: 1.06, plane: "xy", start: 12, z: -0.42, pos: [0, 0.34, 0], parts: [
        { t: "star", R: 0.075, points: 5, depth: 0.03, bevel: 0.01, color: "#ffe07a", emit: 1.3, metal: 0.45, rough: 0.1 },
      ] },
      { t: "star", R: 0.19, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [0.98, 1.1, 0.34], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.06, 0.72, 0.38, 0.065, "#fffbe0", 1.7], [-1.04, 0.8, 0.38, 0.06, "#e0f7ff", 1.6], [0.96, -0.56, 0.46, 0.055, "#fffbe0", 1.6], [-0.94, -0.54, 0.44, 0.05, "#ffe9b0", 1.5], [0.16, 1.66, 0.16, 0.05, "#fffbe0", 1.7], [-0.56, 1.44, 0.28, 0.045, "#c4b5fd", 1.6], [0.08, -1.38, 0.36, 0.05, "#e0f7ff", 1.5], [0.56, 1.12, 0.32, 0.045, "#ffe07a", 1.5], [-0.86, 1.06, 0.3, 0.045, "#fffbe0", 1.5]]),
    ],
  },

  legend: {
    yaw: -20,
    parts: [
      // сияние
      { t: "sphere", r: 1.2, pos: [0, 0.06, -0.5], color: "#6d28d9", opacity: 0.18, emit: 0.5, metal: 0, rough: 0.3, clear: 0.2 },
      // лучи-солнце
      { t: "ring", count: 16, radius: 0.94, plane: "xy", pos: [0, 0.06, -0.34], parts: [
        { t: "petal", len: 0.46, wid: 0.17, depth: 0.06, rot: [0, 0, 0], color: "#e8a51c", ...GOLD, emit: 0.35, clear: 0.5 },
      ] },
      // восьмиконечная звезда-фон
      { t: "star", R: 1.1, points: 8, inner: 0.46, depth: 0.14, bevel: 0.045, pos: [0, 0.06, -0.24], color: "#c98a14", metal: 0.85, rough: 0.18, emit: 0.12 },
      { t: "star", R: 0.92, points: 8, inner: 0.46, depth: 0.1, bevel: 0.035, pos: [0, 0.06, -0.14], color: "#f0b21e", metal: 0.88, rough: 0.14, emit: 0.28 },
      // лавровый венок: золото + изумруд
      { t: "ring", count: 18, radius: 0.88, plane: "xy", pos: [0, 0.06, 0.0], parts: [
        { t: "leaf", len: 0.46, wid: 0.23, depth: 0.06, rot: [0, 0, 62], color: "#e8a51c", ...GOLD, emit: 0.18, double: true },
        { t: "leaf", len: 0.38, wid: 0.2, depth: 0.055, rot: [0, 0, 118], pos: [0, 0.02, 0.04], color: "#1f8f52", metal: 0.18, rough: 0.28, clear: 0.7, emit: 0.12, double: true },
      ] },
      { t: "ring", count: 18, radius: 0.95, plane: "xy", start: 10, z: 0.04, parts: [
        { t: "sphere", r: 0.06, pos: [0, 0.04, 0], color: "#ffd24a", ...GOLD, emit: 0.4 },
      ] },
      // медальон
      { t: "cyl", rt: 0.58, rb: 0.58, h: 0.14, pos: [0, 0.1, 0.12], rot: [90, 0, 0], color: "#16296b", metal: 0.45, rough: 0.2, clear: 0.9 },
      { t: "torus", R: 0.58, r: 0.085, pos: [0, 0.1, 0.16], color: "#e8a51c", ...GOLD },
      { t: "torus", R: 0.47, r: 0.035, pos: [0, 0.1, 0.21], color: "#ffd24a", ...GOLD, emit: 0.3 },
      { t: "sphere", r: [0.52, 0.52, 0.06], pos: [0, 0.1, 0.2], color: "#1b2f7a", metal: 0.35, rough: 0.25, clear: 0.85 },
      { t: "torus", R: 0.52, r: 0.025, pos: [0, 0.1, 0.25], color: "#ffd24a", ...GOLD, emit: 0.4 },
      // камни по ободу
      { t: "ring", count: 6, radius: 0.58, plane: "xy", start: 0, z: 0.22, pos: [0, 0.1, 0], parts: [
        { t: "sphere", r: 0.085, pos: [0, 0, 0], color: "#e11d48", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      { t: "ring", count: 6, radius: 0.58, plane: "xy", start: 20, z: 0.22, pos: [0, 0.1, 0], parts: [
        { t: "sphere", r: 0.075, pos: [0, 0, 0], color: "#10b981", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      { t: "ring", count: 6, radius: 0.58, plane: "xy", start: 40, z: 0.22, pos: [0, 0.1, 0], parts: [
        { t: "sphere", r: 0.07, pos: [0, 0, 0], color: "#3b82f6", metal: 0.42, rough: 0.05, clear: 1, emit: 0.6 },
      ] },
      // монограмма S (тёмная подложка + золото)
      { t: "torus", R: 0.21, r: 0.074, arc: 235, rot: [0, 0, 35], pos: [0, 0.37, 0.31], color: "#6b3f0a", metal: 0.7, rough: 0.3 },
      { t: "torus", R: 0.21, r: 0.074, arc: 235, rot: [0, 0, 215], pos: [0, -0.17, 0.31], color: "#6b3f0a", metal: 0.7, rough: 0.3 },
      { t: "rod", from: [0, 0.16, 0.31], to: [0, -0.04, 0.31], r: 0.074, color: "#6b3f0a", metal: 0.7, rough: 0.3 },
      { t: "torus", R: 0.21, r: 0.06, arc: 235, rot: [0, 0, 35], pos: [0, 0.37, 0.35], color: "#ffd24a", ...GOLD, emit: 0.6 },
      { t: "torus", R: 0.21, r: 0.06, arc: 235, rot: [0, 0, 215], pos: [0, -0.17, 0.35], color: "#ffd24a", ...GOLD, emit: 0.6 },
      { t: "rod", from: [0, 0.16, 0.35], to: [0, -0.04, 0.35], r: 0.06, color: "#ffd24a", ...GOLD, emit: 0.6 },
      // корона над медальоном (тёмно-красная подложка + золото)
      { t: "extrude", shape: "crown", w: 0.82, h: 0.5, spikes: 5, depth: 0.1, bevel: 0.03, pos: [0, 0.9, 0.02], color: "#8f1234", metal: 0.35, rough: 0.3 },
      { t: "extrude", shape: "crown", w: 0.74, h: 0.46, spikes: 5, depth: 0.12, bevel: 0.04, pos: [0, 0.9, 0.1], color: "#f0b21e", ...GOLD, emit: 0.35 },
      { t: "sphere", r: 0.08, pos: [0, 0.76, 0.24], color: "#e11d48", emit: 0.65, metal: 0.4, rough: 0.06 },
      { t: "sphere", r: 0.065, pos: [0.2, 0.76, 0.23], color: "#38bdf8", emit: 0.6, metal: 0.4, rough: 0.06, sym: true },
      { t: "sphere", r: 0.06, pos: [0.288, 1.14, 0.14], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.06, pos: [0.144, 1.14, 0.14], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.07, pos: [0, 1.16, 0.14], color: "#fff2b0", ...GOLD, emit: 0.6 },
      { t: "sphere", r: 0.06, pos: [-0.144, 1.14, 0.14], color: "#ffe07a", ...GOLD, emit: 0.5 },
      { t: "sphere", r: 0.06, pos: [-0.288, 1.14, 0.14], color: "#ffe07a", ...GOLD, emit: 0.5 },
      // лента
      { t: "rbox", w: 1.06, h: 0.24, d: 0.07, rad: 0.05, bevel: 0.025, pos: [0, -0.98, 0.12], color: "#b3123f", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 1.06, h: 0.05, d: 0.08, rad: 0.02, bevel: 0.01, pos: [0, -0.89, 0.14], color: "#e8a51c", ...GOLD },
      { t: "rbox", w: 1.06, h: 0.05, d: 0.08, rad: 0.02, bevel: 0.01, pos: [0, -1.07, 0.14], color: "#e8a51c", ...GOLD },
      { t: "rbox", w: 0.27, h: 0.5, d: 0.07, rad: 0.05, bevel: 0.025, pos: [0.36, -1.24, 0.08], rot: [0, 0, 12], color: "#b3123f", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 0.27, h: 0.5, d: 0.07, rad: 0.05, bevel: 0.025, pos: [-0.36, -1.24, 0.08], rot: [0, 0, -12], color: "#b3123f", metal: 0.15, rough: 0.35 },
      { t: "rbox", w: 0.28, h: 0.08, d: 0.08, rad: 0.03, bevel: 0.015, pos: [0.41, -1.5, 0.09], rot: [0, 0, 12], color: "#e8a51c", ...GOLD },
      { t: "rbox", w: 0.28, h: 0.08, d: 0.08, rad: 0.03, bevel: 0.015, pos: [-0.41, -1.5, 0.09], rot: [0, 0, -12], color: "#e8a51c", ...GOLD },
      { t: "star", R: 0.14, points: 5, depth: 0.05, bevel: 0.016, pos: [0, -0.98, 0.2], color: "#ffcf3f", emit: 0.7, metal: 0.55, rough: 0.1 },
      // орбиты
      { t: "torus", R: 1.18, r: 0.026, rot: [70, 0, -12], pos: [0, 0.2, 0], color: "#e8a51c", ...GOLD, emit: 0.45, opacity: 0.9 },
      { t: "torus", R: 1.34, r: 0.02, rot: [64, 0, 16], pos: [0, 0.2, 0], color: "#38bdf8", metal: 0.35, rough: 0.18, emit: 0.55 },
      // блёстки
      { t: "star", R: 0.22, points: 4, inner: 0.28, depth: 0.04, bevel: 0.012, pos: [0.94, 1.16, 0.34], color: "#fffbe0", emit: 2.0, metal: 0.2, rough: 0.08 },
      { t: "star", R: 0.16, points: 4, inner: 0.3, depth: 0.04, bevel: 0.012, pos: [-0.98, 0.86, 0.32], color: "#fff6c8", emit: 1.9, metal: 0.2, rough: 0.08 },
      ...stars([[1.16, 0.6, 0.38, 0.07, "#fffbe0", 1.8], [-1.14, 0.56, 0.38, 0.065, "#ffe9b0", 1.7], [1.04, -0.52, 0.44, 0.06, "#fffbe0", 1.7], [-1.02, -0.54, 0.42, 0.055, "#ffe9b0", 1.6], [0.16, 1.56, 0.16, 0.055, "#fffbe0", 1.7], [-0.56, 1.38, 0.28, 0.05, "#c4b5fd", 1.6], [0.06, -1.62, 0.34, 0.05, "#e0f7ff", 1.6], [0.76, 0.26, 0.46, 0.055, "#fff6c8", 1.7], [-0.78, 0.22, 0.46, 0.05, "#e0f7ff", 1.6], [0.6, -1.06, 0.42, 0.05, "#ffe07a", 1.5], [-0.6, -1.06, 0.42, 0.045, "#fffbe0", 1.5]]),
    ],
  },
};
