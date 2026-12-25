import AppKit

/// Okey taşlarının ön yüzleri; CoreGraphics ile çizilir.
enum TileArt {
    static let width: CGFloat = 384
    static let height: CGFloat = 536

    static func color(_ color: TileColor) -> CGColor {
        switch color {
        case .red: return rgb(0xC9181E)
        case .black: return rgb(0x1A1A1F)
        case .blue: return rgb(0x1650B8)
        case .yellow: return rgb(0xDD8A00)
        }
    }

    static func face(_ tile: Tile) -> CGImage {
        CardArt.render(width: width, height: height) { ctx in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0xEFE3C6), rgb(0xFBF4E1), rgb(0xF4EAD0)] as CFArray,
                                      locations: [0, 0.6, 1])!
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [])
            if let printed = tile.printed { drawNumber(printed, ctx) } else { drawFakeOkey(ctx) }
        }
    }

    /// Oyulup boyanmış görünüm: altta açık, üstte koyu kenar, ortada asıl renk.
    private static func engrave(_ ctx: CGContext, _ color: CGColor, _ draw: (CGColor) -> Void) {
        for (offset, shade) in [(CGFloat(-4), rgb(0xFFFFFF, 0.95)), (4, rgb(0x5B4A2C, 0.55)), (0, color)] {
            ctx.saveGState()
            ctx.translateBy(x: 0, y: offset)
            draw(shade)
            ctx.restoreGState()
        }
    }

    private static func disc(_ ctx: CGContext, _ center: CGPoint, _ radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private static func drawNumber(_ face: TileFace, _ ctx: CGContext) {
        let ink = color(face.color)
        let isWide = face.number >= 10
        engrave(ctx, ink) { shade in
            CardArt.drawText(String(face.number), in: ctx, center: CGPoint(x: width / 2, y: 338), size: isWide ? 272 : 312,
                             color: shade, font: "Arial-BoldMT", kern: isWide ? -16 : 0)
        }
        // Alttaki yuvarlak oyuk ve içindeki küçük kalp.
        let center = CGPoint(x: width / 2, y: 112)
        disc(ctx, CGPoint(x: center.x, y: center.y - 4), 60, rgb(0xFFFFFF, 0.95))
        disc(ctx, CGPoint(x: center.x, y: center.y + 4), 60, rgb(0x5B4A2C, 0.5))
        disc(ctx, center, 58, ink)
        disc(ctx, center, 46, rgb(0xE7D9B8))
        CardArt.drawSuit(.hearts, in: ctx, center: CGPoint(x: center.x, y: center.y - 3), size: 54, color: ink)
    }

    private static func drawFakeOkey(_ ctx: CGContext) {
        let center = CGPoint(x: width / 2, y: height / 2)
        let green = rgb(0x0E7A45)
        func star(_ radius: CGFloat, _ color: CGColor) {
            ctx.addPath(CardArt.starPath(center.x, center.y, radius))
            ctx.setFillColor(color)
            ctx.fillPath()
        }
        engrave(ctx, green) { star(150, $0) }
        star(112, rgb(0xF4EAD0))
        star(94, rgb(0xC9181E))
        disc(ctx, center, 44, rgb(0xF4EAD0))
        disc(ctx, center, 30, green)
        for y in [70, height - 70] as [CGFloat] {
            for (i, tileColor) in TileColor.allCases.enumerated() {
                disc(ctx, CGPoint(x: width / 2 + (CGFloat(i) - 1.5) * 58, y: y), 17, color(tileColor))
            }
        }
    }

    /// Masadaki yerleri gösteren ince çerçeve.
    static func spot() -> CGImage {
        CardArt.render(width: 240, height: 320) { ctx in
            ctx.addPath(CGPath(roundedRect: CGRect(x: 8, y: 8, width: 224, height: 304), cornerWidth: 34, cornerHeight: 34,
                               transform: nil))
            ctx.setStrokeColor(rgb(0xFFFFFF))
            ctx.setLineWidth(9)
            ctx.strokePath()
        }
    }
}
