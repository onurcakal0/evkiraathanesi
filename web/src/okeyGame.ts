import { Deps, Game } from "./game";
import { okeyReward, Reward } from "./kantin";
import { OkeyEvent, OkeyScore, OkeyState, OkeyView, Reply } from "./net";
import { OkeyScene, Tint, TileTable } from "./okeyScene";
import { sleep } from "./stage";
import { Sheet } from "./tableArt";
import { OKEY } from "./talk";
import { Meld, Rack, Rules, SLOTS, sumPoints, Tile } from "./tiles";

const FOUL = 101;
type Of<K> = Extract<OkeyEvent, { t: K }>;

/** 101 masası: sunucudan gelen olayları taş hareketine, sese ve lafa çevirir; oyuncunun ıstakasını tutar. */
export class OkeyGame extends Game<OkeyState> {
  private table: TileTable;
  private rules = new Rules(0);
  selected: Tile | null = null;
  isDealing = false;
  /** Istakada yan yana duran geçerli perler. */
  series: Meld[] = [];
  pairs: Meld[] = [];
  /** Sunucunun cezası var diye uyardığı hamle; aynısı tekrarlanırsa yapılır. */
  private warned = "";
  private isSending = false;
  /** Oyuncunun iki kez dokunup çevirdiği taşlar. */
  private turned = new Set<Tile>();
  private lastTap = { tile: -1, at: 0 };
  isWorking = false;
  private press: { tile: Tile; x: number; y: number; isDrag: boolean } | null = null;

  constructor(d: Deps, private readonly scene: OkeyScene, first: OkeyState) {
    super(d, scene, first);
    this.table = this.build(null);
    let waited = 0;
    this.every(() => 1800 + Math.random() * 2700, () => {
      if (!this.isPlaying || !d.isAtTable() || this.isDealing) return;
      this.tidy(1 + Math.floor(Math.random() * 3));
      waited = this.isMyTurn ? waited + 3 : 0;
      if (waited > 18) { d.talk.someone([], OKEY.waiting); waited = -7; }
    });
  }

  get rack(): Rack { return this.table.racks[0]!; }
  get seriesPoints(): number { return sumPoints(this.series); }
  get isAssisted(): boolean { return this.state.m?.yardim ?? false; }
  get openKind(): "seri" | "cift" | null { return this.state.m?.actigi[0] ?? null; }
  get canPlay(): boolean { return this.isMyTurn && this.state.m!.evre === "oyna"; }
  get canDraw(): boolean { return this.isMyTurn && this.state.m!.evre === "cek"; }
  get canReturn(): boolean { return this.canPlay && this.state.m!.alinan !== null; }
  /** Elde kalanların ceza değeri. */
  get left(): number { return this.rack.tiles.filter((t) => !this.rules.isOkey(t)).reduce((sum, t) => sum + this.rules.value(t), 0); }
  /** Seçili taşın işlenebileceği ilk per (yalnızca yardımlı oyunda gösterilir). */
  get workTarget(): number | null {
    return this.isAssisted && this.canPlay && this.openKind && this.selected !== null ? this.rules.target(this.selected, this.table.melds) : null;
  }

  /** Perlerin dışında kalan ve yerdeki bir pere uyan taş; okey elde kalır, son taş atmaya saklanır. */
  private get nextWork(): { c: Tile; per: number } | null {
    if (!this.isAssisted || !this.openKind || this.rack.tiles.length < 2) return null;
    const kept = new Set((this.openKind === "seri" ? this.series : this.pairs).flatMap((m) => m.tiles));
    const loose = this.rack.tiles.filter((t) => !kept.has(t) && !this.rules.isOkey(t)).sort((a, b) => this.rules.value(b) - this.rules.value(a));
    for (const c of loose) {
      const per = this.rules.target(c, this.table.melds);
      if (per !== null) return { c, per };
    }
    return null;
  }
  get canAutoWork(): boolean { return !this.isWorking && this.canPlay && this.nextWork !== null; }

