/** Ses efektleri açılışta örnek örnek üretilir, rakip lafları ise kayıttır. */
const RATE = 44100;
const TAU = 2 * Math.PI;
/** Ses dosyaları main.js'in yanındadır; sayfanın adresi başka olabilir. */
const BASE = new URL(".", (document.currentScript as HTMLScriptElement | null)?.src ?? location.href).href;
const range = (a: number, b: number) => a + Math.random() * (b - a);

/** Bant geçiren süzgeçten geçmiş, hızla sönen gürültü: kâğıt sürtünmesi. */
function swish(out: Float32Array, at: number, length: number, low: number, high: number, gain: number): void {
  const first = Math.floor(at * RATE), count = Math.floor(length * RATE);
  const a = 1 - Math.exp((-TAU * high) / RATE), b = 1 - Math.exp((-TAU * low) / RATE);
  let fast = 0, slow = 0;
  for (let i = 0; i < count && first + i < out.length; i++) {
    const t = i / count;
    fast += a * (range(-1, 1) - fast);
    slow += b * (fast - slow);
    out[first + i]! += (fast - slow) * Math.min(1, t * 12) * (1 - t) ** 2.2 * gain;
  }
}

const empty = (seconds: number) => new Float32Array(Math.floor(seconds * RATE));

function collect(): Float32Array {
  const out = empty(0.62);
  for (let i = 0; i < 7; i++) swish(out, 0.05 * i, 0.075, 900 + (700 * i) / 6, 4200 + (2600 * i) / 6, 0.45 + (0.25 * i) / 6);
  swish(out, 0.36, 0.24, 500, 3000, 0.7);
  return out;
}

function shuffleSound(): Float32Array {
  const out = empty(1.35);
  for (let pass = 0; pass < 2; pass++) for (let i = 0; i < 20; i++) swish(out, 0.17 + pass * 0.62 + i * 0.015, 0.024, 1200, 5200 + range(-700, 700), 0.55);
  return out;
}

/** Avucun masaya inmesi: tok gövde, tahta tınısı ve şaplak. */
function slam(gain: number): Float32Array {
  const out = empty(0.75);
  for (let i = 0; i < out.length; i++) {
    const t = i / RATE;
    const value = Math.sin(TAU * (58 + 95 * Math.exp(-t * 38)) * t) * Math.exp(-t * 11) * 1.1
      + Math.sin(TAU * 187 * t) * Math.exp(-t * 24) * 0.45 + Math.sin(TAU * 342 * t) * Math.exp(-t * 34) * 0.28;
    out[i] = value * Math.min(1, t * 2500);
  }
  swish(out, 0, 0.085, 350, 5200, 2.6);
  swish(out, 0.045, 0.2, 200, 1500, 0.6);
  return out.map((x) => Math.tanh(x * gain) * 0.95);
}

/** Yükselen çan arpeji ve sonda tutulan akor. */
function fanfare(notes: number[]): Float32Array {
  const step = 0.095, chord = step * notes.length, out = empty(chord + 1.5);
  const bell = (f: number, at: number, decay: number, gain: number) => {
    const first = Math.floor(at * RATE);
    for (let i = first; i < out.length; i++) {
      const t = (i - first) / RATE;
      const tone = Math.sin(TAU * f * t) + 0.45 * Math.sin(TAU * f * 2 * t) * Math.exp(-t * 4) + 0.22 * Math.sin(TAU * f * 3.01 * t) * Math.exp(-t * 8);
      out[i]! += tone * Math.exp(-t * decay) * Math.min(1, t * 400) * gain;
    }
  };
  notes.forEach((f, i) => bell(f, step * i, 6, 0.2));
  notes.slice(-3).forEach((f) => bell(f, chord, 2.6, 0.13));
  bell(notes[0]! / 2, chord, 3, 0.16);
  const peak = out.reduce((m, x) => Math.max(m, Math.abs(x)), 0);
  return peak > 0.9 ? out.map((x) => (x * 0.9) / peak) : out;
}

/** Kısa, sönen metal veya porselen tınısı. */
function clink(out: Float32Array, start: number, partials: number[], decay: number, gain: number): void {
  for (let i = Math.floor(start * RATE); i < out.length; i++) {
    const t = i / RATE - start;
    let tone = 0;
    partials.forEach((f, k) => { tone += (Math.sin(TAU * f * t) * Math.exp(-t * decay * (1 + 0.5 * k))) / (k + 1); });
    out[i]! += tone * Math.min(1, t * 3000) * gain;
  }
}

/** Kesenin şıkırtısı. */
function coins(): Float32Array {
  const out = empty(0.8);
  for (const start of [0, 0.07, 0.12, 0.21, 0.27]) { const f = range(2700, 3500); clink(out, start, [f, f * 1.51, f * 2.13], 16, 0.16); }
  return out;
}

function sip(): Float32Array {
  const out = empty(0.75);
  for (let i = 0; i < 9; i++) swish(out, 0.03 * i, 0.05, 900 + 90 * i, 3200 + 260 * i, 0.5);
  clink(out, 0.52, [2100, 3460, 5120], 34, 0.12);
  return out;
}

