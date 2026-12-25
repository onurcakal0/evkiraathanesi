import * as THREE from "three";
import { ItemId, PORTIONS } from "./kantin";
import { X, Y, Z } from "./stage";

// Kantin ürünlerinin 3D hâli (Props.swift ve KantinProps.swift ile aynı ölçüler). Yenip içilenler `portion` azaldıkça eksilir.

type P2 = [number, number];
type P3 = [number, number, number];
const turn = (axis: THREE.Vector3, angle: number) => new THREE.Quaternion().setFromAxisAngle(axis, angle);

function material(color: number, roughness: number, metalness = 0, opacity = 1): THREE.MeshStandardMaterial {
  return new THREE.MeshStandardMaterial({ color, roughness, metalness, side: THREE.DoubleSide, transparent: opacity < 1, opacity });
}

/** Yan kesiti (yarıçap, yükseklik) dikey eksen etrafında döndürür. */
const lathe = (profile: P2[]) => new THREE.LatheGeometry(profile.map(([r, y]) => new THREE.Vector2(Math.max(r, 0.0001), y)), 40);

/** Catmull-Rom ile yumuşatılmış kesit. */
function smooth(points: P2[], steps = 7): P2[] {
  const result: P2[] = [];
  for (let i = 0; i < points.length - 1; i++) {
    const a = points[Math.max(0, i - 1)]!, b = points[i]!, c = points[i + 1]!, d = points[Math.min(points.length - 1, i + 2)]!;
    for (let s = 0; s < steps; s++) {
      const t = s / steps, h1 = 2 * t ** 3 - 3 * t * t + 1, h2 = t ** 3 - 2 * t * t + t, h3 = -2 * t ** 3 + 3 * t * t, h4 = t ** 3 - t * t;
      const at = (k: 0 | 1) => h1 * b[k] + (h2 * (c[k] - a[k])) / 2 + h3 * c[k] + (h4 * (d[k] - b[k])) / 2;
      result.push([at(0), at(1)]);
    }
  }
  return [...result, points.at(-1)!];
}

/** Her açılışta aynı dağılımı veren küçük rastgelelik kaynağı. */
function seeded(seed: number): (low: number, high: number) => number {
  let state = Math.imul(seed, 2_654_435_761) | 1;
  return (low, high) => {
    state ^= state << 13; state ^= state >>> 17; state ^= state << 5;
    return low + ((high - low) * (state & 0xffff)) / 65535;
  };
}

class Model extends THREE.Group {
  put(geometry: THREE.BufferGeometry, m: THREE.Material, at: P3 = [0, 0, 0], q?: THREE.Quaternion, parent: THREE.Object3D = this): THREE.Mesh {
    const mesh = new THREE.Mesh(geometry, m);
    mesh.position.set(...at);
    if (q) mesh.quaternion.copy(q);
    mesh.castShadow = mesh.receiveShadow = !m.transparent;
    parent.add(mesh);
    return mesh;
  }
}

const GLASS: P2[] = [[0.17, 0.05], [0.235, 0.12], [0.245, 0.24], [0.185, 0.42], [0.2, 0.6], [0.265, 0.8]];

