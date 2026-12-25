import { readFileSync } from "node:fs";
import { Meld, points, Rack, Rules, sumPoints, Tile } from "../src/tiles";

// Çalıştırma: npm test. İkinci bölüm sunucudaki çözücünün çıktısıyla karşılaştırır: npm test -- <dosya.json>

let failures = 0;
function check(ok: boolean, message: string) { if (!ok && ++failures < 30) console.log("HATA:", message); }
const t = (color: "k" | "s" | "m" | "y", n: number, copy = 0): Tile => "ksmy".indexOf(color) * 26 + (n - 1) * 2 + copy;
const rules = new Rules(t("k", 4)), joker = t("k", 5), joker2 = t("k", 5, 1), fake = 104;
const numbers = (m: Meld | null) => m?.numbers.join();

check(new Rules(t("m", 13)).okey === t("m", 1) >> 1, "13 göstergesinde okey 1");
check(numbers(rules.series([t("m", 4), t("m", 3), t("m", 5)])) === "3,4,5", "karışık sıralı seri");
check(!rules.series([t("m", 12), t("m", 13), t("m", 1)]) && !rules.series([t("m", 3), t("s", 4), t("m", 5)]), "geçersiz seriler");
check(!rules.series([t("k", 9), t("m", 9), t("m", 9, 1)]), "grupta aynı renk");
check(numbers(rules.series([t("m", 12), t("m", 13), joker])) === "11,12,13", "okey 13'ten sonra başa geçer");
check(points(rules.series([joker, t("m", 13), joker2])!) === 39 && points(rules.series([fake, t("k", 6), t("k", 7)])!) === 18, "okey ve sahte okey");
check(!!rules.pair([t("m", 3), joker]) && !rules.pair([t("m", 3), t("k", 3)]), "çift");
const run = rules.series([t("m", 3), t("m", 4), t("m", 5)])!;
check(rules.fits(run, t("m", 6)) && rules.fits(run, t("m", 2)) && rules.fits(run, joker) && !rules.fits(run, t("m", 7)), "işleme");
check(!rules.fits(rules.pair([t("m", 3), t("m", 3, 1)])!, joker), "çifte işlenmez");

const same = (a: Tile[], b: Tile[]) => a.length === b.length && new Set([...a, ...b]).size === a.length;
const deck = Array.from({ length: 106 }, (_, i) => i);
for (let round = 0; round < 400; round++) {
  const hand = deck.map((x) => [Math.random(), x] as const).sort((a, b) => a[0] - b[0]).slice(0, 22).map(([, x]) => x);
  const rack = new Rack();
  rack.sync(hand);
  check(same(rack.tiles, hand), "eşitleme");
  for (let i = 0; i < 40; i++) rack.move(hand[Math.floor(Math.random() * 22)]!, Math.floor(Math.random() * 30));
  check(same(rack.tiles, hand), "taşımada taş kaybolmaz");
  const series = rules.bestSeries(hand);
  rack.arrange(series.map((m) => m.tiles), rules.loose(hand, series));
  check(same(rack.tiles, hand) && sumPoints(rack.series(rules)) >= sumPoints(series), "seri dizme");
  const pairs = rules.bestPairs(hand);
  rack.arrange(pairs.map((m) => m.tiles), rules.loose(hand, pairs));
  check(same(rack.tiles, hand) && rack.pairs(rules).length >= pairs.length, "çift dizme");
}

const file = process.argv[2];
if (file) {
  const cases = JSON.parse(readFileSync(file, "utf8")) as { el: Tile[]; g: Tile; p: number; c: [number, number]; s: number }[];
  cases.forEach((c, i) => {
    const r = new Rules(c.g), pairs = r.bestPairs(c.el), first = r.series(c.el.slice(0, 3 + (i % 4)));
    check(sumPoints(r.bestSeries(c.el)) === c.p && pairs.length === c.c[0] && sumPoints(pairs) === c.c[1] && (first ? points(first) : -1) === c.s, `el ${i} sunucudan farklı`);
  });
  console.log(cases.length, "el sunucuyla karşılaştırıldı");
}
console.log(failures ? `${failures} hata var.` : "Istaka testleri geçti.");
process.exit(failures ? 1 : 0);
