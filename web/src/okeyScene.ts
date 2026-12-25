import * as THREE from "three";
import { RoundedBoxGeometry } from "three/addons/geometries/RoundedBoxGeometry.js";
import { Settings } from "./appearance";
import { flat, Slot, sleep, Stage, range, turnX, turnY, v } from "./stage";
import { wood } from "./tableArt";
import { spot, tileFace } from "./tileArt";
import { COLUMNS, Meld, Rack, SLOTS, Tile, TILE_COUNT } from "./tiles";

/** Masada görünen her şey. Sahne kuralları bilmez, yalnızca bu durumu çizer. Görünmeyen taşların kimliği uydurmadır. */
export interface TileTable {
  stock: Tile[];
  indicator: Tile | null;
  /** Oturma yerine göre; 0 oyuncunun kendisidir. */
  racks: Rack[];
  discards: Tile[][];
  melds: (Meld & { owner: number })[];
  /** Istakadan hafif kaldırılmış taş. */
  raised: Tile | null;
  /** Oyuncunun ıstakasında arkası dönük duran taşlar. */
  flipped: Set<Tile>;
}

export type Target = { kind: "rack"; slot: number } | { kind: "meld"; index: number } | { kind: "stock" | "take" | "discard" | "yazboz" | "treat" };
export type Tint = "meld" | "playable" | "okey";

const SIZE = { x: 0.68, y: 0.95, z: 0.22 };
const PITCH = 0.7, TABLE_SCALE = 0.66, TIER_RISE = SIZE.y * 1.06, TIER_DEPTH = 0.34;
const TINTS: Record<Tint, number> = { meld: 0xd1ffcc, playable: 0xccebff, okey: 0xffe3a0 };
const IDLE_SPOT = 0x739e6b, ACTIVE_SPOT = 0xffd64d;

/** Bir ıstakanın yeri. */
class RackPlace {
  readonly turn: THREE.Quaternion;
  readonly tile: THREE.Quaternion;
  readonly right: THREE.Vector3;
  /** Taşın yukarı ve ön yüz yönü. */
  readonly up: THREE.Vector3;
  readonly out: THREE.Vector3;

  constructor(readonly base: THREE.Vector3, yaw: number, readonly lean: number, readonly scale: number) {
    this.turn = turnY(yaw);
    this.tile = this.turn.clone().multiply(turnX(-lean));
    this.right = v(1, 0, 0).applyQuaternion(this.turn);
    this.up = v(0, 1, 0).applyQuaternion(this.tile);
    this.out = v(0, 0, 1).applyQuaternion(this.tile);
  }

  slot(index: number): Slot {
    const row = Math.floor(index / COLUMNS), x = ((index % COLUMNS) - (COLUMNS - 1) / 2) * PITCH;
    const up = SIZE.y / 2 + (row === 0 ? TIER_RISE : 0), out = row === 0 ? -TIER_DEPTH : 0;
    const p = this.base.clone().addScaledVector(this.right, x * this.scale).addScaledVector(this.up, up * this.scale).addScaledVector(this.out, out * this.scale);
    return { p, q: this.tile, s: this.scale };
  }
}

const RACKS = [
  new RackPlace(v(0, 0.55, 5), 0, 0.66, 1),
  new RackPlace(v(6.9, 0.24, -0.95), Math.PI / 2, 0.2, 0.62),
  new RackPlace(v(0, 0.24, -4.15), Math.PI, 0.2, 0.62),
  new RackPlace(v(-6.9, 0.24, -0.95), -Math.PI / 2, 0.2, 0.62),
];
/** Her oyuncunun attığı taşların köşesi: sonraki oyuncuyla arasındaki köşe. */
const DISCARDS = [v(5.75, 0, 1.15), v(4.55, 0, -3.35), v(-4.55, 0, -3.35), v(-5.75, 0, 1.15)];
const STOCK = v(0.15, 0, -0.85), INDICATOR = v(1.95, 0, -0.85);

