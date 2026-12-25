import AppKit
import SceneKit

struct Ray {
    let origin: simd_float3
    let direction: simd_float3

    func hit(planePoint: simd_float3, normal: simd_float3) -> simd_float3? {
        let slope = simd_dot(direction, normal)
        guard abs(slope) > 1e-5 else { return nil }
        let t = simd_dot(planePoint - origin, normal) / slope
        return t > 0 ? origin + t * direction : nil
    }
}

/// Masada görünen her şey. Sahne kuralları bilmez, yalnızca bu durumu çizer.
struct OkeyTableState {
    var stock: [Tile]
    var indicator: Tile?
    /// Oturma yerine göre ıstakalar; 0 oyuncunun kendisidir.
    var racks: [RackLayout]
    var discards: [[Tile]]
    var melds: [TableMeld]
    /// Istakadan hafif kaldırılmış taşlar: oyuncunun seçtiği veya botun atmak üzere tuttuğu.
    var raised: Set<Tile> = []
    /// Oyuncunun ıstakasında arkası dönük duran taşlar.
    var flipped: Set<Tile> = []
}

enum TileTint { case none, meld, playable, okey }

enum OkeyTarget: Equatable {
    case rack(Int), stock, takeDiscard, ownDiscard, meld(Int), yazboz, treat
}

/// 101 Okey masası. `sync` her taşın olması gereken yeri hesaplar ve yalnızca yeri değişenleri uçurur.
@MainActor
final class OkeyScene {
    private static let tileSize = simd_float3(0.68, 0.95, 0.22)
    private static let pitch: Float = 0.70
    private static let tableScale: Float = 0.66

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private let cameraHome = simd_float3(0, 10.3, 10.6)

    private struct TileNode {
        let node: SCNNode
        let materials: [SCNMaterial]
    }

    /// Bir ıstakanın yeri. `u` taşın yukarı yönü, `n` taşın ön yüz yönüdür.
    private struct Rack {
        let base: simd_float3
        let yaw: Float
        let lean: Float
        let scale: Float
        let columns: Int

        var turn: simd_quatf { simd_quatf(angle: yaw, axis: [0, 1, 0]) }
        var tileOrientation: simd_quatf { turn * simd_quatf(angle: -lean, axis: [1, 0, 0]) }
        var right: simd_float3 { turn.act([1, 0, 0]) }
        var u: simd_float3 { tileOrientation.act([0, 1, 0]) }
        var n: simd_float3 { tileOrientation.act([0, 0, 1]) }
    }

    private static let tierRise = tileSize.y * 1.06
    private static let tierDepth: Float = 0.34

    private let racks: [Rack] = [
        Rack(base: [0, 0.55, 5.0], yaw: 0, lean: 0.66, scale: 1, columns: RackLayout.columns),
        Rack(base: [6.9, 0.24, -0.95], yaw: .pi / 2, lean: 0.2, scale: 0.62, columns: RackLayout.columns),
        Rack(base: [0, 0.24, -4.15], yaw: .pi, lean: 0.2, scale: 0.62, columns: RackLayout.columns),
        Rack(base: [-6.9, 0.24, -0.95], yaw: -.pi / 2, lean: 0.2, scale: 0.62, columns: RackLayout.columns),
    ]
    /// Her oyuncunun attığı taşların köşesi: sonraki oyuncuyla arasındaki köşe.
    private let discardSpots: [simd_float3] = [[5.75, 0, 1.15], [4.55, 0, -3.35], [-4.55, 0, -3.35], [-5.75, 0, 1.15]]
    private let stockCenter = simd_float3(0.15, 0, -0.85)
    private let indicatorSpot = simd_float3(1.95, 0, -0.85)
    private static let yazbozSpot = simd_float3(-2.75, 0, -0.85)
    let yazboz = YazbozProp(at: yazbozSpot)
    private static let treatSpot = simd_float3(3.05, 0, -0.85)
    /// Masa kalabalık olduğu için küçük demirbaşlar öndeki ahşap kenarda durur.
    let kantin = KantinTable(
        treat: .init(position: treatSpot, turn: -0.4, scale: 0.92),
        keepsakes: [.nazar: .init(position: [-4.1, 0.24, 5.28], scale: 0.6), .tespih: .init(position: [4.3, 0.24, 5.28], turn: 0.1, scale: 0.5),
                    .sugarBowl: .init(position: [-5.6, 0.24, 5.28], scale: 0.62), .samovar: .init(position: [-4.35, 0, -4.6], scale: 0.62)],
        rivals: [.init(position: .zero), .init(position: [5.45, 0, -4.2], turn: 0.4), .init(position: [4.35, 0, -4.55], turn: 1.2, scale: 0.9),
                 .init(position: [-5.45, 0, -4.2], turn: 2.4)],
        keepsGlasses: true)

