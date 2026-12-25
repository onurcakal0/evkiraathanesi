import AppKit

// Tüm görseller CoreGraphics ile çalışma anında çizilir; projede hiçbir resim dosyası yoktur.

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

enum CardArt {
    static let width: CGFloat = 640
    static let height: CGFloat = 896

    private static let red = rgb(0xC4161C)
    private static let black = rgb(0x15151A)
    private static let gold = rgb(0xE0A92E)
    private static let darkGold = rgb(0x8A5A12)
    private static let blue = rgb(0x1F4E9E)
    private static let cream = rgb(0xFFFDF6)

    static func render(width: CGFloat, height: CGFloat, _ draw: (CGContext) -> Void) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(width), height: Int(height),
                            bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setAllowsAntialiasing(true)
        ctx.interpolationQuality = .high
        draw(ctx)
        return ctx.makeImage()!
    }

    static func drawText(_ text: String, in ctx: CGContext, center: CGPoint, size: CGFloat,
                         color: CGColor, font name: String = "Georgia-Bold", kern: CGFloat = 0) {
        let font = NSFont(name: name, size: size) ?? .boldSystemFont(ofSize: size)
        let string = NSAttributedString(string: text, attributes: [
            .font: font, .kern: kern, .foregroundColor: NSColor(cgColor: color) ?? .black,
        ])
        let line = CTLineCreateWithAttributedString(string)
        let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
        ctx.textPosition = CGPoint(x: center.x - bounds.midX, y: center.y - bounds.midY)
        CTLineDraw(line, ctx)
    }

    // MARK: - Semboller

    /// (0,0) merkezli, yaklaşık 1x1 birimlik sembolün parçaları (y yukarı). Üst üste binen parçalar
    /// ayrı ayrı doldurulur; tek yolda yön farkı kesişimde delik açar.
    static func suitParts(_ suit: Suit) -> [CGPath] {
        let p = CGMutablePath()
        var parts: [CGPath] = [p]
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        func addStem() {
            let p = CGMutablePath()
            p.move(to: pt(-0.18, -0.5))
            p.addCurve(to: pt(-0.06, -0.1), control1: pt(-0.09, -0.44), control2: pt(-0.07, -0.34))
            p.addLine(to: pt(0.06, -0.1))
            p.addCurve(to: pt(0.18, -0.5), control1: pt(0.07, -0.34), control2: pt(0.09, -0.44))
            p.closeSubpath()
            parts.append(p)
        }
        switch suit {
        case .hearts:
            p.move(to: pt(0, -0.5))
            p.addCurve(to: pt(-0.48, 0.2), control1: pt(-0.1, -0.28), control2: pt(-0.48, -0.08))
            p.addCurve(to: pt(0, 0.27), control1: pt(-0.48, 0.56), control2: pt(-0.08, 0.58))
            p.addCurve(to: pt(0.48, 0.2), control1: pt(0.08, 0.58), control2: pt(0.48, 0.56))
            p.addCurve(to: pt(0, -0.5), control1: pt(0.48, -0.08), control2: pt(0.1, -0.28))
            p.closeSubpath()
        case .diamonds:
            p.move(to: pt(0, 0.52))
            p.addQuadCurve(to: pt(-0.39, 0), control: pt(-0.16, 0.22))
            p.addQuadCurve(to: pt(0, -0.52), control: pt(-0.16, -0.22))
            p.addQuadCurve(to: pt(0.39, 0), control: pt(0.16, -0.22))
            p.addQuadCurve(to: pt(0, 0.52), control: pt(0.16, 0.22))
            p.closeSubpath()
        case .spades:
            p.move(to: pt(0, 0.52))
            p.addCurve(to: pt(-0.47, -0.1), control1: pt(-0.1, 0.28), control2: pt(-0.47, 0.14))
            p.addCurve(to: pt(0, -0.24), control1: pt(-0.47, -0.42), control2: pt(-0.12, -0.42))
            p.addCurve(to: pt(0.47, -0.1), control1: pt(0.12, -0.42), control2: pt(0.47, -0.42))
            p.addCurve(to: pt(0, 0.52), control1: pt(0.47, 0.14), control2: pt(0.1, 0.28))
            p.closeSubpath()
            addStem()
        case .clubs:
            let r: CGFloat = 0.235
            for center in [pt(0, 0.27), pt(-0.25, -0.09), pt(0.25, -0.09)] {
                parts.append(CGPath(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r),
                                    transform: nil))
            }
            parts.append(CGPath(ellipseIn: CGRect(x: -0.12, y: -0.1, width: 0.24, height: 0.24), transform: nil))
            addStem()
        }
        return parts
    }

    private static func color(_ suit: Suit, _ style: FaceStyle) -> CGColor {
        if style == .fourColor {
            if suit == .diamonds { return rgb(0x1A5FC4) }
            if suit == .clubs { return rgb(0x14803C) }
        }
        return suit.isRed ? red : black
    }

    static func drawSuit(_ suit: Suit, in ctx: CGContext, center: CGPoint, size: CGFloat,
                                 color: CGColor, flipped: Bool = false) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        if flipped { ctx.rotate(by: .pi) }
        ctx.scaleBy(x: size, y: size)
        ctx.setFillColor(color)
        for part in suitParts(suit) {
            ctx.addPath(part)
            ctx.fillPath()
        }
        ctx.restoreGState()
    }

    // MARK: - Ön yüz

    static func face(_ card: Card, _ style: FaceStyle) -> CGImage {
        let color = color(card.suit, style)
        return render(width: width, height: height) { ctx in
            ctx.setFillColor(cream)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.setStrokeColor(rgb(0xB9B2A2))
            ctx.setLineWidth(5)
            ctx.addPath(CGPath(roundedRect: CGRect(x: 2.5, y: 2.5, width: width - 5, height: height - 5),
                               cornerWidth: 46, cornerHeight: 46, transform: nil))
            ctx.strokePath()

            if style == .large {
                drawLarge(card, color, ctx)
                return
            }
            twice(ctx) { drawIndex(card, color, ctx) }
            switch card.rank {
            case .ace: drawAce(card.suit, color, ctx)
            case .jack, .queen, .king: drawCourt(card, color, ctx)
            default: drawPips(card, color, ctx)
            }
        }
    }

    /// Çizimi bir düz, bir de 180° döndürülmüş yapar.
    private static func twice(_ ctx: CGContext, _ draw: () -> Void) {
        draw()
        ctx.saveGState()
        ctx.translateBy(x: width, y: height)
        ctx.rotate(by: .pi)
        draw()
        ctx.restoreGState()
    }

    /// Uzaktan okunabilen sade yüz: sol üstte dev değer, sağ altta dev sembol.
    private static func drawLarge(_ card: Card, _ color: CGColor, _ ctx: CGContext) {
        let isTen = card.rank == .ten
        drawText(card.rank.label, in: ctx, center: CGPoint(x: isTen ? 232 : 190, y: height - 232),
                 size: isTen ? 400 : 440, color: color, font: "TimesNewRomanPS-BoldMT", kern: isTen ? -40 : 0)
        drawSuit(card.suit, in: ctx, center: CGPoint(x: width - 235, y: 250), size: 380, color: color)
    }

    private static func drawIndex(_ card: Card, _ color: CGColor, _ ctx: CGContext) {
        let isTen = card.rank == .ten
        drawText(card.rank.label, in: ctx, center: CGPoint(x: 74, y: height - 88),
                 size: isTen ? 136 : 156, color: color,
                 font: "TimesNewRomanPS-BoldMT", kern: isTen ? -14 : 0)
        drawSuit(card.suit, in: ctx, center: CGPoint(x: 74, y: height - 200), size: 88, color: color)
    }

    private static func drawPips(_ card: Card, _ color: CGColor, _ ctx: CGContext) {
        let third: CGFloat = 1 / 3
        let corners: [(CGFloat, CGFloat)] = [(0, 0), (2, 0), (0, 1), (2, 1)]
        let quads: [(CGFloat, CGFloat)] = corners + [(0, third), (2, third), (0, 2 * third), (2, 2 * third)]
        let spots: [(CGFloat, CGFloat)]
        switch card.rank {
        case .two: spots = [(1, 0), (1, 1)]
        case .three: spots = [(1, 0), (1, 0.5), (1, 1)]
        case .four: spots = corners
        case .five: spots = corners + [(1, 0.5)]
        case .six: spots = corners + [(0, 0.5), (2, 0.5)]
        case .seven: spots = corners + [(0, 0.5), (2, 0.5), (1, 0.25)]
        case .eight: spots = corners + [(0, 0.5), (2, 0.5), (1, 0.25), (1, 0.75)]
        case .nine: spots = quads + [(1, 0.5)]
        default: spots = quads + [(1, third / 2), (1, 1 - third / 2)]
        }
        for (column, row) in spots {
            let x = width / 2 + (column - 1) * 128
            let y = height - 150 - row * (height - 300)
            drawSuit(card.suit, in: ctx, center: CGPoint(x: x, y: y), size: 134, color: color, flipped: row > 0.5)
        }
    }

    private static func drawAce(_ suit: Suit, _ color: CGColor, _ ctx: CGContext) {
        let center = CGPoint(x: width / 2, y: height / 2)
        ctx.setStrokeColor(gold)
        for (radius, line) in [(205.0, 7.0), (188.0, 2.5)] as [(CGFloat, CGFloat)] {
            ctx.setLineWidth(line)
            ctx.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius,
                                         width: 2 * radius, height: 2 * radius))
        }
        ctx.setFillColor(gold)
        for i in 0..<24 {
            let a = CGFloat(i) * .pi / 12
            let p = CGPoint(x: center.x + cos(a) * 222, y: center.y + sin(a) * 222)
            ctx.fillEllipse(in: CGRect(x: p.x - 5, y: p.y - 5, width: 10, height: 10))
        }
        drawSuit(suit, in: ctx, center: center, size: 270, color: color)
    }

    // MARK: - Resimli kartlar (J, Q, K)

    private static func drawCourt(_ card: Card, _ color: CGColor, _ ctx: CGContext) {
        let frame = CGRect(x: 136, y: 70, width: width - 272, height: height - 140)
        ctx.setFillColor(rgb(0xFBF1D6))
        ctx.fill(frame)

        twice(ctx) {
            ctx.saveGState()
            ctx.clip(to: CGRect(x: frame.minX, y: height / 2, width: frame.width, height: frame.height / 2))
            ctx.translateBy(x: width / 2, y: height / 2)
            ctx.scaleBy(x: 1.08, y: 1.08)
            drawBust(card, ctx)
            ctx.restoreGState()
            drawSuit(card.suit, in: ctx, center: CGPoint(x: frame.minX + 50, y: frame.maxY - 56), size: 74,
                     color: color)
        }

        ctx.setFillColor(gold)
        ctx.fill(CGRect(x: frame.minX, y: height / 2 - 7, width: frame.width, height: 14))
        ctx.setStrokeColor(darkGold)
        ctx.setLineWidth(2)
        ctx.stroke(CGRect(x: frame.minX, y: height / 2 - 7, width: frame.width, height: 14))
        ctx.setStrokeColor(blue)
        ctx.setLineWidth(5)
        ctx.stroke(frame)
        ctx.setStrokeColor(gold)
        ctx.setLineWidth(3)
        ctx.stroke(frame.insetBy(dx: 8, dy: 8))
    }

    /// Orijin kartın ortasıdır; figür y=0...330 arasına çizilir.
    private static func drawBust(_ card: Card, _ ctx: CGContext) {
        let main = card.suit.isRed ? red : blue
        let accent = card.suit.isRed ? blue : red
        let outline = rgb(0x2A1B10)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)

        func shape(_ fill: CGColor, line: CGFloat = 3, _ build: (CGMutablePath) -> Void) {
            let p = CGMutablePath()
            build(p)
            ctx.addPath(p)
            ctx.setFillColor(fill)
            ctx.setStrokeColor(outline)
            ctx.setLineWidth(line)
            ctx.drawPath(using: .fillStroke)
        }
        func poly(_ fill: CGColor, _ points: [(CGFloat, CGFloat)]) {
            shape(fill) { p in
                p.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                p.closeSubpath()
            }
        }
        func oval(_ fill: CGColor, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, line: CGFloat = 3) {
            shape(fill, line: line) {
                $0.addEllipse(in: CGRect(x: x - w / 2, y: y - h / 2, width: w, height: h))
            }
        }
        func stroke(_ color: CGColor, _ width: CGFloat, _ build: (CGMutablePath) -> Void) {
            let p = CGMutablePath()
            build(p)
            ctx.addPath(p)
            ctx.setStrokeColor(color)
            ctx.setLineWidth(width)
            ctx.strokePath()
        }

        let hair: CGColor
        switch card.rank {
        case .king: hair = rgb(0x8C8478)
        case .queen: hair = card.suit.isRed ? rgb(0xC98A2B) : rgb(0x4A2A16)
        default: hair = card.suit.isRed ? rgb(0xA85A22) : rgb(0x2E1C12)
        }

        // Kaftan
        shape(main) { p in
            p.move(to: CGPoint(x: -175, y: -10))
            p.addLine(to: CGPoint(x: -165, y: 70))
            p.addQuadCurve(to: CGPoint(x: -40, y: 142), control: CGPoint(x: -140, y: 128))
            p.addLine(to: CGPoint(x: 40, y: 142))
            p.addQuadCurve(to: CGPoint(x: 165, y: 70), control: CGPoint(x: 140, y: 128))
            p.addLine(to: CGPoint(x: 175, y: -10))
            p.closeSubpath()
        }
        // Kol şeritleri
        for side in [-1.0, 1.0] as [CGFloat] {
            for i in 0..<3 {
                let x = side * (92 + CGFloat(i) * 24)
                stroke(i == 1 ? gold : accent, 9) {
                    $0.move(to: CGPoint(x: x, y: -10))
                    $0.addLine(to: CGPoint(x: x - side * 14, y: 104 - CGFloat(i) * 14))
                }
            }
        }
        // Göğüs paneli
        poly(gold, [(-52, -10), (-40, 140), (40, 140), (52, -10)])
        for i in 0..<4 {
            let y = 10 + CGFloat(i) * 34
            poly(i % 2 == 0 ? accent : main, [(0, y + 15), (-15, y), (0, y - 15), (15, y)])
            for x in [-31.0, 31.0] as [CGFloat] { oval(cream, x, y + 14, 9, 9, line: 1.5) }
        }

        // Arkadaki saç
        switch card.rank {
        case .queen:
            shape(hair) { p in
                p.move(to: CGPoint(x: -40, y: 262))
                p.addCurve(to: CGPoint(x: -74, y: 112), control1: CGPoint(x: -92, y: 250), control2: CGPoint(x: -58, y: 170))
                p.addQuadCurve(to: CGPoint(x: 74, y: 112), control: CGPoint(x: 0, y: 150))
                p.addCurve(to: CGPoint(x: 40, y: 262), control1: CGPoint(x: 58, y: 170), control2: CGPoint(x: 92, y: 250))
                p.closeSubpath()
            }
        case .jack:
            shape(hair) {
                $0.addRoundedRect(in: CGRect(x: -62, y: 150, width: 124, height: 112), cornerWidth: 34, cornerHeight: 34)
            }
        default:
            shape(hair) {
                $0.addRoundedRect(in: CGRect(x: -64, y: 158, width: 128, height: 100), cornerWidth: 26, cornerHeight: 26)
            }
        }

        // Boyun, yaka, yüz
        let skin = rgb(0xF6D5B4)
        poly(skin, [(-18, 128), (-18, 170), (18, 170), (18, 128)])
        if card.rank == .king {
            poly(cream, [(-70, 124), (-44, 152), (0, 128), (44, 152), (70, 124), (0, 92)])
            for (x, y) in [(-46, 130), (-22, 118), (22, 118), (46, 130), (0, 108)] as [(CGFloat, CGFloat)] {
                oval(outline, x, y, 6, 10, line: 1)
            }
        } else if card.rank == .queen {
            stroke(gold, 8) {
                $0.move(to: CGPoint(x: -34, y: 142))
                $0.addQuadCurve(to: CGPoint(x: 34, y: 142), control: CGPoint(x: 0, y: 108))
            }
            oval(accent, 0, 122, 16, 18, line: 2)
        } else {
            poly(accent, [(-46, 144), (0, 118), (46, 144), (30, 156), (0, 138), (-30, 156)])
        }
        oval(skin, 0, 206, 88, 112)

        // Sakal ve bıyık
        if card.rank == .king {
            shape(hair) { p in
                p.move(to: CGPoint(x: -44, y: 206))
                p.addCurve(to: CGPoint(x: 0, y: 112), control1: CGPoint(x: -46, y: 150), control2: CGPoint(x: -22, y: 122))
                p.addCurve(to: CGPoint(x: 44, y: 206), control1: CGPoint(x: 22, y: 122), control2: CGPoint(x: 46, y: 150))
                p.addQuadCurve(to: CGPoint(x: 0, y: 192), control: CGPoint(x: 26, y: 184))
                p.addQuadCurve(to: CGPoint(x: -44, y: 206), control: CGPoint(x: -26, y: 184))
                p.closeSubpath()
            }
        } else if card.rank == .jack {
            stroke(hair, 5) {
                $0.move(to: CGPoint(x: -20, y: 184))
                $0.addQuadCurve(to: CGPoint(x: 0, y: 190), control: CGPoint(x: -10, y: 194))
                $0.addQuadCurve(to: CGPoint(x: 20, y: 184), control: CGPoint(x: 10, y: 194))
            }
        } else {
            for x in [-26.0, 26.0] as [CGFloat] {
                ctx.setFillColor(rgb(0xE88E7D, 0.55))
                ctx.fillEllipse(in: CGRect(x: x - 10, y: 184, width: 20, height: 16))
            }
        }
        // Gözler, kaşlar, burun, ağız
        for side in [-1.0, 1.0] as [CGFloat] {
            oval(rgb(0xFFFFFF), side * 19, 214, 20, 12, line: 2)
            ctx.setFillColor(outline)
            ctx.fillEllipse(in: CGRect(x: side * 19 - 5, y: 209, width: 10, height: 10))
            stroke(card.rank == .queen ? outline : hair, 4) {
                $0.move(to: CGPoint(x: side * 9, y: 226))
                $0.addQuadCurve(to: CGPoint(x: side * 31, y: 225), control: CGPoint(x: side * 21, y: 234))
            }
        }
        stroke(rgb(0xB07A52), 3) {
            $0.move(to: CGPoint(x: 2, y: 214))
            $0.addLine(to: CGPoint(x: 7, y: 196))
            $0.addLine(to: CGPoint(x: -3, y: 195))
        }
        stroke(rgb(0xB0252B), card.rank == .queen ? 6 : 4) {
            $0.move(to: CGPoint(x: -11, y: 177))
            $0.addQuadCurve(to: CGPoint(x: 11, y: 177), control: CGPoint(x: 0, y: 170))
        }

        // Başlık
        switch card.rank {
        case .king:
            poly(gold, [(-60, 246), (-70, 312), (-36, 280), (0, 322), (36, 280), (70, 312), (60, 246)])
            poly(accent, [(-60, 244), (-60, 260), (60, 260), (60, 244)])
            for (x, y) in [(-70, 312), (0, 322), (70, 312)] as [(CGFloat, CGFloat)] { oval(accent, x, y, 15, 15) }
            for x in [-36.0, 0, 36] as [CGFloat] { oval(cream, x, 252, 10, 10, line: 2) }
        case .queen:
            shape(gold) { p in
                p.move(to: CGPoint(x: -52, y: 246))
                p.addLine(to: CGPoint(x: -56, y: 280))
                p.addQuadCurve(to: CGPoint(x: -20, y: 288), control: CGPoint(x: -36, y: 262))
                p.addQuadCurve(to: CGPoint(x: 0, y: 312), control: CGPoint(x: -14, y: 300))
                p.addQuadCurve(to: CGPoint(x: 20, y: 288), control: CGPoint(x: 14, y: 300))
                p.addQuadCurve(to: CGPoint(x: 56, y: 280), control: CGPoint(x: 36, y: 262))
                p.addLine(to: CGPoint(x: 52, y: 246))
                p.addQuadCurve(to: CGPoint(x: -52, y: 246), control: CGPoint(x: 0, y: 262))
                p.closeSubpath()
            }
            oval(accent, 0, 278, 18, 22)
            for x in [-56.0, 56.0] as [CGFloat] { oval(cream, x, 284, 13, 13) }
            oval(cream, 0, 314, 13, 13)
        default:
            shape(main) { p in
                p.move(to: CGPoint(x: -66, y: 246))
                p.addCurve(to: CGPoint(x: 30, y: 302), control1: CGPoint(x: -78, y: 296), control2: CGPoint(x: -20, y: 312))
                p.addCurve(to: CGPoint(x: 68, y: 246), control1: CGPoint(x: 72, y: 294), control2: CGPoint(x: 82, y: 266))
                p.closeSubpath()
            }
            poly(gold, [(-66, 240), (-66, 256), (68, 256), (68, 240)])
            shape(cream) { p in   // tüy
                p.move(to: CGPoint(x: 44, y: 254))
                p.addCurve(to: CGPoint(x: 128, y: 306), control1: CGPoint(x: 56, y: 300), control2: CGPoint(x: 96, y: 318))
                p.addCurve(to: CGPoint(x: 44, y: 254), control1: CGPoint(x: 108, y: 276), control2: CGPoint(x: 78, y: 262))
                p.closeSubpath()
            }
            stroke(outline, 2) {
                $0.move(to: CGPoint(x: 46, y: 256))
                $0.addQuadCurve(to: CGPoint(x: 118, y: 302), control: CGPoint(x: 78, y: 290))
            }
        }
    }

    // MARK: - Arka yüz

    static func back(_ pattern: BackPattern, _ color: BackColor) -> CGImage {
        let base = rgb(color.base), dark = rgb(color.dark), light = rgb(0xF3D9B0)
        return render(width: width, height: height) { ctx in
            ctx.setFillColor(cream)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))

            let inner = CGRect(x: 34, y: 34, width: width - 68, height: height - 68)
            ctx.saveGState()
            ctx.addPath(CGPath(roundedRect: inner, cornerWidth: 26, cornerHeight: 26, transform: nil))
            ctx.clip()
            ctx.setFillColor(base)
            ctx.fill(inner)
            // Desenler (0,0) merkezli çizilir.
            ctx.translateBy(x: width / 2, y: height / 2)
            switch pattern {
            case .classic: drawLattice(ctx, base, dark, light)
            case .star: drawStars(ctx, dark, light)
            case .scales: drawScales(ctx, base, dark, light)
            case .plain: drawEmblem(ctx, dark, light)
            }
            ctx.restoreGState()

            ctx.setStrokeColor(light)
            ctx.setLineWidth(6)
            ctx.addPath(CGPath(roundedRect: inner.insetBy(dx: 16, dy: 16), cornerWidth: 16, cornerHeight: 16, transform: nil))
            ctx.strokePath()
            ctx.setStrokeColor(base)
            ctx.setLineWidth(5)
            ctx.addPath(CGPath(roundedRect: inner, cornerWidth: 26, cornerHeight: 26, transform: nil))
            ctx.strokePath()
        }
    }

    private static func disc(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: 2 * radius, height: 2 * radius))
    }

    /// Baklava deseni ve orta madalyon.
    private static func drawLattice(_ ctx: CGContext, _ base: CGColor, _ dark: CGColor, _ light: CGColor) {
        let step: CGFloat = 44
        ctx.setStrokeColor(light.copy(alpha: 0.75)!)
        ctx.setLineWidth(3.5)
        for i in -30...30 {
            let offset = CGFloat(i) * step
            for direction in [-1.0, 1.0] as [CGFloat] {
                ctx.move(to: CGPoint(x: offset - 600, y: -600 * direction))
                ctx.addLine(to: CGPoint(x: offset + 600, y: 600 * direction))
            }
        }
        ctx.strokePath()
        for row in -22...22 {
            for column in -16...16 {
                let isEven = row % 2 == 0
                disc(ctx, CGFloat(column) * step + (isEven ? step / 2 : 0), CGFloat(row) * step / 2,
                     isEven ? 8 : 5, isEven ? dark : light)
            }
        }
        for (radius, color) in [(150, light), (140, base), (130, light), (125, base)] as [(CGFloat, CGColor)] {
            disc(ctx, 0, 0, radius, color)
        }
        for i in 0..<16 {
            ctx.saveGState()
            ctx.rotate(by: CGFloat(i) * .pi / 8)
            ctx.setFillColor(i % 2 == 0 ? light : light.copy(alpha: 0.6)!)
            ctx.fillEllipse(in: CGRect(x: -11, y: 34, width: 22, height: 78))
            ctx.restoreGState()
        }
        disc(ctx, 0, 0, 40, light)
        disc(ctx, 0, 0, 32, base)
        disc(ctx, 0, 0, 14, light)
    }

    /// Sekiz köşeli Selçuklu yıldızı.
    static func starPath(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> CGPath {
        let p = CGMutablePath()
        let notch = radius * cos(.pi / 4) / cos(.pi / 8)
        p.addLines(between: (0..<16).map { i in
            let a = CGFloat(i) * .pi / 8, r = i % 2 == 0 ? radius : notch
            return CGPoint(x: x + r * cos(a), y: y + r * sin(a))
        })
        p.closeSubpath()
        return p
    }

    private static func drawStars(_ ctx: CGContext, _ dark: CGColor, _ light: CGColor) {
        let step: CGFloat = 112
        ctx.setLineJoin(.miter)
        for row in -4...4 {
            for column in -3...3 {
                let x = CGFloat(column) * step, y = CGFloat(row) * step
                ctx.addPath(starPath(x, y, step / 2))
                ctx.setFillColor(dark)
                ctx.setStrokeColor(light)
                ctx.setLineWidth(5)
                ctx.drawPath(using: .fillStroke)
                ctx.addPath(starPath(x, y, step * 0.29))
                ctx.setLineWidth(3)
                ctx.strokePath()
                disc(ctx, x, y, 9, light)
                disc(ctx, x + step / 2, y + step / 2, 8, light)
            }
        }
    }

    /// Üst üste binen yaylardan dalga deseni; yukarıdan aşağı çizilir ki alt sıra üsttekini örtsün.
    private static func drawScales(_ ctx: CGContext, _ base: CGColor, _ dark: CGColor, _ light: CGColor) {
        let radius: CGFloat = 52
        for row in stride(from: 18, through: -20, by: -1) {
            for column in -7...7 {
                let x = (CGFloat(column) + (row % 2 == 0 ? 0 : 0.5)) * radius * 2
                let y = CGFloat(row) * radius / 2
                for (scale, color) in [(1, light), (0.9, dark), (0.66, light), (0.57, base), (0.3, light)] as [(CGFloat, CGColor)] {
                    disc(ctx, x, y, radius * scale, color)
                }
            }
        }
    }

    /// Düz zemin, ortada dört sembol.
    private static func drawEmblem(_ ctx: CGContext, _ dark: CGColor, _ light: CGColor) {
        ctx.setStrokeColor(light.copy(alpha: 0.55)!)
        ctx.setLineWidth(3)
        ctx.stroke(CGRect(x: -width / 2 + 78, y: -height / 2 + 78, width: width - 156, height: height - 156))
        disc(ctx, 0, 0, 168, light)
        disc(ctx, 0, 0, 160, dark)
        let spots: [(Suit, CGFloat, CGFloat)] = [(.spades, 0, 76), (.hearts, 76, 0), (.clubs, 0, -76), (.diamonds, -76, 0)]
        for (suit, x, y) in spots {
            drawSuit(suit, in: ctx, center: CGPoint(x: x, y: y), size: 92, color: light)
        }
    }
}

