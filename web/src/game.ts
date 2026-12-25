import { Settings } from "./appearance";
import { Item, item, ItemId, PORTIONS, Reward, Wallet } from "./kantin";
import { Connection, Moment, Reply, State } from "./net";
import { Sound } from "./sound";
import { Stage } from "./stage";
import { Sheet } from "./tableArt";
import { MUHABBET, SOHBET, TableTalk } from "./talk";
import { PHRASES, T } from "./text";

export interface Announcement { title: string; detail: string; tone: "penalty" | "glory" }

/** Oyunların ortak ihtiyaçları. */
export interface Deps {
  host: HTMLElement;
  settings: Settings;
  sound: Sound;
  talk: TableTalk;
  link: Connection;
  wallet: Wallet;
  /** Durum değişti, arayüz yenilensin. */
  changed(): void;
  toast(text: string): void;
  announce(a: Announcement): void;
  /** Masanın üstünde açık pencere yok mu? */
  isAtTable(): boolean;
}

/**
 * Sunucudan gelen durumları sırayla oynatır: önce olayların animasyonu, sonra yeni durum. Geride kalınırsa, sekme gizliyse
 * veya arada durum kaçtıysa animasyonsuz son duruma geçilir.
 */
export abstract class Game<S extends State = State> {
  /** Ekranda görünen durum; olayların animasyonu bitince güncellenir. */
  state: S;
  /** Sıradaki oyuncunun süresinin biteceği an (performance.now). */
  deadline: number | null = null;
  reward: Reward | null = null;
  readonly desk: Desk;
  protected abort = new AbortController();
  protected waiting: { state: S; at: number }[] = [];
  private isRunning = false;
  private readonly timers: ReturnType<typeof setTimeout>[] = [];

  constructor(protected readonly d: Deps, readonly stage: Stage, first: S) {
    this.state = first;
    this.desk = new Desk(d, stage, () => this.isPlaying, () => this.state.koltuklar.map((_, i) => i).slice(1));
    document.addEventListener("visibilitychange", () => { if (!document.hidden) this.hurry(); });
  }

  get isPlaying(): boolean { return this.state.evre === "oyun"; }
  get isMyTurn(): boolean { return this.isPlaying && !this.isRunning && this.state.m?.sira === 0; }
  get names(): string[] { return this.state.koltuklar.map((k, i) => (i === 0 ? T.you : k.ad)); }

  start(first: S): void {
    this.accept(first, performance.now());
    this.jump();
    this.every(() => 6000 + Math.random() * 7000, () => {
      if (this.isPlaying && this.d.isAtTable()) void this.d.talk.chat([...SOHBET.ortak, ...(this.state.oyun === "pisti" ? SOHBET.pisti : [])]);
    });
    this.d.changed();
  }

  protected every(gap: () => number, run: () => void): void {
    const slot = this.timers.length;
    const next = () => { this.timers[slot] = setTimeout(() => { run(); next(); }, gap()); };
    next();
  }

  receive(state: S): void {
    this.waiting.push({ state, at: performance.now() });
    if (this.waiting.length > 4) this.hurry();
    void this.pump();
  }

  /** Bekleyen animasyonları keser, son duruma atlanır. */
  private hurry(): void {
    if (this.waiting.length) this.abort.abort(new DOMException("Son duruma atlandı", "AbortError"));
  }

  private async pump(): Promise<void> {
    if (this.isRunning) return;
    this.isRunning = true;
    while (this.waiting.length) {
      const { state, at } = this.waiting.shift()!;
      const isNext = state.no === this.state.no + 1 && state.olay.length > 0;
      if (this.abort.signal.aborted) this.abort = new AbortController();
      if (isNext && !document.hidden && this.waiting.length < 4) {
        this.configure(state);
        try {
          await this.play(state, this.abort.signal);
          this.accept(state, at);
          this.settle();
        } catch (error) {
          if (!(error instanceof DOMException && error.name === "AbortError")) console.error(error);
          this.accept(state, at);
          this.jump();
        }
      } else {
        const isSame = state.no === this.state.no && state.evre === this.state.evre;
        this.accept(state, at);
        if (!isSame) this.jump();
      }
    }
    this.isRunning = false;
    this.d.changed();
  }

  private accept(state: S, at: number): void {
    const wasPlaying = this.isPlaying;
    this.state = state;
    this.deadline = state.kalan === null ? null : at + state.kalan;
    this.configure(state);
    if (this.isPlaying && !wasPlaying && state.m?.el_no === 1 && state.olay.length) { this.reward = null; this.desk.startGame(); }
    if (state.evre !== "son") this.reward = null;
    else if (!this.reward) {
      const prize = this.prize(state);
      if (prize && this.d.wallet.earn(prize.total, `${state.kod}:${state.no}`)) { this.reward = prize; this.d.sound.play("coins", 0.3); }
    }
  }

