import SceneKit
import SwiftUI

struct LobbyView: View {
    let scene: LobbyScene
    let wallet: Wallet
    let buy: (KantinItem) -> Bool
    let open: (AppModel.Screen) -> Void
    @State private var hovered: AppModel.Screen?
    @State private var showsKantin = false
    @State private var message = KantinDesk.greeting

    var body: some View {
        ZStack(alignment: .bottom) {
            LobbyTable(scene: scene).ignoresSafeArea().accessibilityHidden(true)
            LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: UnitPoint(x: 0.5, y: 0.62), endPoint: .bottom)
                .ignoresSafeArea().allowsHitTesting(false)

            // Ekranın sol yarısı Pişti, sağ yarısı 101: masadaki takıma da tabelaya da tıklanabilir.
            HStack(spacing: 0) {
                choice(.pisti, "Pişti", "1'e 1 ya da 4 kişi")
                choice(.okey, "101 Okey", "Tek ya da eşli")
            }
            Text("Çaylar demlendi, masa hazır")
                .font(.system(size: 15, weight: .medium, design: .serif)).italic()
                .foregroundStyle(.white.opacity(0.75))
                .padding(.bottom, 16)
                .allowsHitTesting(false)

            WalletButton(wallet: wallet) {
                message = KantinDesk.greeting
                showsKantin = true
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

            if showsKantin {
                KantinView(wallet: wallet, message: message, obstacle: obstacle, order: order) { showsKantin = false }
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.22), value: showsKantin)
        .onChange(of: hovered) { scene.focus($0) }
    }

    /// Burada masa olmadığı için yiyecek içecek gelmez; yalnızca demirbaş alınır.
    private func obstacle(_ item: KantinItem) -> String? {
        if !item.isKeepsake { return "Önce bir masaya otur, oraya getireyim." }
        if wallet.keepsakes.contains(item) { return "O zaten masanda duruyor." }
        return wallet.canAfford(item) ? nil : "Kesen yetmedi. Bir oyun al da gel."
    }

    private func order(_ item: KantinItem) {
        if let obstacle = obstacle(item) { message = obstacle } else if buy(item) { message = "Hayırlı olsun, masana koydum!" }
    }

    private func choice(_ screen: AppModel.Screen, _ title: String, _ detail: String) -> some View {
        let isOn = hovered == screen
        return Button { open(screen) } label: {
            VStack(spacing: 3) {
                Spacer()
                VStack(spacing: 2) {
                    Text(title).font(.system(size: 34, weight: .black, design: .serif))
                        .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.94, blue: 0.76), gold], startPoint: .top, endPoint: .bottom))
                    Text(detail).font(.system(size: 14, weight: .medium, design: .serif)).foregroundStyle(.white.opacity(0.85))
                }
                .frame(width: 260, height: 88)
                .background(RoundedRectangle(cornerRadius: 14)
                    .fill(LinearGradient(colors: [Color(red: 0.09, green: isOn ? 0.36 : 0.26, blue: isOn ? 0.23 : 0.17),
                                                  Color(red: 0.03, green: 0.15, blue: 0.10)], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 14).inset(by: 5).stroke(gold.opacity(isOn ? 1 : 0.6), lineWidth: 1.5))
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color(red: 0.36, green: 0.20, blue: 0.09), lineWidth: 4))
                .shadow(color: .black.opacity(0.6), radius: 12, y: 6)
                .scaleEffect(isOn ? 1.05 : 1)
                .padding(.bottom, 52)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { hovered = screen } else if hovered == screen { hovered = nil }
        }
        .animation(.easeOut(duration: 0.18), value: isOn)
        .accessibilityLabel("\(title), \(detail)")
    }
}

private struct LobbyTable: NSViewRepresentable {
    let scene: LobbyScene

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.scene = scene.scene
        view.pointOfView = scene.cameraNode
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {}
}