  /** Taş ıstakada ters mi duruyor? Yardımlı oyunda okey kendiliğinden ters durur, her taş iki dokunuşla çevrilir. */
  private isFlipped(tile: Tile): boolean { return (this.isAssisted && this.rules.isOkey(tile)) !== this.turned.has(tile); }
  private get flipped(): Set<Tile> { return new Set(this.rack.tiles.filter((t) => this.isFlipped(t))); }

  get sheet(): Sheet {
    const m = this.state.m;
    if (!m) return { columns: this.names, rows: [], live: null, totals: this.names.map(() => 0), winners: [] };
    const sum = (values: number[]) => m.taraflar.map((side) => side.reduce((a, i) => a + values[i]!, 0));
    const live = m.sonuc ? null : sum(m.ceza);
    const winners = m.onde.map((side) => m.taraflar.findIndex((t) => t.join() === side.join()));
    return { columns: m.esli ? ["Biz", "Onlar"] : this.names, rows: m.gecmis.map(sum), live, totals: sum(m.toplam).map((t, i) => t + (live?.[i] ?? 0)), winners };
  }

  protected prize(s: OkeyState): Reward | null {
    // Beraberlikte kimse marka almaz.
    return s.m?.onde.length === 1 && s.m.onde[0]!.includes(0) ? okeyReward(s.m.el_sayisi) : null;
  }

  protected seat(names: string[]): void { this.scene.configure(names); }

  // --- Oyuncunun hamleleri

  private async move(t: string, data: Record<string, unknown> = {}): Promise<Reply> {
    if (!this.isMyTurn || this.isSending) return {};
    this.isSending = true;
    const key = t + JSON.stringify(data);
    const reply = await this.act(t, this.warned === key ? { ...data, emin: true } : data);
    this.warned = reply.uyari ? key : "";
    this.isSending = false;
    if (!reply.tamam) this.refresh();
    return reply;
  }

  draw(): void { if (this.canDraw) void this.move("cek"); }
  take(): void { if (this.canDraw) void this.move("al"); }
  giveBack(): void { void this.move("geri"); }
  lay(kind: "seri" | "cift"): void { void this.move("ac", { perler: (kind === "seri" ? this.series : this.pairs).map((m) => m.tiles) }); }
  work(meld = this.workTarget): void { if (this.selected !== null && meld !== null) void this.move("isle", { c: this.selected, per: meld }); }
  /** İşlek taşların hepsini, büyükten küçüğe, teker teker işler. */
  async autoWork(): Promise<void> {
    if (!this.canAutoWork) return;
    this.isWorking = true;
    this.selected = null;
    this.d.changed();
    const turn = this.state.m!.el_no;
    for (let i = 0; i < 22; i++) {
      // Önceki taşın masaya inmesi beklenir; sıra geçtiyse durulur.
      for (let wait = 0; wait < 40 && !this.canPlay; wait++) await new Promise((r) => setTimeout(r, 50));
      const next = this.canPlay && this.state.m!.el_no === turn ? this.nextWork : null;
      if (!next || !(await this.move("isle", next)).tamam) break;
      await new Promise((r) => setTimeout(r, 260));
    }
    this.isWorking = false;
    this.d.changed();
  }

  discard(tile = this.selected): void { if (tile !== null) void this.move("at", { c: tile }); }

  sort(kind: "seri" | "cift"): void {
    if (!this.isAssisted || this.isDealing || !this.rack.tiles.length) return;
    const hand = this.rack.tiles, melds = kind === "seri" ? this.rules.bestSeries(hand) : this.rules.bestPairs(hand);
    this.rack.arrange(melds.map((m) => m.tiles), this.rules.loose(hand, melds));
    this.d.sound.tileRow(7);
    this.refresh();
  }

  private shift(tile: Tile, slot: number): void {
    this.rack.move(tile, slot);
    this.d.sound.tile(0.55);
    this.refresh();
  }

  // --- İşaretçi

  pointerDown(x: number, y: number): void {
    const target = this.isDealing ? null : this.scene.pick(x, y);
    const tile = target?.kind === "rack" ? this.rack.slots[target.slot] ?? null : null;
    this.press = tile === null ? null : { tile, x, y, isDrag: false };
  }

