/** Kantinde satılanlar ve oyuncunun kesesi. Marka yalnızca oyun kazanınca gelir; gerçek parayla ilgisi yoktur. */
export type ItemId = "tea" | "oralet" | "simit" | "coffee" | "gazoz" | "toast" | "round" | "nazar" | "tespih" | "sugarBowl" | "samovar";

export interface Item { id: ItemId; title: string; detail: string; price: number; kind: "drink" | "food" | "round" | "keepsake" }

export const ITEMS: readonly Item[] = [
  { id: "tea", title: "İnce Belli Çay", detail: "Tavşan kanı, demi yerinde", price: 3, kind: "drink" },
  { id: "oralet", title: "Oralet", detail: "Portakallı, çocukluğun tadı", price: 4, kind: "drink" },
  { id: "simit", title: "Simit", detail: "Susamı bol, çıtır çıtır", price: 5, kind: "food" },
  { id: "coffee", title: "Türk Kahvesi", detail: "Orta şekerli, köpüklü", price: 6, kind: "drink" },
  { id: "gazoz", title: "Gazoz", detail: "Buz gibi, şişede", price: 6, kind: "drink" },
  { id: "toast", title: "Kaşarlı Tost", detail: "Kaşarı uzar, elini yakar", price: 9, kind: "food" },
  { id: "round", title: "Masaya Çay", detail: "Rakiplere ikram, gönül alır", price: 10, kind: "round" },
  { id: "nazar", title: "Nazar Boncuğu", detail: "Pişti yiyene birebir", price: 25, kind: "keepsake" },
  { id: "tespih", title: "Kehribar Tespih", detail: "Sıra beklerken çekersin", price: 45, kind: "keepsake" },
  { id: "sugarBowl", title: "Pirinç Şekerlik", detail: "Ustaların masasında durur", price: 70, kind: "keepsake" },
  { id: "samovar", title: "Kendi Semaverin", detail: "Mahallede bir tek sende", price: 150, kind: "keepsake" },
];
export const item = (id: ItemId): Item => ITEMS.find((i) => i.id === id)!;
/** Yenip içilenler kaç tıklamada biter. */
export const PORTIONS = 4;

export interface Reward { parts: { title: string; amount: number }[]; total: number }
const reward = (parts: Reward["parts"]): Reward => ({ parts, total: parts.reduce((sum, p) => sum + p.amount, 0) });

export const pistiWin = (target: number, players: number) => Math.floor(target / 10) * (players === 4 ? 2 : 1);
export const okeyWin = (hands: number) => hands * 4;

export function pistiReward(target: number, players: number, pistis: number, jackPistis: number): Reward {
  const parts = [{ title: "Oyunu aldın", amount: pistiWin(target, players) }];
  if (pistis) parts.push({ title: `${pistis} pişti bahşişi`, amount: pistis });
  if (jackPistis) parts.push({ title: `${jackPistis} valeli pişti bahşişi`, amount: jackPistis * 3 });
  return reward(parts);
}
export const okeyReward = (hands: number): Reward => reward([{ title: `${hands} elin sonunda masa senin`, amount: okeyWin(hands) }]);

const KEY = "kiraathane:kese";

/** Markalar, demirbaşlar ve ödülü alınmış masalar; tarayıcıda saklanır. */
export class Wallet {
  balance = 10; // ilk açılışta çaycının ikramı
  keepsakes: ItemId[] = [];
  private paid: string[] = [];

  constructor() {
    try {
      const saved = JSON.parse(localStorage.getItem(KEY) ?? "null") as { balance: unknown; keepsakes: unknown; paid: unknown } | null;
      if (!saved) return;
      if (typeof saved.balance === "number" && saved.balance >= 0) this.balance = Math.floor(saved.balance);
      if (Array.isArray(saved.keepsakes)) this.keepsakes = ITEMS.filter((i) => i.kind === "keepsake" && (saved.keepsakes as unknown[]).includes(i.id)).map((i) => i.id);
      if (Array.isArray(saved.paid)) this.paid = saved.paid.map(String);
    } catch { /* depolama kapalıysa kese bu oturumluktur */ }
  }

  /** Aynı oyunun ödülü sayfa yenilense de bir kez verilir. */
  earn(amount: number, game: string): boolean {
    if (this.paid.includes(game)) return false;
    this.balance += amount;
    this.paid = [...this.paid, game].slice(-20);
    this.save();
    return true;
  }

  buy(what: Item): boolean {
    if (this.balance < what.price || this.keepsakes.includes(what.id)) return false;
    this.balance -= what.price;
    if (what.kind === "keepsake") this.keepsakes.push(what.id);
    this.save();
    return true;
  }

  private save(): void {
    try {
      localStorage.setItem(KEY, JSON.stringify({ balance: this.balance, keepsakes: this.keepsakes, paid: this.paid }));
    } catch { /* saklanamıyorsa yalnızca bu oturumda geçerli */ }
  }
}