/** Tabağıyla ince belli bardak. `level` içeceğin doluluğudur (0-1). */
export function teaGlass(level = 1, color = 0xa62a08, glow = 0x4a0e02): THREE.Group {
  const root = new Model();
  root.put(lathe([[0.28, 0], [0.46, 0.075], [0.48, 0.09], [0.46, 0.085], [0.3, 0.03], [0.22, 0.015], [0, 0.015]]), material(0xf4efe6, 0.25));
  root.put(lathe([[0.445, 0.087], [0.4, 0.071]]), material(0xb3202a, 0.3));
  root.put(new THREE.CapsuleGeometry(0.018, 0.58, 4, 10), material(0xc9ccd2, 0.2, 1), [0.34, 0.11, 0.1], turn(X, Math.PI / 2).multiply(turn(Z, 0.25)));
  if (level > 0) {
    const tea = smooth(GLASS).map(([r, y]): P2 => [r - 0.018, y + 0.012]).filter(([, y]) => y < 0.1 + 0.6 * level);
    const liquid = material(color, 0.12);
    liquid.emissive.setHex(glow);
    root.put(lathe([[0, tea[0]![1]], ...tea, [0, tea.at(-1)![1]]]), liquid);
  }
  const clear = new THREE.MeshPhongMaterial({ color: 0xedf7ff, specular: 0xffffff, shininess: 90, transparent: true, opacity: level > 0 ? 0.16 : 0.26, side: THREE.DoubleSide, depthWrite: false });
  root.put(lathe([[0, 0.05], ...smooth(GLASS)]), clear).renderOrder = 5;
  root.put(new THREE.TorusGeometry(0.265, 0.007, 8, 40), material(0xe8c766, 0.25, 0.8), [0, 0.8, 0], turn(X, Math.PI / 2));
  return root;
}

function plate(root: Model, r: number): void {
  root.put(lathe([[r * 0.6, 0], [r * 0.97, 0.07], [r, 0.085], [r * 0.96, 0.08], [r * 0.62, 0.025], [0, 0.02]]), material(0xf6f2ea, 0.25));
  root.put(lathe([[r * 0.93, 0.076], [r * 0.84, 0.062]]), material(0x1f4e9e, 0.3));
}

function crumbs(root: Model, m: THREE.Material): void {
  const random = seeded(3);
  for (let i = 0; i < 12; i++) root.put(new THREE.SphereGeometry(random(0.008, 0.02), 8, 6), m, [random(-0.3, 0.3), 0.045, random(-0.3, 0.3)]);
}

function coffee(level: number): THREE.Group {
  const root = new Model(), china = material(0xf7f3ea, 0.18);
  plate(root, 0.44);
  root.put(lathe([[0.13, 0.03], [0.17, 0.06], [0.22, 0.2], [0.245, 0.38], [0.225, 0.38], [0.2, 0.21], [0.15, 0.08], [0, 0.07]]), china);
  root.put(lathe([[0.238, 0.29], [0.243, 0.33]]), material(0xc9972b, 0.3, 0.7));
  root.put(new THREE.TorusGeometry(0.085, 0.02, 10, 24), china, [0.3, 0.23, 0]);
  // İçtikçe alçalır; bitince dipte telve kalır.
  const y = 0.09 + 0.25 * level, radius = 0.15 + (y - 0.08) * 0.24;
  root.put(new THREE.CylinderGeometry(radius, radius, 0.012, 32), material(level > 0 ? 0x4a2a16 : 0x1e0f07, 0.5), [0, y, 0]);
  if (level > 0) root.put(new THREE.TorusGeometry(radius * 0.86, 0.012, 8, 32), material(0x9a6a3c, 0.8), [0, y + 0.004, 0], turn(X, Math.PI / 2));
  root.put(new THREE.BoxGeometry(0.12, 0.09, 0.12), material(0xe88fa0, 0.7), [-0.3, 0.1, 0.12], turn(Y, 0.5)); // lokum
  return root;
}

function gazoz(level: number): THREE.Group {
  const root = new Model();
  const shape: P2[] = [[0.17, 0.02], [0.185, 0.06], [0.185, 0.62], [0.16, 0.76], [0.08, 0.96], [0.068, 1.16], [0.078, 1.2]];
  if (level > 0) {
    const top = 0.1 + 0.8 * level;
    const fill = shape.filter(([, y]) => y < top).map(([r, y]): P2 => [r - 0.012, y + 0.008]);
    const next = shape.find(([, y]) => y >= top) ?? shape.at(-1)!, last = fill.at(-1)!;
    const t = Math.min(1, Math.max(0, (top - last[1]) / Math.max(0.01, next[1] - last[1])));
    fill.push([last[0] + t * (next[0] - last[0]), last[1] + t * (next[1] - last[1])]);
    root.put(lathe([[0, fill[0]![1]], ...fill, [0, top]]), material(0xf4f0c8, 0.1));
  }
  const glass = material(0x3f9a62, 0.06, 0, 0.42);
  glass.depthWrite = false;
  root.put(lathe([[0, 0.02], ...shape]), glass).renderOrder = 5;
  root.put(lathe([[0.1885, 0.24], [0.1885, 0.52]]), material(0xf3e9cf, 0.6));
  root.put(lathe([[0.19, 0.33], [0.19, 0.43]]), material(0xc4161c, 0.5));
  root.put(new THREE.CylinderGeometry(0.09, 0.09, 0.035, 24), material(0xc4161c, 0.35, 0.4), [0.33, 0.02, 0.14]); // kapağı yanına konur
  return root;
}

