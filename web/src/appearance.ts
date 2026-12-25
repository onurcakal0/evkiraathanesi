/** Kullanıcının seçebildiği görünüm seçenekleri ve saklanan ayarlar. */
export interface Option { id: string; title: string }

export const FELTS = [
  { id: "green", title: "Yeşil", hex: 0x10703e }, { id: "burgundy", title: "Bordo", hex: 0x7a1426 },
  { id: "navy", title: "Lacivert", hex: 0x173a78 }, { id: "purple", title: "Mor", hex: 0x4c2370 },
  { id: "teal", title: "Turkuaz", hex: 0x0c6a70 }, { id: "charcoal", title: "Antrasit", hex: 0x3c4046 },
] as const;

export const WOODS = [
  { id: "walnut", title: "Ceviz", hex: 0x5a3218, dark: 0x2c1507, light: 0xa8662f },
  { id: "mahogany", title: "Maun", hex: 0x6a1f12, dark: 0x340a05, light: 0xb04a2c },
  { id: "oak", title: "Meşe", hex: 0xa8743c, dark: 0x6b4119, light: 0xddb072 },
  { id: "ebony", title: "Abanoz", hex: 0x241c19, dark: 0x0a0706, light: 0x5e4a40 },
] as const;

export const PATTERNS = [
  { id: "classic", title: "Klasik" }, { id: "star", title: "Selçuklu" }, { id: "scales", title: "Dalga" }, { id: "plain", title: "Sade" },
] as const;

export const BACKS = [
  { id: "red", title: "Kırmızı", hex: 0x9c1420, dark: 0x5e0810 }, { id: "blue", title: "Mavi", hex: 0x1b3f86, dark: 0x0c1f4a },
  { id: "green", title: "Yeşil", hex: 0x14603a, dark: 0x08341e }, { id: "purple", title: "Mor", hex: 0x55287a, dark: 0x2d1145 },
  { id: "black", title: "Siyah", hex: 0x2a2a30, dark: 0x0e0e11 },
] as const;

export const FACES = [
  { id: "classic", title: "Klasik" }, { id: "large", title: "Büyük Rakam" }, { id: "fourColor", title: "Dört Renk" },
] as const;

export type Pattern = (typeof PATTERNS)[number]["id"];
export type Face = (typeof FACES)[number]["id"];

export interface Settings {
  felt: (typeof FELTS)[number]["id"];
  wood: (typeof WOODS)[number]["id"];
  pattern: Pattern;
  back: (typeof BACKS)[number]["id"];
  face: Face;
  volume: number;
  voices: boolean;
  /** Rakipler kahve argosuyla konuşsun mu. */
  argo: boolean;
  /** Açık küfür de etsinler mi. */
  kufur: boolean;
}

export const DEFAULTS: Settings = {
  felt: "green", wood: "walnut", pattern: "classic", back: "red", face: "classic", volume: 0.8, voices: true, argo: true, kufur: true,
};

export const find = <T extends Option>(options: readonly T[], id: string): T => options.find((o) => o.id === id) ?? options[0]!;

const KEY = "ev-kiraathanesi";

export function loadSettings(): Settings {
  try {
    // Gizli sekmede depolama kapalı olabilir; o zaman varsayılanlarla devam edilir.
    return { ...DEFAULTS, ...JSON.parse(localStorage.getItem(KEY) ?? "{}") };
  } catch {
    return { ...DEFAULTS };
  }
}

export function saveSettings(settings: Settings): void {
  try {
    localStorage.setItem(KEY, JSON.stringify(settings));
  } catch { /* saklanamıyorsa yalnızca bu oturumda geçerli */ }
}
