// 101 Okey taşları, per kuralları ve ıstaka. Hamleleri sunucu doğrular; burası oyuncunun kendi ıstakasını okumak ve
// yardımlı oyunda dizmek içindir. OkeyTiles.swift ve RackLayout.swift ile aynı davranır.

/** Taş 0-105: 0-103 renkli (yüz = taş / 2 = renk * 13 + sayı - 1), 104-105 sahte okey. */
export type Tile = number;
export const TILE_COUNT = 106;

export type MeldKind = "seri" | "grup" | "cift";
export interface Meld { kind: MeldKind; tiles: Tile[]; numbers: number[] }

export const isFake = (tile: Tile) => tile >= 104;
export const colorOf = (face: number) => Math.floor(face / 13);
export const numberOf = (face: number) => (face % 13) + 1;
export const points = (meld: Meld) => meld.numbers.reduce((a, b) => a + b, 0);
export const sumPoints = (melds: Meld[]) => melds.reduce((sum, m) => sum + points(m), 0);

export class Rules {
  /** Göstergenin bir üstü; bu yüzdeki gerçek taşlar jokerdir. */
  readonly okey: number;

  constructor(indicator: Tile) {
    const face = indicator >> 1;
    this.okey = colorOf(face) * 13 + (numberOf(face) % 13);
  }

  isOkey(tile: Tile): boolean { return !isFake(tile) && tile >> 1 === this.okey; }
  /** Sahte okey, okey taşının yerine geçer. */
  face(tile: Tile): number { return isFake(tile) ? this.okey : tile >> 1; }
  value(tile: Tile): number { return numberOf(this.face(tile)); }

  /** Seri veya grup; birden çok yorum mümkünse puanı yüksek olan. */
  series(tiles: Tile[]): Meld | null {
    if (tiles.length < 3) return null;
    const run = this.orderedRun(tiles) ?? this.sortedRun(tiles), group = this.group(tiles);
    return run && group ? (points(group) > points(run) ? group : run) : run ?? group;
  }

  pair(tiles: Tile[]): Meld | null {
    if (tiles.length !== 2) return null;
    const faces = new Set(tiles.filter((t) => !this.isOkey(t)).map((t) => this.face(t)));
    if (faces.size > 1) return null;
    const n = numberOf([...faces][0] ?? this.okey);
    return { kind: "cift", tiles, numbers: [n, n] };
  }

  private group(tiles: Tile[]): Meld | null {
    const faces = tiles.filter((t) => !this.isOkey(t)).map((t) => this.face(t));
    if (tiles.length > 4 || !faces.length || new Set(faces).size !== faces.length) return null;
    const n = numberOf(faces[0]!);
    return faces.every((f) => numberOf(f) === n) ? { kind: "grup", tiles, numbers: tiles.map(() => n) } : null;
  }

  /** Taşlar verildikleri sırada seri mi? 13'ten sonra 1 gelmez. */
  private orderedRun(tiles: Tile[]): Meld | null {
    const anchor = tiles.findIndex((t) => !this.isOkey(t));
    if (anchor < 0) return null;
    const color = colorOf(this.face(tiles[anchor]!)), first = this.value(tiles[anchor]!) - anchor;
    if (first < 1 || first + tiles.length - 1 > 13) return null;
    if (tiles.some((t, i) => !this.isOkey(t) && this.face(t) !== color * 13 + first + i - 1)) return null;
    return { kind: "seri", tiles, numbers: tiles.map((_, i) => first + i) };
  }

  /** Karışık taşları sıralar; okeyler önce boşlukları, sonra üst ucu, sonra alt ucu doldurur. */
  private sortedRun(tiles: Tile[]): Meld | null {
    const jokers = tiles.filter((t) => this.isOkey(t));
    const naturals = tiles.filter((t) => !this.isOkey(t)).sort((a, b) => this.value(a) - this.value(b));
    if (!naturals.length) return null;
    const first = this.value(naturals[0]!), row = [naturals[0]!];
    for (const tile of naturals.slice(1)) {
      while (first + row.length < this.value(tile) && jokers.length) row.push(jokers.pop()!);
      if (first + row.length !== this.value(tile)) return null;
      row.push(tile);
    }
    while (jokers.length) {
      if (first + row.length <= 13) row.push(jokers.pop()!);
      else row.unshift(jokers.pop()!);
    }
    return this.orderedRun(row);
  }

  /** Taş, yerdeki perin ucuna işlenebilir mi? Çifte taş işlenmez. */
  fits(meld: Meld, tile: Tile): boolean {
    if (meld.kind === "cift") return false;
    if (meld.kind === "grup") return this.group([...meld.tiles, tile]) !== null;
    const anchor = meld.tiles.find((t) => !this.isOkey(t));
    if (anchor === undefined) return false;
    const base = colorOf(this.face(anchor)) * 13, low = meld.numbers[0]!, high = meld.numbers.at(-1)!;
    const matches = (n: number) => this.isOkey(tile) || this.face(tile) === base + n - 1;
    return (high < 13 && matches(high + 1)) || (low > 1 && matches(low - 1));
  }

