import AppKit
import SceneKit

/// Kantin ürünlerinin 3D hali. Yenip içilenler `portion` azaldıkça eksilir (4 dolu, 0 boş).
extension Props {
    static func treat(_ item: KantinItem, portion: Int = KantinItem.portions) -> SCNNode {
        let left = max(0, min(KantinItem.portions, portion))
        switch item {
        case .tea, .round: return glassOf(0xA62A08, glow: 0x4A0E02, level: left)
        case .oralet: return glassOf(0xF07A12, glow: 0x7A3000, level: left)
        case .coffee: return coffee(level: left)
        case .gazoz: return gazoz(level: left)
        case .simit: return simit(pieces: left)
        case .toast: return toast(pieces: left)
        case .nazar: return nazar()
        case .tespih: return tespih()
        case .sugarBowl: return sugarBowl()
        case .samovar: return samovar()
        }
    }

    private static func add(_ geometry: SCNGeometry, _ material: SCNMaterial, to root: SCNNode, at position: simd_float3 = .zero,
                            _ orientation: simd_quatf = simd_quatf(angle: 0, axis: [0, 1, 0])) {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.simdPosition = position
        node.simdOrientation = orientation
        root.addChildNode(node)
    }

    private static func glassOf(_ color: UInt32, glow: UInt32, level: Int) -> SCNNode {
        teaGlass(steams: level > 0, level: Float(level) / Float(KantinItem.portions), color: color, glow: glow)
    }

    private static func plate(_ radius: Float, _ root: SCNNode) {
        add(lathe([[radius * 0.6, 0], [radius * 0.97, 0.07], [radius, 0.085], [radius * 0.96, 0.08], [radius * 0.62, 0.025], [0, 0.02]]),
            material(0xF6F2EA, roughness: 0.25), to: root)
        add(lathe([[radius * 0.93, 0.076], [radius * 0.84, 0.062]]), material(0x1F4E9E, roughness: 0.3), to: root)
    }

    private static func coffee(level: Int) -> SCNNode {
        let root = SCNNode()
        plate(0.44, root)
        let china = material(0xF7F3EA, roughness: 0.18)
        add(lathe([[0.13, 0.03], [0.17, 0.06], [0.22, 0.20], [0.245, 0.38], [0.225, 0.38], [0.20, 0.21], [0.15, 0.08], [0, 0.07]]), china, to: root)
        add(lathe([[0.238, 0.29], [0.243, 0.33]]), material(0xC9972B, roughness: 0.3, metal: 0.7), to: root)
        add(SCNTorus(ringRadius: 0.085, pipeRadius: 0.02), china, to: root, at: [0.30, 0.23, 0], simd_quatf(angle: .pi / 2, axis: [1, 0, 0]))
        // İçtikçe alçalır; bitince dipte telve kalır.
        let y = 0.09 + 0.25 * Float(level) / Float(KantinItem.portions)
        let radius = CGFloat(0.15 + (y - 0.08) * 0.24)
        add(SCNCylinder(radius: radius, height: 0.012), material(level > 0 ? 0x4A2A16 : 0x1E0F07, roughness: 0.5), to: root, at: [0, y, 0])
        if level > 0 {
            add(SCNTorus(ringRadius: radius * 0.86, pipeRadius: 0.012), material(0x9A6A3C, roughness: 0.8), to: root, at: [0, y + 0.004, 0])
        }
        // Yanında lokum
        add(SCNBox(width: 0.12, height: 0.09, length: 0.12, chamferRadius: 0.02), material(0xE88FA0, roughness: 0.7), to: root,
            at: [-0.30, 0.10, 0.12], simd_quatf(angle: 0.5, axis: [0, 1, 0]))
        return root
    }