/** Bir oyuncunun perlerini açtığı alan. `origin` kendisine yakın sol köşe, `inward` masanın ortasına doğrudur. */
interface Zone { origin: THREE.Vector3; right: THREE.Vector3; inward: THREE.Vector3; width: number; depth: number; yaw: number }
const ZONES: Zone[] = [
  { origin: v(-3.7, 0, 1.72), right: v(1, 0, 0), inward: v(0, 0, -1), width: 7.4, depth: 1.62, yaw: 0 },
  { origin: v(6.08, 0, 0.72), right: v(0, 0, -1), inward: v(-1, 0, 0), width: 3.62, depth: 2.2, yaw: Math.PI / 2 },
  { origin: v(-3.7, 0, -3.42), right: v(1, 0, 0), inward: v(0, 0, 1), width: 7.4, depth: 1.62, yaw: 0 },
  { origin: v(-6.08, 0, -2.9), right: v(0, 0, 1), inward: v(1, 0, 0), width: 3.62, depth: 2.2, yaw: -Math.PI / 2 },
];
const stackHeight = (level: number, scale: number) => (level + 0.5) * SIZE.z * scale + 0.005;

/** 101 Okey masası. `sync` her taşın olması gereken yeri hesaplar ve yalnızca yeri değişenleri uçurur. */
export class OkeyScene extends Stage {
  private readonly tiles: THREE.Mesh[] = [];
  private readonly placed = new Map<THREE.Object3D, Slot>();
  private readonly rackMaterial = new THREE.MeshStandardMaterial({ roughness: 0.3 });
  private readonly spots = new Map<string, THREE.MeshBasicMaterial>();
  private meldAreas: { minX: number; maxX: number; minZ: number; maxZ: number }[] = [];
  private dragged: THREE.Object3D | null = null;
  private names = "";

  constructor(host: HTMLElement, settings: Settings) {
    super(host, settings, {
      half: { x: 7.6, z: 4.9 }, home: v(0, 10.3, 10.6), look: v(0, 0, 1), narrowest: 1.5,
      paper: v(-2.75, 0.012, -0.85), pencil: v(-1.83, 0, -0.75),
      treat: { p: [3.05, 0, -0.85], turn: -0.4, scale: 0.92 },
      // Masa kalabalık olduğu için küçük demirbaşlar öndeki ahşap kenarda durur.
      keepsakes: { nazar: { p: [-4.1, 0.24, 5.28], scale: 0.6 }, tespih: { p: [4.3, 0.24, 5.28], turn: 0.1, scale: 0.5 },
        sugarBowl: { p: [-5.6, 0.24, 5.28], scale: 0.62 }, samovar: { p: [-4.35, 0, -4.6], scale: 0.62 } },
      rivals: [{ p: [0, 0, 0] }, { p: [5.45, 0, -4.2], turn: 0.4 }, { p: [4.35, 0, -4.55], turn: 1.2, scale: 0.9 }, { p: [-5.45, 0, -4.2], turn: 2.4 }],
      emptyGlasses: true,
    });
    this.setMap(this.rackMaterial, this.texture(wood(settings.wood), true));
    this.addRacks();
    this.addSpots();
    this.addTiles();
    this.kantin.clearRivals();
    this.begin();
  }

  override apply(next: Settings): void {
    const old = this.settings;
    super.apply(next);
    if (next.wood !== old.wood) this.setMap(this.rackMaterial, this.texture(wood(next.wood), true));
  }

  // --- Kurulum

  private addRacks(): void {
    for (const rack of RACKS) {
      const bevel = 0.03;
      const geometry = new THREE.ExtrudeGeometry(rackProfile(rack.lean, rack.base.y / rack.scale), {
        depth: COLUMNS * PITCH + 0.36 - 2 * bevel, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelOffset: -bevel, bevelSegments: 2,
      });
      geometry.translate(0, 0, -(COLUMNS * PITCH + 0.36 - 2 * bevel) / 2);
      const pos = geometry.getAttribute("position"), uv = geometry.getAttribute("uv");
      for (let i = 0; i < pos.count; i++) uv.setXY(i, pos.getZ(i) * 0.15, (pos.getX(i) + pos.getY(i)) * 0.45);
      const mesh = new THREE.Mesh(geometry, this.rackMaterial);
      // Profil (derinlik, yükseklik) düzleminde çizilir, ıstaka boyunca uzatılır.
      mesh.quaternion.copy(rack.turn).multiply(turnY(-Math.PI / 2));
      mesh.position.copy(rack.base);
      mesh.scale.setScalar(rack.scale);
      mesh.castShadow = mesh.receiveShadow = true;
      this.scene.add(mesh);
    }
  }

