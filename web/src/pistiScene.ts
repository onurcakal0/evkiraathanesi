import * as THREE from "three";
import { Settings } from "./appearance";
import { cardBack, CARD_H, CARD_W, cardFace } from "./cardArt";
import { FULL_DECK } from "./cards";
import { makeHand } from "./hand";
import { flat, range, sleep, Slot, Stage, turnX, turnY, turnZ, v } from "./stage";

interface Pose extends Slot { time: number; eases: boolean }
export type Pick = { kind: "card"; index: number } | { kind: "yazboz" | "treat" } | null;
/** Kartlar 0-51 kimlikle anılır. */
export type CardId = number;

const CARD = { w: 1.25, h: 1.75, t: 0.014 };
const height = (index: number) => 0.012 + index * (CARD.t + 0.002);
/** Aynı kart hep aynı hafif dağınıklıkla durur. */
const jitter = (card: CardId, salt: number) => {
  const x = Math.sin((card + 1) * 12.9898 + salt * 78.233) * 43758.547;
  return (x - Math.floor(x)) * 2 - 1;
};

/** Yerler: destedekiler, yerdekiler (alttan üste), eller ve toplananlar. Görünmeyen kartların kimliği uydurmadır. */
export interface CardTable { deck: CardId[]; pile: CardId[]; closed: number; hands: CardId[][]; taken: CardId[][] }

/** Pişti masası: kartların nerede durduğunu ve nasıl hareket ettiğini bilir, kuralları bilmez. */
export class PistiScene extends Stage {
  private readonly cards: THREE.Mesh[] = [];
  private readonly backMaterial = new THREE.MeshStandardMaterial({ roughness: 0.55 });
  private readonly hands = new Map<number, THREE.Group>();
  private proxies: THREE.Mesh[] = [];
  private names: string[] = ["Sen", "Kemal"];
  private seats = [0, Math.PI];
  private collected = [0, 0];
  private humanHand: CardId[] = [];
  private hovered = -1;
  private readonly textureScale: number;

  constructor(host: HTMLElement, settings: Settings) {
    super(host, settings, {
      half: { x: 6.3, z: 4.5 }, home: v(0, 9.3, 9.7), look: v(0, 0, 0.45), narrowest: 1.45,
      paper: v(2.75, 0.012, -0.45), pencil: v(3.67, 0, -0.35),
      treat: { p: [3.45, 0, 2.05], turn: -0.5 },
      keepsakes: { nazar: { p: [-1.55, 0, 1.75], turn: 0.3, scale: 0.72 }, tespih: { p: [-3.6, 0, 2.05], turn: 0.2, scale: 0.8 },
        sugarBowl: { p: [-2.5, 0, 1.2], scale: 0.9 }, samovar: { p: [2.75, 0, -3.45], scale: 0.72 } },
      rivals: [{ p: [0, 0, 0] }, { p: [3.6, 0, -2.15], scale: 0.9 }, { p: [-2.45, 0, -3.35], scale: 0.9 }, { p: [-3.7, 0, -2.1], scale: 0.9 }],
      emptyGlasses: false,
    });
    this.textureScale = this.isPhone ? 0.55 : 0.75;
    this.addCards();
    this.setMap(this.backMaterial, this.texture(cardBack(settings.pattern, settings.back, this.textureScale)));
    this.paintFaces();
    this.begin();
  }

  private addCards(): void {
    const geometry = cardGeometry();
    const edge = new THREE.MeshStandardMaterial({ color: 0xe0d9c7, roughness: 0.8 });
    for (const card of FULL_DECK) {
      const mesh = new THREE.Mesh(geometry, [new THREE.MeshStandardMaterial({ roughness: 0.55 }), this.backMaterial, edge]);
      mesh.castShadow = mesh.receiveShadow = true;
      this.cards.push(mesh);
      this.scene.add(mesh);
      this.place(mesh, this.deckSlot(card.id));
    }
  }

  private paintFaces(): void {
    for (const card of FULL_DECK) {
      const material = (this.cards[card.id]!.material as THREE.MeshStandardMaterial[])[0]!;
      this.setMap(material, this.texture(cardFace(card, this.settings.face, this.textureScale)));
    }
  }

