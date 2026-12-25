import SwiftUI

struct OkeyGameView: View {
    @ObservedObject var game: OkeyModel
    let goToLobby: () -> Void

    var body: some View {
        ZStack {
            OkeyTableRepresentable(game: game).ignoresSafeArea()

            if !game.showsSetup {
                if game.isAssisted { RackSideButtons(game: game) }
                TableTopBar(desk: game.desk, goToLobby: goToLobby, newGame: { game.showsSetup = true }, customize: { game.showsSettings.toggle() }) {
                    Text("\(max(1, game.engine.handNumber)). el / \(game.engine.settings.hands)")
                    Text("Ortada \(game.engine.stock.count) taş")
                    if game.engine.settings.isFolding {
                        Text("Baraj \(game.engine.seriesBar) · \(game.engine.pairsBar) çift").foregroundStyle(gold)
                    }
                }
                    .padding(16)
                    .frame(maxHeight: .infinity, alignment: .top)
                OkeyMessages(game: game)
                    .padding(.top, 60)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                OkeyActionBar(game: game)
                    .padding(.bottom, 12)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                BubbleLayer(talk: game.talk) { [table = game.table] in table.bubblePoint(seat: $0, in: $1) }
                if let announcement = game.announcement {
                    AnnouncementBanner(announcement: announcement)
                        .id(announcement.id)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }

            if game.showsYazboz || game.results != nil, !game.showsSetup, !game.showsSettings {
                YazbozOverlay(sheet: game.yazboz, close: { game.showsYazboz = false }) {
                    if let results = game.results { OkeyReport(game: game, results: results) }
                }
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }

            if game.showsSetup && !game.showsSettings {
                OkeySetup(game: game, goToLobby: goToLobby).transition(.opacity)
            }

            if game.showsSettings {
                SettingsPanel(appearance: $game.appearance, volume: $game.volume, voices: $game.voices, showsCards: false,
                              playSample: game.playVolumeSample) { game.showsSettings = false }
                    .frame(maxHeight: 442)
                    .padding(18)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }

            DeskKantin(desk: game.desk)
        }
        .animation(.easeOut(duration: 0.25), value: game.toast)
        .animation(.easeOut(duration: 0.25), value: game.announcement)
        .animation(.spring(response: 0.38, dampingFraction: 0.8), value: game.showsYazboz || game.results != nil)
        .animation(.easeOut(duration: 0.3), value: game.showsSetup)
        .animation(.easeOut(duration: 0.3), value: game.showsSettings)
    }
}

// MARK: - Kurulum ekranı

struct OkeySetup: View {
    @ObservedObject var game: OkeyModel
    let goToLobby: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 22) {
                Text("101 Okey").font(.system(size: 46, weight: .black, design: .serif)).foregroundStyle(gold)

                VStack(alignment: .leading, spacing: 18) {
                    choice("Kaç el dönelim?", "Son elde cezası en az olan kazanır.",
                           OkeySettings.handChoices.map { ("\($0) El", $0) }, $game.settings.hands)
                    choice("Tek mi, eşli mi?", game.settings.isTeam ? "Karşındaki Kemal eşin; cezalar Biz ve Onlar diye yazılır."
                                                              : "Herkes kendi hesabına.",
                           [("Tekli", false), ("Eşli", true)], $game.settings.isTeam)
                    choice("Yardım olsun mu?", game.settings.isAssisted ? "Istaka dizilir, okey ters durur, işlekler tek düğmeyle işlenir."
                                                                    : "Hesap da dizmek de sende. Çift tıkladığın taş ters döner.",
                           [("Yardımlı", true), ("Yardımsız", false)], $game.settings.isAssisted)
                    choice("Katlama", game.settings.isFolding ? "Sonraki açan, son açılanın üstüne çıkmak zorunda."
                                                              : "Baraj hep 101 ya da 5 çift.",
                           [("Katlamasız", false), ("Katlamalı", true)], $game.settings.isFolding)
                }

                PrizeLabel(amount: Reward.okeyWin(hands: game.settings.hands))
                HStack(spacing: 14) {
                    Button("Ana Menü", action: goToLobby).buttonStyle(GoldButtonStyle(filled: false))
                    if game.isRunning {
                        Button("Masaya Dön") { game.showsSetup = false }
                            .buttonStyle(GoldButtonStyle(filled: false))
                            .keyboardShortcut(.cancelAction)
                    }
                    Button(game.isRunning ? "Baştan Dağıt" : "Masaya Otur") { game.startGame() }
                        .buttonStyle(GoldButtonStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
            .foregroundStyle(.white)
            .padding(34)
            .background(RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.09, green: 0.06, blue: 0.04).opacity(0.94)))
            .overlay(RoundedRectangle(cornerRadius: 24).stroke(gold.opacity(0.55), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.6), radius: 30, y: 12)
            .fixedSize()
        }
        .contentShape(Rectangle())
    }

    private func choice<Value: Hashable>(_ title: String, _ detail: String, _ options: [(String, Value)],
                                         _ selection: Binding<Value>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.system(size: 15, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(options, id: \.1) { name, value in
                    ChoiceChip(title: name, isOn: selection.wrappedValue == value) { selection.wrappedValue = value }
                }
            }
            Text(detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.65))
        }
        .frame(width: 440)
    }
}

