import Foundation
import SwiftUI

/// Oyun akışı: kural motorunu, 3D sahneyi, sesi ve arayüz durumunu birbirine bağlar.
@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var names: [String] = []
    @Published private(set) var yazboz = Yazboz(columns: ["Sen", "Kemal"], totals: [0, 0])
    @Published var showsYazboz = false
    @Published private(set) var deckCount = 52
    @Published private(set) var currentPlayer: Int?
    @Published private(set) var isHumanTurn = false
    @Published private(set) var handResult: HandResult?
    @Published private(set) var winner: Int?
    /// Oyunu kazanınca keseye giren markalar.
    @Published private(set) var reward: Reward?
    @Published private(set) var isRunning = false
    @Published var showsMenu = true
    @Published var showsSettings = false
    @Published var appearance: Appearance {
        didSet {
            table.apply(appearance)
            store.appearance = appearance
        }
    }
    /// Oyunun biteceği puan.
    @Published var target: Int {
        didSet { store.pistiTarget = target }
    }
    @Published var voices: Bool {
        didSet {
            store.voices = voices
            talk.isVoiceOn = voices
        }
    }
    @Published var volume: Double {
        didSet {
            sound.setVolume(volume)
            talk.volume = Float(volume)
            store.volume = volume
        }
    }

    @Published private(set) var talk = TableTalk(names: [])
    let table: TableScene
    let desk: KantinDesk
    private let sound: SoundPlayer
    private let store: SettingsStore
    private var engine = GameEngine(playerCount: 2, starter: 0)
    private var rng = SystemRandomNumberGenerator()
    private var history: [[Int]] = []
    /// Oyun boyunca vurduğum piştiler (bahşiş için).
    private var myPistis = 0, myJackPistis = 0

    private var gameTask: Task<Void, Never>?
    private var chatTask: Task<Void, Never>?
    private var cardChoice: CheckedContinuation<Card, Error>?
    private var nextHand: CheckedContinuation<Void, Error>?

    init(store: SettingsStore = SettingsStore(), wallet: Wallet? = nil) {
        self.store = store
        appearance = store.appearance
        volume = store.volume
        voices = store.voices
        target = store.pistiTarget
        table = TableScene(appearance: store.appearance)
        sound = SoundPlayer()
        desk = KantinDesk(wallet: wallet ?? Wallet(defaults: store.defaults), table: table.kantin, sound: sound)
        table.yazboz.show(yazboz)
        sound.setVolume(store.volume)
        desk.rivals = { [weak self] in self.map { $0.isRunning ? $0.talk.seats : [] } ?? [] }
        desk.onOrder = { [weak self] in self?.react(toOrder: $0) }
    }

    /// Süren oyunun bitiş puanı; menüdeki seçim ancak yeni oyunda geçerli olur.
    var playingTo: Int { engine.target }

    // MARK: - Arayüzden gelen olaylar

    func playVolumeSample() { sound.collect() }

    /// Lobiye dönünce oyun sessizce bekler; geri gelince ortak ayarlar yeniden okunur.
    func setActive(_ isActive: Bool) {
        if isActive {
            if store.appearance != appearance { appearance = store.appearance }
            volume = store.volume
            voices = store.voices
            desk.refresh()
        } else {
            sound.setVolume(0)
            talk.volume = 0
            talk.clear()
            showsSettings = false
            showsYazboz = false
            desk.isOpen = false
            showsMenu = true
        }
    }

    func startGame(playerCount: Int) {
        gameTask?.cancel()
        chatTask?.cancel()
        cardChoice?.resume(throwing: CancellationError())
        cardChoice = nil
        nextHand?.resume(throwing: CancellationError())
        nextHand = nil

        let names = playerCount == 2 ? ["Sen", "Kemal"] : ["Sen", "Elif", "Kemal", "Murat"]
        engine = GameEngine(playerCount: playerCount, starter: Int.random(in: 0..<playerCount, using: &rng),
                            target: target)
        talk.clear()
        talk = TableTalk(names: names)
        talk.isVoiceOn = voices
        talk.volume = Float(volume)
        self.names = names
        history = []
        showsYazboz = false
        updateYazboz()
        deckCount = 52
        currentPlayer = nil
        isHumanTurn = false
        handResult = nil
        winner = nil
        reward = nil
        myPistis = 0
        myJackPistis = 0
        desk.startGame()
        showsMenu = false
        isRunning = true
        table.configure(names: names)

        // İptal edilen eski görev her `await` sonrasında hata fırlatır, yeni oyunun durumuna dokunmaz.
        gameTask = Task { try? await playGame() }
        chatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64.random(in: 6...13) * 1_000_000_000)
                guard let self, !Task.isCancelled else { return }
                if self.isAtTable { self.talk.chat(PistiLines.sohbet + Muhabbet.sohbet, Muhabbet.solo) }
            }
        }
    }

    /// Masada oyun sürüyor ve üstünde açık pencere yok.
    private var isAtTable: Bool { isRunning && !showsMenu && !showsSettings && !showsYazboz && !desk.isOpen && handResult == nil }

    private func react(toOrder item: KantinItem) {
        if item == .round {
            for (i, seat) in talk.seats.shuffled().enumerated() { talk.say(seat, Muhabbet.treated, after: 0.8 + Double(i) * 0.4) }
        } else if isRunning {
            talk.someone(Muhabbet.orderedAlone, chance: 0.8, after: 0.8)
        }
    }

    func continueToNextHand() {
        nextHand?.resume()
        nextHand = nil
    }

    func hover(_ index: Int?) {
        table.setHovered(isHumanTurn && isAtTable ? index : nil)
    }

    func openYazboz() {
        if isRunning, !showsMenu, !showsSettings, handResult == nil { showsYazboz = true }
    }

    func click(_ index: Int) {
        guard isHumanTurn, isAtTable, let choice = cardChoice, let card = table.humanCard(at: index) else { return }
        cardChoice = nil
        isHumanTurn = false
        choice.resume(returning: card)
    }

    // MARK: - Oyun döngüsü

    private func playGame() async throws {
        while true {
            engine.startHand(using: &rng)
            updateYazboz()
            deckCount = 52
            sound.shuffle()
            greetHand()
            try await table.gather(deck: engine.deck + engine.pile.reversed())
            try await table.dealPile(engine.pile) { deckCount -= 1 }

            while !engine.isHandOver {
                if engine.needsDeal {
                    let order = engine.dealRound()
                    try await table.deal(order) { deckCount -= 1 }
                }
                try await playTurn()
            }

            currentPlayer = nil
            table.highlight(seat: nil)
            let result = engine.finishHand()
            history.append(result.scores.map(\.total))
            myPistis += result.scores[0].pistis
            myJackPistis += result.scores[0].jackPistis
            if let owner = result.leftoverOwner, !result.leftovers.isEmpty {
                try await pause(0.5)
                sound.collect()
                try await table.collect(result.leftovers, seat: owner, isPisti: false)
            }
            updateYazboz()
            try await pause(0.4)
            winner = engine.winner
            if winner == 0 {
                let prize = Reward.pisti(target: engine.target, playerCount: engine.playerCount, pistis: myPistis, jackPistis: myJackPistis)
                reward = prize
                desk.wallet.earn(prize.total)
            }
            handResult = result
            reactToHandEnd(result)
            if winner != nil {
                sound.pisti(withJack: winner == 0)
                if winner == 0 { sound.coins() }
                isRunning = false
                return
            }
            try await withCheckedThrowingContinuation { nextHand = $0 }
            try Task.checkCancellation()
            handResult = nil
        }
    }

    private func playTurn() async throws {
        let player = engine.current
        currentPlayer = player
        table.highlight(seat: player)

        let card: Card
        if player == 0 {
            isHumanTurn = true
            let nagging = Task {
                while true {
                    try await Task.sleep(nanoseconds: 14_000_000_000)
                    if isAtTable { talk.someone(PistiLines.waiting) }
                }
            }
            defer { nagging.cancel() }
            card = try await withCheckedThrowingContinuation { cardChoice = $0 }
            try Task.checkCancellation()
        } else {
            try await pause(.random(in: 0.65...1.2))
            // Bota yalnızca kendi eli ve masada herkesin gördüğü bilgiler verilir.
            card = Bot.choose(hand: engine.hands[player], top: engine.pile.last,
                              pileCount: engine.pile.count, using: &rng)
        }

        let pileIndex = engine.pile.count
        // Yerdeki son kartı atan; pişti yenirse tüh çekecek olan odur.
        let previous = (player + engine.playerCount - 1) % engine.playerCount
        let move = engine.play(card)
        let remaining = engine.hands[player]
        guard let capture = move.capture else {
            if pileIndex == 0 { talk.say(player, PistiLines.openThrow, chance: 0.3, isIdle: true) }
            try await table.throwCard(card, seat: player, pileIndex: pileIndex, remaining: remaining)
            return
        }

        if capture == .normal {
            try await table.throwCard(card, seat: player, pileIndex: pileIndex, remaining: remaining)
            try await pause(0.45)
            if move.captured.count >= 7 {
                talk.say(player, card.rank == .jack && Bool.random() ? PistiLines.jackTake : PistiLines.tookBigPile, chance: 0.75, after: 0.3)
                talk.someone(except: [player], PistiLines.lostBigPile, chance: player == 0 ? 0.75 : 0.45, after: 1.0)
            } else {
                talk.say(player, card.rank == .jack ? PistiLines.jackTake : PistiLines.smallTake, chance: 0.4, after: 0.2, isIdle: true)
            }
        } else {
            let isBig = capture == .jackPisti
            try await table.slam(card, seat: player, pileIndex: pileIndex, remaining: remaining, big: isBig) {
                sound.slam(big: isBig)
                talk.say(player, isBig ? PistiLines.madeJackPisti : PistiLines.madePisti, after: 0.25)
                talk.say(previous, PistiLines.gotPisti, after: player == 0 ? 0.35 : 1.1)
                talk.someone(except: [player, previous], PistiLines.watchedPisti, chance: 0.6, after: 1.7)
            }
        }
        sound.collect()
        try await table.collect(move.captured, seat: player, isPisti: capture != .normal)
        updateYazboz()
    }

    /// El başı lafı: puan durumu belliyse öndeki övünür, gerideki umutlanır.
    private func greetHand() {
        let totals = engine.totals
        if let best = totals.max(), let worst = totals.min(), best > worst, Bool.random(), let seat = talk.seats.randomElement() {
            if totals[seat] == best { return talk.say(seat, PistiLines.ahead, after: 0.8) }
            if totals[seat] == worst { return talk.say(seat, PistiLines.behind, after: 0.8) }
        }
        talk.someone(PistiLines.handStart, chance: 0.8, after: 0.8)
    }

    private func reactToHandEnd(_ result: HandResult) {
        if let winner {
            for seat in talk.seats { talk.say(seat, seat == winner ? PistiLines.wonGame : PistiLines.lostGame, after: Double(seat) * 0.7) }
            return
        }
        let points = result.scores.map(\.total)
        for seat in talk.seats {
            if points[seat] == points.max() { talk.say(seat, PistiLines.wonHand, chance: 0.7, after: 0.4) }
            if points[seat] == points.min() { talk.say(seat, PistiLines.lostHand, chance: 0.7, after: 1.3) }
        }
    }

    private func pause(_ seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        try Task.checkCancellation()
    }

    /// Kâğıttaki sayılar: biten eller, bu elde vurulan piştiler ve toplam.
    private func updateYazboz() {
        var next = Yazboz(columns: names, rows: history, totals: engine.totals)
        if history.count < engine.handNumber {
            let live = (0..<engine.playerCount).map {
                engine.pistis[$0] * CaptureKind.pisti.bonus + engine.jackPistis[$0] * CaptureKind.jackPisti.bonus
            }
            next.live = live
            next.totals = zip(next.totals, live).map(+)
        } else if let winner = engine.winner {
            next.winners = [winner]
        }
        guard next != yazboz else { return }
        yazboz = next
        table.yazboz.show(next)
    }
}