  private addSpots(): void {
    const map = this.texture(spot());
    const add = (key: string, at: THREE.Vector3, width = 0.62) => {
      const material = new THREE.MeshBasicMaterial({ map, color: IDLE_SPOT, transparent: true, depthWrite: false });
      const mesh = new THREE.Mesh(new THREE.PlaneGeometry(width, 0.82), material);
      mesh.position.copy(at).setY(0.006);
      mesh.quaternion.copy(flat(true));
      this.scene.add(mesh);
      this.spots.set(key, material);
    };
    add("discard", DISCARDS[0]!);
    add("d1", DISCARDS[1]!);
    add("d2", DISCARDS[2]!);
    add("take", DISCARDS[3]!);
    add("stock", STOCK.clone().add(v(-0.55, 0, 0)), 1.02);
    add("s1", STOCK.clone().add(v(0.55, 0, 0)), 1.02);
  }

  private addTiles(): void {
    const geometry = new RoundedBoxGeometry(SIZE.x, SIZE.y, SIZE.z, this.isPhone ? 2 : 3, 0.05);
    const faces = new Map<number, THREE.Texture>();
    for (let tile = 0; tile < TILE_COUNT; tile++) {
      const face = tile >> 1;
      if (!faces.has(face)) faces.set(face, this.texture(tileFace(tile, this.isPhone ? 0.4 : 0.55)));
      const front = new THREE.MeshStandardMaterial({ map: faces.get(face)!, roughness: 0.32 });
      const body = new THREE.MeshStandardMaterial({ color: 0xf3e8cd, roughness: 0.32 });
      const mesh = new THREE.Mesh(geometry, [body, body, body, body, front, body]);
      mesh.castShadow = mesh.receiveShadow = true;
      this.tiles.push(mesh);
      this.scene.add(mesh);
    }
    this.sync({ stock: this.tiles.map((_, i) => i), indicator: null, racks: RACKS.map(() => new Rack()), discards: [[], [], [], []], melds: [], raised: null, flipped: new Set() }, { instant: true });
  }

  configure(names: string[]): void {
    if (names.join("|") === this.names) return;
    this.names = names.join("|");
    this.clearPlates();
    this.plates = names.map((name, seat) => {
      if (seat === 0) return null;
      // Istakanın masaya bakan sırtında durur, böylece hiçbir taş önünü kapatmaz.
      const rack = RACKS[seat]!, plate = this.makePlate(name);
      plate.position.copy(v(0, 0.62, -1).applyQuaternion(rack.turn).multiplyScalar(rack.scale).add(rack.base));
      plate.quaternion.copy(rack.turn).multiply(turnY(Math.PI)).multiply(turnX(-0.04));
      return plate;
    });
    this.dirty = true;
  }

  // --- Yerler

  /** Ortada üst üste iki deste, yanında bir deste. Dağıtımdan önceki fazlalık önde beşerli istiflenir. */
  private stockSlot(index: number): Slot {
    const side = index % 2 === 0 ? -0.235 : 0.235, h = (level: number) => stackHeight(level, TABLE_SCALE);
    let offset: THREE.Vector3, yaw = 0;
    if (index < 6) { // yandaki tek deste: 2 sıra x 3 kat
      offset = v(0.55 + side, h(Math.floor(index / 2)), 0);
    } else if (index < 20) { // üst üste iki deste: 2 sıra x (4 + 3) kat, üstteki hafif kaymış
      const i = index - 6;
      offset = v(-0.55 + side, h(Math.floor(i / 2)), 0);
      if (i >= 8) { offset.add(v(0.05, 0.015, -0.05)); yaw = 0.05; }
    } else {
      const stack = Math.floor((index - 20) / 5);
      offset = v(((stack % 9) - 4) * 0.52, h((index - 20) % 5), 1.05 + Math.floor(stack / 9) * 0.72);
    }
    return { p: offset.add(STOCK), q: flat(false, yaw), s: TABLE_SCALE };
  }

