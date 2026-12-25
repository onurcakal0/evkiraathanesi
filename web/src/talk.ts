import data from "./generated/lines.json";
import { Sound } from "./sound";

/** `voices`: rakip adı → kayıt dosyası. `by` verilmişse lafı yalnızca o rakip söyler. */
export interface Line { text: string; by?: string; argo?: boolean; kufur?: boolean; voices: Partial<Record<string, string>> }
type Lines<T> = { [K in keyof T]: Line[] };

export const PISTI = data.pisti as Lines<typeof data.pisti>;
export const OKEY = data.okey as Lines<typeof data.okey>;
export const MUHABBET = data.muhabbet as Lines<typeof data.muhabbet>;
export const SOHBET = data.sohbet as { pisti: Line[][]; ortak: Line[][] };

const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));
const pick = <T>(items: readonly T[]): T | undefined => items[Math.floor(Math.random() * items.length)];

/** Botların olaylara tepkisi: baloncuk ve sesli laf. Masadaki insanların yalnızca hazır lafları baloncukla görünür. */
export class TableTalk {
  voicesOn = true;
  /** Kahve argosu söylensin mi. */
  argoOn = true;
  /** Açık küfür; ayarlardan kapatılabilir. */
  swearingOn = true;
  /** Koltuk → bot adı. */
  private bots = new Map<number, string>();
  /** Son söylenenler, eskiden yeniye; aynı laf hemen dönmesin. */
  private recent: string[] = [];
  private busyUntil = 0;
  private lastSpoken = -1e9;
  private open = new Map<number, number>();
  /** Masada bir şey olunca eski konuşmalar ve sohbet susar. */
  private session = 0;
  private conversation = 0;

  constructor(private readonly sound: Sound, private readonly show: (seat: number, text: string | null) => void) {}

  get seats(): number[] { return [...this.bots.keys()]; }

  configure(bots: Map<number, string>): void { this.bots = bots; }

  clear(): void {
    this.session++;
    this.conversation++;
    this.busyUntil = 0;
    for (const seat of this.open.keys()) this.show(seat, null);
    this.open.clear();
  }

  private isClean(line: Line): boolean { return (this.argoOn || !line.argo) && (this.swearingOn || !line.kufur); }
  private allowed(line: Line, name: string): boolean { return (!line.by || line.by === name) && this.isClean(line); }

  /** `chance` ihtimalle söyletir. Sıradan laflar (`idle`) masa yeni konuştuysa atlanır. */
  say(seat: number, lines: readonly Line[], { chance = 1, after = 0, idle = false } = {}): void {
    const name = this.bots.get(seat);
    if (!name || Math.random() >= chance) return;
    if (idle && performance.now() - this.lastSpoken < 7000) return;
    this.conversation++; // masada bir şey oldu, sohbet yarım kalır
    // Herkes önce kendi sesiyle kaydedilmiş laflarını kullanır.
    const mine = lines.filter((l) => this.allowed(l, name)), recorded = mine.filter((l) => l.voices[name]);
    const line = this.freshest(recorded.length ? recorded : mine);
    if (line) void this.speak(seat, line, after);
  }

  /** Verilen koltuklar dışındaki botlardan biri konuşur. */
  someone(except: number[], lines: readonly Line[], options: { chance?: number; after?: number; idle?: boolean } = {}): void {
    const seat = pick(this.seats.filter((s) => !except.includes(s)));
    if (seat !== undefined) this.say(seat, lines, options);
  }

  private freshest(pool: Line[]): Line | undefined {
    return pick(pool.filter((l) => !this.recent.includes(l.text)))
      ?? [...pool].sort((a, b) => this.recent.indexOf(a.text) - this.recent.indexOf(b.text))[0];
  }

  /** Lafı sıraya koyar; söylenip bittiğinde true. Sırası çok geç gelecekse söylemez. */
  private async speak(seat: number, line: Line, after: number, keep?: () => boolean): Promise<boolean> {
    const name = this.bots.get(seat)!, session = this.session, now = performance.now(), file = line.voices[name];
    this.recent = [...this.recent.filter((t) => t !== line.text), line.text].slice(-70);
    const clip = file && this.voicesOn ? await this.sound.loadClip(`voices/${file}`) : null;
    if (session !== this.session) return false;
    // Kimse kimsenin lafını kesmez.
    const due = now + after * 1000, start = Math.max(due, this.busyUntil, performance.now());
    if (start > due + 5000) return false;
    this.lastSpoken = start;
    if (clip) this.busyUntil = start + clip.duration * 1000 + 250;
    await wait(Math.max(0, start - performance.now()));
    if (session !== this.session || (keep && !keep())) return false;
    if (clip) this.sound.playClip(clip);
    this.bubble(seat, line.text, clip ? clip.duration * 1000 + 400 : 0);
    await wait(clip ? clip.duration * 1000 : 1200 + line.text.length * 45);
    return true;
  }

  /** Baloncuğu okunacak kadar gösterir. */
  bubble(seat: number, text: string, atLeast = 0): void {
    this.show(seat, text);
    const session = this.session, stamp = performance.now();
    this.open.set(seat, stamp);
    setTimeout(() => {
      if (session !== this.session || this.open.get(seat) !== stamp) return;
      this.open.delete(seat);
      this.show(seat, null);
    }, Math.max(1700 + text.length * 45, atLeast));
  }

  /** Masa sakinse sohbet açar: ya karşılıklı konuşma ya da birinin kendi kendine lafı. */
  async chat(dialogues: Line[][]): Promise<void> {
    const now = performance.now(), names = [...this.bots.values()];
    if (now < this.busyUntil || now - this.lastSpoken < 6000 || this.open.size) return;
    const options = [...dialogues, ...MUHABBET.solo.map((l) => [l])]
      .filter((talk) => talk.every((l) => names.includes(l.by ?? "") && this.isClean(l)));
    // Karşılıklı konuşmalar azınlıkta kalmasın diye önce türü seçilir.
    const fresh = options.filter((o) => !this.recent.includes(o[0]!.text)), wantsDialogue = Math.random() < 0.5;
    const talk = pick(fresh.filter((o) => o.length > 1 === wantsDialogue)) ?? pick(fresh)
      ?? options.sort((a, b) => this.recent.indexOf(a[0]!.text) - this.recent.indexOf(b[0]!.text))[0];
    if (!talk) return;
    const mine = ++this.conversation, keep = () => mine === this.conversation;
    for (const line of talk) {
      const seat = this.seats.find((s) => this.bots.get(s) === line.by);
      if (seat === undefined || !keep() || !(await this.speak(seat, line, 0.1, keep))) return;
      await wait(350);
    }
  }
}