  /** Masadakilerin adları ve kimin bot olduğu. */
  private configure(state: S): void {
    this.d.talk.configure(new Map(state.koltuklar.flatMap((k, i) => (i && k.bot ? [[i, k.ad] as const] : []))));
    this.seat(state.koltuklar.map((k, i) => (i ? k.ad : T.you)));
  }

  moment(m: Moment): void {
    const { talk, toast, sound } = this.d, who = this.state.koltuklar[m.k];
    if (!who) return;
    if (m.t === "laf") return talk.bubble(m.k, PHRASES[m.i] ?? "");
    sound.play("serve", 0.4);
    this.desk.round(m.k);
    if (m.k) toast(T.treatedBy(who.ad));
    talk.seats.filter((s) => s !== m.k).sort(() => Math.random() - 0.5).forEach((s, i) => talk.say(s, MUHABBET.treated, { after: 0.8 + i * 0.4 }));
  }

  /** Hamleyi yollar; sunucu kabul etmezse nedenini gösterir. */
  protected async act(t: string, data: Record<string, unknown> = {}): Promise<Reply> {
    const reply = await this.d.link.send(t, data);
    if (reply.hata || reply.uyari) this.d.toast((reply.hata ?? reply.uyari)!);
    return reply;
  }

  abstract get sheet(): Sheet;
  /** Oyunu bu oyuncu kazandıysa ödülü. */
  protected abstract prize(state: S): Reward | null;
  protected abstract seat(names: string[]): void;
  protected abstract play(state: S, signal: AbortSignal): Promise<void>;
  /** Olaylar oynatıldıktan sonra: her şey sunucudakiyle aynı mı, sıra kimde. */
  protected abstract settle(): void;
  /** Masayı animasyonsuz kurar. */
  protected abstract jump(): void;
}

/** Bir masanın kantinle ilişkisi: ne söylendi, ne kadarı kaldı, rakiplere çay gitti mi. */
export class Desk {
  message: string = T.kantinHello;
  private treat: ItemId | null = null;
  private portion = 0;
  private hasServed = false;

  constructor(private readonly d: Deps, private readonly stage: Stage, private readonly isPlaying: () => boolean, private readonly rivals: () => number[]) {
    stage.kantin.showKeepsakes(d.wallet.keepsakes);
  }

  startGame(): void {
    this.hasServed = false;
    this.stage.kantin.clearRivals();
  }

  /** Alınamıyorsa nedeni. */
  obstacle(what: Item): string | null {
    if (this.d.wallet.keepsakes.includes(what.id)) return "O zaten masanda duruyor.";
    if (what.kind === "round") {
      if (!this.isPlaying()) return "Önce oyun başlasın, kime ısmarlayacaksın?";
      if (this.hasServed) return "Çayları taze götürdüm, içsinler.";
    } else if (what.kind !== "keepsake" && this.portion > 0) return "Önündekini bitir, tazesi gelir.";
    return this.d.wallet.balance >= what.price ? null : "Kesen yetmedi. Bir oyun al da gel.";
  }

  async order(what: Item): Promise<void> {
    const { sound, wallet, talk, link } = this.d, obstacle = this.obstacle(what);
    if (obstacle) { this.message = obstacle; return; }
    if (what.kind === "round") {
      this.hasServed = true;
      const reply = await link.send("ikram", { u: what.id });
      if (!reply.tamam) { this.hasServed = false; this.message = reply.hata ?? "Olmadı."; return; }
    }
    if (!wallet.buy(what)) return;
    sound.play("coins");
    if (what.kind === "keepsake") {
      this.stage.kantin.showKeepsakes(wallet.keepsakes);
      this.message = "Hayırlı olsun, güle güle kullan!";
    } else if (what.kind === "round") {
      this.message = "Masaya çaylar geliyor, kesene bereket!";
    } else {
      sound.play("serve", 0.4);
      this.bring(what.id);
      this.message = `${what.title} masanda. Tıkladıkça ${what.kind === "drink" ? "içersin" : "yersin"}.`;
      if (this.isPlaying()) talk.someone([], MUHABBET.orderedAlone, { chance: 0.8, after: 0.8 });
    }
  }

  private bring(id: ItemId): void {
    this.treat = id;
    this.portion = PORTIONS;
    this.stage.kantin.showTreat(id, PORTIONS, true);
  }

  /** Biri masaya çay söyledi: söyleyen dışında herkese gider. */
  round(from: number): void {
    this.stage.kantin.serveRivals(this.rivals().filter((s) => s !== from));
    if (from && !this.portion) this.bring("tea");
  }

  /** Masadaki ikramdan bir yudum veya bir lokma. */
  nibble(): void {
    if (!this.treat || !this.portion) return;
    this.portion--;
    this.d.sound.play(item(this.treat).kind === "drink" ? "sip" : "bite");
    this.stage.kantin.showTreat(this.treat, this.portion, false);
  }
}