  private discardSlot(seat: number, level: number, tile: Tile): Slot {
    const wobble = (((tile * 37) % 11) - 5) * 0.012;
    return { p: DISCARDS[seat]!.clone().add(v(wobble, stackHeight(level, TABLE_SCALE), -wobble)), q: flat(true, wobble * 2.2), s: TABLE_SCALE };
  }

  /** Bir oyuncunun perlerini kendi önüne satır satır dizer; sığmazsa hepsini aynı oranda küçültür. */
  private placeMelds(table: TileTable, seat: number, result: Map<Tile, Slot>): void {
    const zone = ZONES[seat]!, melds = table.melds.map((m, index) => ({ m, index })).filter(({ m }) => m.owner === seat);
    for (let scale = 0.7; ; scale *= 0.95) {
      const width = (SIZE.x + 0.012) * scale, height = SIZE.y * scale, gap = 0.36 * scale, rowPitch = height + 0.1;
      let along = 0, row = 0, widest = 0;
      const slots: [Tile, Slot][] = [], areas: [number, OkeyScene["meldAreas"][number]][] = [];
      const at = (a: number, b: number) => zone.origin.clone().addScaledVector(zone.right, a).addScaledVector(zone.inward, b);
      for (const { m, index } of melds) {
        const length = m.tiles.length * width;
        widest = Math.max(widest, length);
        if (along > 0 && along + length > zone.width) { along = 0; row++; }
        const inward = row * rowPitch;
        m.tiles.forEach((tile, i) => {
          slots.push([tile, { p: at(along + (i + 0.5) * width, inward + height / 2).setY(stackHeight(0, scale)), q: flat(true, zone.yaw), s: scale }]);
        });
        const a = at(along, inward), b = at(along + length, inward + height);
        areas.push([index, { minX: Math.min(a.x, b.x), maxX: Math.max(a.x, b.x), minZ: Math.min(a.z, b.z), maxZ: Math.max(a.z, b.z) }]);
        along += length + gap;
      }
      if (((row + 1) * rowPitch <= zone.depth && widest <= zone.width) || scale < 0.3) {
        slots.forEach(([tile, slot]) => result.set(tile, slot));
        areas.forEach(([index, area]) => { this.meldAreas[index] = area; });
        return;
      }
    }
  }

  private slots(table: TileTable): Map<Tile, Slot> {
    const result = new Map<Tile, Slot>();
    table.stock.forEach((tile, i) => result.set(tile, this.stockSlot(i)));
    if (table.indicator !== null) result.set(table.indicator, { p: INDICATOR.clone().setY(stackHeight(0, TABLE_SCALE)), q: flat(true), s: TABLE_SCALE });
    this.meldAreas = [];
    for (let seat = 0; seat < 4; seat++) {
      const rack = RACKS[seat]!;
      for (let i = 0; i < SLOTS; i++) {
        const tile = table.racks[seat]!.slots[i]!;
        if (tile === null) continue;
        const slot = rack.slot(i);
        if (seat === 0 && table.flipped.has(tile)) slot.q = rack.tile.clone().multiply(turnY(Math.PI));
        if (tile === table.raised) slot.p.addScaledVector(rack.up, 0.16 * rack.scale).addScaledVector(rack.out, 0.2 * rack.scale);
        result.set(tile, slot);
      }
      table.discards[seat]!.forEach((tile, i) => result.set(tile, this.discardSlot(seat, i, tile)));
      this.placeMelds(table, seat, result);
    }
    return result;
  }

  // --- Hareket

  /** Kapalı bir taşın gerçekte hangisi olduğu öğrenilince iki taşın kimliği değişir; görüntü yerinde kalır. */
  swap(a: Tile, b: Tile): void {
    if (a === b) return;
    const x = this.tiles[a]!, y = this.tiles[b]!;
    [x.material, y.material] = [y.material, x.material];
    [this.tiles[a], this.tiles[b]] = [y, x];
  }