function simit(pieces: number): THREE.Group {
  const root = new Model(), crust = material(0xa85f1e, 0.75), sesame = material(0xf0dca8, 0.8), random = seeded(7);
  plate(root, 0.6);
  const seed = new THREE.SphereGeometry(0.017, 6, 5);
  for (let piece = 0; piece < pieces; piece++) { // halka dört lokmadır
    const start = (piece * Math.PI) / 2;
    const path = (t: number) => new THREE.Vector3(0.36 * Math.cos(start + (t * Math.PI) / 2), 0.15, 0.36 * Math.sin(start + (t * Math.PI) / 2));
    for (let i = 0; i <= 10; i++) {
      const twist = 0.012 * Math.sin((start + (i / 10) * (Math.PI / 2)) * 14);
      root.put(new THREE.SphereGeometry(0.105 + twist, 18, 12), crust, path(i / 10).toArray());
    }
    for (let i = 0; i < 26; i++) {
      const a = random(0, 2 * Math.PI), p = path(random(0, 1)), out = new THREE.Vector3(p.x, 0, p.z).normalize();
      root.put(seed, sesame, p.addScaledVector(out, 0.11 * Math.cos(a)).add(new THREE.Vector3(0, 0.11 * Math.abs(Math.sin(a)), 0)).toArray());
    }
  }
  if (pieces < PORTIONS) crumbs(root, crust);
  return root;
}

function toast(pieces: number): THREE.Group {
  const root = new Model(), bread = material(0xd79a4e, 0.85), grill = material(0x6e3a14, 0.9), cheese = material(0xffc83a, 0.45);
  plate(root, 0.62);
  for (let piece = 0; piece < pieces; piece++) {
    const part = new THREE.Group();
    part.position.set(piece % 2 ? 0.185 : -0.185, 0.03, piece < 2 ? -0.185 : 0.185);
    part.rotation.y = [0.05, -0.04, -0.06, 0.07][piece]!;
    for (const y of [0.06, 0.19]) root.put(new THREE.BoxGeometry(0.34, 0.09, 0.34), bread, [0, y, 0], undefined, part);
    root.put(new THREE.BoxGeometry(0.36, 0.045, 0.36), cheese, [0, 0.125, 0], undefined, part);
    for (const x of [-0.1, 0, 0.1]) root.put(new THREE.BoxGeometry(0.028, 0.01, 0.29), grill, [x, 0.236, 0], undefined, part);
    root.add(part);
  }
  if (pieces < PORTIONS) crumbs(root, bread);
  return root;
}

function nazar(): THREE.Group {
  const root = new Model();
  for (const [r, h, color] of [[0.4, 0.1, 0x123c9c], [0.27, 0.125, 0xf7f7f2], [0.18, 0.14, 0x58b4e8], [0.085, 0.155, 0x0b0b14]] as const) {
    root.put(new THREE.CylinderGeometry(r, r, h, 44), material(color, 0.08), [0, h / 2, 0]);
  }
  root.put(new THREE.TorusGeometry(0.055, 0.014, 8, 20), material(0xd9a441, 0.3, 0.7), [0, 0.05, -0.45], turn(X, Math.PI / 2));
  return root;
}

