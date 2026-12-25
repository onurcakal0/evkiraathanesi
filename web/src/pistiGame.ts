import { JACK } from "./cards";
import { Deps, Game } from "./game";
import { pistiReward, Reward } from "./kantin";
import { PistiEvent, PistiState } from "./net";
import { CardId, CardTable, PistiScene } from "./pistiScene";
import { sleep } from "./stage";
import { Sheet } from "./tableArt";
import { PISTI } from "./talk";

const rank = (card: CardId) => (card % 13) + 1;

/** Pişti masası: sunucudan gelen olayları kart hareketine, sese ve lafa çevirir. */
export class PistiGame extends Game<PistiState> {
  private table: CardTable = { deck: Array.from({ length: 52 }, (_, i) => i), pile: [], closed: 0, hands: [[], []], taken: [[], []] };
  private isSending = false;

  constructor(d: Deps, private readonly scene: PistiScene, first: PistiState) {
    super(d, scene, first);
    this.scene.prepareHands();
    let waited = 0;
    this.every(() => 1000, () => {
      waited = this.isMyTurn && d.isAtTable() ? waited + 1 : 0;
      if (waited && waited % 14 === 0) d.talk.someone([], PISTI.waiting);
    });
  }

  get deckCount(): number { return this.state.m?.deste ?? 52; }

  get sheet(): Sheet {
    const m = this.state.m;
    if (!m) return { columns: this.names, rows: [], live: null, totals: this.names.map(() => 0), winners: [] };
    return { columns: this.names, rows: m.gecmis, live: m.simdi, totals: m.toplam.map((t, i) => t + (m.simdi?.[i] ?? 0)), winners: m.kazanan };
  }

  protected prize(s: PistiState): Reward | null {
    return s.m?.kazanan[0] === 0 ? pistiReward(s.m.hedef, s.koltuklar.length, ...s.m.bahsis) : null;
  }

  protected seat(names: string[]): void {
    this.scene.configure(names);
    if (this.table.hands.length !== names.length) this.jumpTo(this.state);
  }

  // --- Oyuncu

  point(x: number, y: number): boolean {
    const pick = this.scene.pick(x, y);
    this.scene.setHovered(pick?.kind === "card" && this.isMyTurn ? pick.index : -1);
    return !!pick && (pick.kind !== "card" || this.isMyTurn);
  }

  /** Yazboza dokunulduysa true. */
  click(x: number, y: number): boolean {
    const pick = this.scene.pick(x, y);
    if (pick?.kind === "yazboz") return true;
    if (pick?.kind === "treat") this.desk.nibble();
    if (pick?.kind === "card") void this.throwCard(pick.index);
    return false;
  }

  private async throwCard(index: number): Promise<void> {
    const card = this.scene.humanCard(index);
    if (card === undefined || !this.isMyTurn || this.isSending) return;
    this.isSending = true;
    await this.act("at", { c: card });
    this.isSending = false;
  }

  // --- Olaylar

  /** Kapalı duran `held` kartının aslında `real` olduğu öğrenildi. */
  private reveal(held: CardId, real: CardId): CardId {
    if (held !== real) {
      this.scene.swap(held, real);
      const swap = (c: CardId) => (c === held ? real : c === real ? held : c), t = this.table;
      t.deck = t.deck.map(swap);
      t.pile = t.pile.map(swap);
      t.hands = t.hands.map((h) => h.map(swap));
      t.taken = t.taken.map((h) => h.map(swap));
    }
    return real;
  }

  protected async play(s: PistiState, signal: AbortSignal): Promise<void> {
    for (const e of s.olay) {
      if (e.t === "el") await this.newHand(e, s, signal);
      else if (e.t === "dagit") await this.deal(e, signal);
      else if (e.t === "at") await this.thrown(e, s, signal);
      else await this.handOver(e, s, signal);
    }
  }

  private async newHand(e: Extract<PistiEvent, { t: "el" }>, s: PistiState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d, n = s.koltuklar.length, t = this.table;
    t.deck = [...t.deck, ...t.pile, ...t.hands.flat(), ...t.taken.flat()];
    t.pile = [];
    t.hands = Array.from({ length: n }, () => []);
    t.taken = Array.from({ length: n }, () => []);
    this.scene.highlightPlate(null);
    sound.play("shuffle");
    this.greet(e.no, talk.seats);
    await this.scene.gather(t.deck, signal);
    this.reveal(t.deck.at(-4)!, e.acik);
    t.pile = t.deck.splice(-4).reverse();
    t.closed = 3;
    await this.scene.dealPile(t.pile, () => {}, signal);
  }

  private async deal(e: Extract<PistiEvent, { t: "dagit" }>, signal: AbortSignal): Promise<void> {
    const t = this.table, n = t.hands.length, order: { player: number; card: CardId }[] = [];
    for (let round = 0; round < 4; round++) {
      for (let i = 0; i < n; i++) {
        const player = (e.ilk + i) % n;
        if (player === 0) this.reveal(t.deck.at(-1)!, e.el[round]!);
        const card = t.deck.pop()!;
        t.hands[player]!.push(card);
        order.push({ player, card });
      }
    }
    await this.scene.deal(order, () => {}, signal);
  }