  /** İmlecin altında dokunulacak bir şey varsa true. */
  pointerMove(x: number, y: number): boolean {
    if (this.press) {
      if (!this.press.isDrag && Math.hypot(x - this.press.x, y - this.press.y) < 6) return true;
      if (this.rack.slotOf(this.press.tile) < 0) return false;
      this.press.isDrag = true;
      this.scene.drag(this.press.tile, this.isFlipped(this.press.tile), x, y);
      return true;
    }
    const target = this.isDealing ? null : this.scene.pick(x, y);
    return !!target && (target.kind !== "rack" || this.rack.slots[target.slot] !== null);
  }

  /** Yazboza dokunulduysa true. */
  pointerUp(x: number, y: number): boolean {
    const press = this.press;
    this.press = null;
    this.scene.endDrag();
    if (this.isDealing) return false;
    const target = this.scene.pick(x, y);
    if (press?.isDrag) {
      if (this.rack.slotOf(press.tile) >= 0) {
        if (target?.kind === "rack") { this.selected = null; this.shift(press.tile, target.slot); }
        else if (target?.kind === "discard" && this.canPlay) this.discard(press.tile);
        else if (target?.kind === "meld" && this.canPlay) void this.move("isle", { c: press.tile, per: target.index });
      }
      this.refresh();
      return false;
    }
    switch (target?.kind) {
      case "rack": {
        const tile = this.rack.slots[target.slot]!;
        if (tile !== null) {
          const now = performance.now(), isDouble = this.lastTap.tile === tile && now - this.lastTap.at < 350;
          this.lastTap = { tile: isDouble ? -1 : tile, at: now };
          if (isDouble && !this.turned.delete(tile)) this.turned.add(tile);
          this.selected = isDouble || this.selected === tile ? null : tile;
          this.d.sound.tile(0.3);
          this.refresh();
        } else if (this.selected !== null) {
          const moved = this.selected;
          this.selected = null;
          this.shift(moved, target.slot);
        }
        break;
      }
      case "stock": this.draw(); break;
      case "take": this.take(); break;
      case "discard": this.discard(); break;
      case "meld": this.work(target.index); break;
      case "treat": this.desk.nibble(); break;
      case "yazboz": return true;
    }
    return false;
  }

  pointerCancel(): void {
    this.press = null;
    this.scene.endDrag();
    this.refresh();
  }

  // --- Olaylar

  /** `held` olarak duran kapalı taşın aslında `real` olduğu öğrenildi. */
  private reveal(held: Tile, real: Tile): void {
    if (held === real) return;
    this.scene.swap(held, real);
    const swap = <T extends Tile | null>(t: T): T => (t === held ? real : t === real ? held : t) as T, x = this.table;
    x.stock = x.stock.map(swap);
    x.discards = x.discards.map((d) => d.map(swap));
    for (const rack of x.racks) rack.slots = rack.slots.map(swap);
    if (x.indicator !== null) x.indicator = swap(x.indicator);
    for (const m of x.melds) m.tiles = m.tiles.map(swap);
  }

  /** Oyuncunun ıstakasından çıkan taşları açar ve ıstakadan alır. */
  private pull(seat: number, tiles: Tile[]): void {
    const rack = this.table.racks[seat]!;
    for (const tile of tiles) {
      if (rack.slotOf(tile) < 0) this.reveal(rack.tiles.filter((t) => !tiles.includes(t)).at(-1) ?? rack.tiles[0]!, tile);
      rack.remove(tile);
    }
  }

