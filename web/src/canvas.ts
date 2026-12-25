/** Çizim yardımcıları. Koordinatlar Mac sürümündeki gibi sol alttan başlar, y yukarı artar. */
export type Ctx = CanvasRenderingContext2D;
export const SERIF = '"Tinos", "Times New Roman", serif';
export const DISPLAY = '"Playfair Display", Georgia, serif';
export const HANDWRITING = '"Caveat", "Bradley Hand", cursive';

export const rgb = (hex: number, alpha = 1) =>
  `rgba(${(hex >> 16) & 255},${(hex >> 8) & 255},${hex & 255},${alpha})`;

/** `scale` dokunun gerçek piksel boyutunu küçültür; çizim koordinatları değişmez. */
export function render(width: number, height: number, draw: (ctx: Ctx) => void, scale = 1): HTMLCanvasElement {
  const canvas = document.createElement("canvas");
  canvas.width = Math.round(width * scale);
  canvas.height = Math.round(height * scale);
  const ctx = canvas.getContext("2d")!;
  ctx.setTransform(scale, 0, 0, -scale, 0, height * scale);
  draw(ctx);
  return canvas;
}

export function text(ctx: Ctx, value: string, x: number, y: number, size: number, color: string, font = SERIF, weight = 700): void {
  ctx.save();
  ctx.translate(x, y);
  ctx.scale(1, -1);
  ctx.font = `${weight} ${size}px ${font}`;
  ctx.fillStyle = color;
  const m = ctx.measureText(value);
  ctx.fillText(value, (m.actualBoundingBoxLeft - m.actualBoundingBoxRight) / 2, (m.actualBoundingBoxAscent - m.actualBoundingBoxDescent) / 2);
  ctx.restore();
}

export function disc(ctx: Ctx, x: number, y: number, r: number, color: string): void {
  ctx.fillStyle = color;
  ctx.beginPath();
  ctx.arc(x, y, r, 0, 2 * Math.PI);
  ctx.fill();
}

export function roundRect(ctx: Ctx, x: number, y: number, w: number, h: number, r: number): void {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, r);
}
