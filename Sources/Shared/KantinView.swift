import SceneKit
import SwiftUI

/// Kahvehane markası: pirinç, ortası çay bardaklı.
struct MarkaIcon: View {
    var size: CGFloat = 20

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(red: 1, green: 0.90, blue: 0.58), Color(red: 0.72, green: 0.48, blue: 0.14)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
            Circle().inset(by: size * 0.09).stroke(Color(red: 0.42, green: 0.25, blue: 0.05), lineWidth: max(1, size * 0.055))
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(Color(red: 0.36, green: 0.20, blue: 0.04))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "Kazanırsan 10 marka" etiketi.
struct PrizeLabel: View {
    let amount: Int

    var body: some View {
        HStack(spacing: 5) {
            MarkaIcon(size: 16)
            Text("Kazanana \(amount) marka").font(.system(size: 13, weight: .semibold)).monospacedDigit()
        }
        .foregroundStyle(gold)
    }
}

/// Kesedeki marka sayısı; tıklayınca kantin açılır.
struct WalletButton: View {
    @ObservedObject var wallet: Wallet
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                MarkaIcon(size: 21)
                Text("\(wallet.balance)").monospacedDigit().foregroundStyle(gold)
                Text("Kantin").foregroundStyle(.white.opacity(0.92))
            }
            .font(.system(size: 14, weight: .semibold, design: .serif))
            .padding(.leading, 8).padding(.trailing, 14)
            .frame(height: 36)
            .background(Capsule().fill(.black.opacity(0.5)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help("Kantin")
        .accessibilityLabel("Kantin, kesende \(wallet.balance) marka var")
    }
}

/// Kantinin fiyat listesi. Ana ekranda masa olmadığı için yalnızca demirbaş alınır.
struct KantinView: View {
    @ObservedObject var wallet: Wallet
    let message: String
    /// Alınamıyorsa nedeni; düğme soluk görünür ama basınca çaycı sebebini söyler.
    let obstacle: (KantinItem) -> String?
    let order: (KantinItem) -> Void
    let close: () -> Void

    private let columns = Array(repeating: GridItem(.fixed(196), spacing: 12), count: 4)

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture(perform: close)
            VStack(spacing: 12) {
                header
                section("Çay ocağından", KantinItem.allCases.filter { !$0.isKeepsake })
                section("Masana demirbaş", KantinItem.allCases.filter(\.isKeepsake))
            }
            .padding(22)
            .frame(width: 868)
            .background(RoundedRectangle(cornerRadius: 16).fill(LinearGradient(colors: [Color(red: 0.09, green: 0.16, blue: 0.13), Color(red: 0.05, green: 0.09, blue: 0.08)],
                                                                               startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(LinearGradient(colors: [Color(red: 0.55, green: 0.33, blue: 0.16), Color(red: 0.32, green: 0.17, blue: 0.08)],
                                                                              startPoint: .top, endPoint: .bottom), lineWidth: 9))
            .shadow(color: .black.opacity(0.7), radius: 30, y: 14)
            .foregroundStyle(.white)
            .padding(16)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 1) {
                Text("Kantin").font(.system(size: 32, weight: .black, design: .serif)).foregroundStyle(gold)
                Text("“\(message)”")
                    .font(.system(size: 14, weight: .medium, design: .serif)).italic()
                    .foregroundStyle(.white.opacity(0.85))
                    .accessibilityLabel("Çaycı: \(message)")
            }
            Spacer()
            HStack(spacing: 8) {
                MarkaIcon(size: 30)
                Text("\(wallet.balance)").font(.system(size: 26, weight: .bold, design: .serif)).monospacedDigit()
                Text("marka").font(.system(size: 14, design: .serif)).foregroundStyle(.white.opacity(0.75))
            }
            .accessibilityElement(children: .combine)
            Button("Kapat", action: close).buttonStyle(GoldButtonStyle()).keyboardShortcut(.cancelAction)
        }
    }

    private func section(_ title: String, _ items: [KantinItem]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.system(size: 16, weight: .bold, design: .serif)).foregroundStyle(.white.opacity(0.9))
            LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                ForEach(items) { item in
                    KantinCell(item: item, isOwned: wallet.keepsakes.contains(item), isAvailable: obstacle(item) == nil) { order(item) }
                }
            }
        }
    }
}