    /// Bir oyuncunun perlerini açtığı alan. `origin` kendisine yakın sol köşe, `inward` masanın ortasına doğrudur.
    private struct Zone {
        let origin: simd_float3
        let right: simd_float3
        let inward: simd_float3
        let width: Float
        let depth: Float
        let yaw: Float
    }

    /// Herkes önüne açar. Karşıdakinin perleri okunabilsin diye oyuncuya dönük durur.
    private let zones: [Zone] = [
        Zone(origin: [-3.7, 0, 1.72], right: [1, 0, 0], inward: [0, 0, -1], width: 7.4, depth: 1.62, yaw: 0),
        Zone(origin: [6.08, 0, 0.72], right: [0, 0, -1], inward: [-1, 0, 0], width: 3.62, depth: 2.2, yaw: .pi / 2),
        Zone(origin: [-3.7, 0, -3.42], right: [1, 0, 0], inward: [0, 0, 1], width: 7.4, depth: 1.62, yaw: 0),
        Zone(origin: [-6.08, 0, -2.90], right: [0, 0, 1], inward: [1, 0, 0], width: 3.62, depth: 2.2, yaw: -.pi / 2),
    ]

    private var tiles: [TileNode] = []
    private var placed: [Slot?] = Array(repeating: nil, count: 106)
    private var meldAreas: [(id: Int, min: SIMD2<Float>, max: SIMD2<Float>)] = []
    private var draggedTile: Tile?
    private var plates: [SCNNode?] = []
    private var spotMaterials: [OkeyTarget: SCNMaterial] = [:]

    private var appearance: Appearance
    private let feltMaterial = SCNMaterial()
    private let woodMaterial = SCNMaterial()
    private let rackMaterial = SCNMaterial()

    init(appearance: Appearance, names: [String]) {
        self.appearance = appearance
        TableKit.addRoom(to: scene)
        TableKit.addLights(to: scene)
        TableKit.addTable(to: scene, half: SIMD2(7.6, 4.9), felt: feltMaterial, wood: woodMaterial, appearance: appearance)
        TableKit.addCamera(cameraNode, to: scene, position: cameraHome, target: [0, 0, 1.0])
        buildRacks()
        buildSpots()
        buildPlates(names)
        buildTiles()
        buildProps()
    }

    func apply(_ new: Appearance) {
        let old = appearance
        appearance = new
        if new.felt != old.felt { feltMaterial.diffuse.contents = TableArt.felt(new.felt) }
        if new.wood != old.wood {
            let wood = TableArt.wood(new.wood)
            woodMaterial.diffuse.contents = wood
            rackMaterial.diffuse.contents = wood
        }
    }

    /// Dar pencerede ıstakanın kenarları kesilmesin diye görüş açısı yatayda sabitlenir.
    func fit(aspect: CGFloat) {
        guard let camera = cameraNode.camera, aspect > 0 else { return }
        let narrowest: CGFloat = 1.5, vertical: CGFloat = 42
        camera.projectionDirection = aspect < narrowest ? .horizontal : .vertical
        camera.fieldOfView = aspect < narrowest
            ? 2 * atan(tan(vertical * .pi / 360) * narrowest) * 180 / .pi : vertical
    }