// MARK: - Istakanın yanları

private struct RackSideButtons: View {
    @ObservedObject var game: OkeyModel

    var body: some View {
        GeometryReader { geometry in
            button("Seri\nDiz") { game.sortSeries() }.position(inside(game.table.rackSide(isLeft: true, in: geometry.size), geometry.size))
            button("Çift\nDiz") { game.sortPairs() }.position(inside(game.table.rackSide(isLeft: false, in: geometry.size), geometry.size))
        }
    }

    private func inside(_ point: CGPoint, _ size: CGSize) -> CGPoint {
        CGPoint(x: min(max(point.x, 32), size.width - 32), y: point.y)
    }

    private func button(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .bold, design: .serif))
                .multilineTextAlignment(.center)
                .foregroundStyle(Color(red: 1, green: 0.9, blue: 0.66))
                .frame(width: 50, height: 78)
                .background(RoundedRectangle(cornerRadius: 9)
                    .fill(LinearGradient(colors: [Color(red: 0.50, green: 0.29, blue: 0.14), Color(red: 0.29, green: 0.15, blue: 0.07)],
                                         startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(gold.opacity(0.7), lineWidth: 1.5))
                .shadow(color: .black.opacity(0.5), radius: 4, y: 3)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title.replacingOccurrences(of: "\n", with: " "))
    }
}

// MARK: - Mesajlar

private struct OkeyMessages: View {
    @ObservedObject var game: OkeyModel

    var body: some View {
        VStack(spacing: 8) {
            if game.isHumanTurn {
                pill(game.canDraw ? "Sıra sende: ortadan çek ya da yandan al" : "At bakalım taşını", color: gold, fill: .black.opacity(0.62))
            }
            if let toast = game.toast {
                pill(toast.text, color: .white, fill: Color(red: 0.62, green: 0.1, blue: 0.1).opacity(0.92))
                    .id(toast.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
    }

    private func pill(_ text: String, color: Color, fill: Color) -> some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold, design: .serif))
            .foregroundStyle(color)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 18).fill(fill))
            .frame(maxWidth: 430)
    }
}

/// Kritik an yazısı: arkasına doğru kalınlaşan, öne devrilerek gelen kabartma harfler.
private struct AnnouncementBanner: View {
    let announcement: OkeyModel.Announcement
    @State private var isShown = false

    private var isPenalty: Bool { announcement.tone == .penalty }
    private var face: [Color] {
        isPenalty ? [Color(red: 1, green: 0.72, blue: 0.62), Color(red: 0.90, green: 0.16, blue: 0.13)]
                  : [Color(red: 1, green: 0.96, blue: 0.78), Color(red: 0.95, green: 0.68, blue: 0.20)]
    }
    private var side: Color { isPenalty ? Color(red: 0.36, green: 0.03, blue: 0.04) : Color(red: 0.42, green: 0.24, blue: 0.03) }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                ForEach((1...7).reversed(), id: \.self) { depth in
                    title.foregroundStyle(side).offset(y: CGFloat(depth) * 1.3)
                }
                title.foregroundStyle(LinearGradient(colors: face, startPoint: .top, endPoint: .bottom))
            }
            .shadow(color: .black.opacity(0.7), radius: 12, y: 8)
            Text(announcement.detail)
                .font(.system(size: 25, weight: .bold, design: .serif)).monospacedDigit()
                .foregroundStyle(.white)
                .padding(.horizontal, 24).padding(.vertical, 7)
                .background(Capsule().fill(.black.opacity(0.72)))
                .overlay(Capsule().stroke(face[1].opacity(0.8), lineWidth: 1.5))
        }
        .fixedSize()
        .rotation3DEffect(.degrees(isShown ? 10 : 88), axis: (x: 1, y: 0, z: 0), perspective: 0.6)
        .scaleEffect(isShown ? 1 : 0.5)
        .offset(y: -40)
        .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.56)) { isShown = true } }
    }

    private var title: some View { Text(announcement.title).font(.system(size: 76, weight: .black, design: .serif)) }
}

// MARK: - Alt çubuk

private struct OkeyActionBar: View {
    @ObservedObject var game: OkeyModel

