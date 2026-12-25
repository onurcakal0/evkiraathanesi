import AppKit
import SceneKit

/// 3D masa: kartların nerede durduğunu ve nasıl hareket ettiğini bilir, kuralları bilmez.
///
/// Hareketler tek anahtarlı (`move`) ve mutlak hedefli SCNAction'lardır; yeni hareket eskisinin yerini
/// aldığı için pencere arka planda kalsa bile kartlar her zaman doğru yerde durur.
@MainActor
final class TableScene {
    static let cardSize = SIMD2<Float>(1.25, 1.75)
    static let thickness: Float = 0.014
    static let proxyMask = 2
    static let yazbozMask = 4

    let scene = SCNScene()
    let cameraNode = SCNNode()

    private var cardNodes: [Card: SCNNode] = [:]
    private let proxyRoot = SCNNode()
    private let plateRoot = SCNNode()
    private var plates: [SCNNode?] = []
    private let impactNode = SCNNode()
    let yazboz = YazbozProp(at: [2.75, 0, -0.45])
    /// Rakiplerin çayı ve demirbaşlar, toplanan kartların ve ellerin olmadığı boşluklara konur.
    let kantin = KantinTable(
        treat: .init(position: [3.45, 0, 2.05], turn: -0.5),
        keepsakes: [.nazar: .init(position: [-1.55, 0, 1.75], turn: 0.3, scale: 0.72), .tespih: .init(position: [-3.6, 0, 2.05], turn: 0.2, scale: 0.8),
                    .sugarBowl: .init(position: [-2.5, 0, 1.2], scale: 0.9), .samovar: .init(position: [2.75, 0, -3.45], scale: 0.72)],
        rivals: [.init(position: .zero), .init(position: [3.6, 0, -2.15], scale: 0.9), .init(position: [-2.45, 0, -3.35], scale: 0.9),
                 .init(position: [-3.7, 0, -2.1], scale: 0.9)],
        mask: TableScene.yazbozMask)
    private var hands: [Int: SCNNode] = [:]
    private var names: [String] = []
    private let cameraHome = simd_float3(0, 9.3, 9.7)

    private var seatAngles: [Float] = [0, .pi]
    private var capturedCounts: [Int] = [0, 0]
    private var humanHand: [Card] = []
    private var hoveredIndex: Int?

    private var appearance: Appearance
    private let feltMaterial = SCNMaterial()
    private let woodMaterial = SCNMaterial()
    private var backMaterial = SCNMaterial()

    init(appearance: Appearance) {
        self.appearance = appearance
        buildRoom()
        buildCards()
        scene.rootNode.addChildNode(proxyRoot)
        scene.rootNode.addChildNode(plateRoot)
        scene.rootNode.addChildNode(impactNode)
        yazboz.paper.categoryBitMask = Self.yazbozMask
        yazboz.paper.name = "yazboz"
        scene.rootNode.addChildNode(yazboz.node)
        scene.rootNode.addChildNode(kantin.node)
    }

    /// Yalnızca değişen dokuları yeniden çizer; oyun sürerken de çağrılabilir.
    func apply(_ new: Appearance) {
        let old = appearance
        appearance = new
        if new.felt != old.felt { feltMaterial.diffuse.contents = TableArt.felt(new.felt) }
        if new.wood != old.wood { woodMaterial.diffuse.contents = TableArt.wood(new.wood) }
        if new.backPattern != old.backPattern || new.backColor != old.backColor {
            backMaterial.diffuse.contents = CardArt.back(new.backPattern, new.backColor)
        }
        if new.face != old.face {
            for (card, node) in cardNodes {
                node.geometry?.materials[0].diffuse.contents = CardArt.face(card, new.face)
            }
        }
    }

    // MARK: - Sahne kurulumu

    private func buildRoom() {
        TableKit.addRoom(to: scene)
        TableKit.addLights(to: scene)
        TableKit.addTable(to: scene, half: SIMD2(6.3, 4.5), felt: feltMaterial, wood: woodMaterial, appearance: appearance)
        TableKit.addCamera(cameraNode, to: scene, position: cameraHome, target: [0, 0, 0.45])
    }