  protected async play(s: OkeyState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d, x = this.table, m = s.m!;
    this.warned = "";
    for (const e of s.olay) {
      switch (e.t) {
        case "el": await this.newHand(e, s, signal); break;
        case "cek": {
          const tile = x.stock.at(-1)!;
          if (e.c !== undefined) this.reveal(tile, e.c);
          this.hold(e.k, x.stock.pop()!);
          if (m.deste === 4 && m.actigi[e.k] === null) talk.say(e.k, OKEY.fewTiles, { chance: 0.6, idle: true });
          else if (e.k) talk.say(e.k, OKEY.thinking, { chance: 0.14, after: 0.8, idle: true });
          sound.tile();
          break;
        }
        case "al": {
          const from = (e.k + 3) % 4;
          this.hold(e.k, x.discards[from]!.pop()!);
          talk.say(e.k, OKEY.tookDiscard, { chance: 0.75, after: 0.2 });
          talk.say(from, OKEY.myDiscardTaken, { chance: 0.45, after: e.k ? 1.2 : 0.5 });
          sound.tile();
          break;
        }
        case "geri":
          this.pull(e.k, [e.c]);
          x.discards[(e.k + 3) % 4]!.push(e.c);
          this.foul(e.k, "GERİ KOYDU!", OKEY.youReturned);
          sound.tile();
          break;
        case "ac": await this.laid(e, s, signal); break;
        case "isle":
          await this.lift(e.k, e.c, signal);
          this.pull(e.k, [e.c]);
          x.melds = melds(m);
          sound.tile();
          break;
        case "at":
          await this.lift(e.k, e.c, signal);
          this.pull(e.k, [e.c]);
          x.discards[e.k]!.push(e.c);
          sound.tile(1);
          if (e.ceza) this.foul(e.k, e.ceza === "okey" ? "OKEY ATTI!" : "İŞLEK TAŞ!", OKEY.youFouled);
          break;
        case "bitti": this.refresh(); await this.finished(e, signal); break;
        case "tukendi":
          talk.someone([], OKEY.ranOut, { after: 0.3 });
          this.refresh();
          await sleep(1.2, signal);
          break;
        case "elsonu": break;
      }
      this.refresh();
    }
  }

  private hold(seat: number, tile: Tile): void {
    const rack = this.table.racks[seat]!;
    rack.sync([...rack.tiles, tile]);
  }

  /** Rakip oynayacağı taşı önce ıstakasından hafifçe kaldırır. */
  private async lift(seat: number, tile: Tile, signal: AbortSignal): Promise<void> {
    if (seat === 0) return;
    const rack = this.table.racks[seat]!;
    if (rack.slotOf(tile) < 0) this.reveal(rack.tiles[Math.floor(Math.random() * rack.tiles.length)]!, tile);
    this.table.raised = tile;
    this.refresh();
    await sleep(0.35, signal);
    this.table.raised = null;
  }

  private async newHand(e: Of<"el">, s: OkeyState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d;
    this.isDealing = true;
    this.selected = null;
    this.turned.clear();
    this.d.changed();
    this.scene.highlight(null, []);
    this.scene.setTints(new Map());
    talk.someone([], OKEY.handStart, { chance: 0.75, after: 0.6 });
    sound.tileShuffle();
    await this.scene.scatter(signal);

    // Önce 106 taş istiflenir, sonra dağıtım sırasıyla ıstakalara gider.
    this.table = this.build(s.m!, true);
    this.rules = new Rules(e.gosterge);
    const racks = this.table.racks, hands = racks.map((r) => r.tiles);
    const order = Array.from({ length: 85 }, (_, i) => hands[(e.ilk + i) % 4]![Math.floor(i / 4)]!);
    const empty = racks.map(() => new Rack());
    this.scene.sync({ ...this.table, stock: [...this.table.stock, ...[...order].reverse(), e.gosterge], indicator: null, racks: empty }, { duration: 0.45 });
    sound.tileRow(9);
    await sleep(0.75, signal);
    this.table.flipped = this.flipped;
    this.scene.sync(this.table, { duration: 0.36, delays: new Map(order.map((t, i) => [t, 0.15 + i * 0.022])) });
    for (let i = 0; i < 4; i++) {
      sound.tileRow(6);
      await sleep(0.52, signal);
    }
    await sleep(0.4, signal);
    this.isDealing = false;
  }

