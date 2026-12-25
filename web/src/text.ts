import { PistiScore } from "./net";

/** Oyuncunun baloncukla atabileceği hazır laflar. Sayısı sunucudaki LAF_SAYISI ile aynıdır. */
export const PHRASES = [
  "Hadi ustam, çay soğudu!", "Eline sağlık!", "Vay be!", "Tüh be!", "Yaz oraya, yaz!", "Helal olsun!",
  "Bu el benim.", "Ulan ne oynadın be!", "Hay ben böyle elin…", "Rövanş isterim!", "Çaylar benden!", "Eyvallah!",
  "Ulan yine mi sen!", "At artık, ağaç olduk!", "Kapak olsun!", "Şansına tüküreyim!",
] as const;

/** Arayüzdeki bütün yazılar tek yerde. */
export const T = {
  brand: "Ev Kıraathanesi", pisti: "Pişti", okey: "101 Okey", you: "Sen",
  start: "Oyunu Başlat", sit: "Masaya Otur", waitHost: (name: string) => `${name} oyunu başlatınca oynarsınız.`,
  name: "Adın", namePlaceholder: "Masada görünecek adın", nameTitle: (host: string) => (host ? `${host} seni masaya çağırıyor` : "Masaya otur"),
  code: "Masa kodu", copy: "Linki kopyala", copied: "Kopyalandı", whatsapp: "WhatsApp'tan çağır", share: "Paylaş",
  seats: "Masadakiler", bot: "Bot", empty: "Kimse gelmezse yerine bot oynar", host: "masayı kuran", away: "bağlantısı koptu", moveHere: "Buraya otur", swapSeat: "Yer değiş", kick: "Kaldır",
  shareText: (game: string) => `Ev Kıraathanesi'nde ${game} masası kurdum, gel oturalım:`,
  leave: "Masadan Kalk", menu: "Masa Ayarları", backToTable: "Masaya Dön", quitGame: "Oyunu Bitir",
  customize: "Özelleştir", done: "Bitti", talk: "Laf at", fullscreen: "Tam ekran",
  confirmLeave: "Kalkarsan yerine bot oynar.", confirmQuit: "Oyun yarıda kalır, puanlar silinir.", yes: "Evet", no: "Vazgeç",
  deck: (n: number) => `Destede ${n} kart`, playingTo: (n: number) => `${n} olan alır`,
  stock: (n: number) => `Ortada ${n} taş`, hand: (n: number, of: number) => `${n}. el / ${of}`, bar: (s: number, p: number) => `Baraj ${s} · ${p} çift`,
  pickCard: "Sıra sende: bir kart seç", drawTile: "Sıra sende: taş çek", throwTile: "At bakalım taşını",
  turnOf: (name: string) => `Sıra ${name} oyuncusunda`,
  botPlays: "Yerine bot oynuyor", here: "Buradayım",
  handOver: "El bitti", tilesOut: "Taş tükendi", nextHand: "Sıradaki El", waitingOthers: (ready: number, of: number) => `Diğerleri bekleniyor (${ready}/${of})`,
  newGame: "Yeni Oyun", hostStarts: (name: string) => `Yeni oyunu ${name} açar`,
  youWon: "Kazandın, çaylar onlardan!", teamWon: "Kazandınız, çaylar onlardan!", won: (name: string) => `Oyunu ${name} aldı`, tie: (names: string) => `Berabere: ${names}`,
  sheet: "Yazboz", closeSheet: "Kapat",
  kantin: "Kantin", kantinHello: "Hoş geldin, ne içersin?", fromStove: "Çay ocağından", forTable: "Masana demirbaş", owned: "Masanda", coins: "marka",
  toKantin: "Kantine Uğra", prize: (n: number) => `Kazanana ${n} marka`, treatedBy: (name: string) => `${name} masaya çay söyledi!`,
  felt: "Masa Rengi", wood: "Masa Kenarı", pattern: "Kart Arkası Deseni", back: "Kart Arkası Rengi", face: "Kart Yüzü",
  volume: "Ses", muted: "Kapalı", voices: "Botlar sesli konuşsun", argo: "Kahve argosu olsun", kufur: "Küfür de olsun (18+)", reset: "Görünümü Sıfırla",
  rotate: "Masayı rahat görmek için telefonu yan çevir",
  offline: "Bağlantı koptu, yeniden bağlanıyor…", goHome: "Kıraathaneye Dön",
  noWebGL: "Bu oyun 3D grafik (WebGL) istiyor. Tarayıcında kapalı görünüyor; güncel bir tarayıcıyla deneyebilirsin.",
  noScript: "Bağlantı dosyası yüklenemedi. Sayfayı yenile; reklam engelleyicin varsa bu sayfada kapat.",
  open: { seri: "Elini Aç", cift: "Çiftten Aç" }, lay: { seri: "Per İndir", cift: "Çift İndir" }, work: "İşle", autoWork: "Oto İşle", giveBack: "Geri Koy (+101)", throw: "Taşı At",
  sortSeries: "Seri\nDiz", sortPairs: "Çift\nDiz",
  detail(s: PistiScore): string {
    const parts = [`${s.kart} kart${s.cok ? " +3" : ""}`];
    if (s.pisti) parts.push(`${s.pisti} pişti +${s.pisti * 10}`);
    if (s.vpisti) parts.push(`valeli pişti +${s.vpisti * 20}`);
    if (s.as) parts.push(`${s.as} as`);
    if (s.vale) parts.push(`${s.vale} vale`);
    if (s.sinek) parts.push("sinek 2 +2");
    if (s.karo) parts.push("karo 10 +3");
    return parts.join(" · ");
  },
};

export interface Choice { key: string; title: string; options: { value: number | boolean; title: string }[]; detail(value: number | boolean, seats: string[]): string }
export const CHOICES: Record<"pisti" | "okey", Choice[]> = {
  pisti: [
    { key: "kisi", title: "Kaç kişi?", options: [{ value: 2, title: "1'e 1" }, { value: 4, title: "4 Kişi" }], detail: (v) => (v === 2 ? "Tek rakip." : "Herkes kendine oynar.") },
    { key: "hedef", title: "Oyun kaçta bitsin?", options: [51, 101, 151, 201].map((n) => ({ value: n, title: String(n) })), detail: (v) => `${v} puana ulaşan kazanır.` },
  ],
  okey: [
    { key: "el", title: "Kaç el dönelim?", options: [3, 5, 7, 9, 11].map((n) => ({ value: n, title: `${n} El` })), detail: () => "Son elde cezası en az olan kazanır." },
    { key: "esli", title: "Tek mi, eşli mi?", options: [{ value: false, title: "Tekli" }, { value: true, title: "Eşli" }], detail: (v, seats) => (v ? `Karşındaki ${seats[2] ?? ""} eşin; cezalar Biz ve Onlar diye yazılır.` : "Herkes kendi hesabına.") },
    { key: "yardim", title: "Yardım olsun mu?", options: [{ value: true, title: "Yardımlı" }, { value: false, title: "Yardımsız" }], detail: (v) => (v ? "Istaka dizilir, okey ters durur, işlekler tek düğmeyle işlenir." : "Hesap da dizmek de sizde. İki kez dokunduğun taş ters döner.") },
    { key: "katlama", title: "Katlama", options: [{ value: false, title: "Katlamasız" }, { value: true, title: "Katlamalı" }], detail: (v) => (v ? "Sonraki açan, son açılanın üstüne çıkmak zorunda." : "Baraj hep 101 ya da 5 çift.") },
  ],
};
