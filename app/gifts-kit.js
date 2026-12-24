/* Sandi 2.4 — 3D-кит для подарков (Three.js): примитивы, материалы, студия, сборка модели из рецепта.
   Рецепты (gifts-recipes-*.js) — это декларативные списки частей. Один рецепт = один подарок (id = id подарка).
   ES-модуль; используется и для рендера PNG (harness), и для интерактивного 3D-просмотра в вебе. */
import * as THREE from "./three.module.min.js";

const DEG = Math.PI / 180;

/* ---------------- материалы ---------------- */
function makeMaterial(p) {
  const color = new THREE.Color(p.color || "#cccccc");
  const m = new THREE.MeshPhysicalMaterial({
    color,
    metalness: p.metal == null ? 0.12 : +p.metal,
    roughness: p.rough == null ? 0.3 : +p.rough,
    clearcoat: p.clear == null ? 0.85 : +p.clear,
    clearcoatRoughness: 0.14,
    flatShading: !!p.flat,
    transparent: p.opacity != null && p.opacity < 1,
    opacity: p.opacity == null ? 1 : +p.opacity,
    side: p.double ? THREE.DoubleSide : THREE.FrontSide,
    envMapIntensity: p.env == null ? 1 : +p.env,
    emissive: new THREE.Color(p.emitColor || p.color || "#000000"),
    emissiveIntensity: p.emit ? +p.emit : 0,
  });
  if (p.opacity != null && p.opacity < 1) m.depthWrite = false;
  return m;
}

/* ---------------- геометрия ---------------- */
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

/* ---------------- сборка ---------------- */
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
  // материалы/геометрии — в общий контейнер для dispose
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

/* ---------------- студия ---------------- */
function makeEnvTexture(renderer) {
  const c = document.createElement("canvas");
  c.width = 1024; c.height = 512;
  const x = c.getContext("2d");
  const sky = x.createLinearGradient(0, 0, 0, 512);
  sky.addColorStop(0, "#ffffff");
  sky.addColorStop(0.38, "#e9efff");
  sky.addColorStop(0.55, "#b9c6ff");
  sky.addColorStop(0.72, "#3b3f78");
  sky.addColorStop(1, "#14172e");
  x.fillStyle = sky; x.fillRect(0, 0, 1024, 512);
  const blob = (cx, cy, r, col, a) => {
    const g = x.createRadialGradient(cx, cy, 0, cx, cy, r);
    g.addColorStop(0, col); g.addColorStop(1, "rgba(0,0,0,0)");
    x.globalAlpha = a; x.fillStyle = g; x.beginPath(); x.arc(cx, cy, r, 0, Math.PI * 2); x.fill(); x.globalAlpha = 1;
  };
  blob(760, 130, 210, "#fff8e6", 1);
  blob(210, 170, 200, "#cfe0ff", 0.95);
  blob(520, 360, 260, "#ffd9ec", 0.45);
  blob(940, 330, 150, "#b8ffd9", 0.4);
  const tex = new THREE.CanvasTexture(c);
  tex.mapping = THREE.EquirectangularReflectionMapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  return tex;
}

export function createStage(canvas, size = 448) {
  const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true, preserveDrawingBuffer: true, powerPreference: "high-performance" });
  renderer.setPixelRatio(1);
  renderer.setSize(size, size, false);
  renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.06;
  renderer.outputColorSpace = THREE.SRGBColorSpace;
  const scene = new THREE.Scene();
  scene.environment = makeEnvTexture(renderer);
  scene.environmentIntensity = 0.85;
  const camera = new THREE.PerspectiveCamera(31, 1, 0.1, 100);
  camera.position.set(0, 0.62, 5.75);
  camera.lookAt(0, -0.02, 0);
  const key = new THREE.DirectionalLight(0xffffff, 2.1); key.position.set(3.2, 5.2, 4.2); scene.add(key);
  const rim = new THREE.DirectionalLight(0x9db4ff, 1.7); rim.position.set(-4.2, 2.4, -3.2); scene.add(rim);
  const warm = new THREE.DirectionalLight(0xffd9c2, 0.9); warm.position.set(0.5, -2.2, 3.6); scene.add(warm);
  scene.add(new THREE.AmbientLight(0xffffff, 0.35));
  return { renderer, scene, camera, canvas, size, key, rim, warm };
}

export function renderRecipePng(stage, recipe, yawDeg = -24, size, canvasOut) {
  const canvas = canvasOut || stage.canvas;
  const sizeOut = size || stage.size;
  const prevSize = stage.size;
  if (sizeOut !== prevSize || stage.renderer.domElement !== canvas) {
    stage.renderer.setSize(sizeOut, sizeOut, false);
    stage.size = sizeOut;
  }
  const raw = buildRawGroup(recipe);
  const outer = fitGroup(raw);
  const yaw = new THREE.Group();
  yaw.add(outer);
  yaw.rotation.y = (recipe && recipe.yaw != null ? recipe.yaw : yawDeg) * DEG;
  stage.scene.add(yaw);
  stage.renderer.render(stage.scene, stage.camera);
  const url = canvas.toDataURL("image/png");
  stage.scene.remove(yaw);
  disposeGroup(yaw);
  return url;
}

export { THREE, DEG, makeMaterial };
