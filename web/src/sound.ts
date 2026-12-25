/** Ses efektleri açılışta örnek örnek üretilir, rakip lafları ise kayıttır. */
const RATE = 44100;
const TAU = 2 * Math.PI;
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

const EFFECTS = {
  shuffle: shuffleSound,
  collect,
  slam: () => slam(1.1),
  bigSlam: () => slam(1.9),
  win: () => fanfare([523.25, 659.25, 783.99, 1046.5]),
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

  play(effect: Effect): void {
    const buffer = this.effects.get(effect);
    if (buffer) this.start(buffer);
  }

  private start(buffer: AudioBuffer): void {
    if (this.context?.state !== "running") return;
    const source = this.context.createBufferSource();
    source.buffer = buffer;
    source.connect(this.gain!);
    source.onended = () => this.playing.delete(source);
    this.playing.add(source);
    source.start();
  }

  /** Kaydı indirir (bir kez) ve çözer. İndirilemezse oyun sessiz devam eder. */
  loadClip(file: string): Promise<AudioBuffer | null> {
    if (!this.context) return Promise.resolve(null);
    let clip = this.clips.get(file);
    if (!clip) {
      clip = fetch(`voices/${file}`)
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
