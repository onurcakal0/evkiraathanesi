import AppKit
import SceneKit

/// Bir kartın veya taşın masadaki hedef konumu, yönü ve ölçeği.
struct Slot: Equatable {
    var position: simd_float3
    var orientation: simd_quatf
    var scale: Float = 1
}

/// İki oyunun ortak 3D parçaları: oda, ışık, masa, kamera ve kavisli hareket.
@MainActor
enum TableKit {
    static let activePlateGlow = NSColor(srgbRed: 0.55, green: 0.36, blue: 0.05, alpha: 1)

    static func addRoom(to scene: SCNScene) {
        scene.background.contents = TableArt.room()
        scene.lightingEnvironment.contents = TableArt.environment()
        scene.lightingEnvironment.intensity = 0.75
    }

    static func addCamera(_ node: SCNNode, to scene: SCNScene, position: simd_float3, target: simd_float3) {
        let camera = SCNCamera()
        camera.fieldOfView = 42
        camera.zNear = 0.5
        camera.zFar = 60
        node.camera = camera
        node.simdPosition = position
        node.simdLook(at: target)
        scene.rootNode.addChildNode(node)
    }

    static func addLights(to scene: SCNScene) {
        let key = SCNLight()
        key.type = .spot
        key.color = NSColor(srgbRed: 1, green: 0.95, blue: 0.86, alpha: 1)
        key.intensity = 740
        key.spotInnerAngle = 30
        key.spotOuterAngle = 86
        key.castsShadow = true
        key.shadowMode = .forward
        key.shadowMapSize = CGSize(width: 4096, height: 4096)
        key.shadowSampleCount = 24
        key.shadowRadius = 7
        key.shadowBias = 1.2
        key.shadowColor = NSColor(white: 0, alpha: 0.62)
        key.zNear = 3
        key.zFar = 25
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.simdPosition = [-3.2, 11.5, 2.2]
        keyNode.simdLook(at: [0, 0, 0])
        scene.rootNode.addChildNode(keyNode)

        let fill = SCNLight()
        fill.type = .directional
        fill.intensity = 190
        fill.color = NSColor(srgbRed: 0.88, green: 0.93, blue: 1, alpha: 1)
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.simdPosition = [4, 7, 10]
        fillNode.simdLook(at: [0, 0, 0])
        scene.rootNode.addChildNode(fillNode)
    }

    /// `half` çuhanın yarı boyutlarıdır; ahşap kenar bunun dışına eklenir.
    static func addTable(to scene: SCNScene, half: SIMD2<Double>, felt: SCNMaterial, wood: SCNMaterial, appearance: Appearance) {
        let half = CGPoint(x: half.x, y: half.y)
        let rail: CGFloat = 0.75

        let feltPlane = SCNPlane(width: half.x * 2 + 0.2, height: half.y * 2 + 0.2)
        feltPlane.cornerRadius = 1.0
        feltPlane.cornerSegmentCount = 16
        felt.lightingModel = .physicallyBased
        felt.diffuse.contents = TableArt.felt(appearance.felt)
        felt.diffuse.mipFilter = .linear
        felt.diffuse.maxAnisotropy = 16
        felt.roughness.contents = 1.0
        felt.metalness.contents = 0.0
        feltPlane.materials = [felt]
        let feltNode = SCNNode(geometry: feltPlane)
        feltNode.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        scene.rootNode.addChildNode(feltNode)

        let outer = NSRect(x: -half.x - rail, y: -half.y - rail, width: 2 * (half.x + rail), height: 2 * (half.y + rail))
        let inner = NSRect(x: -half.x, y: -half.y, width: 2 * half.x, height: 2 * half.y)
        let ring = NSBezierPath(roundedRect: outer, xRadius: 1.65, yRadius: 1.65)
        ring.append(NSBezierPath(roundedRect: inner, xRadius: 0.95, yRadius: 0.95))
        ring.windingRule = NSBezierPath.WindingRule.evenOdd
        ring.flatness = 0.005
        let frame = SCNShape(path: ring, extrusionDepth: 0.75)
        frame.chamferRadius = 0.13
        wood.lightingModel = .physicallyBased
        wood.diffuse.contents = TableArt.wood(appearance.wood)
        wood.diffuse.wrapS = .repeat
        wood.diffuse.wrapT = .repeat
        wood.diffuse.mipFilter = .linear
        wood.diffuse.maxAnisotropy = 16
        wood.roughness.contents = 0.34
        wood.metalness.contents = 0.0
        // Doku koordinatı doğrudan dünya konumundan gelir: damarlar her kenarda kenar boyunca akar.
        wood.shaderModifiers = [.geometry: """
        float3 p = _geometry.position.xyz;
        float2 q = abs(p.xy);
        bool sideRail = (q.x - \(half.x)) > (q.y - \(half.y));
        float across = sideRail ? p.x : p.y;
        float along = sideRail ? p.y : p.x;
        _geometry.texcoords[0] = float2(along * 0.16, (across + p.z) * 0.42);
        """]
        frame.materials = [wood]
        let frameNode = SCNNode(geometry: frame)
        frameNode.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
        frameNode.simdPosition = [0, -0.14, 0]
        scene.rootNode.addChildNode(frameNode)
    }

