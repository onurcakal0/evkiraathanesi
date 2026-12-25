import * as THREE from "three";
import { Settings } from "./appearance";
import { cardBack, CARD_H, CARD_W, cardFace } from "./cardArt";
import { Card, CARDS_PER_DEAL, FULL_DECK } from "./engine";
import { makeHand } from "./hand";
import { environment, felt, nameplate, paper, PAPER_H, PAPER_W, Sheet, softDot, wood } from "./tableArt";

/** Bir kartın masadaki hedef konumu ve yönü. */
interface Slot { p: THREE.Vector3; q: THREE.Quaternion }
interface Flight { from: Slot | null; to: Slot; start: number; duration: number; lift: number }
interface Pose extends Slot { time: number; eases: boolean }
export type Pick = { kind: "card"; index: number } | { kind: "yazboz" } | null;

const CARD = { w: 1.25, h: 1.75, t: 0.014 };
const HALF = { x: 6.3, z: 4.5 };
const RAIL = 0.75;
const HOME = new THREE.Vector3(0, 9.3, 9.7);
const LOOK = new THREE.Vector3(0, 0, 0.45);
const FOV = 42;
const X = new THREE.Vector3(1, 0, 0), Y = new THREE.Vector3(0, 1, 0), Z = new THREE.Vector3(0, 0, 1);

const v = (x: number, y: number, z: number) => new THREE.Vector3(x, y, z);
const turnY = (a: number) => new THREE.Quaternion().setFromAxisAngle(Y, a);
const turnX = (a: number) => new THREE.Quaternion().setFromAxisAngle(X, a);
const turnZ = (a: number) => new THREE.Quaternion().setFromAxisAngle(Z, a);
const flat = (faceUp: boolean, yaw: number) => {
  const q = turnY(yaw).multiply(turnX(-Math.PI / 2));
  return faceUp ? q : q.multiply(turnY(Math.PI));
};
const height = (index: number) => 0.012 + index * (CARD.t + 0.002);
/** Aynı kart hep aynı hafif dağınıklıkla durur. */
const jitter = (card: Card, salt: number) => {
  const x = Math.sin((card.id + 1) * 12.9898 + salt * 78.233) * 43758.547;
  return (x - Math.floor(x)) * 2 - 1;
};
const range = (a: number, b: number) => a + Math.random() * (b - a);

/** Oyun iptal edilince bekleyen animasyonları durduran bekleme. */
export function sleep(seconds: number, signal: AbortSignal): Promise<void> {
  return new Promise((resolve, reject) => {
    if (signal.aborted) return reject(signal.reason);
    const abort = () => { clearTimeout(timer); reject(signal.reason); };
    const timer = setTimeout(() => { signal.removeEventListener("abort", abort); resolve(); }, seconds * 1000);
    signal.addEventListener("abort", abort, { once: true });
  });
}

/** 3D masa: kartların nerede durduğunu ve nasıl hareket ettiğini bilir, kuralları bilmez. */
export class TableScene {
  private readonly renderer: THREE.WebGLRenderer;
  private readonly scene = new THREE.Scene();
  private readonly camera = new THREE.PerspectiveCamera(FOV, 1, 0.5, 60);
  private readonly cards: THREE.Mesh[] = [];
  private readonly flights = new Map<number, Flight>();
  private readonly feltMaterial = new THREE.MeshStandardMaterial({ roughness: 1 });
  private readonly woodMaterial = new THREE.MeshStandardMaterial({ roughness: 0.34 });
  private readonly backMaterial = new THREE.MeshStandardMaterial({ roughness: 0.55 });
  private readonly paperMaterial = new THREE.MeshStandardMaterial({ roughness: 0.95, color: 0xe0e0e0 });
  private readonly paperMesh: THREE.Mesh;
  private readonly plates: (THREE.Mesh | null)[] = [];
  private readonly hands = new Map<number, THREE.Group>();
  private readonly ticks = new Set<(now: number) => boolean>();
  private readonly raycaster = new THREE.Raycaster();
  private proxies: THREE.Mesh[] = [];
  private names: string[] = ["Sen", "Kemal"];
  private seats = [0, Math.PI];
  private collected = [0, 0];
  private humanHand: Card[] = [];
  private hovered = -1;
  /** Hareket yokken yeniden çizilmez; tek seferlik değişiklikler bunu işaretler. */
  private dirty = true;
  private textureScale: number;

