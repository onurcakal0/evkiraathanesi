import AppKit
import SceneKit

/// Ana ekran: akşam vakti bir kıraathane köşesi. Masanın solunda Pişti, sağında 101 takımı durur.
@MainActor
final class LobbyScene {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let pistiSet = SCNNode()
    private let okeySet = SCNNode()
    private let feltMaterial = SCNMaterial()
    private let woodMaterial = SCNMaterial()

    init() {
        let appearance = SettingsStore().appearance
        scene.background.contents = NSColor(srgbRed: 0.05, green: 0.03, blue: 0.02, alpha: 1)
        scene.lightingEnvironment.contents = TableArt.environment()
        scene.lightingEnvironment.intensity = 0.32
        TableKit.addCamera(cameraNode, to: scene, position: [0, 5.7, 11.2], target: [0, 2.25, -0.6])
        cameraNode.camera?.wantsHDR = true
        cameraNode.camera?.wantsExposureAdaptation = false
        cameraNode.camera?.bloomIntensity = 0.35
        cameraNode.camera?.bloomThreshold = 1.0
        cameraNode.camera?.bloomBlurRadius = 14
        let drift = SCNAction.sequence([.moveBy(x: 0.5, y: 0.12, z: -0.2, duration: 9), .moveBy(x: -0.5, y: -0.12, z: 0.2, duration: 9)])
        drift.timingMode = .easeInEaseOut
        cameraNode.runAction(.repeatForever(drift))

        TableKit.addTable(to: scene, half: SIMD2(9.4, 4.5), felt: feltMaterial, wood: woodMaterial, appearance: appearance)
        buildWall()
        buildLamps()
        buildPisti(appearance)
        buildOkey()

        let tea = Props.teaGlass(steams: true)
        tea.simdScale = simd_float3(repeating: 1.35)
        tea.simdPosition = [0, 0, 1.5]
        scene.rootNode.addChildNode(tea)
    }

    /// Fare hangi oyunun üstündeyse o takım hafifçe öne kalkar.
    func focus(_ screen: AppModel.Screen?) {
        for (node, isOn) in [(pistiSet, screen == .pisti), (okeySet, screen == .okey)] {
            let move = SCNAction.move(to: SCNVector3(node.position.x, isOn ? 0.28 : 0, isOn ? 0.35 : 0), duration: 0.28)
            move.timingMode = .easeOut
            node.runAction(move, forKey: "focus")
        }
    }

    // MARK: - Duvar

    private func buildWall() {
        let wallZ: Float = -6
        func board(_ width: CGFloat, _ height: CGFloat, _ image: CGImage, at position: simd_float3) {
            let plane = SCNPlane(width: width, height: height)
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = image
            m.diffuse.mipFilter = .linear
            m.roughness.contents = 0.85
            m.metalness.contents = 0.0
            plane.materials = [m]
            let node = SCNNode(geometry: plane)
            node.simdPosition = position
            scene.rootNode.addChildNode(node)
        }
        board(30, 15, LobbyArt.wall(), at: [0, 4.5, wallZ])

        // Altın kabartma tabela
        let text = SCNText(string: "Ev Kıraathanesi", extrusionDepth: 0.22)
        text.font = NSFont(name: "Baskerville-Bold", size: 1.38) ?? .boldSystemFont(ofSize: 1.38)
        text.flatness = 0.01
        text.chamferRadius = 0.035
        text.materials = [Props.material(0xFFCB5C, roughness: 0.3, metal: 0.5)]
        let sign = SCNNode(geometry: text)
        let (low, high) = sign.boundingBox
        sign.position = SCNVector3(-(low.x + high.x) / 2, 3.95, CGFloat(wallZ) + 0.22)
        scene.rootNode.addChildNode(sign)

        func shelf(_ x: Float, _ items: [(SCNNode, Float, Float)]) {
            let plank = SCNBox(width: 3.7, height: 0.12, length: 0.85, chamferRadius: 0.03)
            plank.materials = [Props.material(0x6B3E1E, roughness: 0.45)]
            let node = SCNNode(geometry: plank)
            node.simdPosition = [x, 3.1, wallZ + 0.45]
            scene.rootNode.addChildNode(node)
            for (item, offset, scale) in items {
                item.simdPosition = [x + offset, 3.16, wallZ + 0.5]
                item.simdScale = simd_float3(repeating: scale)
                scene.rootNode.addChildNode(item)
            }
        }
        shelf(-6.7, (0..<5).map { (Props.teaGlass(withSaucer: false, isFull: false), Float($0) * 0.62 - 1.24, 0.95) })
        shelf(6.7, [(Props.samovar(), -0.75, 0.62), (Props.teaGlass(), 0.45, 0.9), (Props.teaGlass(withSaucer: false, isFull: false), 1.25, 0.95)])

        func frame(_ x: Float, _ y: Float, _ width: CGFloat, _ height: CGFloat, _ image: CGImage) {
            let border = SCNBox(width: width + 0.24, height: height + 0.24, length: 0.12, chamferRadius: 0.03)
            border.materials = [Props.material(0x4A2914, roughness: 0.35)]
            let node = SCNNode(geometry: border)
            node.simdPosition = [x, y, wallZ + 0.07]
            scene.rootNode.addChildNode(node)
            board(width, height, image, at: [x, y, wallZ + 0.14])
        }
        frame(-7.0, 5.35, 2.5, 1.65, LobbyArt.bosphorus())
        buildClock(at: [7.0, 5.6, wallZ + 0.1])
    }