    // MARK: - Kurulum

    private func buildRacks() {
        rackMaterial.lightingModel = .physicallyBased
        rackMaterial.diffuse.contents = woodMaterial.diffuse.contents
        rackMaterial.diffuse.wrapS = .repeat
        rackMaterial.diffuse.wrapT = .repeat
        rackMaterial.diffuse.mipFilter = .linear
        rackMaterial.diffuse.maxAnisotropy = 16
        rackMaterial.roughness.contents = 0.3
        rackMaterial.metalness.contents = 0.0
        rackMaterial.shaderModifiers = [.geometry: """
        float3 p = _geometry.position.xyz;
        _geometry.texcoords[0] = float2(p.z * 0.15, (p.x + p.y) * 0.45);
        """]
        for rack in racks {
            let shape = SCNShape(path: Self.rackProfile(lean: rack.lean, floor: rack.base.y / rack.scale),
                                 extrusionDepth: CGFloat(Float(rack.columns) * Self.pitch + 0.36))
            shape.chamferRadius = 0.03
            shape.materials = [rackMaterial]
            let node = SCNNode(geometry: shape)
            // Profil (derinlik, yükseklik) düzleminde çizilir, ıstaka boyunca uzatılır.
            node.simdOrientation = rack.turn * simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
            node.simdPosition = rack.base
            node.simdScale = simd_float3(repeating: rack.scale)
            scene.rootNode.addChildNode(node)
        }
    }

    /// İki basamaklı ıstakanın yan kesiti; orijin alt sıradaki taşın taban ortasıdır.
    static func rackProfile(lean: Float, floor: Float) -> NSBezierPath {
        let wall = tileSize.z / 2 + 0.03
        func at(_ u: Float, _ n: Float) -> NSPoint {
            NSPoint(x: CGFloat(-sin(lean) * u + cos(lean) * n), y: CGFloat(cos(lean) * u + sin(lean) * n))
        }
        let top = tierRise + tileSize.y * 0.72
        let front = at(0.12, wall + 0.14), back = at(top, -tierDepth - wall - 0.13)
        let points = [
            NSPoint(x: front.x + 0.05, y: CGFloat(-floor)), front, at(0.12, wall), at(-0.01, wall), at(-0.01, -wall),
            at(tierRise + 0.1, -wall), at(tierRise + 0.1, -tierDepth + wall), at(tierRise - 0.01, -tierDepth + wall),
            at(tierRise - 0.01, -tierDepth - wall), at(top, -tierDepth - wall), back,
            NSPoint(x: back.x - 0.08, y: CGFloat(-floor)),
        ]
        let path = NSBezierPath()
        path.move(to: points[0])
        points.dropFirst().forEach { path.line(to: $0) }
        path.close()
        return path
    }

    private func buildSpots() {
        let image = TileArt.spot()
        func add(_ target: OkeyTarget?, _ position: simd_float3, width: CGFloat = 0.62) {
            let plane = SCNPlane(width: width, height: 0.82)
            let material = SCNMaterial()
            material.lightingModel = .constant
            material.diffuse.contents = image
            material.multiply.contents = Self.idleSpot
            material.blendMode = .alpha
            material.writesToDepthBuffer = false
            plane.materials = [material]
            let node = SCNNode(geometry: plane)
            node.simdPosition = position + [0, 0.006, 0]
            node.simdOrientation = Self.flat(faceUp: true)
            node.castsShadow = false
            scene.rootNode.addChildNode(node)
            if let target { spotMaterials[target] = material }
        }
        add(.ownDiscard, discardSpots[0])
        add(nil, discardSpots[1])
        add(nil, discardSpots[2])
        add(.takeDiscard, discardSpots[3])
        for x in [Float(-0.55), 0.55] { add(x < 0 ? .stock : nil, stockCenter + [x, 0, 0], width: 1.02) }
    }