    private static func gazoz(level: Int) -> SCNNode {
        let root = SCNNode()
        let shape: [SIMD2<Float>] = [[0.17, 0.02], [0.185, 0.06], [0.185, 0.62], [0.16, 0.76], [0.08, 0.96], [0.068, 1.16], [0.078, 1.20]]
        if level > 0 {
            let top = 0.10 + 0.80 * Float(level) / Float(KantinItem.portions)
            var fill = shape.filter { $0.y < top }.map { SIMD2($0.x - 0.012, $0.y + 0.008) }
            let next = shape.first { $0.y >= top } ?? shape[shape.count - 1], last = fill[fill.count - 1]
            let t = min(1, max(0, (top - last.y) / max(0.01, next.y - last.y)))
            fill.append(last + t * (next - last))
            add(lathe([[0, fill[0].y]] + fill + [[0, top]]), material(0xF4F0C8, roughness: 0.1), to: root)
        }
        let glass = material(0x3F9A62, roughness: 0.06, alpha: 0.42)
        glass.writesToDepthBuffer = false
        let bottle = SCNNode(geometry: lathe([[0, 0.02]] + shape))
        bottle.geometry?.materials = [glass]
        bottle.renderingOrder = 5
        root.addChildNode(bottle)
        add(lathe([[0.1885, 0.24], [0.1885, 0.52]]), material(0xF3E9CF, roughness: 0.6), to: root)
        add(lathe([[0.190, 0.33], [0.190, 0.43]]), material(0xC4161C, roughness: 0.5), to: root)
        // Kapağı yanına konur
        add(SCNCylinder(radius: 0.09, height: 0.035), material(0xC4161C, roughness: 0.35, metal: 0.4), to: root, at: [0.33, 0.02, 0.14])
        return root
    }

    private static func simit(pieces: Int) -> SCNNode {
        let root = SCNNode()
        plate(0.60, root)
        let crust = material(0xA85F1E, roughness: 0.75), sesame = material(0xF0DCA8, roughness: 0.8)
        var random = SeededRandom(seed: 7)
        for piece in 0..<pieces {   // halka dört lokmadır
            let start = Float(piece) * .pi / 2
            let path: (Float) -> simd_float3 = { t in [0.36 * cos(start + t * .pi / 2), 0.15, 0.36 * sin(start + t * .pi / 2)] }
            for i in 0...10 {
                let t = Float(i) / 10, twist = 0.012 * sin((start + t * .pi / 2) * 14)
                add(SCNSphere(radius: CGFloat(0.105 + twist)), crust, to: root, at: path(t))
            }
            for _ in 0..<26 {
                let a = random.next(0, 2 * .pi), p = path(random.next(0, 1)), out = simd_normalize(simd_float3(p.x, 0, p.z))
                let normal = cos(a) * out + abs(sin(a)) * simd_float3(0, 1, 0)
                let seed = SCNSphere(radius: 0.017)
                seed.segmentCount = 8
                add(seed, sesame, to: root, at: p + 0.11 * normal)
            }
        }
        if pieces < KantinItem.portions { crumbs(root, crust) }
        return root
    }

    private static func toast(pieces: Int) -> SCNNode {
        let root = SCNNode()
        plate(0.62, root)
        let bread = material(0xD79A4E, roughness: 0.85), grill = material(0x6E3A14, roughness: 0.9), cheese = material(0xFFC83A, roughness: 0.45)
        for piece in 0..<pieces {
            let part = SCNNode()
            part.simdPosition = [piece % 2 == 0 ? -0.185 : 0.185, 0.03, piece / 2 == 0 ? -0.185 : 0.185]
            part.simdOrientation = simd_quatf(angle: [0.05, -0.04, -0.06, 0.07][piece], axis: [0, 1, 0])
            for y in [Float(0.06), 0.19] {
                add(SCNBox(width: 0.34, height: 0.09, length: 0.34, chamferRadius: 0.03), bread, to: part, at: [0, y, 0])
            }
            add(SCNBox(width: 0.36, height: 0.045, length: 0.36, chamferRadius: 0.02), cheese, to: part, at: [0, 0.125, 0])
            for x in [Float(-0.10), 0, 0.10] {
                add(SCNBox(width: 0.028, height: 0.01, length: 0.29, chamferRadius: 0.004), grill, to: part, at: [x, 0.236, 0])
            }
            root.addChildNode(part)
        }
        if pieces < KantinItem.portions { crumbs(root, bread) }
        return root
    }