function bite(): Float32Array {
  const out = empty(0.55);
  for (let i = 0; i < 11; i++) swish(out, 0.02 + 0.018 * i + range(0, 0.01), 0.016, 700, range(3000, 7000), 1.2);
  for (const start of [0.28, 0.41]) swish(out, start, 0.07, 300, 2200, 0.6);
  return out;
}

/** Bardağın tabağıyla masaya konması. */
function serve(): Float32Array {
  const out = empty(0.5);
  clink(out, 0, [1850, 2980, 4470], 26, 0.24);
  clink(out, 0.06, [2240, 3610, 5300], 30, 0.13);
  swish(out, 0, 0.05, 150, 1400, 0.8);
  return out;
}

/** Ceza: iki basık, inen nota. */
function penalty(): Float32Array {
  const out = empty(0.85);
  for (const [start, f, length] of [[0, 233.1, 0.2], [0.22, 155.6, 0.55]] as const) {
    for (let i = Math.floor(start * RATE); i < Math.min(out.length, Math.floor((start + length) * RATE)); i++) {
      const t = i / RATE - start;
      let tone = 0;
      for (let h = 1; h <= 7; h++) tone += Math.sin(TAU * f * h * t) / h;
      out[i]! += tone * Math.min(1, t * 90) * Math.min(1, (length - t) * 14) * 0.3;
    }
  }
  return out;
}

const EFFECTS = {
  shuffle: shuffleSound, collect, coins, sip, bite, serve, penalty,
  slam: () => slam(1.1),
  bigSlam: () => slam(1.9),
  win: () => fanfare([523.25, 659.25, 783.99, 1046.5]),
  bigWin: () => fanfare([392, 523.25, 659.25, 783.99, 1046.5, 1318.5]),
};
export type Effect = keyof typeof EFFECTS;

export class Sound {
  private context: AudioContext | null = null;
  private gain: GainNode | null = null;
  private readonly effects = new Map<Effect, AudioBuffer>();
  private readonly clips = new Map<string, Promise<AudioBuffer | null>>();
  private readonly playing = new Set<AudioBufferSourceNode>();

  constructor(private volume: number) {}

  /** Tarayıcı sesi ancak kullanıcı dokununca açtırır; ilk tıklamada çağrılır. */
  unlock(): void {
    if (!this.context) {
      this.context = new AudioContext();
      this.gain = this.context.createGain();
      this.gain.gain.value = this.volume;
      this.gain.connect(this.context.destination);
      for (const name of Object.keys(EFFECTS) as Effect[]) {
        const samples = EFFECTS[name]();
        const buffer = this.context.createBuffer(1, samples.length, RATE);
        buffer.getChannelData(0).set(samples);
        this.effects.set(name, buffer);
      }
    }
    if (this.context.state !== "running") void this.context.resume().catch(() => {});
  }

  setVolume(volume: number): void {
    this.volume = volume;
    if (this.gain) this.gain.gain.value = volume;
  }

  play(effect: Effect, after = 0): void {
    const buffer = this.effects.get(effect);
    if (buffer) this.start(buffer, { after });
  }

  /** Gerçek kayıtlardan kesilmiş taş vuruşu. */
  tile(volume = 0.8, after = 0): void {
    const clip = this.loadClip(`sounds/tas${1 + Math.floor(Math.random() * 6)}.wav`);
    void clip.then((buffer) => { if (buffer) this.start(buffer, { volume: volume * range(0.8, 1), rate: range(0.94, 1.07), after }); });
  }

  /** Yan yana dizilen taşlar: tek tek vuruşlar, eşit olmayan aralıklarla. */
  tileRow(count = 5): void {
    for (let i = 0, time = 0; i < count; i++, time += range(0.05, 0.11)) this.tile(range(0.35, 0.7), time);
  }

  tileShuffle(): void { void this.loadClip("sounds/karistirma.wav").then((buffer) => { if (buffer) this.start(buffer); }); }

  private start(buffer: AudioBuffer, { volume = 1, rate = 1, after = 0 } = {}): void {
    if (this.context?.state !== "running") return;
    const source = this.context.createBufferSource();
    source.buffer = buffer;
    source.playbackRate.value = rate;
    const level = this.context.createGain();
    level.gain.value = volume;
    source.connect(level).connect(this.gain!);
    source.onended = () => this.playing.delete(source);
    this.playing.add(source);
    source.start(after ? this.context.currentTime + after : 0);
  }

  /** Kaydı indirir (bir kez) ve çözer. İndirilemezse oyun sessiz devam eder. */
  loadClip(file: string): Promise<AudioBuffer | null> {
    if (!this.context) return Promise.resolve(null);
    let clip = this.clips.get(file);
    if (!clip) {
      clip = fetch(BASE + file)
        .then((r) => (r.ok ? r.arrayBuffer() : Promise.reject(new Error(String(r.status)))))
        .then((data) => this.context!.decodeAudioData(data))
        .catch(() => null);
      this.clips.set(file, clip);
    }
    return clip;
  }

  playClip(buffer: AudioBuffer): void { this.start(buffer); }

  stop(): void {
    for (const source of this.playing) source.stop();
    this.playing.clear();
  }
}
