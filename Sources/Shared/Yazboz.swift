import AppKit
import SceneKit
import SwiftUI

/// Masadaki skor kâğıdının içeriği.
struct Yazboz: Equatable {
    var columns: [String]
    /// Biten ellerin sayıları.
    var rows: [[Int]] = []
    /// Oynanan elde o ana kadar yazılanlar (101'de işlek cezaları, piştide pişti puanları).
    var live: [Int]?
    var totals: [Int]
    /// Oyun bitince yuvarlak içine alınan sütunlar.
    var winners: Set<Int> = []
}

/// Çizgili deftere tükenmez kalemle yazılmış skor kâğıdı.
enum YazbozArt {
    static let width: CGFloat = 900
    static let height: CGFloat = 1120

    private static let pen = rgb(0x1B3C8C)
    private static let redPen = rgb(0xC0252B)

    /// `isBold` masadaki küçük kâğıt içindir: uzaktan okunsun diye daha iri ve kalın yazılır.
    static func paper(_ sheet: Yazboz, isBold: Bool = false) -> CGImage {
        func write(_ text: String, _ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: CGColor) {
            for offset in isBold ? [-3, 0, 3] : [0] as [CGFloat] {
                CardArt.drawText(text, in: ctx, center: CGPoint(x: x + offset, y: y), size: isBold ? size * 1.18 : size, color: color,
                                 font: "BradleyHandITCTT-Bold")
            }
        }
        return draw(sheet, write)
    }

    private static func draw(_ sheet: Yazboz,
                             _ write: @escaping (String, CGContext, CGFloat, CGFloat, CGFloat, CGColor) -> Void) -> CGImage {
        CardArt.render(width: width, height: height) { ctx in
            ctx.setFillColor(rgb(0xFBF6E6))
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            ctx.setLineWidth(2)
            ctx.setStrokeColor(rgb(0x8FB4DC, 0.7))
            for y in stride(from: 40, to: height - 120, by: 66) {
                ctx.move(to: CGPoint(x: 0, y: y))
                ctx.addLine(to: CGPoint(x: width, y: y))
            }
            ctx.strokePath()
            ctx.setStrokeColor(rgb(0xD96A6A, 0.75))
            ctx.move(to: CGPoint(x: 118, y: 0))
            ctx.addLine(to: CGPoint(x: 118, y: height))
            ctx.strokePath()
            for i in 0..<15 {   // spiral delikleri
                ctx.setFillColor(rgb(0x3A2A1C, 0.55))
                ctx.fillEllipse(in: CGRect(x: 30 + CGFloat(i) * 59, y: height - 34, width: 18, height: 18))
            }

            write("Yaz-Boz", ctx, width / 2 + 40, height - 78, 58, redPen)
            let left: CGFloat = 130, column = (width - left - 20) / CGFloat(sheet.columns.count)
            func x(_ i: Int) -> CGFloat { left + (CGFloat(i) + 0.5) * column }
            func line(_ y: CGFloat, _ from: CGFloat, _ to: CGFloat, _ color: CGColor, _ width: CGFloat) {
                ctx.setStrokeColor(color)
                ctx.setLineWidth(width)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: from, y: y + 2))
                ctx.addCurve(to: CGPoint(x: to, y: y - 1), control1: CGPoint(x: from + 120, y: y - 3), control2: CGPoint(x: to - 140, y: y + 4))
                ctx.strokePath()
            }

            let header = height - 160
            for (i, name) in sheet.columns.enumerated() { write(name, ctx, x(i), header, 56, pen) }
            line(header - 42, 26, width - 26, pen, 5)
            ctx.setStrokeColor(pen)
            ctx.setLineWidth(4)
            for i in 1..<sheet.columns.count {
                let px = left + CGFloat(i) * column
                ctx.move(to: CGPoint(x: px + 3, y: header + 34))
                ctx.addLine(to: CGPoint(x: px - 3, y: 128))
            }
            ctx.strokePath()

            // Uzun oyunda satırlar sıklaşır, çok uzarsa son eller gösterilir.
            let shown = sheet.rows.enumerated().suffix(17)
            let pitch = min(62, 720 / CGFloat(shown.count + 1)), ink = pitch / 62
            var y = header - 40 - 42 * ink
            func row(_ label: String, _ values: [Int], _ color: CGColor) {
                write(label, ctx, 66, y, 40 * ink, redPen)
                for (i, value) in values.enumerated() { write("\(value)", ctx, x(i), y, 54 * ink, value < 0 ? rgb(0x15803D) : color) }
                y -= pitch
            }
            for (i, values) in shown { row("\(i + 1).", values, pen) }
            if let live = sheet.live, live.contains(where: { $0 != 0 }) {
                write("şimdi", ctx, 62, y, 32 * ink, redPen)
                for (i, value) in live.enumerated() where value != 0 { write("+\(value)", ctx, x(i), y, 50 * ink, redPen) }
            }