  /** Taşın işlenebileceği ilk per. */
  target(tile: Tile, melds: Meld[]): number | null {
    const i = melds.findIndex((m) => this.fits(m, tile));
    return i < 0 ? null : i;
  }

  // --- Elden per çıkarma

  /** Taşları çakışmayan, toplamı en yüksek seri/grup kümesi (tam arama, ara sonuçlar saklanır). */
  bestSeries(hand: Tile[]): Meld[] {
    const naturals = hand.filter((t) => !this.isOkey(t)), jokers = hand.filter((t) => this.isOkey(t));
    const tiles = [...naturals, ...jokers]; // okeyler sonda: her adayın en düşük biti gerçek taştır
    const places = new Map<number, number[]>();
    naturals.forEach((t, i) => places.set(this.face(t), [...(places.get(this.face(t)) ?? []), i]));
    const candidates: { mask: number; score: number; meld: Meld }[][] = tiles.map(() => []);

    const add = (kind: MeldKind, wanted: number[]) => {
      const missing = wanted.filter((f) => !places.has(f)).length;
      if (missing > jokers.length || missing === wanted.length) return;
      let picks: number[][] = [[]], joker = naturals.length;
      for (const face of wanted) {
        const options = places.get(face) ?? [joker++];
        picks = picks.flatMap((p) => options.map((o) => [...p, o]));
      }
      const numbers = wanted.map(numberOf);
      for (const pick of picks) {
        const mask = pick.reduce((m, i) => m | (1 << i), 0);
        // Eşit puanda az okey harcayan çözüm kazanır.
        candidates[31 - Math.clz32(mask & -mask)]!.push({
          mask, score: numbers.reduce((a, b) => a + b, 0) * 10 - missing, meld: { kind, tiles: pick.map((i) => tiles[i]!), numbers },
        });
      }
    };
    for (let color = 0; color < 4; color++) {
      for (let length = 3; length <= 5; length++) {
        for (let first = 0; first + length <= 13; first++) add("seri", Array.from({ length }, (_, i) => color * 13 + first + i));
      }
    }
    for (let n = 0; n < 13; n++) for (const skipped of [-1, 0, 1, 2, 3]) add("grup", [0, 1, 2, 3].filter((c) => c !== skipped).map((c) => c * 13 + n));

    const memo = new Map<number, { score: number; pick: (typeof candidates)[number][number] | null }>();
    const best = (mask: number): number => {
      if (!mask) return 0;
      const known = memo.get(mask);
      if (known) return known.score;
      let score = best(mask & (mask - 1)), pick = null;
      for (const c of candidates[31 - Math.clz32(mask & -mask)]!) {
        if (c.mask & ~mask) continue;
        const s = c.score + best(mask & ~c.mask);
        if (s > score) { score = s; pick = c; }
      }
      memo.set(mask, { score, pick });
      return score;
    };
    let mask = 2 ** tiles.length - 1;
    best(mask);
    const result: Meld[] = [];
    while (mask) {
      const pick = memo.get(mask)!.pick;
      if (pick) result.push(pick.meld);
      mask &= pick ? ~pick.mask : mask - 1;
    }
    return result;
  }

  /** Eşler ve okeyle tamamlanan çiftler; okeyler en yüksek tek taşlara verilir. */
  bestPairs(hand: Tile[]): Meld[] {
    const jokers = hand.filter((t) => this.isOkey(t)), groups = new Map<number, Tile[]>();
    for (const t of hand.filter((x) => !this.isOkey(x)).sort((a, b) => a - b)) groups.set(this.face(t), [...(groups.get(this.face(t)) ?? []), t]);
    const pairs: Tile[][] = [], singles: Tile[] = [];
    for (const same of groups.values()) {
      while (same.length >= 2) pairs.push([same.shift()!, same.shift()!]);
      singles.push(...same);
    }
    singles.sort((a, b) => this.value(b) - this.value(a) || b - a);
    while (jokers.length && singles.length) pairs.push([singles.shift()!, jokers.pop()!]);
    if (jokers.length === 2) pairs.push(jokers);
    return pairs.map((p) => this.pair(p)!).sort((a, b) => points(b) - points(a) || b.tiles[0]! - a.tiles[0]!);
  }

  /** Perlere girmeyen taşlar: renk ve sayı sırasında, okeyler sonda. */
  loose(hand: Tile[], melds: Meld[]): Tile[] {
    const used = new Set(melds.flatMap((m) => m.tiles));
    const key = (t: Tile) => (this.isOkey(t) ? 1000 : this.face(t)) * 1000 + t;
    return hand.filter((t) => !used.has(t)).sort((a, b) => key(a) - key(b));
  }
}

export const COLUMNS = 15, SLOTS = COLUMNS * 2;