  /** Yeri değişen taşları yeni yerlerine uçurur. `delays` taşa göre gecikmedir (dağıtım için). */
  sync(table: TileTable, { duration = 0.34, delays, instant = false }: { duration?: number; delays?: Map<Tile, number>; instant?: boolean } = {}): void {
    for (const [tile, slot] of this.slots(table)) {
      const mesh = this.tiles[tile]!, old = this.placed.get(mesh);
      if (instant) {
        this.placed.set(mesh, slot);
        this.place(mesh, slot);
        continue;
      }
      if (mesh === this.dragged || (old && old.p.distanceToSquared(slot.p) < 1e-8 && Math.abs(old.q.dot(slot.q)) > 0.999999 && old.s === slot.s)) continue;
      const lift = old && old.p.distanceTo(slot.p) > 1.6 ? 0.75 : 0;
      this.placed.set(mesh, slot);
      this.fly(mesh, slot, duration, delays?.get(tile) ?? 0, lift);
    }
  }

  /** Taşları kapalı olarak masaya dağıtıp karıştırır. */
  async scatter(signal: AbortSignal): Promise<void> {
    for (let pass = 0; pass < 3; pass++) {
      this.tiles.forEach((mesh, id) => {
        const slot = { p: v(range(-4.4, 4.4), stackHeight(id % 3, TABLE_SCALE), range(-2.7, 1.4)), q: flat(false, range(-1.5, 1.5)), s: TABLE_SCALE };
        this.placed.set(mesh, slot);
        this.fly(mesh, slot, pass === 0 ? 0.5 : 0.42);
      });
      await sleep(0.46, signal);
    }
  }

  setTints(tints: Map<Tile, Tint>): void {
    this.tiles.forEach((mesh, id) => {
      const [body, , , , front] = mesh.material as THREE.MeshStandardMaterial[], tint = tints.get(id);
      front!.color.setHex(tint ? TINTS[tint] : 0xffffff);
      body!.color.setHex(0xf3e8cd);
      if (tint) body!.color.multiply(front!.color);
    });
    this.dirty = true;
  }

  /** Sıradaki oyuncunun tabelasını ve oyuncunun kullanabileceği yerleri parlatır. */
  highlight(seat: number | null, targets: string[]): void {
    this.highlightPlate(seat);
    for (const [key, material] of this.spots) material.color.setHex(targets.includes(key) ? ACTIVE_SPOT : IDLE_SPOT);
  }

  // --- İşaretçi

  /** Işının denk geldiği yer: önce ıstaka gözleri, sonra masa. */
  pick(clientX: number, clientY: number): Target | null {
    const ray = this.aim(clientX, clientY), rack = RACKS[0]!, hit = new THREE.Vector3(), plane = new THREE.Plane();
    for (const row of [1, 0]) {
      const center = rack.slot(row * COLUMNS).p.addScaledVector(rack.out, SIZE.z / 2);
      if (!ray.intersectPlane(plane.setFromNormalAndCoplanarPoint(rack.out, center), hit)) continue;
      const local = hit.sub(center), column = Math.round(local.dot(rack.right) / PITCH);
      if (Math.abs(local.dot(rack.up)) <= SIZE.y * 0.53 && column >= 0 && column < COLUMNS) return { kind: "rack", slot: row * COLUMNS + column };
    }
    if (this.raycaster.intersectObjects(this.kantin.pickable, true).length) return { kind: "treat" };
    if (!ray.intersectPlane(plane.set(v(0, 1, 0), -0.14), hit)) return null;
    const { x, z } = hit;
    const index = this.meldAreas.findIndex((a) => a && x > a.minX - 0.08 && x < a.maxX + 0.08 && z > a.minZ - 0.08 && z < a.maxZ + 0.08);
    if (index >= 0) return { kind: "meld", index };
    // Yığınlar yüksek olduğundan üst taşa tıklamak masada biraz arkaya denk gelir.
    const near = (at: THREE.Vector3, back: number, w: number, d: number) => Math.abs(x - at.x) < w && Math.abs(z - at.z + back) < d;
    if (near(DISCARDS[0]!, 0.2, 0.75, 0.9)) return { kind: "discard" };
    if (near(DISCARDS[3]!, 0.2, 0.75, 0.9)) return { kind: "take" };
    if (near(STOCK, 0.45, 1.2, 0.95)) return { kind: "stock" };
    if (near(this.layout.paper, 0, 0.8, 0.95)) return { kind: "yazboz" };
    return null;
  }