  constructor(private readonly host: HTMLElement, private settings: Settings) {
    const isPhone = Math.min(screen.width, screen.height) < 600;
    this.textureScale = isPhone ? 0.55 : 0.75;
    this.renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true, powerPreference: "high-performance" });
    this.renderer.setPixelRatio(Math.min(devicePixelRatio, isPhone ? 1.5 : 2));
    this.renderer.shadowMap.enabled = true;
    this.renderer.shadowMap.type = THREE.PCFShadowMap;
    host.append(this.renderer.domElement);
    this.camera.position.copy(HOME);
    this.camera.lookAt(LOOK);

    const env = new THREE.CanvasTexture(environment());
    env.mapping = THREE.EquirectangularReflectionMapping;
    env.colorSpace = THREE.SRGBColorSpace;
    const pmrem = new THREE.PMREMGenerator(this.renderer);
    this.scene.environment = pmrem.fromEquirectangular(env).texture;
    this.scene.environmentIntensity = 0.62;

    this.addLights(isPhone);
    this.addTable();
    this.addCards();
    this.paperMesh = this.addPaper();
    this.applyTextures();
    new ResizeObserver(() => this.resize()).observe(host);
    this.resize();
    this.renderer.setAnimationLoop(() => this.frame(performance.now()));
  }

  // --- Kurulum

  private texture(canvas: HTMLCanvasElement, repeat = false): THREE.CanvasTexture {
    const t = new THREE.CanvasTexture(canvas);
    t.colorSpace = THREE.SRGBColorSpace;
    t.anisotropy = Math.min(16, this.renderer.capabilities.getMaxAnisotropy());
    if (repeat) t.wrapS = t.wrapT = THREE.RepeatWrapping;
    return t;
  }

  private setMap(material: THREE.MeshStandardMaterial, texture: THREE.Texture): void {
    material.map?.dispose();
    material.map = texture;
    material.needsUpdate = true;
    this.dirty = true;
  }

  private addLights(isPhone: boolean): void {
    const key = new THREE.SpotLight(0xfff2db, 2.45, 0, 0.75, 0.9, 0);
    key.position.set(-3.2, 11.5, 2.2);
    key.castShadow = true;
    key.shadow.mapSize.setScalar(isPhone ? 1024 : 2048);
    key.shadow.radius = 4;
    key.shadow.bias = -0.0006;
    key.shadow.normalBias = 0.012;
    key.shadow.camera.near = 3;
    key.shadow.camera.far = 25;
    const fill = new THREE.DirectionalLight(0xf2f0ff, 1.05);
    fill.position.set(4, 7, 10);
    this.scene.add(key, key.target, fill);
  }

  private addTable(): void {
    const shape = roundedShape(HALF.x + 0.1, HALF.z + 0.1, 1);
    const top = new THREE.ShapeGeometry(shape, 16);
    planarUV(top, (HALF.x + 0.1) * 2, (HALF.z + 0.1) * 2);
    const feltMesh = new THREE.Mesh(top, this.feltMaterial);
    feltMesh.rotation.x = -Math.PI / 2;
    feltMesh.receiveShadow = true;

    const ring = roundedShape(HALF.x + RAIL, HALF.z + RAIL, 1.65);
    ring.holes.push(roundedShape(HALF.x, HALF.z, 0.95));
    const bevel = 0.13;
    const frame = new THREE.ExtrudeGeometry(ring, {
      depth: 0.75 - 2 * bevel, bevelEnabled: true, bevelThickness: bevel, bevelSize: bevel, bevelOffset: -bevel, bevelSegments: 5, curveSegments: 20,
    });
    // Damarlar her kenarda kenar boyunca aksın: üçgenin ortasına göre yön seçilir.
    const pos = frame.getAttribute("position"), uv = frame.getAttribute("uv");
    for (let i = 0; i < pos.count; i += 3) {
      const cx = (pos.getX(i) + pos.getX(i + 1) + pos.getX(i + 2)) / 3, cy = (pos.getY(i) + pos.getY(i + 1) + pos.getY(i + 2)) / 3;
      const isSide = Math.abs(cx) - HALF.x > Math.abs(cy) - HALF.z;
      for (let j = i; j < i + 3; j++) {
        const along = isSide ? pos.getY(j) : pos.getX(j), across = isSide ? pos.getX(j) : pos.getY(j);
        uv.setXY(j, along * 0.16, (across + pos.getZ(j)) * 0.42);
      }
    }
    const frameMesh = new THREE.Mesh(frame, this.woodMaterial);
    frameMesh.rotation.x = -Math.PI / 2;
    frameMesh.position.y = 0.235 - 0.75 + bevel;
    frameMesh.castShadow = frameMesh.receiveShadow = true;
    this.scene.add(feltMesh, frameMesh);
  }

  private addCards(): void {
    const geometry = cardGeometry();
    const edge = new THREE.MeshStandardMaterial({ color: 0xe0d9c7, roughness: 0.8 });
    for (const card of FULL_DECK) {
      const mesh = new THREE.Mesh(geometry, [new THREE.MeshStandardMaterial({ roughness: 0.55 }), this.backMaterial, edge]);
      mesh.castShadow = mesh.receiveShadow = true;
      this.cards.push(mesh);
      this.scene.add(mesh);
      this.place(card, this.deckSlot(card.id));
    }
  }

  private addPaper(): THREE.Mesh {
    const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1.45, (1.45 * PAPER_H) / PAPER_W), this.paperMaterial);
    mesh.position.set(2.75, 0.012, -0.45);
    mesh.quaternion.copy(flat(true, 0.1));
    mesh.receiveShadow = true;
    const pencil = new THREE.Group();
    const part = (g: THREE.BufferGeometry, color: number, x: number) => {
      const m = new THREE.Mesh(g, new THREE.MeshStandardMaterial({ color, roughness: 0.5 }));
      m.rotation.z = -Math.PI / 2;
      m.position.set(x, 0.045, 0);
      m.castShadow = true;
      pencil.add(m);
    };
    part(new THREE.CylinderGeometry(0.04, 0.04, 0.95, 12), 0xd9a21b, 0);
    part(new THREE.CylinderGeometry(0.008, 0.04, 0.14, 12), 0xe8cfa0, 0.545);
    part(new THREE.CylinderGeometry(0, 0.014, 0.05, 8), 0x222222, 0.6);
    part(new THREE.CylinderGeometry(0.041, 0.041, 0.08, 12), 0xc0503c, -0.51);
    pencil.position.set(3.67, 0, -0.35);
    pencil.rotation.y = 1.35;
    this.scene.add(mesh, pencil);
    return mesh;
  }

  private applyTextures(): void {
    const s = this.settings;
    this.setMap(this.feltMaterial, this.texture(felt(s.felt)));
    this.setMap(this.woodMaterial, this.texture(wood(s.wood), true));
    this.setMap(this.backMaterial, this.texture(cardBack(s.pattern, s.back, this.textureScale)));
    this.paintFaces();
  }

  private paintFaces(): void {
    for (const card of FULL_DECK) {
      const material = (this.cards[card.id]!.material as THREE.MeshStandardMaterial[])[0]!;
      this.setMap(material, this.texture(cardFace(card, this.settings.face, this.textureScale)));
    }
  }

  /** Yalnızca değişen dokuları yeniden çizer; oyun sürerken de çağrılabilir. */
  apply(next: Settings): void {
    const old = this.settings;
    this.settings = { ...next };
    if (next.felt !== old.felt) this.setMap(this.feltMaterial, this.texture(felt(next.felt)));
    if (next.wood !== old.wood) this.setMap(this.woodMaterial, this.texture(wood(next.wood), true));
    if (next.pattern !== old.pattern || next.back !== old.back) {
      this.setMap(this.backMaterial, this.texture(cardBack(next.pattern, next.back, this.textureScale)));
    }
    if (next.face !== old.face) this.paintFaces();
  }

  private resize(): void {
    const { clientWidth: w, clientHeight: h } = this.host;
    if (!w || !h) return;
    this.renderer.setSize(w, h);
    this.camera.aspect = w / h;
    // Dar ekranda masanın iki yanı kesilmesin diye görüş açısı yatayda sabitlenir.
    const narrowest = 1.45, half = Math.tan((FOV * Math.PI) / 360);
    this.camera.fov = (Math.atan(half * Math.max(1, narrowest / this.camera.aspect)) * 360) / Math.PI;
    this.camera.updateProjectionMatrix();
    this.dirty = true;
  }

  // --- Yerler

  private deckSlot(index: number): Slot { return { p: v(-2.75, height(index), -0.35), q: flat(false, 0.06) }; }

  private pileSlot(index: number, card: Card, faceUp: boolean): Slot {
    return { p: v(0.1 + 0.2 * jitter(card, 1), height(index), -0.35 + 0.14 * jitter(card, 2)), q: flat(faceUp, 0.24 * jitter(card, 3)) };
  }

  private isSide(seat: number): boolean { return this.seats.length === 4 && seat % 2 === 1; }

  private handSlot(seat: number, index: number, count: number): Slot {
    const offset = index - (count - 1) / 2;
    if (seat === 0) {
      return { p: v(offset * 1.32, 1.35 - 0.04 * offset * offset, 4.35 + 0.03 * index), q: turnX(-0.8).multiply(turnZ(-offset * 0.055)) };
    }
    const turn = turnY(this.seats[seat]!);
    return { p: v(offset * 0.62, height(index), this.isSide(seat) ? 5 : 3.25).applyQuaternion(turn), q: turn.clone().multiply(flat(false, -offset * 0.05)) };
  }

  private collectedSlot(seat: number, index: number, crosswise: boolean): Slot {
    const turn = turnY(this.seats[seat]!);
    const local = this.isSide(seat) ? v(2.95, height(index), 5) : v(4.65, height(index), 3.05);
    return { p: local.applyQuaternion(turn), q: turn.clone().multiply(flat(crosswise, crosswise ? Math.PI / 2 : 0)) };
  }

  // --- Hareket

  private place(card: Card, slot: Slot): void {
    this.dirty = true;
    this.flights.delete(card.id);
    this.cards[card.id]!.position.copy(slot.p);
    this.cards[card.id]!.quaternion.copy(slot.q);
  }

  private move(card: Card, to: Slot, duration: number, delay = 0, lift = 0): void {
    this.flights.set(card.id, { from: null, to, start: performance.now() + delay * 1000, duration: duration * 1000, lift });
  }

  private frame(now: number): void {
    if (!this.dirty && !this.flights.size && !this.ticks.size) return;
    this.dirty = false;
    for (const [id, f] of this.flights) {
      if (now < f.start) continue;
      const mesh = this.cards[id]!;
      f.from ??= { p: mesh.position.clone(), q: mesh.quaternion.clone() };
      const t = Math.min(1, (now - f.start) / f.duration), eased = 1 - (1 - t) ** 3;
      mesh.position.lerpVectors(f.from.p, f.to.p, eased);
      mesh.position.y += f.lift * 4 * eased * (1 - eased);
      mesh.quaternion.slerpQuaternions(f.from.q, f.to.q, eased);
      if (t === 1) this.flights.delete(id);
    }
    for (const tick of this.ticks) if (!tick(now)) this.ticks.delete(tick);
    this.renderer.render(this.scene, this.camera);
  }

  // --- Oyun olayları

  configure(names: string[]): void {
    this.dirty = true;
    this.names = names;
    this.seats = names.length === 2 ? [0, Math.PI] : [0, Math.PI / 2, Math.PI, -Math.PI / 2];
    for (const plate of this.plates) if (plate) this.scene.remove(plate);
    for (const hand of this.hands.values()) this.scene.remove(hand);
    this.hands.clear();
    this.ticks.clear();
    this.camera.position.copy(HOME);
    this.plates.length = 0;
    names.forEach((name, seat) => {
      if (seat === 0) return void this.plates.push(null);
      const plate = new THREE.Mesh(new THREE.PlaneGeometry(1.9, 0.445),
        new THREE.MeshStandardMaterial({ map: this.texture(nameplate(name)), roughness: 0.4, metalness: 0.15, emissive: 0x000000 }));
      plate.position.copy(v(0, 0.248, this.isSide(seat) ? 6.675 : 4.875).applyQuaternion(turnY(this.seats[seat]!)));
      plate.quaternion.copy(turnY(this.isSide(seat) ? this.seats[seat]! : 0).multiply(turnX(-Math.PI / 2)));
      plate.receiveShadow = true;
      this.scene.add(plate);
      this.plates.push(plate);
    });
  }

  highlight(seat: number | null): void {
    this.dirty = true;
    this.plates.forEach((plate, i) => (plate?.material as THREE.MeshStandardMaterial | undefined)?.emissive.setHex(i === seat ? 0x7a4c08 : 0));
  }

  showSheet(sheet: Sheet): void { this.setMap(this.paperMaterial, this.texture(paper(sheet, true))); }

  /** Tüm kartları desteye toplar ve karıştırır. `deck` alttan üste sıradadır. */
  async gather(deck: Card[], signal: AbortSignal): Promise<void> {
    this.collected = this.seats.map(() => 0);
    this.setHumanHand([]);
    for (const hand of this.hands.values()) hand.visible = false;
    deck.forEach((card, i) => this.move(card, this.deckSlot(i), 0.45, i * 0.004, 0.6));
    await sleep(0.75, signal);
    for (let pass = 0; pass < 2; pass++) {
      deck.forEach((card, i) => {
        const slot = this.deckSlot(i), even = i % 2 === 0;
        slot.p.x += even ? -0.72 : 0.72;
        slot.p.y += 0.15;
        slot.q = flat(false, even ? 0.16 : -0.04);
        this.move(card, slot, 0.16);
      });
      await sleep(0.18, signal);
      deck.forEach((card, i) => this.move(card, this.deckSlot(i), 0.14, i * 0.005));
      await sleep(0.45, signal);
    }
  }

  async dealPile(cards: Card[], onCard: () => void, signal: AbortSignal): Promise<void> {
    for (const [i, card] of cards.entries()) {
      this.move(card, this.pileSlot(i, card, i === cards.length - 1), 0.34, 0, 0.5);
      onCard();
      await sleep(0.16, signal);
    }
    await sleep(0.25, signal);
  }

  async deal(order: { player: number; card: Card }[], onCard: () => void, signal: AbortSignal): Promise<void> {
    const dealt = this.seats.map(() => 0);
    for (const { player, card } of order) {
      this.move(card, this.handSlot(player, dealt[player]!++, CARDS_PER_DEAL), 0.38, 0, 0.7);
      onCard();
      await sleep(0.085, signal);
    }
    await sleep(0.35, signal);
    this.setHumanHand(order.filter((d) => d.player === 0).map((d) => d.card));
  }

  private closeRanks(seat: number, remaining: Card[]): void {
    if (seat === 0) this.setHumanHand(remaining);
    remaining.forEach((card, i) => this.move(card, this.handSlot(seat, i, remaining.length), 0.28));
  }

  async throwCard(card: Card, seat: number, pileIndex: number, remaining: Card[], signal: AbortSignal): Promise<void> {
    this.move(card, this.pileSlot(pileIndex, card, true), 0.36, 0, seat === 0 ? 0.35 : 0.8);
    this.closeRanks(seat, remaining);
    await sleep(0.3, signal);
  }

  /** Yerdeki kartları düzeltip alanın önüne taşır. Piştide alınan kart açık ve yan konur. */
  async collect(cards: Card[], seat: number, isPisti: boolean, signal: AbortSignal): Promise<void> {
    cards.forEach((card, i) => this.move(card, { p: v(0.1, height(i) + 0.25, -0.35), q: this.cards[card.id]!.quaternion.clone() }, 0.18));
    await sleep(0.2, signal);
    cards.forEach((card, i) =>
      this.move(card, this.collectedSlot(seat, this.collected[seat]! + i, isPisti && i === 0), 0.45, Math.min(0.25, i * 0.02), 0.9));
    this.collected[seat]! += cards.length;
    await sleep(0.6, signal);
  }

  /** Oyuncunun eli kartı alır, havaya kaldırır ve masaya vurur. `onImpact` tam vuruş anında çağrılır. */
  async slam(card: Card, seat: number, pileIndex: number, remaining: Card[], big: boolean, onImpact: () => void, signal: AbortSignal): Promise<void> {
    const mesh = this.cards[card.id]!;
    this.flights.delete(card.id);
    this.closeRanks(seat, remaining);
    const hand = this.handOf(seat);

    const target = this.pileSlot(pileIndex, card, true);
    const turn = turnY(this.seats[seat]!);
    const local = (x: number, y: number, z: number) => v(x, y, z).applyQuaternion(turn);
    const tilt = (pitch: number, roll = 0) => turn.clone().multiply(turnX(pitch)).multiply(turnZ(roll));
    // Avuç kartın arkasında kalır, parmaklar kartın üstüne gelir.
    const reach = local(0.12, 0, 1.15);
    const grab = mesh.position.clone().add(reach);
    const down = target.p.clone().add(reach);
    const away = local(1.4, 2.4, this.isSide(seat) ? 10.5 : 9);
    const hold = seat === 0 ? 0.5 : 0.1, peak = big ? 2.7 : 2.3, w = big ? 0.42 : 0.34;
    const pose = (time: number, p: THREE.Vector3, q: THREE.Quaternion, eases = true): Pose => ({ time, p, q, eases });
    const path = [
      pose(0, away, tilt(0.15)),
      pose(0.34, grab.clone().add(v(0, 0.17, 0)), tilt(hold)),
      pose(0.42, grab.clone().add(v(0, 0.15, 0)), tilt(hold)),
      pose(0.42 + w, down.clone().add(local(0, peak, 0.7)), tilt(0.62, 0.12)),
      pose(0.54 + w, down.clone().add(local(0, peak + 0.12, 0.8)), tilt(0.68, 0.12)),
      pose(0.63 + w, down, tilt(0), false), // vuruş: hızlanarak iner
      pose(0.69 + w, down.clone().add(v(0, 0.09, 0)), tilt(0.03)),
      pose(0.77 + w, down, tilt(0)),
      pose(1.25 + w, down, tilt(0)),
      pose(1.75 + w, away, tilt(0.15)),
    ];
    const grabTime = path[1]!.time, impact = path[5]!.time, end = path.at(-1)!.time;
    const began = performance.now(), start = mesh.quaternion.clone();
    const upright = path[0]!.q.clone().invert();
    const inPalm = v(-0.12, 0.02, -1.15);
    hand.visible = true;
    this.ticks.add((now) => {
      if (!hand.visible) return false;
      const time = Math.min(end, (now - began) / 1000);
      const next = Math.max(1, path.findIndex((f) => f.time > time) < 0 ? path.length - 1 : path.findIndex((f) => f.time > time));
      const a = path[next - 1]!, b = path[next]!;
      const t = Math.min(1, Math.max(0, (time - a.time) / (b.time - a.time)));
      const u = b.eases ? t * t * (3 - 2 * t) : t * t;
      hand.position.lerpVectors(a.p, b.p, u);
      hand.quaternion.slerpQuaternions(a.q, b.q, u);
      if (time >= impact) {
        mesh.position.copy(target.p);
        mesh.quaternion.copy(target.q);
      } else if (time >= grabTime) {
        mesh.position.copy(inPalm).applyQuaternion(hand.quaternion).add(hand.position);
        const lying = hand.quaternion.clone().multiply(upright).multiply(target.q);
        mesh.quaternion.slerpQuaternions(start, lying, Math.min(1, (time - grabTime) / 0.3));
      }
      return time < end;
    });
    await sleep(impact, signal);
    onImpact();
    this.dust(target.p, big);
    this.shake(big ? 0.3 : 0.19);
    this.jolt(card, big ? 0.34 : 0.2);
    await sleep(end - impact + 0.05, signal);
    hand.visible = false;
    this.place(card, target);
  }

  private handOf(seat: number): THREE.Group {
    let hand = this.hands.get(seat);
    if (!hand) {
      hand = makeHand(this.names[seat]!);
      this.hands.set(seat, hand);
      this.scene.add(hand);
    }
    return hand;
  }

  /** İlk vuruşta takılma olmasın diye elleri önceden üretir. */
  prepareHands(): void { this.names.forEach((_, seat) => { this.handOf(seat).visible = false; }); }

  private shake(size: number): void {
    const began = performance.now(), length = 380;
    this.ticks.add((now) => {
      const t = (now - began) / length;
      this.camera.position.copy(HOME);
      if (t >= 1) return false;
      const amount = size * (1 - t) ** 1.6, wave = Math.cos(t * 9 * Math.PI);
      this.camera.position.x += amount * 0.5 * wave;
      this.camera.position.y -= amount * wave;
      return true;
    });
  }

  /** Vuruşla masadaki bütün kartlar bir an havalanır. */
  private jolt(slammed: Card, rise: number): void {
    const now0 = performance.now();
    const items = FULL_DECK.filter((c) => c.id !== slammed.id && !this.flights.has(c.id) && !this.humanHand.some((h) => h.id === c.id))
      .map((c) => ({ id: c.id, mesh: this.cards[c.id]!, base: this.cards[c.id]!.position.y, h: rise * range(0.35, 1), d: range(160, 230) }));
    this.ticks.add((now) => {
      let active = false;
      for (const item of items) {
        if (this.flights.has(item.id)) continue;
        const t = Math.min(1, (now - now0) / item.d);
        item.mesh.position.y = item.base + item.h * 4 * t * (1 - t);
        if (t < 1) active = true;
      }
      return active;
    });
  }

  private dotTexture?: THREE.Texture;
  private dust(at: THREE.Vector3, big: boolean): void {
    this.dotTexture ??= new THREE.CanvasTexture(softDot());
    const group = new THREE.Group();
    const puffs = Array.from({ length: big ? 46 : 28 }, () => {
      const sprite = new THREE.Sprite(new THREE.SpriteMaterial({ map: this.dotTexture!, color: 0xede0c2, transparent: true, depthWrite: false }));
      const angle = range(0, 2 * Math.PI);
      sprite.position.set(at.x + Math.cos(angle) * 0.9, 0.08, at.z + Math.sin(angle) * 0.9);
      group.add(sprite);
      return { sprite, speed: v(Math.cos(angle), range(0.1, 0.45), Math.sin(angle)).multiplyScalar(range(1.2, big ? 3 : 2.2)), size: range(0.35, 0.8), life: range(0.5, 1), from: sprite.position.clone() };
    });
    this.scene.add(group);
    const began = performance.now();
    this.ticks.add((now) => {
      const time = (now - began) / 1000;
      for (const p of puffs) {
        const t = Math.min(1, time / p.life);
        p.sprite.position.copy(p.from).addScaledVector(p.speed, (1 - Math.exp(-3.4 * time)) / 3.4);
        p.sprite.scale.setScalar(p.size * (0.7 + t));
        p.sprite.material.opacity = 0.2 * (1 - t);
      }
      if (time < 1) return true;
      this.scene.remove(group);
      puffs.forEach((p) => p.sprite.material.dispose());
      return false;
    });
  }

  // --- Oyuncunun eli ve işaretçi

  private setHumanHand(cards: Card[]): void {
    this.humanHand = cards;
    this.hovered = -1;
    // Görünmez yüzeyler sabit durur; kart yükselirken imleç altından kaçıp titremez.
    for (const proxy of this.proxies) proxy.geometry.dispose();
    this.proxies = cards.map((_, i) => {
      const slot = this.handSlot(0, i, cards.length);
      const mesh = new THREE.Mesh(new THREE.PlaneGeometry(1.32, CARD.h + 0.12));
      mesh.position.copy(slot.p);
      mesh.quaternion.copy(slot.q);
      mesh.updateMatrixWorld();
      return mesh;
    });
  }

  setHovered(index: number): void {
    if (index === this.hovered) return;
    const old = this.hovered;
    this.hovered = index;
    for (const i of [old, index]) {
      const card = this.humanHand[i];
      if (!card) continue;
      const slot = this.handSlot(0, i, this.humanHand.length);
      if (i === index) slot.p.add(v(0, 0.22, 0.12).applyQuaternion(slot.q));
      this.move(card, slot, 0.16);
    }
  }

  humanCard(index: number): Card | undefined { return this.humanHand[index]; }

  pick(clientX: number, clientY: number): Pick {
    const box = this.renderer.domElement.getBoundingClientRect();
    this.raycaster.setFromCamera(new THREE.Vector2(((clientX - box.left) / box.width) * 2 - 1, 1 - ((clientY - box.top) / box.height) * 2), this.camera);
    const hit = this.raycaster.intersectObjects([...this.proxies, this.paperMesh], false)[0];
    if (!hit) return null;
    return hit.object === this.paperMesh ? { kind: "yazboz" } : { kind: "card", index: this.proxies.indexOf(hit.object as THREE.Mesh) };
  }

  /** Dünya noktasının sahne içindeki piksel konumu. */
  private project(point: THREE.Vector3): { x: number; y: number } {
    const p = point.project(this.camera);
    return { x: ((p.x + 1) / 2) * this.host.clientWidth, y: ((1 - p.y) / 2) * this.host.clientHeight };
  }

  bubblePoint(seat: number): { x: number; y: number } {
    return this.project(v(0, 0.9, this.isSide(seat) ? 5.4 : 4.4).applyQuaternion(turnY(this.seats[seat] ?? 0)));
  }

  /** Testlerin tıklama noktası bulması için. */
  screenPoint(target: "yazboz" | number): { x: number; y: number } {
    return this.project((target === "yazboz" ? this.paperMesh : this.proxies[target]!).position.clone());
  }
}