  /** Perler masaya teker teker, taşları tıkırdayarak iner. */
  private async laid(e: Of<"ac">, s: OkeyState, signal: AbortSignal): Promise<void> {
    const { sound, talk } = this.d;
    if (e.deger !== null) {
      if (e.k === 0) talk.someone([], OKEY.youOpened, { chance: 0.8, after: 0.9 });
      else {
        talk.say(e.k, e.tur === "cift" ? OKEY.openedPairs : OKEY.opened);
        talk.someone([e.k], OKEY.othersOpened, { chance: 0.6, after: 1.4 });
        this.d.toast(`${this.names[e.k]} ${e.tur === "cift" ? `${e.deger} çiftle` : `${e.deger} ile`} açtı`);
      }
    }
    this.pull(e.k, e.perler.flat());
    this.table.melds = melds(s.m!);
    const delays = new Map(e.perler.flatMap((tiles, i) => tiles.map((t, j) => [t, i * 0.5 + j * 0.05] as const)));
    this.scene.sync(this.table, { delays });
    for (const tiles of e.perler) {
      sound.tileRow(tiles.length);
      await sleep(0.5, signal);
    }
  }

  private async finished(e: Of<"bitti">, signal: AbortSignal): Promise<void> {
    const { sound, talk, announce } = this.d, doubles = [e.elden, e.okeyle, e.cift].filter(Boolean).length;
    const title = e.okeyle ? (e.elden ? "ELDEN OKEY VURDU!" : "OKEY VURDU!") : e.elden ? "ELDEN BİTTİ!" : e.cift ? "ÇİFTTEN BİTTİ!" : "BİTTİ!";
    announce({ title, detail: `${this.names[e.k]}  ${-FOUL * 2 ** doubles}`, tone: "glory" });
    sound.play(doubles ? "bigWin" : "win");
    if (e.okeyle) { sound.play("bigSlam"); this.scene.jolt(); }
    talk.say(e.k, doubles ? [...OKEY.wonBig, ...OKEY.won] : OKEY.won, { after: 0.6 });
    talk.seats.filter((seat) => seat !== e.k).forEach((seat, i) => talk.say(seat, OKEY.lost, { chance: 0.8, after: 1.3 + i * 0.8 }));
    await sleep(2.4, signal);
  }

  private foul(seat: number, title: string, lines: typeof OKEY.youFouled): void {
    const { sound, talk, announce } = this.d;
    announce({ title, detail: `${this.names[seat]}  +${FOUL} CEZA`, tone: "penalty" });
    sound.play("penalty");
    if (seat === 0) talk.someone([], lines, { after: 0.5 });
    else talk.say(seat, OKEY.foul, { after: 0.4 });
  }

  /** Rakip ıstakasında bir taşı rastgele başka göze taşır; gerçek taşları bilinmez, yalnızca masa canlı dursun diyedir. */
  private tidy(seat: number): void {
    const rack = this.table.racks[seat]!, tiles = rack.tiles;
    if (!tiles.length || this.waiting.length) return;
    rack.move(tiles[Math.floor(Math.random() * tiles.length)]!, Math.floor(Math.random() * SLOTS));
    this.d.sound.tile(0.22);
    this.scene.sync(this.table);
  }

  // --- Eşitleme

  protected settle(): void {
    const m = this.state.m, x = this.table;
    if (!m) return this.jump();
    const matches = x.stock.length === m.deste && x.racks.every((r, i) => r.tiles.length === m.adet[i]) && m.el.every((t) => this.rack.slotOf(t) >= 0)
      && x.discards.every((d, i) => d.join() === m.atilan[i]!.join());
    if (!matches) return this.jump();
    x.melds = melds(m);
    this.refresh();
    this.showSheet();
  }

  protected jump(): void {
    this.d.talk.clear();
    this.isDealing = false;
    this.selected = null;
    this.press = null;
    this.scene.endDrag();
    this.table = this.build(this.state.m);
    this.rules = new Rules(this.state.m?.gosterge ?? 0);
    this.table.flipped = this.flipped;
    this.scene.sync(this.table, { instant: true });
    this.refresh();
    this.showSheet();
  }

  /** Sunucunun bildirdiği masayı kurar; görünmeyen taşlara uydurma kimlik verir. */
  private build(m: OkeyView | null, isNew = false): TileTable {
    const known = new Set<Tile>(m ? [...m.el, ...m.atilan.flat(), ...m.yer.flatMap((y) => y[2]), m.gosterge] : []);
    const free = Array.from({ length: 106 }, (_, i) => i).filter((t) => !known.has(t));
    const racks = [0, 1, 2, 3].map((seat) => {
      const rack = new Rack(), hand = seat === 0 ? m?.el ?? [] : free.splice(0, m?.adet[seat] ?? 0);
      if (seat === 0 && !isNew) this.recall(rack);
      if (rack.tiles.length) rack.sync(hand); else rack.arrange([], hand);
      return rack;
    });
    return { stock: free, indicator: m?.gosterge ?? null, racks, discards: (m?.atilan ?? [[], [], [], []]).map((d) => [...d]), melds: m ? melds(m) : [], raised: null, flipped: new Set() };
  }

