import * as THREE from "three";

/**
 * Masaya kart vuran el: yumuşak birleşen kapsüllerden (SDF) tek parça organik bir ağ.
 * Sağ el, avuç aşağı; parmaklar -Z, bilek +Z yönündedir. Orijin avucun ortasında, masaya değen hizadadır.
 */
type V3 = [number, number, number];
interface Capsule { a: V3; b: V3; ra: number; rb: number }

const LOOKS: Record<string, { skin: number; sleeve: number; cuff: number; girth: number }> = {
  Sen: { skin: 0xad8468, sleeve: 0x293d66, cuff: 0xebebeb, girth: 1 },
  Elif: { skin: 0xb9957d, sleeve: 0x9e2133, cuff: 0x801726, girth: 0.86 },
  Kemal: { skin: 0x9b6f54, sleeve: 0x4d4d52, cuff: 0xdbdbdb, girth: 1 },
  Murat: { skin: 0xa3775b, sleeve: 0x543821, cuff: 0xb8a885, girth: 1 },
};

export function makeHand(name: string): THREE.Group {
  const look = LOOKS[name] ?? LOOKS.Sen!;
  const group = new THREE.Group();
  const mesh = new THREE.Mesh(surface(look.girth), new THREE.MeshStandardMaterial({ color: look.skin, roughness: 0.52 }));
  group.add(mesh);
  const tube = (front: number, rear: number, z: number, length: number, color: number) => {
    const cone = new THREE.Mesh(new THREE.CylinderGeometry(front, rear, length, 36),
      new THREE.MeshStandardMaterial({ color, roughness: 0.95, side: THREE.DoubleSide }));
    cone.rotation.x = -Math.PI / 2;
    cone.scale.set(1, 1, 0.82);
    cone.position.set(0, 0.36, z + length / 2);
    group.add(cone);
  };
  const g = look.girth < 1 ? 0.88 : 1;
  tube(0.47 * g, 0.5 * g, 1.62, 0.42, look.cuff);
  tube(0.55 * g, 0.95 * g, 1.9, 9, look.sleeve);
  group.traverse((o) => { o.castShadow = true; o.receiveShadow = true; });
  return group;
}

function capsules(g: number): Capsule[] {
  const parts: Capsule[] = [];
  const fingers: { root: V3; angle: number; lengths: number[]; radius: number }[] = [
    { root: [-0.5, 0.27, -0.42], angle: 9, lengths: [0.5, 0.33, 0.26], radius: 0.15 },
    { root: [-0.16, 0.3, -0.54], angle: 2, lengths: [0.56, 0.38, 0.27], radius: 0.157 },
    { root: [0.17, 0.29, -0.49], angle: -4, lengths: [0.51, 0.35, 0.26], radius: 0.15 },
    { root: [0.47, 0.25, -0.33], angle: -13, lengths: [0.39, 0.26, 0.23], radius: 0.13 },
  ];
  for (const f of fingers) {
    let p = f.root, r = f.radius * g;
    const yaw = (f.angle * Math.PI) / 180;
    f.lengths.forEach((length, i) => {
      const pitch = [0.02, -0.2, -0.17][i]!; // ilk boğum hafif yukarı, sonrakiler masaya iner
      const next: V3 = [p[0] - Math.sin(yaw) * Math.cos(pitch) * length, p[1] + Math.sin(pitch) * length, p[2] - Math.cos(yaw) * Math.cos(pitch) * length];
      parts.push({ a: p, b: next, ra: r, rb: r * 0.9 });
      p = next;
      r *= 0.9;
    });
    parts.push({ a: [f.root[0] * 0.45, 0.34, 1], b: f.root, ra: 0.25 * g, rb: 0.185 * g });
  }
  const add = (a: V3, b: V3, ra: number, rb: number) => parts.push({ a, b, ra: ra * g, rb: rb * g });
  add([-0.27, 0.22, 0.62], [-0.3, 0.22, 0], 0.27, 0.22);
  add([0.3, 0.22, 0.66], [0.3, 0.22, 0], 0.26, 0.21);
  add([-0.28, 0.24, 0.82], [-0.74, 0.22, 0.3], 0.25, 0.19);
  add([-0.74, 0.22, 0.3], [-0.95, 0.19, -0.08], 0.18, 0.155);
  add([-0.95, 0.19, -0.08], [-1, 0.16, -0.36], 0.152, 0.125);
  add([-0.11, 0.35, 0.95], [-0.13, 0.36, 2.2], 0.27, 0.29);
  add([0.13, 0.35, 0.95], [0.13, 0.36, 2.2], 0.26, 0.29);
  return parts;
}