    private static let idleSpot = NSColor(srgbRed: 0.45, green: 0.62, blue: 0.42, alpha: 1)

    private func buildPlates(_ names: [String]) {
        plates = names.enumerated().map { seat, name in
            guard seat > 0 else { return nil }
            let node = TableKit.nameplate(name)
            // Istakanın masaya bakan sırtında durur, böylece hiçbir taş önünü kapatmaz.
            let rack = racks[seat]
            node.simdPosition = rack.base + rack.scale * rack.turn.act([0, 0.62, -1.0])
            node.simdOrientation = rack.turn * simd_quatf(angle: .pi, axis: [0, 1, 0]) * simd_quatf(angle: -0.04, axis: [1, 0, 0])
            scene.rootNode.addChildNode(node)
            return node
        }
    }

    private func buildProps() {
        scene.rootNode.addChildNode(yazboz.node)
        scene.rootNode.addChildNode(kantin.node)
        kantin.clearRivals()
    }

    private func buildTiles() {
        let size = Self.tileSize
        for tile in Tile.fullSet {
            let box = SCNBox(width: CGFloat(size.x), height: CGFloat(size.y), length: CGFloat(size.z), chamferRadius: 0.05)
            box.chamferSegmentCount = 4
            let front = Self.ivory(TileArt.face(tile)), body = Self.ivory(NSColor(cgColor: rgb(0xF3E8CD))!)
            box.materials = [front, body, body, body, body, body]
            let node = SCNNode(geometry: box)
            tiles.append(TileNode(node: node, materials: [front, body]))
            scene.rootNode.addChildNode(node)
        }
        let start = OkeyTableState(stock: Tile.fullSet, indicator: nil, racks: Array(repeating: RackLayout(), count: 4),
                                   discards: [[], [], [], []], melds: [])
        for (id, slot) in slots(for: start) {
            placed[id] = slot
            tiles[id].node.simdPosition = slot.position
            tiles[id].node.simdOrientation = slot.orientation
            tiles[id].node.simdScale = simd_float3(repeating: slot.scale)
        }
    }