    var body: some View {
        HStack(spacing: 9) {
            if game.isAssisted { counter }
            if game.myOpenKind != .pairs {
                action(game.myOpenKind == nil ? "Elini Aç" : "Per İndir", isOn: game.canPlay) { game.laySeries() }
            }
            if game.myOpenKind != .series {
                action(game.myOpenKind == nil ? "Çiftten Aç" : "Çift İndir", isOn: game.canPlay) { game.layPairs() }
            }
            if game.isAssisted, game.myOpenKind != nil {
                // Uyan bir taş seçiliyse yalnızca onu, seçili değilse işleklerin hepsini işler.
                if game.targetForSelected != nil {
                    action("İşle", isOn: true) { game.workSelected() }
                } else {
                    action("Oto İşle", isOn: game.canAutoWork) { game.autoWork() }
                }
            }
            if game.canReturn {
                action("Geri Koy (+101)", isOn: true) { game.returnDiscard() }
            }
            action("Taşı At", isOn: game.canPlay && game.selected != nil) { game.discardSelected() }
        }
        .padding(.horizontal, 14).padding(.vertical, 7)
        .background(Capsule().fill(.black.opacity(0.6)))
        .fixedSize()
    }

    private var counter: some View {
        let isReady = game.seriesPoints >= game.engine.seriesBar || game.pairsOnRack.count >= game.engine.pairsBar
        return HStack(spacing: 10) {
            if game.myOpenKind == nil {
                Text("\(game.seriesPoints)/\(game.engine.seriesBar)")
                    .font(.system(size: 19, weight: .bold, design: .serif))
                    .accessibilityLabel("Per toplamı \(game.seriesPoints), baraj \(game.engine.seriesBar)")
                Text("Çift \(game.pairsOnRack.count)/\(game.engine.pairsBar)").font(.system(size: 13, weight: .semibold))
            } else {
                Text("Elde \(game.rack.tiles.filter { !game.engine.rules.isOkey($0) }.map(game.engine.rules.value).reduce(0, +)) kaldı")
                    .font(.system(size: 14, weight: .semibold))
            }
        }
        .monospacedDigit()
        .foregroundStyle(isReady && game.myOpenKind == nil ? Color(red: 0.55, green: 1, blue: 0.6) : .white)
        .padding(.horizontal, 10)
    }

    private func action(_ title: String, isOn: Bool, perform: @escaping () -> Void) -> some View {
        Button(title, action: perform).buttonStyle(GoldButtonStyle()).disabled(!isOn).opacity(isOn ? 1 : 0.4)
    }
}

// MARK: - Yazboz

private struct OkeyReport: View {
    @ObservedObject var game: OkeyModel
    let results: [OkeyPlayerResult]

    var body: some View {
        HandReport(title: title, entries: results.indices.map { i in
            HandReport.Entry(name: OkeyModel.names[i], value: results[i].penalty > 0 ? "+\(results[i].penalty)" : "\(results[i].penalty)",
                             detail: explanation(results[i], i), isGood: results[i].penalty < 0)
        }, reward: game.reward, openKantin: game.desk.open, button: game.engine.isGameOver ? "Yeni Oyun" : "Sıradaki El") {
            if game.engine.isGameOver { game.showsSetup = true } else {
                game.showsYazboz = false
                game.continueToNextHand()
            }
        }
    }

    private var title: String {
        let engine = game.engine
        guard engine.isGameOver else { return engine.finisher == nil ? "Taş tükendi" : "\(engine.handNumber). el bitti" }
        let leaders = engine.leaders
        if leaders.count > 1 { return "Berabere: " + leaders.map(name).joined(separator: ", ") }
        if leaders[0].contains(0) { return engine.settings.isTeam ? "Kazandınız, çaylar onlardan!" : "Kazandın, çaylar onlardan!" }
        return "Oyunu \(name(of: leaders[0])) aldı"
    }

    private func name(of side: [Int]) -> String { side.map { OkeyModel.names[$0] }.joined(separator: " ve ") }

    private func explanation(_ result: OkeyPlayerResult, _ player: Int) -> String {
        let engine = game.engine
        var parts: [String] = []
        if result.isFinisher {
            let how = (engine.finishedByHand ? ["elden"] : []) + (engine.finishedWithOkey ? ["okey vurarak"] : [])
                + (engine.openKinds[player] == .pairs ? ["çiftten"] : [])
            parts.append((how.isEmpty ? "bitti" : how.joined(separator: ", ") + " bitti") + " \(result.base)")
        } else {
            parts.append((result.didOpen ? (engine.openKinds[player] == .pairs ? "çiftten açtı, elinde" : "elinde") : "açamadı") + " \(result.base)")
        }
        if result.okeyPenalty > 0 { parts.append("elde okey +\(result.okeyPenalty)") }
        if result.instantPenalty > 0 { parts.append("ceza +\(result.instantPenalty)") }
        return parts.joined(separator: " · ")
    }
}