function distance(x: number, y: number, z: number, parts: Capsule[]): number {
  let result = 10;
  const k = 0.085; // yumuşak birleşim payı
  for (const c of parts) {
    const bx = c.b[0] - c.a[0], by = c.b[1] - c.a[1], bz = c.b[2] - c.a[2];
    const px = x - c.a[0], py = y - c.a[1], pz = z - c.a[2];
    const t = Math.min(1, Math.max(0, (px * bx + py * by + pz * bz) / (bx * bx + by * by + bz * bz)));
    const d = Math.sqrt((px - t * bx) ** 2 + (py - t * by) ** 2 + (pz - t * bz) ** 2) - (c.ra + (c.rb - c.ra) * t);
    const h = Math.max(k - Math.abs(result - d), 0) / k;
    result = Math.min(result, d) - h * h * k * 0.25;
  }
  return result;
}

/** "Surface nets": işaret değiştiren her hücreye bir köşe, her kenara bir dörtgen. */
function surface(girth: number): THREE.BufferGeometry {
  const parts = capsules(girth), cell = 0.046;
  const low = [-1.28, -0.08, -1.92] as const, high = [0.98, 0.78, 2.1] as const;
  const n = [0, 1, 2].map((i) => Math.floor((high[i]! - low[i]!) / cell)) as V3;
  const at = (x: number, y: number, z: number) => x + (n[0] + 1) * (y + (n[1] + 1) * z);
  const field = new Float32Array((n[0] + 1) * (n[1] + 1) * (n[2] + 1));
  for (let z = 0; z <= n[2]; z++) for (let y = 0; y <= n[1]; y++) for (let x = 0; x <= n[0]; x++) {
    field[at(x, y, z)] = distance(low[0] + cell * x, low[1] + cell * y, low[2] + cell * z, parts);
  }
  const positions: number[] = [], normals: number[] = [], index: number[] = [];
  const vertex = new Int32Array(field.length).fill(-1);
  for (let z = 0; z < n[2]; z++) for (let y = 0; y < n[1]; y++) for (let x = 0; x < n[0]; x++) {
    let sx = 0, sy = 0, sz = 0, count = 0;
    for (let i = 0; i < 8; i++) for (let axis = 0; axis < 3; axis++) {
      if ((i >> axis) & 1) continue;
      const j = i | (1 << axis);
      const da = field[at(x + (i & 1), y + ((i >> 1) & 1), z + (i >> 2))]!, db = field[at(x + (j & 1), y + ((j >> 1) & 1), z + (j >> 2))]!;
      if (da < 0 === db < 0) continue;
      const t = da / (da - db);
      sx += (i & 1) + (axis === 0 ? t : 0);
      sy += ((i >> 1) & 1) + (axis === 1 ? t : 0);
      sz += (i >> 2) + (axis === 2 ? t : 0);
      count++;
    }
    if (!count) continue;
    const px = low[0] + cell * (x + sx / count), py = low[1] + cell * (y + sy / count), pz = low[2] + cell * (z + sz / count), e = 0.012;
    const nx = distance(px + e, py, pz, parts) - distance(px - e, py, pz, parts);
    const ny = distance(px, py + e, pz, parts) - distance(px, py - e, pz, parts);
    const nz = distance(px, py, pz + e, parts) - distance(px, py, pz - e, parts);
    const l = Math.hypot(nx, ny, nz) || 1;
    vertex[at(x, y, z)] = positions.length / 3;
    positions.push(px, py, pz);
    normals.push(nx / l, ny / l, nz / l);
  }
  const quad = (a: number, b: number, c: number, d: number, flip: boolean) => {
    const v = [vertex[a]!, vertex[b]!, vertex[c]!, vertex[d]!] as const;
    if (v.some((i) => i < 0)) return;
    if (flip) index.push(v[0], v[2], v[1], v[0], v[3], v[2]);
    else index.push(v[0], v[1], v[2], v[0], v[2], v[3]);
  };
  for (let z = 1; z < n[2]; z++) for (let y = 1; y < n[1]; y++) for (let x = 1; x < n[0]; x++) {
    const inside = field[at(x, y, z)]! < 0;
    if (inside !== field[at(x + 1, y, z)]! < 0) quad(at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z), !inside);
    if (inside !== field[at(x, y + 1, z)]! < 0) quad(at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1), !inside);
    if (inside !== field[at(x, y, z + 1)]! < 0) quad(at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z), !inside);
  }
  const geometry = new THREE.BufferGeometry();
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(positions, 3));
  geometry.setAttribute("normal", new THREE.Float32BufferAttribute(normals, 3));
  geometry.setIndex(index);
  return geometry;
}