function tespih(): THREE.Group {
  const root = new Model(), amber = material(0xc9660e, 0.14), silver = material(0xd8dce2, 0.25, 0.8);
  amber.emissive.setHex(0x3a1500);
  for (let i = 0; i < 33; i++) { // masaya bırakılmış gibi hafif bozuk bir halka
    const a = (i / 33) * 2 * Math.PI, r = 0.5 + 0.07 * Math.sin(a * 3 + 0.6), isMark = i === 11 || i === 22;
    root.put(new THREE.SphereGeometry(isMark ? 0.036 : 0.05, 16, 12), isMark ? silver : amber, [r * Math.cos(a) * 1.15, 0.05, r * Math.sin(a) * 0.82]);
  }
  root.put(new THREE.CapsuleGeometry(0.034, 0.17, 4, 12), amber, [0.76, 0.05, 0.06], turn(Z, Math.PI / 2));
  for (let i = 0; i < 9; i++) { // püskül
    const spread = (i - 4) * 0.055;
    root.put(new THREE.CapsuleGeometry(0.009, 0.24, 3, 6), silver, [1, 0.025, 0.06 + spread * 0.55], turn(Y, -spread * 1.4).multiply(turn(Z, Math.PI / 2)));
  }
  return root;
}

function sugarBowl(): THREE.Group {
  const root = new Model(), sugar = material(0xffffff, 0.9), random = seeded(11);
  root.put(lathe([[0.2, 0], [0.24, 0.03], [0.13, 0.1], [0.16, 0.16], [0.36, 0.28], [0.4, 0.42], [0.37, 0.42], [0.33, 0.3], [0, 0.24]]), material(0xe2ac45, 0.28, 0.6));
  for (let i = 0; i < 15; i++) {
    const a = i * 2.4, r = 0.26 * Math.sqrt((i % 9) / 9), angle = random(0, 1.5);
    const axis = new THREE.Vector3(random(-0.4, 0.4), 1, random(-0.4, 0.4)).normalize();
    root.put(new THREE.BoxGeometry(0.12, 0.12, 0.12), sugar, [r * Math.cos(a), i < 9 ? 0.4 : 0.5, r * Math.sin(a)], turn(axis, angle));
  }
  return root;
}

function samovar(): THREE.Group {
  const root = new Model(), brass = material(0xe2ac45, 0.3, 0.55);
  root.put(lathe(smooth([[0.42, 0], [0.46, 0.08], [0.2, 0.22], [0.24, 0.34], [0.52, 0.55], [0.6, 0.95], [0.55, 1.35], [0.4, 1.52], [0.22, 1.6], [0.2, 1.86], [0.28, 1.92]])), brass);
  root.put(lathe(smooth([[0.12, 1.92], [0.3, 2.02], [0.33, 2.2], [0.2, 2.36], [0.05, 2.42], [0.06, 2.5], [0, 2.54]])), material(0xf4efe6, 0.2));
  for (const side of [-1, 1]) root.put(new THREE.TorusGeometry(0.16, 0.028, 10, 28), brass, [side * 0.66, 1.08, 0]);
  root.put(new THREE.CylinderGeometry(0.035, 0.035, 0.34, 16), brass, [0, 0.62, 0.66], turn(X, Math.PI / 2));
  return root;
}

/** `portion`: 4 dolu, 0 boş. */
export function makeItem(id: ItemId, portion = PORTIONS): THREE.Group {
  const left = Math.max(0, Math.min(PORTIONS, portion)), level = left / PORTIONS;
  switch (id) {
    case "tea": case "round": return teaGlass(level);
    case "oralet": return teaGlass(level, 0xf07a12, 0x7a3000);
    case "coffee": return coffee(level);
    case "gazoz": return gazoz(level);
    case "simit": return simit(left);
    case "toast": return toast(left);
    case "nazar": return nazar();
    case "tespih": return tespih();
    case "sugarBowl": return sugarBowl();
    case "samovar": return samovar();
  }
}

export function disposeModel(root: THREE.Object3D): void {
  root.traverse((o) => {
    if (!(o instanceof THREE.Mesh)) return;
    (o.geometry as THREE.BufferGeometry).dispose();
    (o.material as THREE.Material).dispose();
  });
}
