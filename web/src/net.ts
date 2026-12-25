import type { Item } from "./kantin";
import type { MeldKind, Tile } from "./tiles";

// Sunucuyla konuşma. Koltuklar her zaman bu oyuncuya göre döner: 0 kendisidir.

export interface Seat { yer: number; ad: string; bot: boolean; sahip: boolean; bagli: boolean; uzak: boolean; hazir: boolean }

export interface PistiScore { as: number; vale: number; sinek: boolean; karo: boolean; pisti: number; vpisti: number; kart: number; cok: boolean; toplam: number }
export interface PistiView {
  hedef: number; el_no: number; sira: number | null; deste: number; yer: (number | null)[]; el: number[]; adet: number[]; alinan: number[];
  simdi: number[] | null; toplam: number[]; gecmis: number[][]; sonuc: PistiScore[] | null; kazanan: number[]; bahsis: [number, number];
}
export type PistiEvent =
  | { t: "el"; no: number; acik: number }
  | { t: "dagit"; ilk: number; el: number[] }
  | { t: "at"; k: number; c: number; al: null | "normal" | "pisti" | "vale"; n: number }
  | { t: "elsonu"; k: number | null; artan: number };

export interface OkeyScore { biten: boolean; acti: boolean; taban: number; okey: number; ceza: number; cift: boolean; toplam: number }
export interface OkeyView {
  el_sayisi: number; esli: boolean; yardim: boolean; katlama: boolean; el_no: number; sira: number | null; evre: "cek" | "oyna" | "bitti";
  deste: number; gosterge: Tile; el: Tile[]; adet: number[]; atilan: Tile[][]; yer: [number, MeldKind, Tile[], number[]][]; actigi: ("seri" | "cift" | null)[];
  baraj: number; cift_baraj: number; alinan: Tile | null; geri_koydu: boolean; ceza: number[]; toplam: number[]; gecmis: number[][];
  sonuc: OkeyScore[] | null; taraflar: number[][]; biten: number | null; elden: boolean; okeyle: boolean; onde: number[][];
}
export type OkeyEvent =
  | { t: "el"; no: number; ilk: number; gosterge: Tile; el: Tile[] }
  | { t: "cek"; k: number; c?: Tile }
  | { t: "al" | "geri"; k: number; c: Tile }
  | { t: "ac"; k: number; perler: Tile[][]; tur: "seri" | "cift"; deger: number | null }
  | { t: "isle"; k: number; c: Tile; per: number }
  | { t: "at"; k: number; c: Tile; ceza: null | "okey" | "islek" }
  | { t: "bitti"; k: number; okeyle: boolean; elden: boolean; cift: boolean }
  | { t: "tukendi" | "elsonu" };

export type Phase = "lobi" | "oyun" | "elsonu" | "son";
interface Common { no: number; kod: string; tek: boolean; evre: Phase; sahip: boolean; koltuklar: Seat[]; kalan: number | null }
export interface PistiState extends Common { oyun: "pisti"; ayar: { kisi: 2 | 4; hedef: number }; m: PistiView | null; olay: PistiEvent[] }
export interface OkeyState extends Common { oyun: "okey"; ayar: { el: number; esli: boolean; yardim: boolean; katlama: boolean }; m: OkeyView | null; olay: OkeyEvent[] }
export type State = PistiState | OkeyState;

/** Oyunu değiştirmeyen anlar. */
export type Moment = { t: "laf"; k: number; i: number } | { t: "ikram"; k: number; u: Item["id"] };
export interface Reply { tamam?: true; hata?: string; uyari?: string; yeniden?: true }
interface JoinReply { jeton?: string; hata?: string; bitti?: true; ad_gerek?: true }

interface Socket {
  connected: boolean;
  on(event: string, handler: (...args: never[]) => void): void;
  emit(event: string, data: unknown, reply: (r: never) => void): void;
}
declare const io: (path: string) => Socket;

export interface Handlers {
  state(s: State): void;
  moment(m: Moment): void;
  link(isUp: boolean): void;
  needName(message: string | null): void;
  closed(message: string): void;
}

export class Connection {
  private readonly socket: Socket;
  private name = "";
  private over = false;
  private readonly key: string;

  constructor(private readonly code: string, private readonly handlers: Handlers) {
    this.key = `kiraathane:${code}`;
    this.socket = io("/kiraathane");
    this.socket.on("connect", () => { handlers.link(true); this.join(); });
    this.socket.on("disconnect", () => { if (!this.over) handlers.link(false); });
    this.socket.on("durum", (s: State) => { if (!this.over) handlers.state(s); });
    this.socket.on("an", (m: Moment) => { if (!this.over) handlers.moment(m); });
    this.socket.on("cikarildin", () => this.close("Masadan kaldırıldın."));
  }

  private close(message: string): void {
    if (this.over) return;
    this.over = true;
    this.handlers.closed(message);
  }

  private get token(): string | null { try { return localStorage.getItem(this.key); } catch { return this.fallback; } }
  private set token(value: string | null) {
    this.fallback = value;
    try { if (value) localStorage.setItem(this.key, value); else localStorage.removeItem(this.key); } catch { /* yalnızca bu oturumda */ }
  }
  private fallback: string | null = null;

  setName(name: string): void {
    this.name = name;
    if (this.socket.connected) this.join();
  }

  private join(): void {
    if (this.over) return;
    if (!this.token && !this.name) return this.handlers.needName(null);
    this.socket.emit("katil", { kod: this.code, jeton: this.token, ad: this.name }, (r: JoinReply) => {
      if (r.jeton) this.token = r.jeton;
      else if (r.ad_gerek) { this.token = null; this.handlers.needName(this.name ? r.hata! : null); }
      else if (r.bitti) this.close(r.hata!);
    });
  }

  send(t: string, data: Record<string, unknown> = {}): Promise<Reply> {
    return new Promise((resolve) => {
      if (!this.socket.connected) return resolve({ hata: "Bağlantı koptu, yeniden bağlanıyor." });
      this.socket.emit("hamle", { ...data, t }, (r: Reply) => {
        if (r.yeniden) this.join();
        resolve(r);
      });
    });
  }

  async leave(): Promise<void> {
    this.over = true;
    await Promise.race([this.send("ayril"), new Promise((r) => setTimeout(r, 1500))]);
    this.token = null;
  }
}
