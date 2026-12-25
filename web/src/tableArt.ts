import { FELTS, find, WOODS } from "./appearance";
import { Ctx, DISPLAY, HANDWRITING, render, rgb, roundRect, text } from "./canvas";

/** Piksel gürültüsünden çuha dokusu ve ince altın süs çizgisi. */
export function felt(id: string): HTMLCanvasElement {
  const w = 1600, h = 1150, hex = find(FELTS, id).hex;
  const channels = [(hex >> 16) & 255, (hex >> 8) & 255, hex & 255];
  return render(w, h, (ctx) => {
    const image = ctx.createImageData(w, h);
    let seed = 0x9e3779b9;
    const random = () => {
      seed ^= seed << 13; seed ^= seed >>> 17; seed ^= seed << 5;
      return (seed & 0xffff) / 65535;
    };
    for (let y = 0, i = 0; y < h; y++) {
      let fiber = 0.5; // yatay lifler: gürültü satır boyunca yumuşatılır
      for (let x = 0; x < w; x++, i += 4) {
        fiber = fiber * 0.6 + random() * 0.4;
        const shade = 0.7 + 0.26 * fiber + 0.14 * (random() - 0.5);
        for (let c = 0; c < 3; c++) image.data[i + c] = channels[c]! * shade;
        image.data[i + 3] = 255;
      }
    }
    ctx.putImageData(image, 0, 0);
    ctx.strokeStyle = rgb(0xe3c36a, 0.45);
    for (const [inset, line] of [[0.055, 3.2], [0.065, 1.4]] as const) {
      ctx.lineWidth = line;
      roundRect(ctx, w * inset, w * inset, w - 2 * w * inset, h - 2 * w * inset, 56);
      ctx.stroke();
    }
  });
}

/** Damarları x ekseni boyunca uzanan, yatayda dikişsiz ahşap dokusu. */
export function wood(id: string): HTMLCanvasElement {
  const w = 1024, h = 256, kind = find(WOODS, id);
  const range = (a: number, b: number) => a + Math.random() * (b - a);
  return render(w, h, (ctx) => {
    ctx.fillStyle = rgb(kind.hex);
    ctx.fillRect(0, 0, w, h);
    for (let i = 0; i < 420; i++) {
      const y = range(-10, h + 10), amplitude = range(1, 7), phase = range(0, 2 * Math.PI), waves = 1 + Math.floor(Math.random() * 3);
      ctx.strokeStyle = Math.random() < 0.5 ? rgb(kind.dark, range(0.08, 0.35)) : rgb(kind.light, range(0.06, 0.28));
      ctx.lineWidth = range(0.6, 3.2);
      ctx.beginPath();
      for (let x = 0; x <= w; x += 16) ctx.lineTo(x, y + amplitude * Math.sin((x / w) * 2 * Math.PI * waves + phase));
      ctx.stroke();
    }
  });
}

export function nameplate(name: string): HTMLCanvasElement {
  return render(640, 150, (ctx) => {
    const g = ctx.createLinearGradient(0, 0, 0, 150);
    g.addColorStop(0, rgb(0xb98a34)); g.addColorStop(0.55, rgb(0xf0d48a)); g.addColorStop(1, rgb(0xb98a34));
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 640, 150);
    ctx.strokeStyle = rgb(0x5c3d0c);
    ctx.lineWidth = 4;
    roundRect(ctx, 14, 14, 612, 122, 22);
    ctx.stroke();
    text(ctx, name, 320, 75, 78, rgb(0x3a2405), DISPLAY);
  });
}

/** Yansımalar için tavan aydınlığı; alt taraf koyu. */
export function environment(): HTMLCanvasElement {
  return render(256, 128, (ctx) => {
    const g = ctx.createLinearGradient(0, 0, 0, 128);
    g.addColorStop(0, rgb(0x3a3028)); g.addColorStop(0.5, rgb(0x8c8176)); g.addColorStop(1, rgb(0xfff4e2));
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 256, 128);
  });
}

export function softDot(): HTMLCanvasElement {
  return render(64, 64, (ctx) => {
    const g = ctx.createRadialGradient(32, 32, 0, 32, 32, 32);
    g.addColorStop(0, "rgba(255,255,255,1)"); g.addColorStop(0.45, "rgba(255,255,255,.45)"); g.addColorStop(1, "rgba(255,255,255,0)");
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, 64, 64);
  });
}

