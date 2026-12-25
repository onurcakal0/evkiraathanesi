import SceneKit
import SwiftUI

struct PistiView: View {
    @ObservedObject var game: GameModel
    let goToLobby: () -> Void

    var body: some View {
        ZStack {
            TableViewRepresentable(game: game).ignoresSafeArea()

            if !game.names.isEmpty && !game.showsMenu {
                TableTopBar(desk: game.desk, goToLobby: goToLobby, newGame: { game.showsMenu = true }, customize: { game.showsSettings.toggle() }) {
                    Text("Destede \(game.deckCount) kart")
                    Text("\(game.playingTo) olan alır").foregroundStyle(gold)
                }
                .padding(16)
                .frame(maxHeight: .infinity, alignment: .top)
            }

            if game.isHumanTurn && !game.showsMenu && !game.showsSettings {
                Text("Sıra sende: bir kart seç")
                    .font(.system(size: 15, weight: .semibold, design: .serif))
                    .foregroundStyle(gold)
                    .padding(.horizontal, 18).padding(.vertical, 8)
                    .background(Capsule().fill(.black.opacity(0.55)))
                    .padding(.bottom, 14)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            if !game.showsMenu {
                BubbleLayer(talk: game.talk) { [table = game.table] in table.bubblePoint(seat: $0, in: $1) }
            }

            if game.showsYazboz || game.handResult != nil, !game.showsMenu, !game.showsSettings {
                YazbozOverlay(sheet: game.yazboz, close: { game.showsYazboz = false }) {
                    if let result = game.handResult { PistiReport(game: game, result: result) }
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }

            if game.showsMenu && !game.showsSettings {
                StartMenu(game: game, goToLobby: goToLobby).transition(.opacity)
            }

            // Masa görünür kalsın diye panel sağdadır ve arka plan karartılmaz.
            if game.showsSettings {
                SettingsPanel(appearance: $game.appearance, volume: $game.volume, voices: $game.voices, showsCards: true,
                              playSample: game.playVolumeSample) { game.showsSettings = false }
                    .padding(18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            DeskKantin(desk: game.desk)
        }
        .animation(.easeOut(duration: 0.25), value: game.isHumanTurn)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: game.showsYazboz || game.handResult != nil)
        .animation(.easeOut(duration: 0.3), value: game.showsMenu)
        .animation(.easeOut(duration: 0.3), value: game.showsSettings)
    }
}

// MARK: - Açılış ekranı

private struct StartMenu: View {
    @ObservedObject var game: GameModel
    let goToLobby: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 26) {
                VStack(spacing: 4) {
                    Text("PİŞTİ")
                        .font(.system(size: 92, weight: .black, design: .serif))
                        .foregroundStyle(LinearGradient(colors: [Color(red: 1, green: 0.93, blue: 0.7), gold],
                                                        startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.6), radius: 10, y: 5)
                    Text("♣  ♦  \(game.target) puana ulaşan kazanır  ♥  ♠")
                        .font(.system(size: 16, design: .serif))
                        .foregroundStyle(.white.opacity(0.8))
                }
                VStack(spacing: 9) {
                    Text("Oyun kaçta bitsin?").font(.system(size: 15, weight: .semibold, design: .serif)).foregroundStyle(.white.opacity(0.85))
                    HStack(spacing: 10) {
                        ForEach(GameEngine.targetChoices, id: \.self) { target in
                            ChoiceChip(title: "\(target)", isOn: game.target == target) { game.target = target }
                                .frame(width: 84)
                        }
                    }
                }
                HStack(spacing: 20) {
                    modeButton(count: 2, title: "1'e 1", detail: "Tek rakip", prize: Reward.pistiWin(target: game.target, playerCount: 2))
                    modeButton(count: 4, title: "4 Kişilik", detail: "Üç rakip, herkes kendine", prize: Reward.pistiWin(target: game.target, playerCount: 4))
                }
                HStack(spacing: 14) {
                    Button("Ana Menü", action: goToLobby)
                        .buttonStyle(GoldButtonStyle(filled: false))
                    Button("Özelleştir") { game.showsSettings = true }
                        .buttonStyle(GoldButtonStyle(filled: false))
                    if game.isRunning {
                        Button("Oyuna Dön") { game.showsMenu = false }
                            .buttonStyle(GoldButtonStyle(filled: false))
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }
        }
        .contentShape(Rectangle())
    }

    private func modeButton(count: Int, title: String, detail: String, prize: Int) -> some View {
        Button { game.startGame(playerCount: count) } label: {
            VStack(spacing: 10) {
                HStack(spacing: 5) {
                    ForEach(0..<count, id: \.self) { i in
                        Image(systemName: "person.fill")
                            .foregroundStyle(i == 0 ? gold : .white.opacity(0.6))
                    }
                }
                .font(.system(size: 24))
                Text(title).font(.system(size: 27, weight: .bold, design: .serif))
                Text(detail).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                PrizeLabel(amount: prize)
            }
            .frame(width: 220, height: 170)
        }
        .buttonStyle(ModeButtonStyle())
    }
}

private struct ModeButtonStyle: ButtonStyle {
    @State private var isHovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 18)
                .fill(Color(red: 0.05, green: isHovering ? 0.36 : 0.27, blue: isHovering ? 0.22 : 0.16)))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(gold.opacity(isHovering ? 1 : 0.6), lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 18))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: isHovering)
            .onHover { isHovering = $0 }
    }
}

