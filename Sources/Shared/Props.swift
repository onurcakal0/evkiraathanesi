import AppKit
import SceneKit

/// Kıraathane eşyaları: ince belli bardak, semaver ve benzeri dönel gövdeler.
@MainActor
enum Props {
    /// Yan kesiti (yarıçap, yükseklik) dikey eksen etrafında döndürür. Kesit alttan üste, dış yüzden verilir.
    static func lathe(_ profile: [SIMD2<Float>], segments: Int = 44) -> SCNGeometry {
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], indices: [Int32] = []
        for (i, p) in profile.enumerated() {
            let before = profile[max(0, i - 1)], after = profile[min(profile.count - 1, i + 1)]
            let slope = simd_normalize(after - before)
            for s in 0...segments {
                let a = Float(s) / Float(segments) * 2 * .pi
                vertices.append(SCNVector3(p.x * cos(a), p.y, p.x * sin(a)))
                normals.append(SCNVector3(slope.y * cos(a), -slope.x, slope.y * sin(a)))
            }
        }
        let ring = Int32(segments + 1)
        for i in 0..<Int32(profile.count - 1) {
            for s in 0..<Int32(segments) {
                let a = i * ring + s, b = a + ring
                indices += [a, b, a + 1, a + 1, b, b + 1]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    static func material(_ hex: UInt32, roughness: Double, metal: Double = 0, alpha: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = NSColor(cgColor: rgb(hex))
        m.roughness.contents = roughness
        m.metalness.contents = metal
        m.transparency = alpha
        m.isDoubleSided = true
        return m
    }

    /// Catmull-Rom ile yumuşatılmış kesit.
    private static func smooth(_ points: [SIMD2<Float>], steps: Int = 7) -> [SIMD2<Float>] {
        var result: [SIMD2<Float>] = []
        for i in 0..<points.count - 1 {
            let a = points[max(0, i - 1)], b = points[i], c = points[i + 1], d = points[min(points.count - 1, i + 2)]
            for s in 0..<steps {
                let t = Float(s) / Float(steps)
                let m1 = (c - a) * 0.5, m2 = (d - b) * 0.5
                let h1 = 2 * t * t * t - 3 * t * t + 1, h2 = t * t * t - 2 * t * t + t
                let h3 = -2 * t * t * t + 3 * t * t, h4 = t * t * t - t * t
                result.append(h1 * b + h2 * m1 + h3 * c + h4 * m2)
            }
        }
        return result + [points[points.count - 1]]
    }

    private static let glassShape: [SIMD2<Float>] = [[0.17, 0.05], [0.235, 0.12], [0.245, 0.24], [0.185, 0.42], [0.20, 0.60], [0.265, 0.80]]

    /// Tabağıyla ince belli bardak; yaklaşık 0,85 birim yüksek.
    /// `level` içeceğin doluluğudur (0-1).
    static func teaGlass(withSaucer: Bool = true, isFull: Bool = true, steams: Bool = false, level: Float = 1,
                         color: UInt32 = 0xA62A08, glow: UInt32 = 0x4A0E02) -> SCNNode {
        let root = SCNNode()
        if withSaucer {
            let plate = lathe([[0.28, 0], [0.46, 0.075], [0.48, 0.09], [0.46, 0.085], [0.30, 0.03], [0.22, 0.015], [0, 0.015]])
            plate.materials = [material(0xF4EFE6, roughness: 0.25)]
            root.addChildNode(SCNNode(geometry: plate))
            let band = lathe([[0.445, 0.087], [0.40, 0.071]])
            band.materials = [material(0xB3202A, roughness: 0.3)]
            root.addChildNode(SCNNode(geometry: band))
            let spoon = SCNNode(geometry: SCNCapsule(capRadius: 0.018, height: 0.62))
            spoon.geometry?.materials = [material(0xC9CCD2, roughness: 0.2, metal: 1)]
            spoon.simdPosition = [0.34, 0.11, 0.10]
            spoon.simdOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0]) * simd_quatf(angle: 0.25, axis: [0, 0, 1])
            root.addChildNode(spoon)
        }
        if isFull && level > 0 {
            var tea = smooth(glassShape).map { SIMD2($0.x - 0.018, $0.y + 0.012) }.filter { $0.y < 0.10 + 0.60 * level }
            tea.insert([0, tea[0].y], at: 0)
            tea.append([0, tea[tea.count - 1].y])
            let geometry = lathe(tea)
            let liquid = material(color, roughness: 0.12)
            liquid.emission.contents = NSColor(cgColor: rgb(glow))
            geometry.materials = [liquid]
            root.addChildNode(SCNNode(geometry: geometry))
        }
        let glass = lathe([[0, 0.05]] + smooth(glassShape))
        // Cam yalnızca parlamalarıyla görünür; içindeki çayı örtmez.
        let clear = SCNMaterial()
        clear.lightingModel = .blinn
        clear.diffuse.contents = NSColor(srgbRed: 0.93, green: 0.97, blue: 1, alpha: 1)
        clear.specular.contents = NSColor.white
        clear.shininess = 0.9
        clear.transparency = isFull ? 0.16 : 0.26
        clear.transparencyMode = .singleLayer
        clear.isDoubleSided = true
        clear.writesToDepthBuffer = false
        glass.materials = [clear]
        let glassNode = SCNNode(geometry: glass)
        glassNode.renderingOrder = 5
        glassNode.castsShadow = !isFull
        root.addChildNode(glassNode)
        let rim = SCNTorus(ringRadius: 0.265, pipeRadius: 0.007)
        rim.materials = [material(0xE8C766, roughness: 0.25, metal: 0.8)]
        let rimNode = SCNNode(geometry: rim)
        rimNode.simdPosition = [0, 0.80, 0]
        root.addChildNode(rimNode)

        if steams {
            let steam = SCNParticleSystem()
            steam.particleImage = TableArt.softDot()
            steam.birthRate = 9
            steam.warmupDuration = 3
            steam.particleLifeSpan = 2.6
            steam.particleLifeSpanVariation = 0.6
            steam.emitterShape = SCNCylinder(radius: 0.12, height: 0.01)
            steam.emittingDirection = SCNVector3(0, 1, 0)
            steam.spreadingAngle = 9
            steam.particleVelocity = 0.42
            steam.particleVelocityVariation = 0.12
            steam.particleSize = 0.22
            steam.particleSizeVariation = 0.08
            steam.particleColor = NSColor(white: 1, alpha: 0.16)
            steam.blendMode = .alpha
            steam.isLightingEnabled = false
            let fade = CAKeyframeAnimation()
            fade.values = [0, 1, 0.6, 0]
            let grow = CABasicAnimation()
            grow.fromValue = 0.12
            grow.toValue = 0.42
            steam.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade),
                                         .size: SCNParticlePropertyController(animation: grow)]
            let emitter = SCNNode()
            emitter.simdPosition = [0, 0.74, 0]
            emitter.addParticleSystem(steam)
            root.addChildNode(emitter)
        }
        return root
    }

    static func samovar() -> SCNNode {
        let root = SCNNode()
        let brass = material(0xE2AC45, roughness: 0.3, metal: 0.55)
        let body = lathe(smooth([[0.42, 0], [0.46, 0.08], [0.20, 0.22], [0.24, 0.34], [0.52, 0.55], [0.60, 0.95], [0.55, 1.35], [0.40, 1.52],
                                 [0.22, 1.60], [0.20, 1.86], [0.28, 1.92]]))
        body.materials = [brass]
        root.addChildNode(SCNNode(geometry: body))
        let pot = lathe(smooth([[0.12, 1.92], [0.30, 2.02], [0.33, 2.20], [0.20, 2.36], [0.05, 2.42], [0.06, 2.50], [0, 2.54]]))
        pot.materials = [material(0xF4EFE6, roughness: 0.2)]
        root.addChildNode(SCNNode(geometry: pot))
        for side in [Float(-1), 1] {
            let handle = SCNNode(geometry: SCNTorus(ringRadius: 0.16, pipeRadius: 0.028))
            handle.geometry?.materials = [brass]
            handle.simdPosition = [side * 0.66, 1.08, 0]
            handle.simdOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
            root.addChildNode(handle)
        }
        let tap = SCNNode(geometry: SCNCylinder(radius: 0.035, height: 0.34))
        tap.geometry?.materials = [brass]
        tap.simdPosition = [0, 0.62, 0.66]
        tap.simdOrientation = simd_quatf(angle: .pi / 2, axis: [1, 0, 0])
        root.addChildNode(tap)
        return root
    }

    /// Ucu açılmış kurşun kalem; X ekseni boyunca yatar.
    static func pencil() -> SCNNode {
        let root = SCNNode()
        func part(_ geometry: SCNGeometry, _ hex: UInt32, _ x: Float) {
            geometry.materials = [material(hex, roughness: 0.5)]
            let node = SCNNode(geometry: geometry)
            node.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [0, 0, 1])
            node.simdPosition = [x, 0.045, 0]
            root.addChildNode(node)
        }
        part(SCNCylinder(radius: 0.04, height: 0.95), 0xD9A21B, 0)
        part(SCNCone(topRadius: 0.008, bottomRadius: 0.04, height: 0.14), 0xE8CFA0, 0.545)
        part(SCNCone(topRadius: 0, bottomRadius: 0.014, height: 0.05), 0x222222, 0.60)
        part(SCNCylinder(radius: 0.041, height: 0.08), 0xC0503C, -0.51)
        return root
    }
}
