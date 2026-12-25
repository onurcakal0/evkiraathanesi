import AppKit
import SceneKit

/// Masaya kart vuran el: yumuşak birleşen kapsüllerden (SDF) tek parça organik bir ağ üretir.
///
/// Sağ el, avuç aşağı; parmaklar -Z, bilek +Z yönündedir. Orijin avucun ortasında, masaya değen hizadadır.
enum HandMesh {
    private struct Capsule {
        let a: simd_float3, b: simd_float3
        let ra: Float, rb: Float
    }

    struct Look {
        let skin: NSColor
        let sleeve: NSColor
        let cuff: NSColor
        var isSlim = false
    }

    /// Sıradaki oturma yerine göre eller: sen, Elif, Kemal, Murat.
    static let looks: [String: Look] = [
        "Sen": Look(skin: NSColor(srgbRed: 0.87, green: 0.66, blue: 0.52, alpha: 1),
                    sleeve: NSColor(srgbRed: 0.16, green: 0.24, blue: 0.40, alpha: 1), cuff: NSColor(white: 0.92, alpha: 1)),
        "Elif": Look(skin: NSColor(srgbRed: 0.93, green: 0.75, blue: 0.63, alpha: 1),
                     sleeve: NSColor(srgbRed: 0.62, green: 0.13, blue: 0.20, alpha: 1),
                     cuff: NSColor(srgbRed: 0.50, green: 0.09, blue: 0.15, alpha: 1), isSlim: true),
        "Kemal": Look(skin: NSColor(srgbRed: 0.78, green: 0.56, blue: 0.42, alpha: 1),
                      sleeve: NSColor(srgbRed: 0.30, green: 0.30, blue: 0.32, alpha: 1), cuff: NSColor(white: 0.86, alpha: 1)),
        "Murat": Look(skin: NSColor(srgbRed: 0.82, green: 0.60, blue: 0.46, alpha: 1),
                      sleeve: NSColor(srgbRed: 0.33, green: 0.22, blue: 0.13, alpha: 1),
                      cuff: NSColor(srgbRed: 0.72, green: 0.66, blue: 0.52, alpha: 1)),
    ]

    @MainActor
    static func make(_ look: Look) -> SCNNode {
        let node = SCNNode()
        let skin = SCNMaterial()
        skin.lightingModel = .physicallyBased
        skin.diffuse.contents = look.skin.blended(withFraction: 0.22, of: .black)
        skin.roughness.contents = 0.52
        skin.metalness.contents = 0.0
        let mesh = surface(girth: look.isSlim ? 0.86 : 1)
        mesh.materials = [skin]
        node.addChildNode(SCNNode(geometry: mesh))

        func cloth(_ color: NSColor) -> SCNMaterial {
            let m = SCNMaterial()
            m.lightingModel = .physicallyBased
            m.diffuse.contents = color
            m.roughness.contents = 0.95
            m.metalness.contents = 0.0
            return m
        }
        func tube(_ bottom: CGFloat, _ top: CGFloat, from z: Float, length: CGFloat, _ color: NSColor) {
            let cone = SCNCone(topRadius: bottom, bottomRadius: top, height: length)
            cone.radialSegmentCount = 40
            cone.materials = [cloth(color)]
            let tube = SCNNode(geometry: cone)
            tube.simdOrientation = simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
            tube.simdScale = [1, 1, 0.82]
            tube.simdPosition = [0, 0.36, z + Float(length) / 2]
            node.addChildNode(tube)
        }
        let girth: CGFloat = look.isSlim ? 0.88 : 1
        tube(0.47 * girth, 0.50 * girth, from: 1.62, length: 0.42, look.cuff)
        tube(0.55 * girth, 0.95 * girth, from: 1.90, length: 9, look.sleeve)
        return node
    }

    // MARK: - Biçim

    private static func capsules(girth g: Float) -> [Capsule] {
        var parts: [Capsule] = []
        // Parmak: kök, yön (derece), boğum boyları, kalınlık
        let fingers: [(root: simd_float3, angle: Float, lengths: [Float], radius: Float)] = [
            ([-0.50, 0.27, -0.42], 9, [0.50, 0.33, 0.26], 0.150),
            ([-0.16, 0.30, -0.54], 2, [0.56, 0.38, 0.27], 0.157),
            ([0.17, 0.29, -0.49], -4, [0.51, 0.35, 0.26], 0.150),
            ([0.47, 0.25, -0.33], -13, [0.39, 0.26, 0.23], 0.130),
        ]
        for finger in fingers {
            var point = finger.root, radius = finger.radius * g
            let yaw = finger.angle * .pi / 180
            for (i, length) in finger.lengths.enumerated() {
                // İlk boğum hafif yukarı kavisli, sonrakiler masaya iner.
                let pitch: Float = [0.02, -0.20, -0.17][i]
                let direction = simd_float3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
                let next = point + length * direction
                parts.append(Capsule(a: point, b: next, ra: radius, rb: radius * 0.9))
                point = next
                radius *= 0.9
            }
            // Tarak kemiği: bilekten parmak köküne
            parts.append(Capsule(a: [finger.root.x * 0.45, 0.34, 1.0], b: finger.root, ra: 0.25 * g, rb: 0.185 * g))
        }
        // Avuç dolgusu, başparmak, bilek
        parts.append(Capsule(a: [-0.27, 0.22, 0.62], b: [-0.30, 0.22, 0.0], ra: 0.27 * g, rb: 0.22 * g))
        parts.append(Capsule(a: [0.30, 0.22, 0.66], b: [0.30, 0.22, 0.0], ra: 0.26 * g, rb: 0.21 * g))
        parts.append(Capsule(a: [-0.28, 0.24, 0.82], b: [-0.74, 0.22, 0.30], ra: 0.25 * g, rb: 0.19 * g))
        parts.append(Capsule(a: [-0.74, 0.22, 0.30], b: [-0.95, 0.19, -0.08], ra: 0.18 * g, rb: 0.155 * g))
        parts.append(Capsule(a: [-0.95, 0.19, -0.08], b: [-1.00, 0.16, -0.36], ra: 0.152 * g, rb: 0.125 * g))
        parts.append(Capsule(a: [-0.11, 0.35, 0.95], b: [-0.13, 0.36, 2.2], ra: 0.27 * g, rb: 0.29 * g))
        parts.append(Capsule(a: [0.13, 0.35, 0.95], b: [0.13, 0.36, 2.2], ra: 0.26 * g, rb: 0.29 * g))
        return parts
    }

