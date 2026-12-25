import { readFileSync } from "node:fs";
import { Card, CARDS_PER_DEAL, chooseCard, FULL_DECK, GameEngine, points, secureRandom, shuffle, Suit, TARGETS } from "../src/engine";

// Çalıştırma: npm test

let failures = 0;
function check(condition: boolean, message: string) {
  if (!condition && ++failures < 30) console.log("HATA:", message);
}
const c = (suit: Suit, rank: number): Card => FULL_DECK[suit * 13 + rank - 1]!;
const CL = 0, HE = 2, SP = 3;

/** İstenen yer kartları (alttan üste) ve dağıtım sırasıyla 2 kişilik el kurar. */
function rigged(pile: Card[], deal: Card[]): GameEngine {
  const front = [...pile, ...deal];
  const rest = FULL_DECK.filter((card) => !front.includes(card));
  const engine = new GameEngine(2, 0);
  engine.startHand(secureRandom, [...rest, ...front.reverse()]);
  engine.dealRound();
  return engine;
}

const closed = [c(CL, 3), c(CL, 4), c(CL, 5)];
{
  const deal = [c(SP, 9), c(HE, 2), c(SP, 2), c(HE, 11), c(SP, 11), c(HE, 7), c(CL, 11), c(HE, 8)];
  const e = rigged([...closed, c(HE, 9)], deal);
  const kinds = deal.map((card) => e.play(card).capture);
  check(JSON.stringify(kinds) === JSON.stringify(["normal", null, "pisti", null, "jackPisti", null, "normal", null]), `alma türleri ${kinds}`);
  check(e.pistis[0] === 1 && e.jackPistis[0] === 1 && e.needsDeal, "pişti sayıları");
}
check(FULL_DECK.reduce((n, card) => n + points(card), 0) === 13, "destede 13 puan");

{ // Karıştırma: her kart her konuma yaklaşık eşit sıklıkta düşer.
  const counts = Array(52).fill(0);
  for (let i = 0; i < 52_000; i++) {
    const d = [...FULL_DECK];
    shuffle(d, secureRandom);
    counts[d.indexOf(FULL_DECK[0]!)]++;
  }
  const chi = counts.reduce((s, n) => s + (n - 1000) ** 2 / 1000, 0);
  check(chi < 110, `karıştırma dağılımı, ki-kare ${chi}`);
}

for (const playerCount of [2, 4] as const) {
  for (const target of TARGETS) {
    const wins = Array(playerCount).fill(0);
    for (let game = 0; game < 400; game++) {
      const e = new GameEngine(playerCount, game % playerCount, target);
      while (e.winner === null) {
        e.startHand(secureRandom);
        while (!e.isHandOver) {
          if (e.needsDeal) {
            e.dealRound();
            check(e.hands.every((h) => h.length === CARDS_PER_DEAL), "herkese 4 kart");
          }
          e.play(chooseCard(e.hands[e.current]!, e.pile.at(-1), e.pile.length, secureRandom));
          const all = [...e.deck, ...e.pile, ...e.hands.flat(), ...e.captured.flat()];
          if (new Set(all).size !== 52 || all.length !== 52) check(false, "kart korunumu");
        }
        const bonus = e.pistis.reduce((a, b) => a + b) * 10 + e.jackPistis.reduce((a, b) => a + b) * 20;
        const r = e.finishHand();
        if (r.leftoverOwner !== null) {
          const most = r.scores.some((s) => s.hasMostCards) ? 3 : 0;
          check(r.scores.reduce((n, s) => n + s.total, 0) === 13 + bonus + most, "el puanı toplamı");
        }
      }
      check(e.totals[e.winner]! >= target, "bitiş puanı");
      wins[e.winner]++;
    }
    console.log(`${playerCount} kişilik, ${target} puan: galibiyetler ${wins}`);
  }
}

// İsteğe bağlı: Swift motorunun oynadığı ellerin kaydı verilirse sonuçlar bire bir karşılaştırılır.
const record = process.argv[2];
if (record) {
  const games = JSON.parse(readFileSync(record, "utf8")) as { players: 2 | 4; starter: number; deck: number[]; plays: number[]; kinds: string[]; totals: number[]; counts: number[] }[];
  for (const g of games) {
    const e = new GameEngine(g.players, g.starter);
    e.startHand(secureRandom, g.deck.map((id) => FULL_DECK[id]!));
    const kinds = g.plays.map((id) => {
      if (e.needsDeal) e.dealRound();
      return e.play(FULL_DECK[id]!).capture ?? "none";
    });
    const r = e.finishHand();
    check(kinds.join() === g.kinds.join(), "Swift ile alma türleri aynı");
    check(e.totals.join() === g.totals.join() && r.scores.map((s) => s.cardCount).join() === g.counts.join(), "Swift ile puanlar aynı");
  }
  console.log(`Swift ile ${games.length} el karşılaştırıldı`);
}

console.log(failures === 0 ? "Tüm testler geçti." : `${failures} hata var.`);
process.exit(failures === 0 ? 0 : 1);