/// Oyun masasındayken açılan kantin.
struct DeskKantin: View {
    @ObservedObject var desk: KantinDesk

    var body: some View {
        ZStack {
            if desk.isOpen {
                KantinView(wallet: desk.wallet, message: desk.message, obstacle: desk.obstacle, order: desk.order) { desk.isOpen = false }
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.22), value: desk.isOpen)
    }
}

private struct KantinCell: View {
    let item: KantinItem
    let isOwned: Bool
    let isAvailable: Bool
    let order: () -> Void
    @State private var isHovering = false

    var body: some View {
        Button(action: order) {
            VStack(spacing: 2) {
                Image(decorative: KantinArt.picture(of: item), scale: 2)
                    .resizable().interpolation(.high).aspectRatio(contentMode: .fit)
                    .frame(height: 76)
                Text(item.title).font(.system(size: 15, weight: .bold, design: .serif))
                Text(item.detail).font(.system(size: 11)).foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1).minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 8).padding(.vertical, 8)
            .frame(width: 196)
            .overlay(alignment: .topTrailing) { price.padding(7) }
            .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(isHovering ? 0.13 : 0.06)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(gold.opacity(isHovering && isAvailable ? 0.9 : 0.2)))
            .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .accessibilityLabel("\(item.title), \(isOwned ? "masanda" : "\(item.price) marka")")
    }

    @ViewBuilder private var price: some View {
        if isOwned {
            Text("Masanda").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(red: 0.55, green: 1, blue: 0.6))
                .frame(height: 24)
        } else {
            HStack(spacing: 5) {
                MarkaIcon(size: 17)
                Text("\(item.price)").font(.system(size: 14, weight: .bold)).monospacedDigit()
            }
            .foregroundStyle(gold)
            .padding(.leading, 6).padding(.trailing, 9).frame(height: 24)
            .background(Capsule().fill(.black.opacity(0.35)))
            .opacity(isAvailable ? 1 : 0.45)
        }
    }
}

/// Ürünlerin listedeki resimleri: masadaki 3D modellerin stüdyo ışığında çekilmiş hali.
@MainActor
enum KantinArt {
    private static var pictures: [KantinItem: CGImage] = [:]
    private static let renderer = SCNRenderer(device: nil, options: nil)
    private static let environment = TableArt.environment()

    /// Resimleri kantin açılmadan, ekranı takmayacak aralıklarla hazırlar.
    static func prepare() async {
        for item in KantinItem.allCases where pictures[item] == nil {
            try? await Task.sleep(nanoseconds: 120_000_000)
            _ = picture(of: item)
        }
    }

    static func picture(of item: KantinItem) -> CGImage {
        if let picture = pictures[item] { return picture }
        let scene = SCNScene()
        scene.background.contents = NSColor.clear
        scene.lightingEnvironment.contents = environment
        scene.lightingEnvironment.intensity = 0.8
        let root = SCNNode()
        if item == .round {   // tepside üç çay
            for (x, z) in [(-0.52, 0.12), (0, -0.42), (0.52, 0.12)] as [(Float, Float)] {
                let tea = Props.teaGlass()
                tea.simdPosition = [x, 0, z]
                root.addChildNode(tea)
            }
        } else {
            root.addChildNode(Props.treat(item))
        }
        scene.rootNode.addChildNode(root)
        for (kind, intensity, position) in [(SCNLight.LightType.directional, 900, [-3, 6, 4]), (.directional, 420, [5, 3, 5])]
            as [(SCNLight.LightType, CGFloat, simd_float3)] {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = kind
            node.light?.intensity = intensity
            node.simdPosition = position
            node.simdLook(at: .zero)
            scene.rootNode.addChildNode(node)
        }
        let (center, radius) = root.boundingSphere
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 26
        let middle = simd_float3(center)
        let isFlat = [.nazar, .tespih, .simit, .toast].contains(item)
        let direction = simd_normalize(simd_float3(0, isFlat ? 1.5 : 0.55, 1))
        camera.simdPosition = middle + direction * radius * 4.1
        scene.rootNode.addChildNode(camera)
        camera.simdLook(at: middle)
        renderer.scene = scene
        renderer.pointOfView = camera
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: 360, height: 240), antialiasingMode: .multisampling4X)
        let picture = image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
        pictures[item] = picture
        return picture
    }
}