    private static func crumbs(_ root: SCNNode, _ m: SCNMaterial) {
        var random = SeededRandom(seed: 3)
        for _ in 0..<12 {
            add(SCNSphere(radius: CGFloat(random.next(0.008, 0.02))), m, to: root, at: [random.next(-0.3, 0.3), 0.045, random.next(-0.3, 0.3)])
        }
    }

    private static func nazar() -> SCNNode {
        let root = SCNNode()
        let lean = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
        for (radius, height, color) in [(0.40, 0.10, 0x123C9C), (0.27, 0.125, 0xF7F7F2), (0.18, 0.14, 0x58B4E8), (0.085, 0.155, 0x0B0B14)]
            as [(CGFloat, CGFloat, UInt32)] {
            let disc = SCNCylinder(radius: radius, height: height)
            disc.radialSegmentCount = 48
            add(disc, material(color, roughness: 0.08), to: root, at: [0, Float(height) / 2, 0], lean)
        }
        add(SCNTorus(ringRadius: 0.055, pipeRadius: 0.014), material(0xD9A441, roughness: 0.3, metal: 0.7), to: root, at: [0, 0.05, -0.45])
        return root
    }

    private static func tespih() -> SCNNode {
        let root = SCNNode()
        let amber = material(0xC9660E, roughness: 0.14)
        amber.emission.contents = NSColor(cgColor: rgb(0x3A1500))
        let silver = material(0xD8DCE2, roughness: 0.25, metal: 0.8)
        for i in 0..<33 {   // masaya bırakılmış gibi hafif bozuk bir halka
            let a = Float(i) / 33 * 2 * .pi
            let r = 0.50 + 0.07 * sin(a * 3 + 0.6)
            let isMark = i == 11 || i == 22
            add(SCNSphere(radius: isMark ? 0.036 : 0.050), isMark ? silver : amber, to: root, at: [r * cos(a) * 1.15, 0.05, r * sin(a) * 0.82])
        }
        add(SCNCapsule(capRadius: 0.034, height: 0.24), amber, to: root, at: [0.76, 0.05, 0.06], simd_quatf(angle: .pi / 2, axis: [0, 0, 1]))
        for i in 0..<9 {   // püskül
            let spread = (Float(i) - 4) * 0.055
            add(SCNCapsule(capRadius: 0.009, height: 0.26), silver, to: root, at: [1.0, 0.025, 0.06 + spread * 0.55],
                simd_quatf(angle: -spread * 1.4, axis: [0, 1, 0]) * simd_quatf(angle: .pi / 2, axis: [0, 0, 1]))
        }
        return root
    }

    private static func sugarBowl() -> SCNNode {
        let root = SCNNode()
        let brass = material(0xE2AC45, roughness: 0.28, metal: 0.6)
        add(lathe([[0.20, 0], [0.24, 0.03], [0.13, 0.10], [0.16, 0.16], [0.36, 0.28], [0.40, 0.42], [0.37, 0.42], [0.33, 0.30], [0, 0.24]]), brass, to: root)
        let sugar = material(0xFFFFFF, roughness: 0.9)
        var random = SeededRandom(seed: 11)
        for i in 0..<15 {
            let a = Float(i) * 2.4, r = 0.26 * sqrt(Float(i % 9) / 9)
            let turn = simd_quatf(angle: random.next(0, 1.5), axis: simd_normalize([random.next(-0.4, 0.4), 1, random.next(-0.4, 0.4)]))
            add(SCNBox(width: 0.12, height: 0.12, length: 0.12, chamferRadius: 0.012), sugar, to: root,
                at: [r * cos(a), i < 9 ? 0.40 : 0.50, r * sin(a)], turn)
        }
        return root
    }
}