  override apply(next: Settings): void {
    const old = this.settings;
    super.apply(next);
    if (next.pattern !== old.pattern || next.back !== old.back) {
      this.setMap(this.backMaterial, this.texture(cardBack(next.pattern, next.back, this.textureScale)));
    }
    if (next.face !== old.face) this.paintFaces();
  }

  // --- Yerler

  private deckSlot(index: number): Slot { return { p: v(-2.75, height(index), -0.35), q: flat(false, 0.06) }; }

  private pileSlot(index: number, card: CardId, faceUp: boolean): Slot {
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

  private move(card: CardId, to: Slot, duration: number, delay = 0, lift = 0): void { this.fly(this.cards[card]!, to, duration, delay, lift); }

  /** Kapalı bir kartın gerçekte hangisi olduğu öğrenilince iki kartın kimliği değişir; görüntü yerinde kalır. */
  swap(a: CardId, b: CardId): void {
    if (a === b) return;
    const [x, y] = [this.cards[a]!, this.cards[b]!];
    const [m, n] = [x.material as THREE.Material[], y.material as THREE.Material[]];
    [m[0], n[0]] = [n[0]!, m[0]!];
    [this.cards[a], this.cards[b]] = [y, x];
  }

  /** Her kartı bulunduğu yere animasyonsuz koyar. */
  sync(t: CardTable): void {
    this.ticks.clear();
    this.camera.position.copy(this.layout.home);
    for (const hand of this.hands.values()) hand.visible = false;
    t.deck.forEach((c, i) => this.place(this.cards[c]!, this.deckSlot(i)));
    t.pile.forEach((c, i) => this.place(this.cards[c]!, this.pileSlot(i, c, i >= t.closed)));
    t.hands.forEach((hand, seat) => hand.forEach((c, i) => this.place(this.cards[c]!, this.handSlot(seat, i, hand.length))));
    t.taken.forEach((cards, seat) => cards.forEach((c, i) => this.place(this.cards[c]!, this.collectedSlot(seat, i, false))));
    this.collected = t.taken.map((c) => c.length);
    this.setHumanHand(t.hands[0] ?? []);
  }

  // --- Oyun olayları

  configure(names: string[]): void {
    if (names.join("|") === this.names.join("|") && this.plates.length) return;
    this.dirty = true;
    this.names = names;
    this.seats = names.length === 2 ? [0, Math.PI] : [0, Math.PI / 2, Math.PI, -Math.PI / 2];
    if (this.collected.length !== names.length) this.collected = names.map(() => 0);
    for (const hand of this.hands.values()) this.scene.remove(hand);
    this.hands.clear();
    this.clearPlates();
    names.forEach((name, seat) => {
      if (seat === 0) return void this.plates.push(null);
      const plate = this.makePlate(name);
      plate.position.copy(v(0, 0.248, this.isSide(seat) ? 6.675 : 4.875).applyQuaternion(turnY(this.seats[seat]!)));
      plate.quaternion.copy(turnY(this.isSide(seat) ? this.seats[seat]! : 0).multiply(turnX(-Math.PI / 2)));
      this.plates.push(plate);
    });
  }

  /** Tüm kartları desteye toplar ve karıştırır. `deck` alttan üste sıradadır. */
  async gather(deck: CardId[], signal: AbortSignal): Promise<void> {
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

  async dealPile(cards: CardId[], onCard: () => void, signal: AbortSignal): Promise<void> {
    for (const [i, card] of cards.entries()) {
      this.move(card, this.pileSlot(i, card, i === cards.length - 1), 0.34, 0, 0.5);
      onCard();
      await sleep(0.16, signal);
    }
    await sleep(0.25, signal);
  }

  async deal(order: { player: number; card: CardId }[], onCard: () => void, signal: AbortSignal): Promise<void> {
    const dealt = this.seats.map(() => 0);
    for (const { player, card } of order) {
      this.move(card, this.handSlot(player, dealt[player]!++, 4), 0.38, 0, 0.7);
      onCard();
      await sleep(0.085, signal);
    }
    await sleep(0.35, signal);
    this.setHumanHand(order.filter((d) => d.player === 0).map((d) => d.card));
  }

  private closeRanks(seat: number, remaining: CardId[]): void {
    if (seat === 0) this.setHumanHand(remaining);
    remaining.forEach((card, i) => this.move(card, this.handSlot(seat, i, remaining.length), 0.28));
  }

  async throwCard(card: CardId, seat: number, pileIndex: number, remaining: CardId[], signal: AbortSignal): Promise<void> {
    this.move(card, this.pileSlot(pileIndex, card, true), 0.36, 0, seat === 0 ? 0.35 : 0.8);
    this.closeRanks(seat, remaining);
    await sleep(0.3, signal);
  }

  /** Yerdeki kartları düzeltip alanın önüne taşır. Piştide alınan kart açık ve yan konur. */
  async collect(cards: CardId[], seat: number, isPisti: boolean, signal: AbortSignal): Promise<void> {
    cards.forEach((card, i) => this.move(card, { p: v(0.1, height(i) + 0.25, -0.35), q: this.cards[card]!.quaternion.clone() }, 0.18));
    await sleep(0.2, signal);
    cards.forEach((card, i) =>
      this.move(card, this.collectedSlot(seat, this.collected[seat]! + i, isPisti && i === 0), 0.45, Math.min(0.25, i * 0.02), 0.9));
    this.collected[seat]! += cards.length;
    await sleep(0.6, signal);
  }

  /** Oyuncunun eli kartı alır, havaya kaldırır ve masaya vurur. `onImpact` tam vuruş anında çağrılır. */
  async slam(card: CardId, seat: number, pileIndex: number, remaining: CardId[], big: boolean, onImpact: () => void, signal: AbortSignal): Promise<void> {
    const mesh = this.cards[card]!;
    this.flights.delete(mesh);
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
    this.place(mesh, target);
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

  /** Vuruşla masadaki bütün kartlar bir an havalanır. */
  private jolt(slammed: CardId, rise: number): void {
    const now0 = performance.now();
    const items = FULL_DECK.filter((c) => c.id !== slammed && !this.flights.has(this.cards[c.id]!) && !this.humanHand.includes(c.id))
      .map((c) => ({ mesh: this.cards[c.id]!, base: this.cards[c.id]!.position.y, h: rise * range(0.35, 1), d: range(160, 230) }));
    this.ticks.add((now) => {
      let active = false;
      for (const item of items) {
        if (this.flights.has(item.mesh)) continue;
        const t = Math.min(1, (now - now0) / item.d);
        item.mesh.position.y = item.base + item.h * 4 * t * (1 - t);
        if (t < 1) active = true;
      }
      return active;
    });
  }

  // --- Oyuncunun eli ve işaretçi

  private setHumanHand(cards: CardId[]): void {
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
      if (card === undefined) continue;
      const slot = this.handSlot(0, i, this.humanHand.length);
      if (i === index) slot.p.add(v(0, 0.22, 0.12).applyQuaternion(slot.q));
      this.move(card, slot, 0.16);
    }
  }

  humanCard(index: number): CardId | undefined { return this.humanHand[index]; }

  pick(clientX: number, clientY: number): Pick {
    this.aim(clientX, clientY);
    const hit = this.raycaster.intersectObjects([...this.proxies, this.paperMesh, ...this.kantin.pickable], true)[0];
    if (!hit) return null;
    if (hit.object === this.paperMesh) return { kind: "yazboz" };
    const index = this.proxies.indexOf(hit.object as THREE.Mesh);
    return index < 0 ? { kind: "treat" } : { kind: "card", index };
  }

  bubblePoint(seat: number): { x: number; y: number } {
    return this.project(v(0, 0.9, this.isSide(seat) ? 5.4 : 4.4).applyQuaternion(turnY(this.seats[seat] ?? 0)));
  }

  /** Testlerin tıklama noktası bulması için. */
  screenPoint(target: "yazboz" | number): { x: number; y: number } {
    return this.project((target === "yazboz" ? this.paperMesh : this.proxies[target]!).position.clone());
  }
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