    private func buildClock(at position: simd_float3) {
        let clock = SCNNode()
        clock.simdPosition = position
        let face = SCNPlane(width: 1.72, height: 1.72)
        face.cornerRadius = 0.86
        face.cornerSegmentCount = 24
        let dial = SCNMaterial()
        dial.lightingModel = .physicallyBased
        dial.diffuse.contents = LobbyArt.dial()
        dial.roughness.contents = 0.5
        let rim = Props.material(0x4A2914, roughness: 0.35)
        face.materials = [dial]
        let faceNode = SCNNode(geometry: face)
        faceNode.simdPosition = [0, 0, 0.05]
        clock.addChildNode(faceNode)
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.88, pipeRadius: 0.075))
        ring.geometry?.materials = [rim]
        ring.simdOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        ring.simdPosition = [0, 0, 0.05]
        clock.addChildNode(ring)

        func hand(_ length: CGFloat, _ width: CGFloat) -> SCNNode {
            let box = SCNBox(width: width, height: length, length: 0.02, chamferRadius: 0.005)
            box.materials = [Props.material(0x1A1A1A, roughness: 0.6)]
            let node = SCNNode(geometry: box)
            node.pivot = SCNMatrix4MakeTranslation(0, -length / 2 + 0.06, 0)
            node.position = SCNVector3(0, 0, 0.09)
            clock.addChildNode(node)
            return node
        }
        let hours = hand(0.46, 0.06), minutes = hand(0.68, 0.04)
        func setTime() {
            let now = Calendar.current.dateComponents([.hour, .minute], from: Date())
            let m = Double(now.minute ?? 0), h = Double((now.hour ?? 0) % 12) + m / 60
            hours.eulerAngles.z = CGFloat(-h / 12 * 2 * .pi)
            minutes.eulerAngles.z = CGFloat(-m / 60 * 2 * .pi)
        }
        setTime()
        clockTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in MainActor.assumeIsolated { setTime() } }
        scene.rootNode.addChildNode(clock)
    }

    private var clockTimer: Timer?

    // MARK: - Işık

    private func buildLamps() {
        for (x, isMain) in [(Float(0), true), (-6.2, false), (6.2, false)] {
            let pivot = SCNNode()
            pivot.simdPosition = [x, 13, isMain ? 0.2 : -2.6]
            let drop: Float = isMain ? 4.6 : 4.9
            let cord = SCNNode(geometry: SCNCylinder(radius: 0.025, height: CGFloat(drop)))
            cord.geometry?.materials = [Props.material(0x151515, roughness: 0.8)]
            cord.simdPosition = [0, -drop / 2, 0]
            pivot.addChildNode(cord)
            let shade = SCNNode(geometry: Props.lathe([[0.10, 0.52], [0.16, 0.50], [0.30, 0.36], [0.78, 0.06], [0.86, 0], [0.84, 0.0], [0.28, 0.32]]))
            shade.geometry?.materials = [Props.material(0x1F5B3C, roughness: 0.3)]
            shade.simdPosition = [0, -drop - 0.4, 0]
            pivot.addChildNode(shade)
            let bulb = SCNNode(geometry: SCNSphere(radius: 0.19))
            let glow = SCNMaterial()
            glow.lightingModel = .constant
            glow.diffuse.contents = NSColor(srgbRed: 1, green: 0.88, blue: 0.62, alpha: 1)
            glow.emission.contents = NSColor(srgbRed: 1, green: 0.80, blue: 0.45, alpha: 1)
            bulb.geometry?.materials = [glow]
            bulb.simdPosition = [0, -drop - 0.30, 0]
            bulb.castsShadow = false
            pivot.addChildNode(bulb)

            let light = SCNLight()
            light.color = NSColor(srgbRed: 1, green: 0.80, blue: 0.55, alpha: 1)
            if isMain {
                light.type = .spot
                light.intensity = 560
                light.spotInnerAngle = 40
                light.spotOuterAngle = 125
                light.castsShadow = true
                light.shadowMapSize = CGSize(width: 2048, height: 2048)
                light.shadowSampleCount = 16
                light.shadowRadius = 8
                light.shadowColor = NSColor(white: 0, alpha: 0.6)
                light.zNear = 0.8
                light.zFar = 30
            } else {
                light.type = .omni
                light.intensity = 130
                light.attenuationEndDistance = 11
            }
            let lightNode = SCNNode()
            lightNode.light = light
            lightNode.simdPosition = [0, -drop - 0.55, 0]
            lightNode.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            pivot.addChildNode(lightNode)
            pivot.eulerAngles.z = -0.012
            let swing = SCNAction.sequence([.rotateBy(x: 0, y: 0, z: 0.024, duration: 2.8), .rotateBy(x: 0, y: 0, z: -0.024, duration: 2.8)])
            swing.timingMode = .easeInEaseOut
            pivot.runAction(.repeatForever(swing))
            scene.rootNode.addChildNode(pivot)
        }

        // Odanın önünden gelen yumuşak dolgu; tabelayı ve taş yüzlerini okutur.
        let fill = SCNLight()
        fill.type = .directional
        fill.intensity = 230
        fill.color = NSColor(srgbRed: 1, green: 0.88, blue: 0.74, alpha: 1)
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.simdPosition = [2, 8, 14]
        fillNode.simdLook(at: [0, 2, -2])
        scene.rootNode.addChildNode(fillNode)
    }

    // MARK: - Oyun takımları

    private func buildPisti(_ appearance: Appearance) {
        let outline = TableScene.cardOutline()
        let back = TableScene.paper(CardArt.back(appearance.backPattern, appearance.backColor))
        let edge = Props.material(0xE0D9C7, roughness: 0.8)
        func card(_ card: Card) -> SCNNode {
            let geometry = TableScene.cardGeometry(outline)
            geometry.materials = [TableScene.paper(CardArt.face(card, appearance.face)), back, edge]
            return SCNNode(geometry: geometry)
        }
        let fan = [Card(suit: .hearts, rank: .king), Card(suit: .spades, rank: .jack), Card(suit: .diamonds, rank: .ten),
                   Card(suit: .clubs, rank: .two), Card(suit: .hearts, rank: .ace)]
        let center = simd_float3(-3.75, 1.3, 1.35)
        for (i, value) in fan.enumerated() {
            let node = card(value), offset = Float(i) - 2, angle = -offset * 0.20
            // Alttaki ortak noktadan açılan yelpaze
            let radius: Float = 2.4
            let lean = simd_quatf(angle: -0.36, axis: [1, 0, 0])
            node.simdPosition = center + lean.act([radius * sin(-angle), radius * (cos(angle) - 1), 0.022 * Float(i)])
            node.simdOrientation = lean * simd_quatf(angle: angle, axis: [0, 0, 1])
            node.simdScale = simd_float3(repeating: 1.12)
            pistiSet.addChildNode(node)
        }
        for i in 0..<30 {
            let node = SCNNode(geometry: pistiSet.childNodes[0].geometry)
            node.simdPosition = [-6.1, 0.012 + Float(i) * 0.016, 0.1]
            node.simdOrientation = simd_quatf(angle: 0.35 + Float(i % 5) * 0.012, axis: [0, 1, 0]) * simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            pistiSet.addChildNode(node)
        }
        scene.rootNode.addChildNode(pistiSet)
    }

    private func buildOkey() {
        let base = simd_float3(3.85, 0.42, 1.7), lean: Float = 0.5, columns = 6
        let rackShape = SCNShape(path: OkeyScene.rackProfile(lean: lean, floor: 0.42), extrusionDepth: CGFloat(Float(columns) * 0.7 + 0.36))
        rackShape.chamferRadius = 0.03
        rackShape.materials = [Props.material(0x6E3F1F, roughness: 0.35)]
        let rack = SCNNode(geometry: rackShape)
        rack.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        rack.simdPosition = base
        okeySet.addChildNode(rack)

        func tile(_ tile: Tile) -> SCNNode {
            let box = SCNBox(width: 0.68, height: 0.95, length: 0.22, chamferRadius: 0.05)
            let front = OkeyScene.ivory(TileArt.face(tile)), body = OkeyScene.ivory(NSColor(cgColor: rgb(0xF3E8CD))!)
            box.materials = [front, body, body, body, body, body]
            return SCNNode(geometry: box)
        }
        let turn = simd_quatf(angle: -lean, axis: [1, 0, 0])
        let u = turn.act([0, 1, 0]), n = turn.act([0, 0, 1])
        let rows: [[Tile?]] = [[.with(.red, 9), .with(.black, 9), .with(.blue, 9), nil, Tile(id: 104), nil],
                               [.with(.yellow, 10), .with(.yellow, 11), .with(.yellow, 12), .with(.yellow, 13), nil, .with(.red, 1)]]
        for (r, row) in rows.enumerated() {
            for (c, value) in row.enumerated() {
                guard let value else { continue }
                let node = tile(value)
                let up: Float = 0.475 + (r == 0 ? 0.95 * 1.06 : 0), out: Float = r == 0 ? -0.34 : 0
                node.simdPosition = base + [(Float(c) - 2.5) * 0.7, 0, 0] + up * u + out * n
                node.simdOrientation = turn
                okeySet.addChildNode(node)
            }
        }
        for i in 0..<14 {   // yanda duran kapalı deste
            let node = tile(.with(.black, 1))
            node.simdScale = simd_float3(repeating: 0.8)
            node.simdPosition = [6.75 + Float(i % 2) * 0.57, 0.09 + Float(i / 2) * 0.176, 0.2]
            node.simdOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            okeySet.addChildNode(node)
        }
        scene.rootNode.addChildNode(okeySet)
    }
}