    private func buildCards() {
        let outline = Self.cardOutline()
        backMaterial = Self.paper(CardArt.back(appearance.backPattern, appearance.backColor))
        let edge = SCNMaterial()
        edge.lightingModel = .physicallyBased
        edge.diffuse.contents = NSColor(srgbRed: 0.88, green: 0.85, blue: 0.78, alpha: 1)
        edge.roughness.contents = 0.8
        for card in Card.fullDeck {
            let geometry = Self.cardGeometry(outline)
            geometry.materials = [Self.paper(CardArt.face(card, appearance.face)), backMaterial, edge]
            let node = SCNNode(geometry: geometry)
            cardNodes[card] = node
            scene.rootNode.addChildNode(node)
        }
        for (i, card) in Card.fullDeck.enumerated() { place(card, deckSlot(i)) }
    }

    static func paper(_ image: CGImage) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = image
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 16
        m.roughness.contents = 0.55
        m.metalness.contents = 0.0
        return m
    }

    /// Yuvarlatılmış köşeli kart çevresi, saat yönünün tersine.
    static func cardOutline() -> [SIMD2<Float>] {
        let radius: Float = 0.09, steps = 6
        let half = cardSize / 2
        let corners: [(SIMD2<Float>, Float)] = [
            ([half.x - radius, half.y - radius], 0), ([-half.x + radius, half.y - radius], .pi / 2),
            ([-half.x + radius, -half.y + radius], .pi), ([half.x - radius, -half.y + radius], 1.5 * .pi),
        ]
        return corners.flatMap { center, start in
            (0...steps).map { i -> SIMD2<Float> in
                let a = start + Float(i) / Float(steps) * .pi / 2
                return center + radius * SIMD2(cos(a), sin(a))
            }
        }
    }

    /// Üç parçalı kart: ön yüz (+Z), arka yüz (-Z), kenar.
    static func cardGeometry(_ outline: [SIMD2<Float>]) -> SCNGeometry {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], uvs: [CGPoint] = []
        var elements: [SCNGeometryElement] = []
        let z = thickness / 2
        let n = outline.count

        for side in [Float(1), -1] {
            let base = Int32(vertices.count)
            for p in [SIMD2<Float>(0, 0)] + outline {
                vertices.append(SCNVector3(p.x, p.y, side * z))
                normals.append(SCNVector3(0, 0, side))
                uvs.append(CGPoint(x: CGFloat(0.5 + side * p.x / cardSize.x), y: CGFloat(0.5 - p.y / cardSize.y)))
            }
            var indices: [Int32] = []
            for i in 0..<n {
                let a = base + 1 + Int32(i), b = base + 1 + Int32((i + 1) % n)
                indices += side > 0 ? [base, a, b] : [base, b, a]
            }
            elements.append(SCNGeometryElement(indices: indices, primitiveType: .triangles))
        }

        let base = Int32(vertices.count)
        for p in outline {
            let normal = simd_normalize(p)
            for side in [Float(1), -1] {
                vertices.append(SCNVector3(p.x, p.y, side * z))
                normals.append(SCNVector3(normal.x, normal.y, 0))
                uvs.append(.zero)
            }
        }
        var indices: [Int32] = []
        for i in 0..<n {
            let a = base + Int32(2 * i), b = base + Int32(2 * ((i + 1) % n))
            indices += [a, a + 1, b, b, a + 1, b + 1]
        }
        elements.append(SCNGeometryElement(indices: indices, primitiveType: .triangles))

        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: uvs)], elements: elements)
    }

    // MARK: - Konumlar

    private static func yaw(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: [0, 1, 0]) }

    private static func flat(faceUp: Bool, yaw angle: Float) -> simd_quatf {
        let lying = yaw(angle) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        return faceUp ? lying : lying * simd_quatf(angle: .pi, axis: [0, 1, 0])
    }

    private static func height(_ index: Int) -> Float { 0.012 + Float(index) * (thickness + 0.002) }

    /// Aynı kart hep aynı hafif dağınıklıkla durur.
    private static func jitter(_ card: Card, _ salt: Int) -> Float {
        let x = sin(Float(card.suit.rawValue * 13 + card.rank.rawValue) * 12.9898 + Float(salt) * 78.233) * 43758.547
        return (x - x.rounded(.down)) * 2 - 1
    }

    private func deckSlot(_ index: Int) -> Slot {
        Slot(position: [-2.75, Self.height(index), -0.35], orientation: Self.flat(faceUp: false, yaw: 0.06))
    }

    private func pileSlot(_ index: Int, _ card: Card, faceUp: Bool) -> Slot {
        Slot(position: [0.1 + 0.2 * Self.jitter(card, 1), Self.height(index), -0.35 + 0.14 * Self.jitter(card, 2)],
             orientation: Self.flat(faceUp: faceUp, yaw: 0.24 * Self.jitter(card, 3)))
    }

    private func handSlot(seat: Int, index: Int, count: Int) -> Slot {
        let offset = Float(index) - Float(count - 1) / 2
        if seat == 0 {
            // Oyuncunun eli: kameraya dönük yelpaze.
            let fan = -offset * 0.055
            let lean = simd_quatf(angle: -0.80, axis: [1, 0, 0]) * simd_quatf(angle: fan, axis: [0, 0, 1])
            return Slot(position: [offset * 1.32, 1.35 - 0.04 * offset * offset, 4.35 + 0.03 * Float(index)],
                        orientation: lean)
        }
        // Botlar: masada kapalı, üst üste binen sıra.
        let turn = Self.yaw(seatAngles[seat])
        let distance: Float = seatAngles.count == 2 || seat == 2 ? 3.25 : 5.0
        let local = simd_float3(offset * 0.62, Self.height(index), distance)
        return Slot(position: turn.act(local),
                    orientation: turn * Self.flat(faceUp: false, yaw: -offset * 0.05))
    }

    private func capturedSlot(seat: Int, index: Int, crosswise: Bool) -> Slot {
        let turn = Self.yaw(seatAngles[seat])
        let isSide = seatAngles.count == 4 && seat % 2 == 1
        let local = isSide ? simd_float3(2.95, Self.height(index), 5.0) : simd_float3(4.65, Self.height(index), 3.05)
        return Slot(position: turn.act(local),
                    orientation: turn * Self.flat(faceUp: crosswise, yaw: crosswise ? .pi / 2 : 0))
    }

    // MARK: - Hareket

    private func place(_ card: Card, _ slot: Slot) {
        guard let node = cardNodes[card] else { return }
        node.removeAction(forKey: "move")
        node.simdPosition = slot.position
        node.simdOrientation = slot.orientation
    }

    private func move(_ card: Card, to slot: Slot, duration: TimeInterval, delay: TimeInterval = 0, lift: Float = 0) {
        let flight = TableKit.flight(to: slot, duration: duration, lift: lift)
        cardNodes[card]?.runAction(.sequence([.wait(duration: delay), flight]), forKey: "move")
    }

    private func pause(_ seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        try Task.checkCancellation()
    }

    // MARK: - Oyun olayları

    func configure(names: [String]) {
        hands.values.forEach { $0.removeFromParentNode() }
        hands = [:]
        self.names = names
        seatAngles = names.count == 2 ? [0, .pi] : [0, .pi / 2, .pi, -.pi / 2]
        plateRoot.childNodes.forEach { $0.removeFromParentNode() }
        plates = names.enumerated().map { seat, name in
            guard seat > 0 else { return nil }   // oyuncunun kendi tabelası yok
            let node = TableKit.nameplate(name)
            let isSide = names.count == 4 && seat % 2 == 1
            let turn = Self.yaw(seatAngles[seat])
            node.simdPosition = turn.act([0, 0.248, isSide ? 6.675 : 4.875])
            // Yazı oyuncu tarafından okunabilsin: karşıdaki düz, yandakiler kenar boyunca.
            node.simdOrientation = Self.yaw(isSide ? seatAngles[seat] : 0) * simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            plateRoot.addChildNode(node)
            return node
        }
    }

    func highlight(seat: Int?) {
        for (i, plate) in plates.enumerated() {
            plate?.geometry?.firstMaterial?.emission.contents =
                i == seat ? TableKit.activePlateGlow : NSColor.black
        }
    }

    /// Tüm kartları desteye toplar ve karıştırma hareketi yapar. `deck` alttan üste sıradadır.
    func gather(deck: [Card]) async throws {
        capturedCounts = Array(repeating: 0, count: seatAngles.count)
        setHumanHand([])
        hands.values.forEach { $0.removeAllActions(); $0.isHidden = true }
        for (i, card) in deck.enumerated() {
            move(card, to: deckSlot(i), duration: 0.45, delay: Double(i) * 0.004, lift: 0.6)
        }
        try await pause(0.75)
        for _ in 0..<2 {
            for (i, card) in deck.enumerated() {
                var slot = deckSlot(i)
                slot.position.x += i % 2 == 0 ? -0.72 : 0.72
                slot.position.y += 0.15
                slot.orientation = Self.flat(faceUp: false, yaw: i % 2 == 0 ? 0.16 : -0.04)
                move(card, to: slot, duration: 0.16)
            }
            try await pause(0.18)
            for (i, card) in deck.enumerated() {
                move(card, to: deckSlot(i), duration: 0.14, delay: Double(i) * 0.005)
            }
            try await pause(0.45)
        }
    }

    /// Yere 3 kapalı, 1 açık kart koyar.
    func dealPile(_ cards: [Card], onCard: () -> Void) async throws {
        for (i, card) in cards.enumerated() {
            move(card, to: pileSlot(i, card, faceUp: i == cards.count - 1), duration: 0.34, lift: 0.5)
            onCard()
            try await pause(0.16)
        }
        try await pause(0.25)
    }

    func deal(_ order: [(player: Int, card: Card)], onCard: () -> Void) async throws {
        let perSeat = GameEngine.cardsPerDeal
        var dealt = Array(repeating: 0, count: seatAngles.count)
        for (player, card) in order {
            move(card, to: handSlot(seat: player, index: dealt[player], count: perSeat), duration: 0.38, lift: 0.7)
            dealt[player] += 1
            onCard()
            try await pause(0.085)
        }
        try await pause(0.35)
        setHumanHand(order.filter { $0.player == 0 }.map(\.card))
    }

    /// Kartı elden ortaya atar; `remaining` oyuncunun elinde kalanlardır.
    func throwCard(_ card: Card, seat: Int, pileIndex: Int, remaining: [Card]) async throws {
        move(card, to: pileSlot(pileIndex, card, faceUp: true), duration: 0.36, lift: seat == 0 ? 0.35 : 0.8)
        if seat == 0 { setHumanHand(remaining) }
        for (i, other) in remaining.enumerated() {
            move(other, to: handSlot(seat: seat, index: i, count: remaining.count), duration: 0.28)
        }
        try await pause(0.3)
    }

    /// Yerdeki kartları önce düzeltir, sonra alan oyuncunun önüne taşır.
    /// Piştide alınan kart, gelenekte olduğu gibi destenin arasına açık ve yan konur.
    func collect(_ cards: [Card], seat: Int, isPisti: Bool) async throws {
        for (i, card) in cards.enumerated() {
            guard let node = cardNodes[card] else { continue }
            move(card, to: Slot(position: [0.1, Self.height(i) + 0.25, -0.35], orientation: node.simdOrientation),
                 duration: 0.18)
        }
        try await pause(0.2)
        for (i, card) in cards.enumerated() {
            let slot = capturedSlot(seat: seat, index: capturedCounts[seat] + i, crosswise: isPisti && i == 0)
            move(card, to: slot, duration: 0.45, delay: min(0.25, Double(i) * 0.02), lift: 0.9)
        }
        capturedCounts[seat] += cards.count
        try await pause(0.6)
    }

    // MARK: - Masaya vuran el

    /// Oyuncunun eli kartı alır, havaya kaldırır ve masaya vurur. `onImpact` tam vuruş anında çağrılır.
    func slam(_ card: Card, seat: Int, pileIndex: Int, remaining: [Card], big: Bool, onImpact: () -> Void) async throws {
        guard let cardNode = cardNodes[card] else { return }
        if seat == 0 { setHumanHand(remaining) }
        for (i, other) in remaining.enumerated() {
            move(other, to: handSlot(seat: seat, index: i, count: remaining.count), duration: 0.28)
        }

        let hand = hands[seat] ?? HandMesh.make(HandMesh.looks[names[seat]] ?? HandMesh.looks["Sen"]!)
        hands[seat] = hand
        hand.isHidden = false
        if hand.parent == nil { scene.rootNode.addChildNode(hand) }

        let target = pileSlot(pileIndex, card, faceUp: true)
        let turn = Self.yaw(seatAngles[seat])
        let grab = simd_float3(cardNode.simdPosition.x, cardNode.simdPosition.y + 0.05, cardNode.simdPosition.z)
        // Avuç kartın arkasında kalır, parmaklar kartın üstüne gelir.
        let reach = turn.act([0.12, 0, 1.15])
        let tilt = { (pitch: Float, roll: Float) in
            turn * simd_quatf(angle: pitch, axis: [1, 0, 0]) * simd_quatf(angle: roll, axis: [0, 0, 1])
        }
        let away = turn.act([1.4, 2.4, seatAngles.count == 4 && seat % 2 == 1 ? 10.5 : 9])
        let peak: Float = big ? 2.7 : 2.3
        let windup: Double = big ? 0.42 : 0.34
        let path: [HandFrame] = [
            HandFrame(time: 0, position: away, orientation: tilt(0.15, 0), eases: true),
            HandFrame(time: 0.34, position: grab + reach + [0, 0.12, 0], orientation: tilt(seat == 0 ? 0.5 : 0.1, 0), eases: true),
            HandFrame(time: 0.42, position: grab + reach + [0, 0.10, 0], orientation: tilt(seat == 0 ? 0.5 : 0.1, 0), eases: true),
            HandFrame(time: 0.42 + windup, position: target.position + reach + turn.act([0, peak, 0.7]), orientation: tilt(0.62, 0.12), eases: true),
            HandFrame(time: 0.54 + windup, position: target.position + reach + turn.act([0, peak + 0.12, 0.8]), orientation: tilt(0.68, 0.12), eases: true),
            HandFrame(time: 0.63 + windup, position: target.position + reach, orientation: tilt(0, 0), eases: false),
            HandFrame(time: 0.69 + windup, position: target.position + reach + [0, 0.09, 0], orientation: tilt(0.03, 0), eases: true),
            HandFrame(time: 0.77 + windup, position: target.position + reach, orientation: tilt(0, 0), eases: true),
            HandFrame(time: 1.25 + windup, position: target.position + reach, orientation: tilt(0, 0), eases: true),
            HandFrame(time: 1.75 + windup, position: away, orientation: tilt(0.15, 0), eases: true),
        ]
        cardNode.removeAction(forKey: "move")
        let impact = path[5].time
        start(Self.swing(path, card: cardNode, grabTime: path[1].time, impactTime: impact, reach: [-0.12, 0, -1.15], target: target), on: hand)

        try await pause(impact)
        onImpact()
        impactNode.simdPosition = [target.position.x, 0.06, target.position.z]
        impactNode.addParticleSystem(TableKit.dust(big: big))
        TableKit.shake(cameraNode, home: cameraHome, size: big ? 0.30 : 0.19)
        joltCards(except: card, height: big ? 0.34 : 0.2)
        try await pause(path[9].time - impact + 0.05)
        hand.isHidden = true
        place(card, target)
    }

    private func start(_ swing: SCNAction, on hand: SCNNode) { hand.runAction(swing, forKey: "slam") }

    /// Vuruşla masadaki bütün kartlar bir an havalanır.
    private func joltCards(except slammed: Card, height: Float) {
        for (card, node) in cardNodes where card != slammed && !humanHand.contains(card) {
            let rise = CGFloat(height * .random(in: 0.35...1)), time = Double.random(in: 0.07...0.1)
            let up = SCNAction.moveBy(x: 0, y: rise, z: 0, duration: time), down = SCNAction.moveBy(x: 0, y: -rise, z: 0, duration: time * 1.3)
            up.timingMode = .easeOut
            down.timingMode = .easeIn
            node.runAction(.sequence([up, down]))
        }
    }

    private struct HandFrame {
        let time: Double
        let position: simd_float3
        let orientation: simd_quatf
        /// Bu kareye yumuşak mı, hızlanarak (vuruş) mı gelinir.
        let eases: Bool
    }

    nonisolated private static func swing(_ path: [HandFrame], card: SCNNode, grabTime: Double, impactTime: Double,
                                          reach: simd_float3, target: Slot) -> SCNAction {
        final class State: @unchecked Sendable {
            let card: SCNNode
            var from: simd_quatf?
            init(_ card: SCNNode) { self.card = card }
        }
        let state = State(card)
        return .customAction(duration: path[path.count - 1].time) { @Sendable node, elapsed in
            let time = Double(elapsed)
            let next = path.firstIndex { $0.time > time } ?? path.count - 1
            let a = path[max(0, next - 1)], b = path[next]
            let t = Float(min(1, max(0, (time - a.time) / max(0.001, b.time - a.time))))
            let u = b.eases ? t * t * (3 - 2 * t) : t * t
            node.simdPosition = simd_mix(a.position, b.position, simd_float3(repeating: u))
            node.simdOrientation = simd_slerp(a.orientation, b.orientation, u)

            guard time >= grabTime else { return }
            let card = state.card
            if time >= impactTime {
                card.simdPosition = target.position
                card.simdOrientation = target.orientation
            } else {
                // Kart parmakların altında, elle birlikte hareket eder ve yolda açık yüzüne döner.
                let start = state.from ?? card.simdOrientation
                state.from = start
                let turned = min(1, Float((time - grabTime) / 0.3))
                card.simdPosition = node.simdPosition + node.simdOrientation.act(reach + [0, 0.02, 0])
                let lying = node.simdOrientation * path[0].orientation.inverse * target.orientation
                card.simdOrientation = simd_slerp(start, lying, turned)
            }
        }
    }

    // MARK: - Oyuncunun eli

    private func setHumanHand(_ cards: [Card]) {
        humanHand = cards
        hoveredIndex = nil
        // Görünmez tıklama yüzeyleri sabit durur; böylece kart yükselirken imleç altından kaçıp titremez.
        proxyRoot.childNodes.forEach { $0.removeFromParentNode() }
        for index in cards.indices {
            let slot = handSlot(seat: 0, index: index, count: cards.count)
            let plane = SCNPlane(width: 1.32, height: CGFloat(Self.cardSize.y) + 0.12)
            plane.firstMaterial?.colorBufferWriteMask = []
            plane.firstMaterial?.writesToDepthBuffer = false
            let node = SCNNode(geometry: plane)
            node.name = String(index)
            node.categoryBitMask = Self.proxyMask
            node.castsShadow = false
            node.simdPosition = slot.position
            node.simdOrientation = slot.orientation
            proxyRoot.addChildNode(node)
        }
    }

    /// Konuşma baloncuğunun çıkacağı nokta: oyuncunun kapalı kartlarının biraz arkası.
    func bubblePoint(seat: Int, in size: CGSize) -> CGPoint {
        guard seatAngles.indices.contains(seat) else { return .zero }
        let isSide = seatAngles.count == 4 && seat % 2 == 1
        return TableKit.project(Self.yaw(seatAngles[seat]).act([0, 0.9, isSide ? 5.4 : 4.4]), camera: cameraNode, in: size)
    }

    func setHovered(_ index: Int?) {
        let index = index.flatMap { humanHand.indices.contains($0) ? $0 : nil }
        guard index != hoveredIndex else { return }
        let old = hoveredIndex
        hoveredIndex = index
        for i in [old, index].compactMap({ $0 }) {
            var slot = handSlot(seat: 0, index: i, count: humanHand.count)
            if i == index { slot.position += slot.orientation.act([0, 0.22, 0.12]) }
            move(humanHand[i], to: slot, duration: 0.16)
        }
    }

    func humanCard(at index: Int) -> Card? {
        humanHand.indices.contains(index) ? humanHand[index] : nil
    }
}