    static func ivory(_ contents: Any) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = contents
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 16
        m.roughness.contents = 0.32
        m.metalness.contents = 0.0
        return m
    }

    // MARK: - Yerler

    private static func flat(faceUp: Bool, yaw: Float = 0) -> simd_quatf {
        let lying = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        return faceUp ? lying : lying * simd_quatf(angle: .pi, axis: [0, 1, 0])
    }

    private static func flipped(_ orientation: simd_quatf) -> simd_quatf { orientation * simd_quatf(angle: .pi, axis: [0, 1, 0]) }

    private func rackSlot(_ rack: Rack, row: Int, column: Int) -> Slot {
        let x = (Float(column) - Float(rack.columns - 1) / 2) * Self.pitch
        var up = Self.tileSize.y / 2, out: Float = 0
        if row == 0 {
            up += Self.tierRise
            out = -Self.tierDepth
        }
        let position = rack.base + rack.scale * (x * rack.right + up * rack.u + out * rack.n)
        return Slot(position: position, orientation: rack.tileOrientation, scale: rack.scale)
    }

    private static func stackHeight(_ level: Int, _ scale: Float) -> Float { (Float(level) + 0.5) * tileSize.z * scale + 0.005 }

    /// Ortada üst üste iki deste, yanında bir deste. Dağıtımdan önceki fazlalık önde beşerli istiflenir.
    private func stockSlot(_ index: Int) -> Slot {
        let height = { Self.stackHeight($0, Self.tableScale) }
        let side: Float = index % 2 == 0 ? -0.235 : 0.235
        var offset: simd_float3, yaw: Float = 0
        switch index {
        case 0..<6:      // yandaki tek deste: 2 sıra x 3 kat
            offset = [0.55 + side, height(index / 2), 0]
        case 6..<20:     // üst üste iki deste: 2 sıra x (4 + 3) kat, üstteki hafif kaymış
            let i = index - 6
            offset = [-0.55 + side, height(i / 2), 0]
            if i >= 8 {
                offset += [0.05, 0.015, -0.05]
                yaw = 0.05
            }
        default:
            let stack = (index - 20) / 5
            offset = [(Float(stack % 9) - 4) * 0.52, height((index - 20) % 5), 1.05 + Float(stack / 9) * 0.72]
        }
        return Slot(position: stockCenter + offset, orientation: Self.flat(faceUp: false, yaw: yaw), scale: Self.tableScale)
    }

    private func discardSlot(seat: Int, level: Int, tile: Tile) -> Slot {
        let wobble = Float((tile.id * 37) % 11 - 5) * 0.012
        return Slot(position: discardSpots[seat] + [wobble, Self.stackHeight(level, Self.tableScale), -wobble],
                    orientation: Self.flat(faceUp: true, yaw: wobble * 2.2), scale: Self.tableScale)
    }

    /// Bir oyuncunun perlerini kendi önüne satır satır dizer; sığmazsa hepsini aynı oranda küçültür.
    private func meldSlots(_ melds: [TableMeld], in zone: Zone) -> [(id: Int, slot: Slot)] {
        var scale: Float = 0.7
        while true {
            let tileWidth = (Self.tileSize.x + 0.012) * scale, tileHeight = Self.tileSize.y * scale
            let gap = 0.36 * scale, rowPitch = tileHeight + 0.10
            var along: Float = 0, row = 0, widest: Float = 0
            var result: [(id: Int, slot: Slot)] = []
            var areas: [(id: Int, min: SIMD2<Float>, max: SIMD2<Float>)] = []
            for meld in melds {
                let width = Float(meld.shape.tiles.count) * tileWidth
                widest = max(widest, width)
                if along > 0, along + width > zone.width {
                    along = 0
                    row += 1
                }
                let inward = Float(row) * rowPitch
                for (i, tile) in meld.shape.tiles.enumerated() {
                    let position = zone.origin + (along + (Float(i) + 0.5) * tileWidth) * zone.right
                        + (inward + tileHeight / 2) * zone.inward + [0, Self.stackHeight(0, scale), 0]
                    result.append((tile.id, Slot(position: position, orientation: Self.flat(faceUp: true, yaw: zone.yaw), scale: scale)))
                }
                let a = zone.origin + along * zone.right + inward * zone.inward
                let b = zone.origin + (along + width) * zone.right + (inward + tileHeight) * zone.inward
                areas.append((meld.id, [min(a.x, b.x), min(a.z, b.z)], [max(a.x, b.x), max(a.z, b.z)]))
                along += width + gap
            }
            if (Float(row + 1) * rowPitch <= zone.depth && widest <= zone.width) || scale < 0.3 {
                meldAreas += areas
                return result
            }
            scale *= 0.95
        }
    }

    private func slots(for state: OkeyTableState) -> [(id: Int, slot: Slot)] {
        var result: [(id: Int, slot: Slot)] = []
        for (i, tile) in state.stock.enumerated() { result.append((tile.id, stockSlot(i))) }
        if let indicator = state.indicator {
            let position = indicatorSpot + [0, Self.stackHeight(0, Self.tableScale), 0]
            result.append((indicator.id, Slot(position: position, orientation: Self.flat(faceUp: true), scale: Self.tableScale)))
        }
        for seat in 0..<4 {
            for i in 0..<RackLayout.size {
                guard let tile = state.racks[seat][i] else { continue }
                var slot = rackSlot(racks[seat], row: i / RackLayout.columns, column: i % RackLayout.columns)
                if seat == 0, state.flipped.contains(tile) { slot.orientation = Self.flipped(slot.orientation) }
                if state.raised.contains(tile) { slot.position += racks[seat].scale * (0.16 * racks[seat].u + 0.2 * racks[seat].n) }
                result.append((tile.id, slot))
            }
            for (i, tile) in state.discards[seat].enumerated() { result.append((tile.id, discardSlot(seat: seat, level: i, tile: tile))) }
        }
        meldAreas = []
        for seat in 0..<4 { result += meldSlots(state.melds.filter { $0.owner == seat }, in: zones[seat]) }
        return result
    }

    // MARK: - Hareket

    /// Yeri değişen taşları yeni yerlerine uçurur. `delays` taş kimliğine göre gecikmedir (dağıtım için).
    func sync(_ state: OkeyTableState, duration: TimeInterval = 0.34, delays: [Int: TimeInterval] = [:]) {
        for (id, slot) in slots(for: state) where placed[id] != slot && id != draggedTile?.id {
            let distance = placed[id].map { simd_distance($0.position, slot.position) } ?? 0
            fly(id, to: slot, duration: duration, delay: delays[id] ?? 0, lift: distance > 1.6 ? 0.75 : 0)
        }
    }

    private func fly(_ id: Int, to slot: Slot, duration: TimeInterval, delay: TimeInterval = 0, lift: Float = 0) {
        placed[id] = slot
        let flight = TableKit.flight(to: slot, duration: duration, lift: lift)
        tiles[id].node.runAction(.sequence([.wait(duration: delay), flight]), forKey: "move")
    }

    /// Taşları kapalı olarak masaya dağıtıp karıştırır.
    func scatter() async throws {
        for pass in 0..<3 {
            for id in tiles.indices {
                let slot = Slot(position: [.random(in: -4.4...4.4), Self.stackHeight(id % 3, Self.tableScale), .random(in: -2.7...1.4)],
                                orientation: Self.flat(faceUp: false, yaw: .random(in: -1.5...1.5)), scale: Self.tableScale)
                fly(id, to: slot, duration: pass == 0 ? 0.5 : 0.42)
            }
            try await Task.sleep(nanoseconds: 460_000_000)
            try Task.checkCancellation()
        }
    }

    func setTints(_ tints: [Int: TileTint]) {
        for (id, tile) in tiles.enumerated() {
            let color: NSColor
            switch tints[id] ?? .none {
            case .none: color = .white
            case .meld: color = NSColor(srgbRed: 0.82, green: 1, blue: 0.80, alpha: 1)
            case .playable: color = NSColor(srgbRed: 0.80, green: 0.92, blue: 1, alpha: 1)
            case .okey: color = NSColor(srgbRed: 1, green: 0.89, blue: 0.63, alpha: 1)
            }
            for material in tile.materials where material.multiply.contents as? NSColor != color {
                material.multiply.contents = color
            }
        }
    }

    /// Sıradaki oyuncunun tabelasını ve oyuncunun kullanabileceği yerleri parlatır.
    func highlight(seat: Int?, targets: Set<OkeyTarget>) {
        for (i, plate) in plates.enumerated() {
            plate?.geometry?.firstMaterial?.emission.contents = i == seat ? TableKit.activePlateGlow : NSColor.black
        }
        for (target, material) in spotMaterials {
            material.multiply.contents = targets.contains(target) ? NSColor(srgbRed: 1, green: 0.84, blue: 0.3, alpha: 1) : Self.idleSpot
        }
    }

    // MARK: - Fare

    /// Işının denk geldiği yer: önce ıstaka gözleri, sonra masa.
    func pick(_ ray: Ray) -> OkeyTarget? {
        let rack = racks[0]
        for row in [1, 0] {
            let center = rackSlot(rack, row: row, column: 0).position + rack.n * (Self.tileSize.z / 2)
            guard let hit = ray.hit(planePoint: center, normal: rack.n) else { continue }
            let local = hit - center
            let column = Int((simd_dot(local, rack.right) / Self.pitch).rounded())
            if abs(simd_dot(local, rack.u)) <= Self.tileSize.y * 0.53, (0..<rack.columns).contains(column) {
                return .rack(row * RackLayout.columns + column)
            }
        }
        guard let hit = ray.hit(planePoint: [0, 0.14, 0], normal: [0, 1, 0]) else { return nil }
        let point = SIMD2(hit.x, hit.z)
        for area in meldAreas where all(point .>= area.min - 0.08) && all(point .<= area.max + 0.08) { return .meld(area.id) }
        func isNear(_ spot: simd_float3, _ x: Float, _ z: Float) -> Bool { abs(point.x - spot.x) < x && abs(point.y - spot.z) < z }
        // Yığınlar yüksek olduğundan üst taşa tıklamak masada biraz arkaya denk gelir.
        if isNear(discardSpots[0] - [0, 0, 0.2], 0.62, 0.8) { return .ownDiscard }
        if isNear(discardSpots[3] - [0, 0, 0.2], 0.62, 0.8) { return .takeDiscard }
        if isNear(stockCenter - [0, 0, 0.45], 1.2, 0.95) { return .stock }
        if isNear(Self.yazbozSpot, 0.8, 0.95) { return .yazboz }
        if isNear(Self.treatSpot - [0, 0, 0.15], 0.6, 0.75) { return .treat }
        return nil
    }

    func drag(_ tile: Tile, isFlipped: Bool, along ray: Ray) {
        draggedTile = tile
        let rack = racks[0]
        let plane = rack.base + rack.n * 0.55
        guard let hit = ray.hit(planePoint: plane, normal: rack.n) else { return }
        let node = tiles[tile.id].node
        node.removeAction(forKey: "move")
        node.simdPosition = hit
        node.simdOrientation = isFlipped ? Self.flipped(rack.tileOrientation) : rack.tileOrientation
        node.simdScale = simd_float3(repeating: 1)
    }

    /// Sürükleme biter; sonraki `sync` taşı yeni (veya eski) yerine götürür.
    func endDrag() {
        guard let tile = draggedTile else { return }
        placed[tile.id] = nil
        draggedTile = nil
    }

    /// Istakanın solundaki veya sağındaki düğmenin ekrandaki yeri.
    func rackSide(isLeft: Bool, in size: CGSize) -> CGPoint {
        let rack = racks[0], half = Float(rack.columns) * Self.pitch / 2 + 0.62
        return TableKit.project(rack.base + (isLeft ? -half : half) * rack.right + 0.95 * rack.u, camera: cameraNode, in: size)
    }

    func bubblePoint(seat: Int, in size: CGSize) -> CGPoint {
        TableKit.project(racks[seat].base + [0, seat == 2 ? 1.5 : 1.3, seat == 2 ? 0 : -0.4], camera: cameraNode, in: size)
    }

    /// Masadaki taşları bir an zıplatır (okey vurma).
    func jolt() {
        TableKit.shake(cameraNode, home: cameraHome, size: 0.26)
    }

    /// Istaka gözünün, masa hedefinin dünya konumu (testler tıklama noktası üretmek için kullanır).
    func worldPoint(of target: OkeyTarget) -> simd_float3? {
        switch target {
        case .rack(let i): return rackSlot(racks[0], row: i / RackLayout.columns, column: i % RackLayout.columns).position + racks[0].n * 0.11
        case .stock: return stockCenter + [0, 0.14, 0]
        case .yazboz: return Self.yazbozSpot + [0, 0.14, 0]
        case .treat: return Self.treatSpot + [0, 0.14, 0]
        case .ownDiscard: return discardSpots[0] + [0, 0.14, 0]
        case .takeDiscard: return discardSpots[3] + [0, 0.14, 0]
        case .meld(let id):
            return meldAreas.first { $0.id == id }.map { [($0.min.x + $0.max.x) / 2, 0.14, ($0.min.y + $0.max.y) / 2] }
        }
    }
}

extension OkeyTarget: Hashable {}
