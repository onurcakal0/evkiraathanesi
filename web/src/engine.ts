// Piştinin saf kuralları; Sources/Pisti/Engine.swift ile aynı davranır. Ekran ve ses bilmez.

export type Suit = 0 | 1 | 2 | 3; // Sinek, Karo, Kupa, Maça
export const CLUBS = 0, DIAMONDS = 1, HEARTS = 2, SPADES = 3;
export const JACK = 11;

export interface Card {
  /** 0-51: suit * 13 + rank - 1 */
  readonly id: number;
  readonly suit: Suit;
  readonly rank: number;
}

export const FULL_DECK: readonly Card[] = Array.from({ length: 52 }, (_, id) => ({
  id, suit: Math.floor(id / 13) as Suit, rank: (id % 13) + 1,
}));

export const isRed = (suit: Suit) => suit === DIAMONDS || suit === HEARTS;
export const rankLabel = (rank: number) => ({ 1: "A", 11: "J", 12: "Q", 13: "K" })[rank] ?? String(rank);

const isClubTwo = (c: Card) => c.suit === CLUBS && c.rank === 2;
const isDiamondTen = (c: Card) => c.suit === DIAMONDS && c.rank === 10;

/** As 1, Vale 1, Sinek 2'lisi 2, Karo 10'lusu 3 puan. */
export function points(c: Card): number {
  if (isClubTwo(c)) return 2;
  if (isDiamondTen(c)) return 3;
  return c.rank === 1 || c.rank === JACK ? 1 : 0;
}

/** 0 ≤ sonuç < 1 döndüren rastgelelik kaynağı. */
export type Random = () => number;

const buffer = new Uint32Array(1);
/** Tarayıcının kriptografik kaynağı; tahmin edilemez ve dengelidir. */
export const secureRandom: Random = () => crypto.getRandomValues(buffer)[0]! / 2 ** 32;

/** Fisher-Yates: sondan başa gidilir, her kart kendisi dahil önündeki rastgele bir kartla değişir. */
export function shuffle<T>(items: T[], random: Random): void {
  for (let i = items.length - 1; i >= 1; i--) {
    const j = Math.floor(random() * (i + 1));
    [items[i], items[j]] = [items[j]!, items[i]!];
  }
}

export type Capture = "normal" | "pisti" | "jackPisti";
export const BONUS: Record<Capture, number> = { normal: 0, pisti: 10, jackPisti: 20 };

export interface Move {
  player: number;
  card: Card;
  /** null ise kart yerde kaldı. */
  capture: Capture | null;
  /** Alınan kartlar, alttan üste; atılan kart sondadır. */
  captured: Card[];
}

export interface HandScore {
  aces: number;
  jacks: number;
  hasClubTwo: boolean;
  hasDiamondTen: boolean;
  pistis: number;
  jackPistis: number;
  cardCount: number;
  hasMostCards: boolean;
  total: number;
}

export interface HandResult {
  scores: HandScore[];
  leftovers: Card[];
  leftoverOwner: number | null;
}

export const TARGETS = [51, 101, 151, 201] as const;
export const CARDS_PER_DEAL = 4;

export class GameEngine {
  totals: number[];
  handNumber = 0;
  current: number;
  /** Son eleman destenin en üstüdür. */
  deck: Card[] = [];
  /** Son eleman yerdeki en üst karttır. El başında ilk 3 kart kapalıdır. */
  pile: Card[] = [];
  hands: Card[][];
  captured: Card[][];
  pistis: number[];
  jackPistis: number[];
  lastCapturer: number | null = null;

  constructor(readonly playerCount: 2 | 4, private starter: number, readonly target = 101) {
    this.current = starter;
    this.totals = this.zeros();
    this.pistis = this.zeros();
    this.jackPistis = this.zeros();
    this.hands = this.empties();
    this.captured = this.empties();
  }

  private zeros(): number[] { return Array(this.playerCount).fill(0); }
  private empties(): Card[][] { return Array.from({ length: this.playerCount }, () => []); }

  get needsDeal(): boolean { return this.hands.every((h) => h.length === 0) && this.deck.length > 0; }
  get isHandOver(): boolean { return this.hands.every((h) => h.length === 0) && this.deck.length === 0; }

  /** Hedefe ulaşanlar içinde en yüksek puanlı oyuncu. Tepede eşitlik varsa null; bir el daha oynanır. */
  get winner(): number | null {
    const best = Math.max(...this.totals);
    if (best < this.target) return null;
    const leaders = this.totals.flatMap((t, i) => (t === best ? [i] : []));
    return leaders.length === 1 ? leaders[0]! : null;
  }

  /** `deck` verilirse o sırayla başlar (testler için), yoksa yeni deste karılır. */
  startHand(random: Random, deck?: Card[]): void {
    if (this.handNumber > 0) this.starter = (this.starter + 1) % this.playerCount;
    this.handNumber += 1;
    this.current = this.starter;
    this.deck = deck ? [...deck] : [...FULL_DECK];
    if (!deck) shuffle(this.deck, random);
    this.hands = this.empties();
    this.captured = this.empties();
    this.pistis = this.zeros();
    this.jackPistis = this.zeros();
    this.lastCapturer = null;
    this.pile = Array.from({ length: 4 }, () => this.deck.pop()!);
  }

