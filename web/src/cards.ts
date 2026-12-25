// İskambil kartları. Kurallar sunucudadır; burada yalnızca kartın ne olduğu bilinir.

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