// MARK: - El sonu

private struct PistiReport: View {
    @ObservedObject var game: GameModel
    let result: HandResult

    var body: some View {
        HandReport(title: title, entries: result.scores.indices.map { i in
            HandReport.Entry(name: game.names[i], value: "+\(result.scores[i].total)", detail: explanation(result.scores[i]),
                             isGood: result.scores[i].total == result.scores.map(\.total).max())
        }, reward: game.reward, openKantin: game.desk.open, button: game.winner == nil ? "Sıradaki El" : "Yeni Oyun") {
            game.showsYazboz = false
            if game.winner == nil { game.continueToNextHand() } else { game.showsMenu = true }
        }
    }

    private var title: String {
        switch game.winner {
        case nil: return "El bitti"
        case 0: return "Kazandın, çaylar onlardan!"
        case let winner?: return "Oyunu \(game.names[winner]) aldı"
        }
    }

    private func explanation(_ s: HandScore) -> String {
        var parts = ["\(s.cardCount) kart" + (s.hasMostCards ? " +3" : "")]
        if s.pistis > 0 { parts.append("\(s.pistis) pişti +\(s.pistis * CaptureKind.pisti.bonus)") }
        if s.jackPistis > 0 { parts.append("valeli pişti +\(s.jackPistis * CaptureKind.jackPisti.bonus)") }
        if s.aces > 0 { parts.append("\(s.aces) as") }
        if s.jacks > 0 { parts.append("\(s.jacks) vale") }
        if s.hasClubTwo { parts.append("sinek 2 +2") }
        if s.hasDiamondTen { parts.append("karo 10 +3") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - SceneKit köprüsü

private struct TableViewRepresentable: NSViewRepresentable {
    let game: GameModel

    func makeNSView(context: Context) -> TableView {
        let view = TableView(frame: .zero)
        view.scene = game.table.scene
        view.pointOfView = game.table.cameraNode
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.isPlaying = true
        view.onHover = { [weak game] in game?.hover($0) }
        view.onClick = { [weak game] in game?.click($0) }
        view.onYazboz = { [weak game] in game?.openYazboz() }
        view.onTreat = { [weak game] in game?.desk.nibble() }
        return view
    }

    func updateNSView(_ view: TableView, context: Context) {}
}

/// Fare olaylarını oyuncunun elindeki kart sırasına çevirir.
final class TableView: SCNView {
    var onHover: ((Int?) -> Void)?
    var onClick: ((Int) -> Void)?
    var onYazboz: (() -> Void)?
    var onTreat: (() -> Void)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect],
                                  owner: self)
        addTrackingArea(area)
        tracking = area
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseMoved(with event: NSEvent) { onHover?(cardIndex(at: event)) }
    override func mouseExited(with event: NSEvent) { onHover?(nil) }
    override func mouseDown(with event: NSEvent) {
        let name = nodeName(at: event)
        if let index = name.flatMap({ Int($0) }) { onClick?(index) } else if name == "yazboz" { onYazboz?() } else if name == KantinTable.treatName { onTreat?() }
    }

    private func cardIndex(at event: NSEvent) -> Int? { nodeName(at: event).flatMap { Int($0) } }

    private func nodeName(at event: NSEvent) -> String? {
        let point = convert(event.locationInWindow, from: nil)
        let hits = hitTest(point, options: [.categoryBitMask: TableScene.proxyMask | TableScene.yazbozMask,
                                            .searchMode: SCNHitTestSearchMode.closest.rawValue])
        return hits.first?.node.name
    }
}
