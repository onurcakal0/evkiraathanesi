import { BACKS, Face, find, Pattern } from "./appearance";
import { Ctx, disc, render, rgb, roundRect, text } from "./canvas";
import { Card, CLUBS, DIAMONDS, HEARTS, isRed, rankLabel, SPADES, Suit } from "./cards";

// Kartlar çalışma anında çizilir; projede hiçbir resim dosyası yoktur.

export const CARD_W = 640, CARD_H = 896;
const W = CARD_W, H = CARD_H;
const RED = rgb(0xc4161c), BLACK = rgb(0x15151a), GOLD = rgb(0xe0a92e), DARK_GOLD = rgb(0x8a5a12), BLUE = rgb(0x1f4e9e), CREAM = rgb(0xfffdf6);

/** (0,0) merkezli, yaklaşık 1x1 birimlik sembol. */
export function suit(ctx: Ctx, kind: Suit, x: number, y: number, size: number, color: string, flipped = false): void {
  ctx.save();
  ctx.translate(x, y);
  if (flipped) ctx.rotate(Math.PI);
  ctx.scale(size, size);
  ctx.fillStyle = color;
  const stem = () => {
    ctx.beginPath();
    ctx.moveTo(-0.18, -0.5);
    ctx.bezierCurveTo(-0.09, -0.44, -0.07, -0.34, -0.06, -0.1);
    ctx.lineTo(0.06, -0.1);
    ctx.bezierCurveTo(0.07, -0.34, 0.09, -0.44, 0.18, -0.5);
    ctx.fill();
  };
  ctx.beginPath();
  if (kind === HEARTS) {
    ctx.moveTo(0, -0.5);
    ctx.bezierCurveTo(-0.1, -0.28, -0.48, -0.08, -0.48, 0.2);
    ctx.bezierCurveTo(-0.48, 0.56, -0.08, 0.58, 0, 0.27);
    ctx.bezierCurveTo(0.08, 0.58, 0.48, 0.56, 0.48, 0.2);
    ctx.bezierCurveTo(0.48, -0.08, 0.1, -0.28, 0, -0.5);
    ctx.fill();
  } else if (kind === DIAMONDS) {
    ctx.moveTo(0, 0.52);
    ctx.quadraticCurveTo(-0.16, 0.22, -0.39, 0);
    ctx.quadraticCurveTo(-0.16, -0.22, 0, -0.52);
    ctx.quadraticCurveTo(0.16, -0.22, 0.39, 0);
    ctx.quadraticCurveTo(0.16, 0.22, 0, 0.52);
    ctx.fill();
  } else if (kind === SPADES) {
    ctx.moveTo(0, 0.52);
    ctx.bezierCurveTo(-0.1, 0.28, -0.47, 0.14, -0.47, -0.1);
    ctx.bezierCurveTo(-0.47, -0.42, -0.12, -0.42, 0, -0.24);
    ctx.bezierCurveTo(0.12, -0.42, 0.47, -0.42, 0.47, -0.1);
    ctx.bezierCurveTo(0.47, 0.14, 0.1, 0.28, 0, 0.52);
    ctx.fill();
    stem();
  } else {
    for (const [cx, cy] of [[0, 0.27], [-0.25, -0.09], [0.25, -0.09]] as const) disc(ctx, cx, cy, 0.235, color);
    disc(ctx, 0, 0.02, 0.12, color);
    stem();
  }
  ctx.restore();
}

function inkOf(kind: Suit, face: Face): string {
  if (face === "fourColor") {
    if (kind === DIAMONDS) return rgb(0x1a5fc4);
    if (kind === CLUBS) return rgb(0x14803c);
  }
  return isRed(kind) ? RED : BLACK;
}

/** Çizimi bir düz, bir de 180° döndürülmüş yapar. */
function twice(ctx: Ctx, draw: () => void): void {
  draw();
  ctx.save();
  ctx.translate(W, H);
  ctx.rotate(Math.PI);
  draw();
  ctx.restore();
}