            line(122, 26, width - 26, pen, 6)
            line(112, 40, width - 40, pen, 4)
            write("=", ctx, 66, 66, 62, redPen)
            for (i, value) in sheet.totals.enumerated() {
                write("\(value)", ctx, x(i), 64, 66, pen)
                if sheet.winners.contains(i) {
                    ctx.setStrokeColor(redPen)
                    ctx.setLineWidth(6)
                    ctx.strokeEllipse(in: CGRect(x: x(i) - min(100, column / 2 - 6), y: 18, width: min(200, column - 12), height: 92))
                }
            }
        }
    }
}

/// Masada duran kâğıt ve yanındaki kalem.
@MainActor
final class YazbozProp {
    static let size = SIMD2<Float>(1.45, 1.45 * Float(YazbozArt.height / YazbozArt.width))
    let node = SCNNode()
    let paper: SCNNode
    private let material = SCNMaterial()

    init(at position: simd_float3) {
        material.lightingModel = .physicallyBased
        material.roughness.contents = 0.95
        material.multiply.contents = NSColor(white: 0.88, alpha: 1)
        material.diffuse.mipFilter = .linear
        material.diffuse.maxAnisotropy = 16
        let plane = SCNPlane(width: CGFloat(Self.size.x), height: CGFloat(Self.size.y))
        plane.materials = [material]
        paper = SCNNode(geometry: plane)
        paper.simdPosition = [0, 0.012, 0]
        paper.simdOrientation = simd_quatf(angle: 0.10, axis: [0, 1, 0]) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        node.addChildNode(paper)
        let pencil = Props.pencil()
        pencil.simdPosition = [0.92, 0, 0.1]
        pencil.simdOrientation = simd_quatf(angle: 1.35, axis: [0, 1, 0])
        node.addChildNode(pencil)
        node.simdPosition = position
    }

    func show(_ sheet: Yazboz) { material.diffuse.contents = YazbozArt.paper(sheet, isBold: true) }
}

/// Kâğıt eline alınmış gibi büyür. El bitince yanında kimin ne yazdığı da görünür.
struct YazbozOverlay<Report: View>: View {
    let sheet: Yazboz
    let close: () -> Void
    @ViewBuilder let report: () -> Report

    var body: some View {
        ZStack {
            Color.black.opacity(0.5).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            HStack(spacing: 26) {
                Image(decorative: YazbozArt.paper(sheet), scale: 1)
                    .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .frame(maxHeight: 560)
                    .clipShape(RoundedRectangle(cornerRadius: 4))
                    .rotationEffect(.degrees(-1.6))
                    .shadow(color: .black.opacity(0.6), radius: 22, y: 12)
                    .accessibilityElement()
                    .accessibilityLabel("Yazboz. " + zip(sheet.columns, sheet.totals).map { "\($0): \($1)" }.joined(separator: ", "))
                    .onTapGesture(perform: close)
                report()
            }
            .padding(30)
        }
    }
}

/// Yazbozun yanındaki el özeti: her oyuncu için sayı ve nedeni.
struct HandReport: View {
    struct Entry {
        let name: String
        let value: String
        let detail: String
        let isGood: Bool
    }

    let title: String
    let entries: [Entry]
    /// Oyunu kazanınca keseye giren markalar.
    var reward: Reward?
    var openKantin: () -> Void = {}
    let button: String
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.system(size: 26, weight: .bold, design: .serif)).foregroundStyle(gold)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(entries.indices, id: \.self) { i in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(entries[i].name).font(.system(size: 17, weight: .bold, design: .serif))
                        Spacer()
                        Text(entries[i].value)
                            .font(.system(size: 17, weight: .bold)).monospacedDigit()
                            .foregroundStyle(entries[i].isGood ? Color(red: 0.55, green: 1, blue: 0.6) : .white)
                    }
                    Text(entries[i].detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let reward { prize(reward) }
            HStack(spacing: 10) {
                if reward != nil {
                    Button("Kantine Uğra", action: openKantin).buttonStyle(GoldButtonStyle(filled: false))
                }
                Button(button, action: action).buttonStyle(GoldButtonStyle()).keyboardShortcut(.defaultAction)
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: 330)
        .background(RoundedRectangle(cornerRadius: 20).fill(Color(red: 0.09, green: 0.06, blue: 0.04).opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(gold.opacity(0.55), lineWidth: 1.5))
    }

    private func prize(_ reward: Reward) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                MarkaIcon(size: 26)
                Text("Keseye \(reward.total) marka").font(.system(size: 18, weight: .bold, design: .serif)).foregroundStyle(gold)
            }
            if reward.parts.count > 1 {
                Text(reward.parts.map { "\($0.title) +\($0.amount)" }.joined(separator: " · "))
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(gold.opacity(0.12)))
    }
}