/** Masadaki skor kâğıdının içeriği. */
export interface Sheet {
  columns: string[];
  rows: number[][];
  /** Oynanan elde o ana kadar yazılan pişti puanları. */
  live: number[] | null;
  totals: number[];
  /** Oyun bitince yuvarlak içine alınan sütunlar. */
  winners: number[];
}

export const PAPER_W = 900, PAPER_H = 1120;

/** Çizgili deftere tükenmez kalemle yazılmış yazboz. `bold` masadaki küçük kâğıt içindir. */
export function paper(sheet: Sheet, bold = false): HTMLCanvasElement {
  const W = PAPER_W, H = PAPER_H, pen = rgb(0x1b3c8c), red = rgb(0xc0252b);
  return render(W, H, (ctx: Ctx) => {
    const write = (value: string, x: number, y: number, size: number, color: string) => {
      for (const offset of bold ? [-3, 0, 3] : [0]) text(ctx, value, x + offset, y, size * (bold ? 1.45 : 1.3), color, HANDWRITING);
    };
    ctx.fillStyle = rgb(0xfbf6e6);
    ctx.fillRect(0, 0, W, H);
    ctx.lineWidth = 2;
    ctx.strokeStyle = rgb(0x8fb4dc, 0.7);
    ctx.beginPath();
    for (let y = 40; y < H - 120; y += 66) { ctx.moveTo(0, y); ctx.lineTo(W, y); }
    ctx.stroke();
    ctx.strokeStyle = rgb(0xd96a6a, 0.75);
    ctx.beginPath(); ctx.moveTo(118, 0); ctx.lineTo(118, H); ctx.stroke();
    ctx.fillStyle = rgb(0x3a2a1c, 0.55);
    for (let i = 0; i < 15; i++) { ctx.beginPath(); ctx.arc(39 + i * 59, H - 25, 9, 0, 7); ctx.fill(); }

    write("Yaz-Boz", W / 2 + 40, H - 78, 58, red);
    const left = 130, column = (W - left - 20) / sheet.columns.length;
    const x = (i: number) => left + (i + 0.5) * column;
    ctx.lineCap = "round";
    const line = (y: number, from: number, to: number, color: string, width: number) => {
      ctx.strokeStyle = color;
      ctx.lineWidth = width;
      ctx.beginPath();
      ctx.moveTo(from, y + 2);
      ctx.bezierCurveTo(from + 120, y - 3, to - 140, y + 4, to, y - 1);
      ctx.stroke();
    };
    const header = H - 160;
    sheet.columns.forEach((name, i) => write(name, x(i), header, 52, pen));
    line(header - 42, 26, W - 26, pen, 5);
    ctx.lineWidth = 4;
    ctx.beginPath();
    for (let i = 1; i < sheet.columns.length; i++) { ctx.moveTo(left + i * column + 3, header + 34); ctx.lineTo(left + i * column - 3, 128); }
    ctx.stroke();

    // Uzun oyunda satırlar sıklaşır, çok uzarsa son eller gösterilir.
    const shown = sheet.rows.map((values, i) => ({ values, i })).slice(-17);
    const pitch = Math.min(62, 720 / (shown.length + 1)), ink = pitch / 62;
    let y = header - 40 - 42 * ink;
    for (const { values, i } of shown) {
      write(`${i + 1}.`, 66, y, 40 * ink, red);
      values.forEach((v, c) => write(String(v), x(c), y, 54 * ink, pen));
      y -= pitch;
    }
    if (sheet.live?.some((v) => v)) {
      write("şimdi", 62, y, 32 * ink, red);
      sheet.live.forEach((v, c) => { if (v) write(`+${v}`, x(c), y, 50 * ink, red); });
    }
    line(122, 26, W - 26, pen, 6);
    line(112, 40, W - 40, pen, 4);
    write("=", 66, 66, 62, red);
    sheet.totals.forEach((v, i) => write(String(v), x(i), 64, 66, pen));
    for (const winner of sheet.winners) {
      ctx.strokeStyle = red;
      ctx.lineWidth = 6;
      ctx.beginPath();
      ctx.ellipse(x(winner), 64, Math.min(100, column / 2 - 6), 46, 0, 0, 7);
      ctx.stroke();
    }
  }, bold ? 0.8 : 1);
}