export function cardFace(card: Card, face: Face, scale = 1): HTMLCanvasElement {
  const ink = inkOf(card.suit, face);
  const isTen = card.rank === 10;
  return render(W, H, (ctx) => {
    ctx.fillStyle = CREAM;
    ctx.fillRect(0, 0, W, H);
    ctx.strokeStyle = rgb(0xb9b2a2);
    ctx.lineWidth = 5;
    roundRect(ctx, 2.5, 2.5, W - 5, H - 5, 46);
    ctx.stroke();
    if (face === "large") {
      text(ctx, rankLabel(card.rank), isTen ? 232 : 190, H - 232, isTen ? 380 : 440, ink);
      suit(ctx, card.suit, W - 235, 250, 380, ink);
      return;
    }
    twice(ctx, () => {
      text(ctx, rankLabel(card.rank), 74, H - 88, isTen ? 122 : 156, ink);
      suit(ctx, card.suit, 74, H - 200, 88, ink);
    });
    if (card.rank === 1) ace(ctx, card.suit, ink);
    else if (card.rank > 10) court(ctx, card, ink);
    else pips(ctx, card, ink);
  }, scale);
}

function pips(ctx: Ctx, card: Card, ink: string): void {
  const third = 1 / 3;
  const corners = [[0, 0], [2, 0], [0, 1], [2, 1]];
  const sides = [[0, 0.5], [2, 0.5]];
  const quads = [...corners, [0, third], [2, third], [0, 2 * third], [2, 2 * third]];
  const spots: Record<number, number[][]> = {
    2: [[1, 0], [1, 1]], 3: [[1, 0], [1, 0.5], [1, 1]], 4: corners, 5: [...corners, [1, 0.5]], 6: [...corners, ...sides],
    7: [...corners, ...sides, [1, 0.25]], 8: [...corners, ...sides, [1, 0.25], [1, 0.75]], 9: [...quads, [1, 0.5]],
    10: [...quads, [1, third / 2], [1, 1 - third / 2]],
  };
  for (const [column, row] of spots[card.rank]! as [number, number][]) {
    suit(ctx, card.suit, W / 2 + (column - 1) * 128, H - 150 - row * (H - 300), 134, ink, row > 0.5);
  }
}

function ace(ctx: Ctx, kind: Suit, ink: string): void {
  ctx.strokeStyle = GOLD;
  for (const [r, line] of [[205, 7], [188, 2.5]] as const) {
    ctx.lineWidth = line;
    ctx.beginPath();
    ctx.arc(W / 2, H / 2, r, 0, 2 * Math.PI);
    ctx.stroke();
  }
  for (let i = 0; i < 24; i++) disc(ctx, W / 2 + Math.cos((i * Math.PI) / 12) * 222, H / 2 + Math.sin((i * Math.PI) / 12) * 222, 5, GOLD);
  suit(ctx, kind, W / 2, H / 2, 270, ink);
}

function court(ctx: Ctx, card: Card, ink: string): void {
  const x = 136, y = 70, w = W - 272, h = H - 140;
  ctx.fillStyle = rgb(0xfbf1d6);
  ctx.fillRect(x, y, w, h);
  twice(ctx, () => {
    ctx.save();
    ctx.beginPath();
    ctx.rect(x, H / 2, w, h / 2);
    ctx.clip();
    ctx.translate(W / 2, H / 2);
    ctx.scale(1.08, 1.08);
    bust(ctx, card);
    ctx.restore();
    suit(ctx, card.suit, x + 50, y + h - 56, 74, ink);
  });
  ctx.fillStyle = GOLD;
  ctx.fillRect(x, H / 2 - 7, w, 14);
  ctx.strokeStyle = DARK_GOLD;
  ctx.lineWidth = 2;
  ctx.strokeRect(x, H / 2 - 7, w, 14);
  ctx.strokeStyle = BLUE;
  ctx.lineWidth = 5;
  ctx.strokeRect(x, y, w, h);
  ctx.strokeStyle = GOLD;
  ctx.lineWidth = 3;
  ctx.strokeRect(x + 8, y + 8, w - 16, h - 16);
}