  /** Sayfa yenilense de ıstaka dizildiği gibi kalır. */
  private get rackKey(): string { return `kiraathane:istaka:${this.state.kod}:${this.state.m?.el_no}:${this.state.m?.gosterge}`; }
  private recall(rack: Rack): void {
    try {
      const saved = JSON.parse(sessionStorage.getItem(this.rackKey) ?? "null") as unknown;
      if (Array.isArray(saved) && saved.length === SLOTS && saved.every((t) => t === null || (Number.isInteger(t) && t >= 0 && t < 106))) rack.slots = saved as (Tile | null)[];
    } catch { /* saklanmamışsa baştan dizilir */ }
  }

  private refresh(): void {
    const rack = this.rack, m = this.state.m;
    if (this.selected !== null && rack.slotOf(this.selected) < 0) this.selected = null;
    this.series = rack.series(this.rules);
    this.pairs = rack.pairs(this.rules);
    this.table.flipped = this.flipped;
    const raised = this.table.raised;
    this.scene.sync(raised === null ? { ...this.table, raised: this.selected } : this.table);
    this.scene.setTints(this.tints);
    if (this.isPlaying && m && !this.isDealing) {
      const mine = m.sira === 0;
      this.scene.highlight(m.sira, !mine ? [] : m.evre === "cek" ? (m.geri_koydu ? ["stock"] : ["stock", "take"]) : ["discard"]);
      try { sessionStorage.setItem(this.rackKey, JSON.stringify(rack.slots)); } catch { /* saklanamıyorsa yalnızca bu oturumda */ }
    } else this.scene.highlight(null, []);
    this.d.changed();
  }

  /** Yardımlı oyunda: okeyler altın, açılabilecek perler yeşil, işlek taşlar mavi. */
  private get tints(): Map<Tile, Tint> {
    const tints = new Map<Tile, Tint>(), m = this.state.m;
    if (!m || !this.isAssisted || this.isDealing) return tints;
    for (const t of this.rack.tiles) if (this.rules.target(t, this.table.melds) !== null) tints.set(t, "playable");
    // Seriyle açmaya uzak ama çifte yakınsa çiftler vurgulanır.
    const prefersPairs = this.openKind === "cift" || (!this.openKind && this.pairs.length >= 4 && this.seriesPoints < m.baraj);
    for (const meld of prefersPairs ? this.pairs : this.series) for (const t of meld.tiles) tints.set(t, "meld");
    for (const t of this.rack.tiles) if (this.rules.isOkey(t)) tints.set(t, "okey");
    return tints;
  }

  private shown = "";
  private showSheet(): void {
    const key = JSON.stringify(this.sheet);
    if (key !== this.shown) { this.shown = key; this.scene.showSheet(this.sheet); }
  }
}

const melds = (m: OkeyView): TileTable["melds"] => m.yer.map(([owner, kind, tiles, numbers]) => ({ owner, kind, tiles: [...tiles], numbers }));

/** El sonu dökümü: "elden, okeyle bitti -404" gibi. */
export function explain(m: OkeyView, score: OkeyScore): string {
  const parts: string[] = [];
  if (score.biten) {
    const how = [m.elden && "elden", m.okeyle && "okey vurarak", score.cift && "çiftten"].filter(Boolean).join(", ");
    parts.push(`${how ? `${how} bitti` : "bitti"} ${score.taban}`);
  } else parts.push(`${score.acti ? (score.cift ? "çiftten açtı, elinde" : "elinde") : "açamadı"} ${score.taban}`);
  if (score.okey) parts.push(`elde okey +${score.okey}`);
  if (score.ceza) parts.push(`ceza +${score.ceza}`);
  return parts.join(" · ");
}