  private async thrown(e: Extract<PistiEvent, { t: "at" }>, s: PistiState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d, t = this.table, hand = t.hands[e.k]!, n = t.hands.length;
    this.scene.highlightPlate(e.k);
    if (!hand.includes(e.c)) this.reveal(hand[Math.floor(Math.random() * hand.length)]!, e.c);
    const rest = t.hands[e.k] = t.hands[e.k]!.filter((c) => c !== e.c), index = t.pile.length;
    t.pile.push(e.c);
    // Yerdeki son kartı atan; pişti yenirse tüh çekecek olan odur.
    const previous = (e.k + n - 1) % n, isJack = rank(e.c) === JACK;
    if (!e.al) {
      if (index === 0) talk.say(e.k, PISTI.openThrow, { chance: 0.3, idle: true });
      return this.scene.throwCard(e.c, e.k, index, rest, signal);
    }
    if (e.al === "normal") {
      await this.scene.throwCard(e.c, e.k, index, rest, signal);
      await sleep(0.45, signal);
      if (e.n >= 7) {
        talk.say(e.k, isJack && Math.random() < 0.5 ? PISTI.jackTake : PISTI.tookBigPile, { chance: 0.75, after: 0.3 });
        talk.someone([e.k], PISTI.lostBigPile, { chance: e.k === 0 ? 0.75 : 0.45, after: 1 });
      } else talk.say(e.k, isJack ? PISTI.jackTake : PISTI.smallTake, { chance: 0.4, after: 0.2, idle: true });
    } else {
      const big = e.al === "vale";
      await this.scene.slam(e.c, e.k, index, rest, big, () => {
        sound.play(big ? "bigSlam" : "slam");
        talk.say(e.k, big ? PISTI.madeJackPisti : PISTI.madePisti, { after: 0.25 });
        talk.say(previous, PISTI.gotPisti, { after: e.k === 0 ? 0.35 : 1.1 });
        talk.someone([e.k, previous], PISTI.watchedPisti, { chance: 0.6, after: 1.7 });
      }, signal);
    }
    sound.play("collect");
    const cards = t.pile;
    t.pile = [];
    t.closed = 0;
    t.taken[e.k]!.push(...cards);
    await this.scene.collect(cards, e.k, e.al !== "normal", signal);
    if (s.evre === "oyun") this.showSheet(s);
  }

  private async handOver(e: Extract<PistiEvent, { t: "elsonu" }>, s: PistiState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d, t = this.table, m = s.m!;
    this.scene.highlightPlate(null);
    if (e.k !== null && t.pile.length) {
      await sleep(0.5, signal);
      sound.play("collect");
      const cards = t.pile;
      t.pile = [];
      t.taken[e.k]!.push(...cards);
      await this.scene.collect(cards, e.k, false, signal);
    }
    await sleep(0.4, signal);
    if (s.evre === "son") {
      sound.play(m.kazanan[0] === 0 ? "bigWin" : "win");
      for (const seat of talk.seats) talk.say(seat, m.kazanan.includes(seat) ? PISTI.wonGame : PISTI.lostGame, { after: seat * 0.7 });
      return;
    }
    const points = m.sonuc!.map((x) => x.toplam);
    for (const seat of talk.seats) {
      if (points[seat] === Math.max(...points)) talk.say(seat, PISTI.wonHand, { chance: 0.7, after: 0.4 });
      else if (points[seat] === Math.min(...points)) talk.say(seat, PISTI.lostHand, { chance: 0.7, after: 1.3 });
    }
  }

  /** El başı lafı: puan durumu belliyse öndeki övünür, gerideki umutlanır. */
  private greet(hand: number, seats: number[]): void {
    const { talk } = this.d, totals = hand > 1 ? this.state.m?.toplam : undefined, seat = seats[Math.floor(Math.random() * seats.length)];
    if (totals && seat !== undefined && Math.max(...totals) > Math.min(...totals) && Math.random() < 0.5) {
      if (totals[seat] === Math.max(...totals)) return talk.say(seat, PISTI.ahead, { after: 0.8 });
      if (totals[seat] === Math.min(...totals)) return talk.say(seat, PISTI.behind, { after: 0.8 });
    }
    talk.someone([], PISTI.handStart, { chance: 0.8, after: 0.8 });
  }

  // --- Eşitleme

  protected settle(): void {
    const m = this.state.m, t = this.table;
    if (!m) return this.jump();
    const matches = t.deck.length === m.deste && t.pile.length === m.yer.length && t.hands.every((h, i) => h.length === m.adet[i])
      && t.taken.every((h, i) => h.length === m.alinan[i]) && m.el.every((c) => t.hands[0]!.includes(c));
    if (!matches) return this.jump();
    this.scene.highlightPlate(m.sira);
    this.showSheet(this.state);
  }

  protected jump(): void {
    this.d.talk.clear();
    this.jumpTo(this.state);
    this.scene.highlightPlate(this.state.m?.sira ?? null);
    this.showSheet(this.state);
  }

  private jumpTo(s: PistiState): void {
    const m = s.m, n = s.koltuklar.length;
    const known = new Set<CardId>([...(m?.el ?? []), ...(m?.yer ?? []).filter((c) => c !== null)]);
    const free = Array.from({ length: 52 }, (_, i) => i).filter((c) => !known.has(c));
    const draw = (count: number) => free.splice(0, count);
    this.table = {
      pile: (m?.yer ?? []).map((c) => c ?? draw(1)[0]!), closed: (m?.yer ?? []).filter((c) => c === null).length,
      hands: Array.from({ length: n }, (_, i) => (i === 0 ? [...(m?.el ?? [])] : draw(m?.adet[i] ?? 0))),
      taken: Array.from({ length: n }, (_, i) => draw(m?.alinan[i] ?? 0)),
      deck: free,
    };
    this.scene.sync(this.table);
  }

  private shown = "";
  private showSheet(s: PistiState): void {
    const before = this.state;
    this.state = s;
    const sheet = this.sheet, key = JSON.stringify(sheet);
    this.state = before;
    if (key !== this.shown) { this.shown = key; this.scene.showSheet(sheet); }
  }
}
