import { HandScore } from "./engine";

/** Arayüzdeki bütün yazılar tek yerde; başka dil eklemek için burası çevrilir. */
export const T = {
  title: "Pişti",
  reaches: (n: number) => `${n} puana ulaşan kazanır`,
  target: "Oyun kaçta bitsin?",
  duel: "1'e 1", duelDetail: "Tek rakip",
  four: "4 Kişilik", fourDetail: "Üç rakip, herkes kendine",
  customize: "Özelleştir", resume: "Oyuna Dön", newGame: "Yeni Oyun", done: "Bitti",
  deck: (n: number) => `Destede ${n} kart`,
  playingTo: (n: number) => `${n} olan alır`,
  yourTurn: "Sıra sende: bir kart seç",
  handOver: "El bitti", nextHand: "Sıradaki El",
  youWon: "Kazandın, çaylar onlardan!",
  won: (name: string) => `Oyunu ${name} aldı`,
  sheet: "Yazboz", closeSheet: "Kapat",
  felt: "Masa Rengi", wood: "Masa Kenarı", pattern: "Kart Arkası Deseni", back: "Kart Arkası Rengi", face: "Kart Yüzü",
  volume: "Ses", muted: "Kapalı", voices: "Rakipler sesli konuşsun", reset: "Görünümü Sıfırla",
  rotate: "Masayı rahat görmek için telefonu yan çevir",
  noWebGL: "Bu oyun 3D grafik (WebGL) istiyor. Tarayıcında kapalı görünüyor; güncel bir tarayıcıyla deneyebilirsin.",
  you: "Sen",
  detail(s: HandScore): string {
    const parts = [`${s.cardCount} kart${s.hasMostCards ? " +3" : ""}`];
    if (s.pistis) parts.push(`${s.pistis} pişti +${s.pistis * 10}`);
    if (s.jackPistis) parts.push(`valeli pişti +${s.jackPistis * 20}`);
    if (s.aces) parts.push(`${s.aces} as`);
    if (s.jacks) parts.push(`${s.jacks} vale`);
    if (s.hasClubTwo) parts.push("sinek 2 +2");
    if (s.hasDiamondTen) parts.push("karo 10 +3");
    return parts.join(" · ");
  },
};