    static func nameplate(_ name: String) -> SCNNode {
        let plane = SCNPlane(width: 1.9, height: 0.445)
        plane.cornerRadius = 0.09
        let brass = SCNMaterial()
        brass.lightingModel = .physicallyBased
        brass.diffuse.contents = TableArt.nameplate(name)
        brass.diffuse.mipFilter = .linear
        brass.diffuse.maxAnisotropy = 16
        brass.metalness.contents = 0.15
        brass.roughness.contents = 0.4
        brass.emission.contents = NSColor.black
        plane.materials = [brass]
        return SCNNode(geometry: plane)
    }

    /// Kavisli uçuş. Kapanış SceneKit'in çizim iş parçacığında çalıştığı için MainActor'a bağlı değildir.
    nonisolated static func flight(to slot: Slot, duration: TimeInterval, lift: Float) -> SCNAction {
        final class Start: @unchecked Sendable { var slot: Slot? }
        let start = Start()
        let fly = SCNAction.customAction(duration: duration) { @Sendable node, elapsed in
            let from = start.slot ?? Slot(position: node.simdPosition, orientation: node.simdOrientation,
                                         scale: node.simdScale.x)
            start.slot = from
            let t = min(1, max(0, Float(elapsed) / Float(duration)))
            let eased = 1 - pow(1 - t, 3)
            var position = simd_mix(from.position, slot.position, simd_float3(repeating: eased))
            position.y += lift * 4 * eased * (1 - eased)
            node.simdPosition = position
            node.simdOrientation = simd_slerp(from.orientation, slot.orientation, eased)
            node.simdScale = simd_float3(repeating: from.scale + (slot.scale - from.scale) * eased)
        }
        let settle = SCNAction.run { @Sendable node in
            node.simdPosition = slot.position
            node.simdOrientation = slot.orientation
            node.simdScale = simd_float3(repeating: slot.scale)
        }
        return .sequence([fly, settle])
    }

    /// Dünya noktasının, verilen boyuttaki görünümde SwiftUI koordinatı (sol üst köken).
    static func project(_ point: simd_float3, camera node: SCNNode, in size: CGSize) -> CGPoint {
        guard let camera = node.camera, size.height > 0 else { return .zero }
        let p = simd_mul(node.simdWorldTransform.inverse, simd_float4(point, 1))
        let half = camera.projectionDirection == .horizontal ? size.width / 2 : size.height / 2
        let scale = half / tan(camera.fieldOfView * .pi / 360) / CGFloat(-p.z)
        return CGPoint(x: size.width / 2 + CGFloat(p.x) * scale, y: size.height / 2 - CGFloat(p.y) * scale)
    }

    /// Masaya vurunca kalkan toz halkası.
    static func dust(big: Bool) -> SCNParticleSystem {
        let system = SCNParticleSystem()
        system.particleImage = TableArt.softDot()
        system.birthRate = big ? 700 : 420
        system.emissionDuration = 0.07
        system.loops = false
        system.particleLifeSpan = 0.75
        system.particleLifeSpanVariation = 0.3
        system.emitterShape = SCNTorus(ringRadius: 0.95, pipeRadius: 0.05)
        system.birthLocation = .surface
        system.birthDirection = .surfaceNormal
        system.particleVelocity = big ? 4.6 : 3.4
        system.particleVelocityVariation = 1.6
        system.dampingFactor = 3.4
        system.particleSize = 0.26
        system.particleSizeVariation = 0.12
        system.particleColor = NSColor(srgbRed: 0.93, green: 0.88, blue: 0.76, alpha: 0.10)
        system.blendMode = .alpha
        system.isLightingEnabled = false
        let fade = CAKeyframeAnimation()
        fade.values = [1, 0.7, 0]
        system.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        return system
    }

    static func shake(_ node: SCNNode, home: simd_float3, size: Float) {
        let steps = 9
        var moves = (0..<steps).map { i -> SCNAction in
            let amount = size * pow(1 - Float(i) / Float(steps), 1.6)
            let offset = simd_float3(i % 2 == 0 ? amount * 0.5 : -amount * 0.5, i % 2 == 0 ? -amount : amount * 0.8, 0)
            return .move(to: SCNVector3(home + offset), duration: 0.042)
        }
        moves.append(.move(to: SCNVector3(home), duration: 0.05))
        node.runAction(.sequence(moves), forKey: "shake")
    }
}