/// Her açılışta aynı dağılımı veren küçük rastgelelik kaynağı.
private struct SeededRandom {
    private var state: UInt32
    init(seed: UInt32) { state = seed &* 2_654_435_761 | 1 }

    mutating func next(_ low: Float, _ high: Float) -> Float {
        state ^= state << 13
        state ^= state >> 17
        state ^= state << 5
        return low + (high - low) * Float(state & 0xFFFF) / 65535
    }
}

/// Kantinden gelenlerin masadaki yeri. Her oyun kendi boş köşelerini verir.
@MainActor
final class KantinTable {
    struct Place {
        var position: simd_float3
        var turn: Float = 0
        var scale: Float = 1
    }

    /// Tıklanınca bir lokma yenen ikramın adı (dokunma testi için).
    static let treatName = "ikram"

    let node = SCNNode()
    private let treatPlace: Place
    private let keepsakePlaces: [KantinItem: Place]
    private let rivalPlaces: [Place]
    private var treatNode: SCNNode?
    private var keepsakeNodes: [KantinItem: SCNNode] = [:]
    private var rivalNodes: [SCNNode] = []
    private let mask: Int
    /// Çay ısmarlanana kadar rakiplerin önünde boş bardak dursun mu.
    private let keepsGlasses: Bool

    init(treat: Place, keepsakes: [KantinItem: Place], rivals: [Place], mask: Int = 1, keepsGlasses: Bool = false) {
        treatPlace = treat
        keepsakePlaces = keepsakes
        rivalPlaces = rivals
        self.mask = mask
        self.keepsGlasses = keepsGlasses
    }

    private func put(_ object: SCNNode, _ place: Place) {
        object.simdPosition = place.position
        object.simdOrientation = simd_quatf(angle: place.turn, axis: [0, 1, 0])
        object.simdScale = simd_float3(repeating: place.scale)
        node.addChildNode(object)
    }

    /// `portion` nil ise ikram kaldırılır. Yeni gelen ikram masaya yukarıdan konur.
    func showTreat(_ item: KantinItem?, portion: Int, isNew: Bool) {
        treatNode?.removeFromParentNode()
        treatNode = nil
        guard let item else { return }
        let object = Props.treat(item, portion: portion)
        object.enumerateHierarchy { child, _ in
            child.categoryBitMask = mask
            child.name = Self.treatName
        }
        put(object, treatPlace)
        treatNode = object
        if isNew { drop(object, after: 0) }
    }

    func showKeepsakes(_ items: Set<KantinItem>) {
        for item in items where keepsakeNodes[item] == nil {
            guard let place = keepsakePlaces[item] else { continue }
            let object = Props.treat(item)
            put(object, place)
            keepsakeNodes[item] = object
        }
    }

    /// Rakiplerin çayları; `count` masadaki rakip sayısıdır.
    func serveRivals(_ seats: [Int]) {
        removeRivals()
        for (i, seat) in seats.enumerated() where rivalPlaces.indices.contains(seat) {
            let tea = Props.treat(.tea)
            put(tea, rivalPlaces[seat])
            rivalNodes.append(tea)
            drop(tea, after: 0.25 * Double(i))
        }
    }

    /// Yeni oyunda çaylar kalkar.
    func clearRivals() {
        removeRivals()
        guard keepsGlasses else { return }
        for place in rivalPlaces.dropFirst() {
            let glass = Props.teaGlass(isFull: false)
            put(glass, place)
            rivalNodes.append(glass)
        }
    }

    private func removeRivals() {
        rivalNodes.forEach { $0.removeFromParentNode() }
        rivalNodes = []
    }

    private func drop(_ object: SCNNode, after delay: Double) {
        let home = object.position
        object.position.y += 2.2
        object.opacity = 0
        let fall = SCNAction.group([.fadeIn(duration: 0.15), .move(to: home, duration: 0.42)])
        fall.timingMode = .easeIn
        object.runAction(.sequence([.wait(duration: delay), fall]))
    }
}