/// Ana ekranın duvar resimleri.
enum LobbyArt {
    /// Üstü badana, altı ahşap lambri duvar.
    static func wall() -> CGImage {
        let w: CGFloat = 2400, h: CGFloat = 1200
        return CardArt.render(width: w, height: h) { ctx in
            let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                      colors: [rgb(0x8E5A34), rgb(0xB07A48), rgb(0x7A4B2C)] as CFArray, locations: [0, 0.55, 1])!
            ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 380), end: CGPoint(x: 0, y: h), options: [])
            var rng = SystemRandomNumberGenerator()
            for _ in 0..<900 {   // eskimiş badana lekeleri
                let r = CGFloat.random(in: 12...90, using: &rng)
                ctx.setFillColor(Bool.random(using: &rng) ? rgb(0xFFE2B0, 0.018) : rgb(0x2A1408, 0.022))
                ctx.fillEllipse(in: CGRect(x: .random(in: -50...w, using: &rng), y: .random(in: 380...h, using: &rng), width: r * 2, height: r))
            }
            let wood = TableArt.wood(.walnut)
            for i in 0..<24 {
                let x = CGFloat(i) * 100
                ctx.saveGState()
                ctx.clip(to: CGRect(x: x, y: 0, width: 100, height: 400))
                ctx.translateBy(x: x + 100, y: CGFloat(i * 137 % 300) - 300)
                ctx.rotate(by: .pi / 2)
                ctx.draw(wood, in: CGRect(x: 0, y: 0, width: 900, height: 100))
                ctx.restoreGState()
                ctx.setFillColor(rgb(0x160A04, 0.85))
                ctx.fill(CGRect(x: x, y: 0, width: 4, height: 400))
            }
            ctx.draw(wood, in: CGRect(x: 0, y: 392, width: w, height: 34))
            ctx.setFillColor(rgb(0x160A04, 0.7))
            ctx.fill(CGRect(x: 0, y: 388, width: w, height: 5))
        }
    }

    /// Çerçevedeki resim: gün batımında Boğaz, köprü, vapur ve martılar.
    static func bosphorus() -> CGImage {
        CardArt.render(width: 750, height: 495) { ctx in
            let sky = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                 colors: [rgb(0xF6B25E), rgb(0xE07B4C), rgb(0x5A4A78)] as CFArray, locations: [0, 0.4, 1])!
            ctx.drawLinearGradient(sky, start: CGPoint(x: 0, y: 190), end: CGPoint(x: 0, y: 495), options: [])
            ctx.setFillColor(rgb(0xFFE9A8))
            ctx.fillEllipse(in: CGRect(x: 500, y: 205, width: 74, height: 74))
            let sea = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                 colors: [rgb(0x1E3A5A), rgb(0xC9764E)] as CFArray, locations: [0, 1])!
            ctx.drawLinearGradient(sea, start: .zero, end: CGPoint(x: 0, y: 195), options: [])
            let dark = rgb(0x2B2338)
            ctx.setFillColor(dark)
            ctx.move(to: CGPoint(x: 0, y: 190))   // tepeler
            ctx.addCurve(to: CGPoint(x: 330, y: 190), control1: CGPoint(x: 90, y: 290), control2: CGPoint(x: 230, y: 250))
            ctx.addLine(to: CGPoint(x: 0, y: 190))
            ctx.fillPath()
            for (x, height) in [(120, 120), (176, 120)] as [(CGFloat, CGFloat)] {   // minareler
                ctx.fill(CGRect(x: x, y: 230, width: 7, height: height - 20))
                ctx.move(to: CGPoint(x: x - 2, y: 210 + height))
                ctx.addLine(to: CGPoint(x: x + 9, y: 210 + height))
                ctx.addLine(to: CGPoint(x: x + 3.5, y: 236 + height))
                ctx.fillPath()
            }
            ctx.fillEllipse(in: CGRect(x: 126, y: 228, width: 52, height: 62))
            ctx.setStrokeColor(dark)   // köprü
            ctx.setLineWidth(5)
            ctx.move(to: CGPoint(x: 230, y: 232)); ctx.addLine(to: CGPoint(x: 750, y: 232)); ctx.strokePath()
            for x in [340, 640] as [CGFloat] { ctx.fill(CGRect(x: x, y: 180, width: 10, height: 165)) }
            ctx.setLineWidth(3)
            ctx.move(to: CGPoint(x: 230, y: 250))
            ctx.addQuadCurve(to: CGPoint(x: 345, y: 342), control: CGPoint(x: 300, y: 270))
            ctx.addQuadCurve(to: CGPoint(x: 645, y: 342), control: CGPoint(x: 495, y: 130))
            ctx.addQuadCurve(to: CGPoint(x: 750, y: 256), control: CGPoint(x: 690, y: 272))
            ctx.strokePath()
            ctx.setFillColor(rgb(0xF2E8D8))   // vapur
            ctx.fill(CGRect(x: 250, y: 118, width: 170, height: 24))
            ctx.fill(CGRect(x: 280, y: 142, width: 110, height: 18))
            ctx.setFillColor(rgb(0x1B2233))
            ctx.move(to: CGPoint(x: 232, y: 118)); ctx.addLine(to: CGPoint(x: 440, y: 118))
            ctx.addLine(to: CGPoint(x: 420, y: 92)); ctx.addLine(to: CGPoint(x: 252, y: 92)); ctx.fillPath()
            ctx.setFillColor(rgb(0xC9972B)); ctx.fill(CGRect(x: 326, y: 160, width: 20, height: 34))
            ctx.setStrokeColor(rgb(0xFFF6E4))   // martılar
            ctx.setLineWidth(3.5)
            for (x, y) in [(90, 400), (160, 430), (230, 385), (420, 420)] as [(CGFloat, CGFloat)] {
                ctx.move(to: CGPoint(x: x - 16, y: y + 7))
                ctx.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - 7, y: y + 12))
                ctx.addQuadCurve(to: CGPoint(x: x + 16, y: y + 7), control: CGPoint(x: x + 7, y: y + 12))
            }
            ctx.strokePath()
        }
    }

    static func dial() -> CGImage {
        CardArt.render(width: 512, height: 512) { ctx in
            ctx.setFillColor(rgb(0xF7EED8))
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            for hour in 1...12 {
                let a = CGFloat(hour) / 12 * 2 * .pi
                CardArt.drawText("\(hour)", in: ctx, center: CGPoint(x: 256 + sin(a) * 192, y: 256 + cos(a) * 192), size: 52, color: rgb(0x2A1A10))
            }
            ctx.setFillColor(rgb(0x2A1A10))
            ctx.fillEllipse(in: CGRect(x: 244, y: 244, width: 24, height: 24))
        }
    }
}