// MARK: - Masa dokuları

enum TableArt {
    /// Piksel gürültüsünden çuha dokusu ve ince altın süs çizgisi.
    static func felt(_ color: FeltColor) -> CGImage {
        let width = 2560, height = 1840
        let channels = [16, 8, 0].map { Float((color.hex >> $0) & 0xFF) }
        return CardArt.render(width: CGFloat(width), height: CGFloat(height)) { ctx in
            let bytes = ctx.data!.bindMemory(to: UInt8.self, capacity: ctx.bytesPerRow * height)
            var seed: UInt32 = 0x9E3779B9
            func random() -> Float {
                seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
                return Float(seed & 0xFFFF) / 65535
            }
            for y in 0..<height {
                // Yatay lifler: gürültü satır boyunca yumuşatılır.
                var fiber: Float = 0.5
                for x in 0..<width {
                    fiber = fiber * 0.6 + random() * 0.4
                    let shade = 0.70 + 0.26 * fiber + 0.14 * (random() - 0.5)
                    let i = y * ctx.bytesPerRow + x * 4
                    bytes[i] = UInt8(max(0, min(255, channels[0] * shade)))
                    bytes[i + 1] = UInt8(max(0, min(255, channels[1] * shade)))
                    bytes[i + 2] = UInt8(max(0, min(255, channels[2] * shade)))
                    bytes[i + 3] = 255
                }
            }
            let bounds = CGRect(x: 0, y: 0, width: width, height: height)
            for (inset, line) in [(0.055, 5.0), (0.065, 2.0)] as [(CGFloat, CGFloat)] {
                let rect = bounds.insetBy(dx: CGFloat(width) * inset, dy: CGFloat(width) * inset)
                ctx.setStrokeColor(rgb(0xE3C36A, 0.45))
                ctx.setLineWidth(line)
                ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 90, cornerHeight: 90, transform: nil))
                ctx.strokePath()
            }
        }
    }

    /// Damarları x ekseni boyunca uzanan, yatayda dikişsiz ahşap dokusu.
    static func wood(_ kind: WoodKind) -> CGImage {
        let w: CGFloat = 1024, h: CGFloat = 256
        return CardArt.render(width: w, height: h) { ctx in
            ctx.setFillColor(rgb(kind.base))
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<420 {
                let y = CGFloat.random(in: -10...(h + 10), using: &rng)
                let amplitude = CGFloat.random(in: 1...7, using: &rng)
                let phase = CGFloat.random(in: 0...(2 * .pi), using: &rng)
                let waves = CGFloat(Int.random(in: 1...3, using: &rng))
                let dark = Bool.random(using: &rng)
                ctx.setStrokeColor(dark ? rgb(kind.darkGrain, .random(in: 0.08...0.35, using: &rng))
                                        : rgb(kind.lightGrain, .random(in: 0.06...0.28, using: &rng)))
                ctx.setLineWidth(.random(in: 0.6...3.2, using: &rng))
                for x in stride(from: 0, through: w, by: 16) {
                    let p = CGPoint(x: x, y: y + amplitude * sin(x / w * 2 * .pi * waves + phase))
                    if x == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
                }
                ctx.strokePath()
            }
        }
    }

    static func nameplate(_ name: String) -> CGImage {
        CardArt.render(width: 640, height: 150) { ctx in
            let rect = CGRect(x: 4, y: 4, width: 632, height: 142)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 30, cornerHeight: 30, transform: nil))
            ctx.clip()
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0xB98A34), rgb(0xF0D48A), rgb(0xB98A34)] as CFArray,
                                      locations: [0, 0.55, 1])!
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 150), options: [])
            ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 10, dy: 10), cornerWidth: 22, cornerHeight: 22, transform: nil))
            ctx.setStrokeColor(rgb(0x5C3D0C))
            ctx.setLineWidth(4)
            ctx.strokePath()
            CardArt.drawText(name, in: ctx, center: CGPoint(x: 320, y: 75), size: 78, color: rgb(0x3A2405))
        }
    }

    /// Işık yansımaları için tavan aydınlığı; alt taraf koyu.
    static func environment() -> CGImage {
        CardArt.render(width: 512, height: 256) { ctx in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0x3A3028), rgb(0x8C8176), rgb(0xFFF4E2)] as CFArray,
                                      locations: [0, 0.5, 1])!
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
        }
    }

    /// Toz ve buhar parçacıkları için yumuşak nokta.
    static func softDot() -> CGImage {
        CardArt.render(width: 64, height: 64) { ctx in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0xFFFFFF), rgb(0xFFFFFF, 0.45), rgb(0xFFFFFF, 0)] as CFArray, locations: [0, 0.45, 1])!
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    static func room() -> CGImage {
        CardArt.render(width: 1024, height: 640) { ctx in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0x4A2E22), rgb(0x1C110D), rgb(0x0B0706)] as CFArray,
                                      locations: [0, 0.6, 1])!
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 512, y: 420), startRadius: 0,
                                   endCenter: CGPoint(x: 512, y: 420), endRadius: 720,
                                   options: [.drawsAfterEndLocation])
        }
    }
}