  drag(tile: Tile, isFlipped: boolean, clientX: number, clientY: number): void {
    const rack = RACKS[0]!, hit = new THREE.Vector3(), mesh = this.tiles[tile]!;
    const plane = new THREE.Plane().setFromNormalAndCoplanarPoint(rack.out, rack.base.clone().addScaledVector(rack.out, 0.55));
    this.dragged = mesh;
    if (!this.aim(clientX, clientY).intersectPlane(plane, hit)) return;
    this.place(mesh, { p: hit, q: isFlipped ? rack.tile.clone().multiply(turnY(Math.PI)) : rack.tile, s: 1 });
  }

  /** Sürükleme biter; sonraki `sync` taşı yeni (veya eski) yerine götürür. */
  endDrag(): void {
    if (this.dragged) this.placed.delete(this.dragged);
    this.dragged = null;
  }

  /** Istakanın solundaki veya sağındaki düğmenin ekrandaki yeri. */
  rackSide(isLeft: boolean): { x: number; y: number } {
    const rack = RACKS[0]!, half = (COLUMNS * PITCH) / 2 + 0.62;
    return this.project(rack.base.clone().addScaledVector(rack.right, isLeft ? -half : half).addScaledVector(rack.up, 0.95));
  }

  /** Karşıdakinin lafı ıstakasının sağ ucunda çıkar; ortada sıra bilgisi durur. */
  bubblePoint(seat: number): { x: number; y: number } {
    return seat === 0 ? this.project(v(0, 1.6, 3.6)) : this.project(RACKS[seat]!.base.clone().add(seat === 2 ? v(3.6, 1.2, 0) : v(0, 1.3, -0.4)));
  }

  /** Masadaki taşları bir an zıplatır (okey vurma). */
  jolt(): void { this.shake(0.26); }

  /** Testlerin tıklama noktası bulması için. */
  screenPoint(target: Target): { x: number; y: number } {
    switch (target.kind) {
      case "rack": return this.project(RACKS[0]!.slot(target.slot).p.addScaledVector(RACKS[0]!.out, 0.11));
      case "meld": { const a = this.meldAreas[target.index]!; return this.project(v((a.minX + a.maxX) / 2, 0.14, (a.minZ + a.maxZ) / 2)); }
      case "stock": return this.project(STOCK.clone().setY(0.14));
      case "discard": return this.project(DISCARDS[0]!.clone().setY(0.14));
      case "take": return this.project(DISCARDS[3]!.clone().setY(0.14));
      case "yazboz": return this.project(this.layout.paper);
      case "treat": return this.project(this.kantin.treatPoint);
    }
  }
}

/** İki basamaklı ıstakanın yan kesiti; orijin alt sıradaki taşın taban ortasıdır. */
function rackProfile(lean: number, floor: number): THREE.Shape {
  const wall = SIZE.z / 2 + 0.03, top = TIER_RISE + SIZE.y * 0.72;
  const at = (u: number, n: number) => new THREE.Vector2(-Math.sin(lean) * u + Math.cos(lean) * n, Math.cos(lean) * u + Math.sin(lean) * n);
  const front = at(0.12, wall + 0.14), back = at(top, -TIER_DEPTH - wall - 0.13);
  return new THREE.Shape([
    new THREE.Vector2(front.x + 0.05, -floor), front, at(0.12, wall), at(-0.01, wall), at(-0.01, -wall), at(TIER_RISE + 0.1, -wall),
    at(TIER_RISE + 0.1, -TIER_DEPTH + wall), at(TIER_RISE - 0.01, -TIER_DEPTH + wall), at(TIER_RISE - 0.01, -TIER_DEPTH - wall), at(top, -TIER_DEPTH - wall), back,
    new THREE.Vector2(back.x - 0.08, -floor),
  ]);
}
