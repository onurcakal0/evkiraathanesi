import lines from "./generated/lines.json";
import { Sound } from "./sound";

type Voices = Partial<Record<string, string>>;
interface Line { text: string; voices: Voices }
export type Occasion = keyof typeof lines;

const LINES = lines as Record<Occasion, Line[]>;
const wait = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms));

/** Rakiplerin olaylara tepkisi: baloncuk ve sesli laf. Oyuncunun kendisi (0) konuşmaz. */
export class TableTalk {
  voicesOn = true;
  private names: string[] = [];
  private recent: string[] = [];
  private busyUntil = 0;
  private lastSpoken = 0;
  /** Oyun değişince eski konuşmalar susar. */
  private session = 0;

  constructor(private readonly sound: Sound, private readonly show: (seat: number, text: string | null) => void) {}

  get seats(): number[] { return this.names.map((_, i) => i).slice(1); }

  start(names: string[]): void {
    this.clear();
    this.names = names;
    for (const list of Object.values(LINES)) {
      for (const line of list) for (const name of names) if (line.voices[name]) void this.sound.loadClip(line.voices[name]!);
    }
  }

  clear(): void {
    this.session++;
    this.busyUntil = 0;
    this.seats.forEach((seat) => this.show(seat, null));
  }

  /** `chance` ihtimalle söyletir. Sıradan laflar (`idle`) masa yeni konuştuysa atlanır. */
  async say(seat: number, occasion: Occasion, { chance = 1, after = 0, idle = false } = {}): Promise<void> {
    const name = this.names[seat], session = this.session, now = performance.now();
    if (!seat || !name || Math.random() >= chance) return;
    if (idle && now - this.lastSpoken < 7000) return;
    // Herkes önce kendi sesiyle kaydedilmiş laflarını kullanır.
    const all = LINES[occasion], recorded = all.filter((l) => l.voices[name]);
    const pool = recorded.length ? recorded : all;
    const fresh = pool.filter((l) => !this.recent.includes(l.text));
    const line = pick(fresh.length ? fresh : pool);
    const file = line.voices[name];
    const clip = file && this.voicesOn ? await this.sound.loadClip(file) : null;
    if (session !== this.session) return;

    // Kimse kimsenin lafını kesmez; sıra çok geç gelecekse laf bayatlar.
    const start = Math.max(now + after * 1000, this.busyUntil);
    if (start > now + after * 1000 + 7000) return;
    this.recent = [...this.recent, line.text].slice(-14);
    this.lastSpoken = start;
    if (clip) this.busyUntil = start + clip.duration * 1000 + 250;
    await wait(Math.max(0, start - performance.now()));
    if (session !== this.session) return;
    this.show(seat, line.text);
    if (clip) this.sound.playClip(clip);
    await wait(Math.max(1700 + line.text.length * 45, clip ? clip.duration * 1000 + 400 : 0));
    if (session === this.session) this.show(seat, null);
  }

  /** Verilen oyuncular dışındaki rakiplerden biri konuşur. */
  someone(except: number[], occasion: Occasion, options: { chance?: number; after?: number; idle?: boolean } = {}): void {
    const seats = this.seats.filter((s) => !except.includes(s));
    if (seats.length) void this.say(pick(seats), occasion, options);
  }
}

const pick = <T>(items: readonly T[]): T => items[Math.floor(Math.random() * items.length)]!;