function roundedShape(x: number, y: number, r: number): THREE.Shape {
  const s = new THREE.Shape();
  s.moveTo(-x + r, -y).lineTo(x - r, -y).absarc(x - r, -y + r, r, -Math.PI / 2, 0, false);
  s.lineTo(x, y - r).absarc(x - r, y - r, r, 0, Math.PI / 2, false);
  s.lineTo(-x + r, y).absarc(-x + r, y - r, r, Math.PI / 2, Math.PI, false);
  s.lineTo(-x, -y + r).absarc(-x + r, -y + r, r, Math.PI, 1.5 * Math.PI, false);
  return s;
}

function planarUV(geometry: THREE.BufferGeometry, w: number, h: number): void {
  const pos = geometry.getAttribute("position"), uv = geometry.getAttribute("uv");
  for (let i = 0; i < pos.count; i++) uv.setXY(i, pos.getX(i) / w + 0.5, pos.getY(i) / h + 0.5);
}

/** Yuvarlak köşeli kart: ön yüz (+Z), arka yüz (-Z), kenar. */
function cardGeometry(): THREE.BufferGeometry {
  const r = 0.09, steps = 6, hx = CARD.w / 2, hy = CARD.h / 2, z = CARD.t / 2;
  const outline: [number, number][] = [];
  for (const [cx, cy, from] of [[hx - r, hy - r, 0], [-hx + r, hy - r, 1], [-hx + r, -hy + r, 2], [hx - r, -hy + r, 3]] as const) {
    for (let i = 0; i <= steps; i++) {
      const a = ((from + i / steps) * Math.PI) / 2;
      outline.push([cx + r * Math.cos(a), cy + r * Math.sin(a)]);
    }
  }
  const pos: number[] = [], normal: number[] = [], uv: number[] = [], index: number[] = [];
  const n = outline.length, geometry = new THREE.BufferGeometry();
  for (const side of [1, -1]) {
    const base = pos.length / 3, start = index.length;
    for (const [x, y] of [[0, 0] as [number, number], ...outline]) {
      pos.push(x, y, side * z);
      normal.push(0, 0, side);
      uv.push(0.5 + (side * x) / CARD.w, 0.5 + y / CARD.h);
    }
    for (let i = 0; i < n; i++) {
      const a = base + 1 + i, b = base + 1 + ((i + 1) % n);
      index.push(...(side > 0 ? [base, a, b] : [base, b, a]));
    }
    geometry.addGroup(start, n * 3, side > 0 ? 0 : 1);
  }
  const base = pos.length / 3, start = index.length;
  for (const [x, y] of outline) for (const side of [1, -1]) {
    const l = Math.hypot(x, y);
    pos.push(x, y, side * z);
    normal.push(x / l, y / l, 0);
    uv.push(0, 0);
  }
  for (let i = 0; i < n; i++) {
    const a = base + 2 * i, b = base + 2 * ((i + 1) % n);
    index.push(a, a + 1, b, b, a + 1, b + 1);
  }
  geometry.addGroup(start, n * 6, 2);
  geometry.setAttribute("position", new THREE.Float32BufferAttribute(pos, 3));
  geometry.setAttribute("normal", new THREE.Float32BufferAttribute(normal, 3));
  geometry.setAttribute("uv", new THREE.Float32BufferAttribute(uv, 2));
  geometry.setIndex(index);
  return geometry;
}

if (Math.abs(CARD_W / CARD_H - CARD.w / CARD.h) > 0.001) throw new Error("Kart resmi ile kart ölçüsü uyuşmuyor");
