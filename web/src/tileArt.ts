import { Ctx, disc, render, rgb, roundRect } from "./canvas";
import { starPath, suit } from "./cardArt";
import { HEARTS } from "./cards";
import { colorOf, isFake, numberOf, Tile } from "./tiles";

/** Okey taşlarının ön yüzleri (TileArt.swift ile aynı çizim). */
const W = 384, H = 536;
const COLORS = [0xc9181e, 0x1a1a1f, 0x1650b8, 0xdd8a00].map((c) => rgb(c));

/** Oyulup boyanmış görünüm: altta açık, üstte koyu kenar, ortada asıl renk. */
function engrave(ctx: Ctx, color: string, draw: (shade: string) => void): void {
  for (const [offset, shade] of [[-4, rgb(0xffffff, 0.95)], [4, rgb(0x5b4a2c, 0.55)], [0, color]] as const) {
    ctx.save();
    ctx.translate(0, offset);
    draw(shade);
    ctx.restore();
  }
}

function number(ctx: Ctx, value: string, y: number, size: number, color: string): void {
  ctx.save();
  ctx.translate(W / 2, y);
  ctx.scale(1, -1);
  ctx.font = `700 ${size}px Arial, "Liberation Sans", Helvetica, sans-serif`;
  ctx.fillStyle = color;
  ctx.letterSpacing = value.length > 1 ? "-16px" : "0px";
  const m = ctx.measureText(value);
  ctx.fillText(value, (m.actualBoundingBoxLeft - m.actualBoundingBoxRight) / 2, (m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2);
  ctx.restore();
}

export function tileFace(tile: Tile, scale: number): HTMLCanvasElement {
  return render(W, H, (ctx) => {
    const g = ctx.createLinearGradient(0, 0, 0, H);
    g.addColorStop(0, rgb(0xefe3c6)); g.addColorStop(0.6, rgb(0xfbf4e1)); g.addColorStop(1, rgb(0xf4ead0));
    ctx.fillStyle = g;
    ctx.fillRect(0, 0, W, H);
    if (isFake(tile)) return fakeOkey(ctx);
    const face = tile >> 1, ink = COLORS[colorOf(face)]!, n = numberOf(face), x = W / 2, y = 112;
    engrave(ctx, ink, (shade) => number(ctx, String(n), 338, n >= 10 ? 272 : 312, shade));
    // Alttaki yuvarlak oyuk ve içindeki küçük kalp.
    disc(ctx, x, y - 4, 60, rgb(0xffffff, 0.95));
    disc(ctx, x, y + 4, 60, rgb(0x5b4a2c, 0.5));
    disc(ctx, x, y, 58, ink);
    disc(ctx, x, y, 46, rgb(0xe7d9b8));
    suit(ctx, HEARTS, x, y - 3, 54, ink);
  }, scale);
}

function fakeOkey(ctx: Ctx): void {
  const x = W / 2, y = H / 2, green = rgb(0x0e7a45);
  const star = (radius: number, color: string) => { ctx.beginPath(); starPath(ctx, x, y, radius); ctx.fillStyle = color; ctx.fill(); };
  engrave(ctx, green, (shade) => star(150, shade));
  star(112, rgb(0xf4ead0));
  star(94, rgb(0xc9181e));
  disc(ctx, x, y, 44, rgb(0xf4ead0));
  disc(ctx, x, y, 30, green);
  for (const row of [70, H - 70]) COLORS.forEach((color, i) => disc(ctx, x + (i - 1.5) * 58, row, 17, color));
}

/** Masadaki yerleri gösteren ince çerçeve. */
export function spot(): HTMLCanvasElement {
  return render(240, 320, (ctx) => {
    ctx.strokeStyle = "#fff";
    ctx.lineWidth = 9;
    roundRect(ctx, 8, 8, 224, 304, 34);
    ctx.stroke();
  });
}