/** Orijin kartın ortasıdır; figür y = 0...330 arasına çizilir. */
function bust(ctx: Ctx, card: Card): void {
  const red = isRed(card.suit);
  const main = red ? RED : BLUE, accent = red ? BLUE : RED, outline = rgb(0x2a1b10);
  const isKing = card.rank === 13, isQueen = card.rank === 12;
  ctx.lineJoin = "round";
  ctx.lineCap = "round";

  const shape = (fill: string, build: () => void, line = 3) => {
    ctx.beginPath();
    build();
    ctx.fillStyle = fill;
    ctx.fill();
    ctx.strokeStyle = outline;
    ctx.lineWidth = line;
    ctx.stroke();
  };
  const poly = (fill: string, points: number[][]) => shape(fill, () => {
    points.forEach(([px, py], i) => (i ? ctx.lineTo(px!, py!) : ctx.moveTo(px!, py!)));
    ctx.closePath();
  });
  const oval = (fill: string, cx: number, cy: number, w: number, h: number, line = 3) =>
    shape(fill, () => ctx.ellipse(cx, cy, w / 2, h / 2, 0, 0, 2 * Math.PI), line);
  const stroke = (color: string, width: number, build: () => void) => {
    ctx.beginPath();
    build();
    ctx.strokeStyle = color;
    ctx.lineWidth = width;
    ctx.stroke();
  };
  const both = (draw: (side: number) => void) => { draw(-1); draw(1); };

  const hair = isKing ? rgb(0x8c8478) : isQueen ? (red ? rgb(0xc98a2b) : rgb(0x4a2a16)) : red ? rgb(0xa85a22) : rgb(0x2e1c12);

  // Kaftan
  shape(main, () => {
    ctx.moveTo(-175, -10);
    ctx.lineTo(-165, 70);
    ctx.quadraticCurveTo(-140, 128, -40, 142);
    ctx.lineTo(40, 142);
    ctx.quadraticCurveTo(140, 128, 165, 70);
    ctx.lineTo(175, -10);
    ctx.closePath();
  });
  both((side) => {
    for (let i = 0; i < 3; i++) {
      const px = side * (92 + i * 24);
      stroke(i === 1 ? GOLD : accent, 9, () => { ctx.moveTo(px, -10); ctx.lineTo(px - side * 14, 104 - i * 14); });
    }
  });
  poly(GOLD, [[-52, -10], [-40, 140], [40, 140], [52, -10]]);
  for (let i = 0; i < 4; i++) {
    const py = 10 + i * 34;
    poly(i % 2 === 0 ? accent : main, [[0, py + 15], [-15, py], [0, py - 15], [15, py]]);
    both((side) => oval(CREAM, side * 31, py + 14, 9, 9, 1.5));
  }

  // Arkadaki saç
  if (isQueen) {
    shape(hair, () => {
      ctx.moveTo(-40, 262);
      ctx.bezierCurveTo(-92, 250, -58, 170, -74, 112);
      ctx.quadraticCurveTo(0, 150, 74, 112);
      ctx.bezierCurveTo(58, 170, 92, 250, 40, 262);
      ctx.closePath();
    });
  } else {
    shape(hair, () => (isKing ? ctx.roundRect(-64, 158, 128, 100, 26) : ctx.roundRect(-62, 150, 124, 112, 34)));
  }

  // Boyun, yaka, yüz
  const skin = rgb(0xf6d5b4);
  poly(skin, [[-18, 128], [-18, 170], [18, 170], [18, 128]]);
  if (isKing) {
    poly(CREAM, [[-70, 124], [-44, 152], [0, 128], [44, 152], [70, 124], [0, 92]]);
    for (const [px, py] of [[-46, 130], [-22, 118], [22, 118], [46, 130], [0, 108]] as const) oval(outline, px, py, 6, 10, 1);
  } else if (isQueen) {
    stroke(GOLD, 8, () => { ctx.moveTo(-34, 142); ctx.quadraticCurveTo(0, 108, 34, 142); });
    oval(accent, 0, 122, 16, 18, 2);
  } else {
    poly(accent, [[-46, 144], [0, 118], [46, 144], [30, 156], [0, 138], [-30, 156]]);
  }
  oval(skin, 0, 206, 88, 112);

  if (isKing) {
    shape(hair, () => {
      ctx.moveTo(-44, 206);
      ctx.bezierCurveTo(-46, 150, -22, 122, 0, 112);
      ctx.bezierCurveTo(22, 122, 46, 150, 44, 206);
      ctx.quadraticCurveTo(26, 184, 0, 192);
      ctx.quadraticCurveTo(-26, 184, -44, 206);
    });
  } else if (isQueen) {
    both((side) => {
      ctx.fillStyle = rgb(0xe88e7d, 0.55);
      ctx.beginPath();
      ctx.ellipse(side * 26, 192, 10, 8, 0, 0, 2 * Math.PI);
      ctx.fill();
    });
  } else {
    stroke(hair, 5, () => { ctx.moveTo(-20, 184); ctx.quadraticCurveTo(-10, 194, 0, 190); ctx.quadraticCurveTo(10, 194, 20, 184); });
  }
  both((side) => {
    oval(rgb(0xffffff), side * 19, 214, 20, 12, 2);
    disc(ctx, side * 19, 214, 5, outline);
    stroke(isQueen ? outline : hair, 4, () => { ctx.moveTo(side * 9, 226); ctx.quadraticCurveTo(side * 21, 234, side * 31, 225); });
  });
  stroke(rgb(0xb07a52), 3, () => { ctx.moveTo(2, 214); ctx.lineTo(7, 196); ctx.lineTo(-3, 195); });
  stroke(rgb(0xb0252b), isQueen ? 6 : 4, () => { ctx.moveTo(-11, 177); ctx.quadraticCurveTo(0, 170, 11, 177); });

  // Başlık
  if (isKing) {
    poly(GOLD, [[-60, 246], [-70, 312], [-36, 280], [0, 322], [36, 280], [70, 312], [60, 246]]);
    poly(accent, [[-60, 244], [-60, 260], [60, 260], [60, 244]]);
    for (const [px, py] of [[-70, 312], [0, 322], [70, 312]] as const) oval(accent, px, py, 15, 15);
    for (const px of [-36, 0, 36]) oval(CREAM, px, 252, 10, 10, 2);
  } else if (isQueen) {
    shape(GOLD, () => {
      ctx.moveTo(-52, 246);
      ctx.lineTo(-56, 280);
      ctx.quadraticCurveTo(-36, 262, -20, 288);
      ctx.quadraticCurveTo(-14, 300, 0, 312);
      ctx.quadraticCurveTo(14, 300, 20, 288);
      ctx.quadraticCurveTo(36, 262, 56, 280);
      ctx.lineTo(52, 246);
      ctx.quadraticCurveTo(0, 262, -52, 246);
    });
    oval(accent, 0, 278, 18, 22);
    both((side) => oval(CREAM, side * 56, 284, 13, 13));
    oval(CREAM, 0, 314, 13, 13);
  } else {
    shape(main, () => {
      ctx.moveTo(-66, 246);
      ctx.bezierCurveTo(-78, 296, -20, 312, 30, 302);
      ctx.bezierCurveTo(72, 294, 82, 266, 68, 246);
      ctx.closePath();
    });
    poly(GOLD, [[-66, 240], [-66, 256], [68, 256], [68, 240]]);
    shape(CREAM, () => {
      ctx.moveTo(44, 254);
      ctx.bezierCurveTo(56, 300, 96, 318, 128, 306);
      ctx.bezierCurveTo(108, 276, 78, 262, 44, 254);
    });
    stroke(outline, 2, () => { ctx.moveTo(46, 256); ctx.quadraticCurveTo(78, 290, 118, 302); });
  }
}