    private static func distance(_ p: simd_float3, _ parts: [Capsule]) -> Float {
        var result: Float = 10
        for c in parts {
            let ab = c.b - c.a, ap = p - c.a
            let t = min(1, max(0, simd_dot(ap, ab) / simd_length_squared(ab)))
            let d = simd_length(ap - t * ab) - (c.ra + (c.rb - c.ra) * t)
            // Yumuşak birleşim: komşu boğumlar ve avuç tek deri gibi kaynaşır.
            let k: Float = 0.085
            let h = max(k - abs(result - d), 0) / k
            result = min(result, d) - h * h * k * 0.25
        }
        return result
    }

    /// "Surface nets": işaret değiştiren her hücreye bir köşe, her kenara bir dörtgen.
    private static func surface(girth: Float) -> SCNGeometry {
        let parts = capsules(girth: girth)
        let cell: Float = 0.042
        let low = simd_float3(-1.28, -0.08, -1.92), high = simd_float3(0.98, 0.78, 2.1)
        let n = SIMD3<Int>(Int((high.x - low.x) / cell), Int((high.y - low.y) / cell), Int((high.z - low.z) / cell))
        func at(_ x: Int, _ y: Int, _ z: Int) -> Int { x + (n.x + 1) * (y + (n.y + 1) * z) }
        func point(_ x: Int, _ y: Int, _ z: Int) -> simd_float3 { low + cell * simd_float3(Float(x), Float(y), Float(z)) }

        var field = [Float](repeating: 0, count: (n.x + 1) * (n.y + 1) * (n.z + 1))
        for z in 0...n.z { for y in 0...n.y { for x in 0...n.x { field[at(x, y, z)] = distance(point(x, y, z), parts) } } }

        var vertices: [SCNVector3] = [], normals: [SCNVector3] = []
        var cellVertex = [Int32](repeating: -1, count: field.count)
        let corners = (0..<8).map { ($0 & 1, $0 >> 1 & 1, $0 >> 2) }
        for z in 0..<n.z { for y in 0..<n.y { for x in 0..<n.x {
            var sum = simd_float3.zero, count: Float = 0
            for i in 0..<8 { for axis in 0..<3 where i >> axis & 1 == 0 {
                let a = corners[i], b = corners[i | 1 << axis]
                let da = field[at(x + a.0, y + a.1, z + a.2)], db = field[at(x + b.0, y + b.1, z + b.2)]
                guard (da < 0) != (db < 0) else { continue }
                sum += simd_mix(point(x + a.0, y + a.1, z + a.2), point(x + b.0, y + b.1, z + b.2),
                                simd_float3(repeating: da / (da - db)))
                count += 1
            } }
            guard count > 0 else { continue }
            let p = sum / count, e: Float = 0.012
            let normal = simd_normalize(simd_float3(
                distance(p + [e, 0, 0], parts) - distance(p - [e, 0, 0], parts),
                distance(p + [0, e, 0], parts) - distance(p - [0, e, 0], parts),
                distance(p + [0, 0, e], parts) - distance(p - [0, 0, e], parts)))
            cellVertex[at(x, y, z)] = Int32(vertices.count)
            vertices.append(SCNVector3(p))
            normals.append(SCNVector3(normal))
        } } }

        var indices: [Int32] = []
        func quad(_ a: Int, _ b: Int, _ c: Int, _ d: Int, _ flip: Bool) {
            let v = [a, b, c, d].map { cellVertex[$0] }
            guard v.allSatisfy({ $0 >= 0 }) else { return }
            indices += flip ? [v[0], v[2], v[1], v[0], v[3], v[2]] : [v[0], v[1], v[2], v[0], v[2], v[3]]
        }
        for z in 1..<n.z { for y in 1..<n.y { for x in 1..<n.x {
            let inside = field[at(x, y, z)] < 0
            if inside != (field[at(x + 1, y, z)] < 0) { quad(at(x, y - 1, z - 1), at(x, y, z - 1), at(x, y, z), at(x, y - 1, z), !inside) }
            if inside != (field[at(x, y + 1, z)] < 0) { quad(at(x - 1, y, z - 1), at(x - 1, y, z), at(x, y, z), at(x, y, z - 1), !inside) }
            if inside != (field[at(x, y, z + 1)] < 0) { quad(at(x - 1, y - 1, z), at(x, y - 1, z), at(x, y, z), at(x - 1, y, z), !inside) }
        } } }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }
}