/** İki katlı ıstaka: 2 sıra x 15 göz. İlk 15 göz üst sıradır. */
export class Rack {
  slots: (Tile | null)[] = Array(SLOTS).fill(null);

  get tiles(): Tile[] { return this.slots.filter((t) => t !== null); }
  slotOf(tile: Tile): number { return this.slots.indexOf(tile); }

  remove(tile: Tile): void {
    const i = this.slotOf(tile);
    if (i >= 0) this.slots[i] = null;
  }

  /** Eldeki taşlarla eşitler: gidenleri kaldırır, yenileri boş bir göze koyar. */
  sync(hand: Tile[]): void {
    for (const t of this.tiles) if (!hand.includes(t)) this.remove(t);
    for (const t of hand) if (this.slotOf(t) < 0) this.add(t);
  }

  /** Yeni taş, mevcut perlere karışmasın diye önce iki yanı boş bir göze konur. */
  private add(tile: Tile): void {
    const order = [...Array.from({ length: COLUMNS }, (_, i) => SLOTS - 1 - i), ...Array.from({ length: COLUMNS }, (_, i) => COLUMNS - 1 - i)];
    const isLonely = (i: number) => (i % COLUMNS === 0 || this.slots[i - 1] === null) && (i % COLUMNS === COLUMNS - 1 || this.slots[i + 1] === null);
    const free = order.filter((i) => this.slots[i] === null);
    this.slots[free.find(isLonely) ?? free[0]!] = tile;
  }

  /** Taşı göze taşır. Göz doluysa sıradakileri en yakın boşluğa doğru kaydırır; sıra doluysa yer değiştirir. */
  move(tile: Tile, target: number): void {
    const source = this.slotOf(tile);
    if (source < 0 || source === target) return;
    this.slots[source] = null;
    if (this.slots[target] === null) { this.slots[target] = tile; return; }
    const row = Math.floor(target / COLUMNS) * COLUMNS;
    const free = Array.from({ length: COLUMNS }, (_, i) => row + i).filter((i) => this.slots[i] === null);
    if (!free.length) {
      this.slots[source] = this.slots[target]!;
      this.slots[target] = tile;
      return;
    }
    const gap = free.reduce((a, b) => (Math.abs(b - target) < Math.abs(a - target) ? b : a));
    const step = gap < target ? 1 : -1;
    for (let i = gap; i !== target; i += step) this.slots[i] = this.slots[i + step]!;
    this.slots[target] = tile;
  }

  /** Verilen perleri aralarında boşlukla dizer, kalan taşları boş gözlere sırayla koyar. */
  arrange(groups: Tile[][], rest: Tile[]): void {
    for (const spacing of [1, 0]) {
      const next: (Tile | null)[] = Array(SLOTS).fill(null), used = [0, 0];
      const fits = groups.every((group) => {
        const row = [0, 1].find((r) => used[r]! + group.length <= COLUMNS);
        if (row === undefined) return false;
        group.forEach((t, i) => { next[row * COLUMNS + used[row]! + i] = t; });
        used[row]! += group.length + spacing;
        return true;
      });
      if (!fits) continue;
      const free: number[] = [];
      for (const row of [1, 0]) for (let i = Math.min(used[row]!, COLUMNS); i < COLUMNS; i++) free.push(row * COLUMNS + i);
      if (free.length < rest.length) free.push(...next.flatMap((t, i) => (t === null && !free.includes(i) ? [i] : [])));
      rest.forEach((t, i) => { next[free[i]!] = t; });
      this.slots = next;
      return;
    }
  }

  /** Yan yana duran taş öbekleri, soldan sağa. */
  private get segments(): Tile[][] {
    const result: Tile[][] = [];
    for (let i = 0; i < SLOTS; i++) {
      const t = this.slots[i]!;
      if (t === null) continue;
      if (i % COLUMNS === 0 || this.slots[i - 1] === null) result.push([]);
      result.at(-1)!.push(t);
    }
    return result;
  }

  series(rules: Rules): Meld[] { return this.segments.flatMap((s) => split(s, 3, 13, (t) => rules.series(t), points)); }
  pairs(rules: Rules): Meld[] { return this.segments.flatMap((s) => split(s, 2, 2, (t) => rules.pair(t), () => 1)); }
}

/** Öbeği, toplam değeri en yüksek olacak şekilde yan yana perlere böler. */
function split(tiles: Tile[], min: number, max: number, make: (t: Tile[]) => Meld | null, value: (m: Meld) => number): Meld[] {
  const best: { score: number; melds: Meld[] }[] = [{ score: 0, melds: [] }];
  for (let end = 1; end <= tiles.length; end++) {
    let option = best[end - 1]!;
    for (let length = min; length <= Math.min(max, end); length++) {
      const meld = make(tiles.slice(end - length, end));
      if (!meld) continue;
      const before = best[end - length]!;
      if (before.score + value(meld) > option.score) option = { score: before.score + value(meld), melds: [...before.melds, meld] };
    }
    best.push(option);
  }
  return best[tiles.length]!.melds;
}