  /** Her oyuncuya sırayla birer birer 4 kart dağıtır; dağıtım sırasını döndürür. */
  dealRound(): { player: number; card: Card }[] {
    const order: { player: number; card: Card }[] = [];
    for (let round = 0; round < CARDS_PER_DEAL; round++) {
      for (let offset = 0; offset < this.playerCount && this.deck.length > 0; offset++) {
        const player = (this.starter + offset) % this.playerCount;
        const card = this.deck.pop()!;
        this.hands[player]!.push(card);
        order.push({ player, card });
      }
    }
    return order;
  }

  play(card: Card): Move {
    const player = this.current;
    const hand = this.hands[player]!;
    const index = hand.findIndex((c) => c.id === card.id);
    if (index < 0) throw new Error("Oyuncunun elinde olmayan kart oynanamaz");
    hand.splice(index, 1);
    this.current = (this.current + 1) % this.playerCount;

    const top = this.pile.at(-1);
    let capture: Capture | null = null;
    if (top && (top.rank === card.rank || card.rank === JACK)) {
      const isPisti = this.pile.length === 1 && top.rank === card.rank;
      capture = !isPisti ? "normal" : card.rank === JACK ? "jackPisti" : "pisti";
    }
    this.pile.push(card);
    if (!capture) return { player, card, capture, captured: [] };

    const captured = this.pile;
    this.pile = [];
    this.captured[player]!.push(...captured);
    this.lastCapturer = player;
    if (capture === "pisti") this.pistis[player]! += 1;
    if (capture === "jackPisti") this.jackPistis[player]! += 1;
    return { player, card, capture, captured };
  }

  /** Yerde kalanları son alana verir, puanları hesaplar ve toplama ekler. */
  finishHand(): HandResult {
    const leftovers = this.pile;
    if (this.lastCapturer !== null) this.captured[this.lastCapturer]!.push(...leftovers);
    this.pile = [];

    const counts = this.captured.map((c) => c.length);
    const most = Math.max(...counts);
    // Kart sayısında eşitlik varsa +3 kimseye yazılmaz.
    const isAlone = most > 0 && counts.filter((n) => n === most).length === 1;
    const scores = this.captured.map((cards, p): HandScore => {
      const score = {
        aces: cards.filter((c) => c.rank === 1).length,
        jacks: cards.filter((c) => c.rank === JACK).length,
        hasClubTwo: cards.some(isClubTwo),
        hasDiamondTen: cards.some(isDiamondTen),
        pistis: this.pistis[p]!,
        jackPistis: this.jackPistis[p]!,
        cardCount: cards.length,
        hasMostCards: isAlone && cards.length === most,
      };
      const total = score.aces + score.jacks + (score.hasClubTwo ? 2 : 0) + (score.hasDiamondTen ? 3 : 0)
        + score.pistis * BONUS.pisti + score.jackPistis * BONUS.jackPisti + (score.hasMostCards ? 3 : 0);
      return { ...score, total };
    });
    scores.forEach((s, p) => { this.totals[p]! += s.total; });
    return { scores, leftovers, leftoverOwner: this.lastCapturer };
  }
}

/**
 * Bot yalnızca parametre olarak verilenleri görür: kendi eli, yerdeki açık kart ve yerdeki kart sayısı.
 * Desteye, rakip ellere veya geçmiş kartlara erişimi yoktur.
 */
export function chooseCard(hand: readonly Card[], top: Card | undefined, pileCount: number, random: Random): Card {
  if (top) {
    // Aynı değerde kart varsa al; birden fazlaysa puanlı olanı garantiye al.
    const matches = hand.filter((c) => c.rank === top.rank);
    if (matches.length) return matches.reduce((a, b) => (points(b) > points(a) ? b : a));
    // Vale'yi az kart için harcamaya isteksiz, kalabalık veya puanlı yer için istekli.
    const jack = hand.find((c) => c.rank === JACK);
    if (jack) {
      const desire = (pileCount >= 4 ? 0.85 : [0.05, 0.05, 0.25, 0.5][pileCount]!) + (points(top) > 0 ? 0.35 : 0);
      if (random() < desire) return jack;
    }
  }
  // Alamıyorsa en az pişman olacağı kartı atar.
  let best = hand[0]!;
  let bestCost = Infinity;
  for (const card of hand) {
    let cost = random();
    if (card.rank === JACK) {
      cost += 100;
    } else {
      cost += points(card) * 2.5 * (1 + 0.1 * pileCount);
      // Eşi elimde olan kartı rakibin tutturma ihtimali düşük, benim geri alma ihtimalim yüksek.
      const twins = hand.filter((c) => c.rank === card.rank).length - 1;
      cost -= twins * (pileCount === 0 ? 2 : 1.2);
    }
    if (cost < bestCost) {
      best = card;
      bestCost = cost;
    }
  }
  return best;
}