/** Sekiz köşeli Selçuklu yıldızı. */
export function starPath(ctx: Ctx, x: number, y: number, r: number): void {
  const notch = (r * Math.cos(Math.PI / 4)) / Math.cos(Math.PI / 8);
  for (let i = 0; i < 16; i++) {
    const a = (i * Math.PI) / 8, q = i % 2 === 0 ? r : notch;
    ctx.lineTo(x + q * Math.cos(a), y + q * Math.sin(a));
  }
  ctx.closePath();
}

export function cardBack(pattern: Pattern, colorId: string, scale = 1): HTMLCanvasElement {
  const color = find(BACKS, colorId);
  const base = rgb(color.hex), dark = rgb(color.dark), light = (a = 1) => rgb(0xf3d9b0, a);
  return render(W, H, (ctx) => {
    ctx.fillStyle = CREAM;
    ctx.fillRect(0, 0, W, H);
    ctx.save();
    roundRect(ctx, 34, 34, W - 68, H - 68, 26);
    ctx.clip();
    ctx.fillStyle = base;
    ctx.fillRect(0, 0, W, H);
    ctx.translate(W / 2, H / 2);
    if (pattern === "classic") {
      const step = 44;
      ctx.strokeStyle = light(0.75);
      ctx.lineWidth = 3.5;
      ctx.beginPath();
      for (let i = -30; i <= 30; i++) {
        for (const d of [-1, 1]) { ctx.moveTo(i * step - 600, -600 * d); ctx.lineTo(i * step + 600, 600 * d); }
      }
      ctx.stroke();
      for (let row = -22; row <= 22; row++) {
        const even = row % 2 === 0;
        for (let col = -16; col <= 16; col++) disc(ctx, col * step + (even ? step / 2 : 0), (row * step) / 2, even ? 8 : 5, even ? dark : light());
      }
      for (const [r, c] of [[150, light()], [140, base], [130, light()], [125, base]] as const) disc(ctx, 0, 0, r, c);
      for (let i = 0; i < 16; i++) {
        ctx.save();
        ctx.rotate((i * Math.PI) / 8);
        ctx.fillStyle = light(i % 2 === 0 ? 1 : 0.6);
        ctx.beginPath();
        ctx.ellipse(0, 73, 11, 39, 0, 0, 2 * Math.PI);
        ctx.fill();
        ctx.restore();
      }
      for (const [r, c] of [[40, light()], [32, base], [14, light()]] as const) disc(ctx, 0, 0, r, c);
    } else if (pattern === "star") {
      const star = (cx: number, cy: number, r: number) => { ctx.beginPath(); starPath(ctx, cx, cy, r); };
      const step = 112;
      for (let row = -4; row <= 4; row++) {
        for (let col = -3; col <= 3; col++) {
          const cx = col * step, cy = row * step;
          star(cx, cy, step / 2);
          ctx.fillStyle = dark;
          ctx.fill();
          ctx.strokeStyle = light();
          ctx.lineWidth = 5;
          ctx.stroke();
          star(cx, cy, step * 0.29);
          ctx.lineWidth = 3;
          ctx.stroke();
          disc(ctx, cx, cy, 9, light());
          disc(ctx, cx + step / 2, cy + step / 2, 8, light());
        }
      }
    } else if (pattern === "scales") {
      const r = 52;
      for (let row = 18; row > -20; row--) {
        for (let col = -7; col <= 7; col++) {
          const cx = (col + (row % 2 === 0 ? 0 : 0.5)) * r * 2, cy = (row * r) / 2;
          for (const [s, c] of [[1, light()], [0.9, dark], [0.66, light()], [0.57, base], [0.3, light()]] as const) disc(ctx, cx, cy, r * s, c);
        }
      }
    } else {
      ctx.strokeStyle = light(0.55);
      ctx.lineWidth = 3;
      ctx.strokeRect(-W / 2 + 78, -H / 2 + 78, W - 156, H - 156);
      disc(ctx, 0, 0, 168, light());
      disc(ctx, 0, 0, 160, dark);
      for (const [k, px, py] of [[SPADES, 0, 76], [HEARTS, 76, 0], [CLUBS, 0, -76], [DIAMONDS, -76, 0]] as const) suit(ctx, k, px, py, 92, light());
    }
    ctx.restore();
    ctx.strokeStyle = light();
    ctx.lineWidth = 6;
    roundRect(ctx, 50, 50, W - 100, H - 100, 16);
    ctx.stroke();
    ctx.strokeStyle = base;
    ctx.lineWidth = 5;
    roundRect(ctx, 34, 34, W - 68, H - 68, 26);
    ctx.stroke();
  }, scale);
}
