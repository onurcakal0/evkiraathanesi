import AppKit

// Uygulama simgesini CardArt ile çizip .iconset klasörüne yazar. build.sh çalıştırır.

let folder = URL(fileURLWithPath: CommandLine.arguments[1])

func icon(_ size: CGFloat) -> CGImage {
    CardArt.render(width: size, height: size) { ctx in
        ctx.scaleBy(x: size / 1024, y: size / 1024)
        let plate = CGPath(roundedRect: CGRect(x: 100, y: 100, width: 824, height: 824),
                           cornerWidth: 186, cornerHeight: 186, transform: nil)
        ctx.saveGState()
        ctx.addPath(plate)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: [CGColor(srgbRed: 0.04, green: 0.28, blue: 0.15, alpha: 1),
                                           CGColor(srgbRed: 0.12, green: 0.55, blue: 0.31, alpha: 1)] as CFArray,
                                  locations: [0, 1])!
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 100), end: CGPoint(x: 0, y: 924), options: [])
        let cards: [(CGImage, CGFloat, CGFloat, CGSize)] = [
            (CardArt.face(Card(suit: .spades, rank: .jack), .classic), 0.26, -130, CGSize(width: 370, height: 518)),
            (CardArt.face(Card(suit: .hearts, rank: .ace), .classic), 0.02, -10, CGSize(width: 370, height: 518)),
            (TileArt.face(.with(.red, 1)), -0.2, 165, CGSize(width: 300, height: 419)),
        ]
        for (image, angle, x, box) in cards {
            ctx.saveGState()
            ctx.translateBy(x: 512 + x, y: 500)
            ctx.rotate(by: angle)
            let rect = CGRect(x: -box.width / 2, y: -box.height / 2, width: box.width, height: box.height)
            let shape = CGPath(roundedRect: rect, cornerWidth: 28, cornerHeight: 28, transform: nil)
            ctx.setShadow(offset: CGSize(width: 0, height: -10 * size / 1024), blur: 30 * size / 1024,
                          color: CGColor(gray: 0, alpha: 0.6))
            ctx.addPath(shape)
            ctx.setFillColor(.white)
            ctx.fillPath()
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            ctx.addPath(shape)
            ctx.clip()
            ctx.draw(image, in: rect)
            ctx.restoreGState()
        }
        ctx.restoreGState()
    }
}

for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
        let png = NSBitmapImageRep(cgImage: icon(CGFloat(points * scale))).representation(using: .png, properties: [:])!
        try png.write(to: folder.appendingPathComponent(name))
    }
}
