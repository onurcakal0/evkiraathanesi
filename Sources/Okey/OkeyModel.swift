import Foundation
import SwiftUI

/// 101 Okey akışı: motoru, sahneyi, sesi, rakiplerin tavrını ve arayüzü birbirine bağlar.
@MainActor
final class OkeyModel: ObservableObject {
    static let names = ["Sen", "Elif", "Kemal", "Murat"]
    /// Herkesin oyun temposu farklıdır: Kemal hızlı, Murat ağırkanlı.
    private static let paces = [1, 1.0, 0.8, 1.25]

    /// Kısa uyarı satırı.
    struct Toast: Equatable {
        let text: String
        let id = UUID()
    }

    /// Kritik anlarda masanın ortasında çıkan yazı.
    struct Announcement: Equatable {
        enum Tone { case penalty, glory }
        let title: String
        let detail: String
        let tone: Tone
        let id = UUID()
    }

    /// Kurulum ekranında düzenlenen seçimler; oyun başlayınca motora kopyalanır.
    @Published var settings = OkeySettings()
    @Published var showsSetup = true
    @Published var showsSettings = false
    @Published var showsYazboz = false
    @Published private(set) var isRunning = false
    @Published private(set) var engine = OkeyEngine(settings: OkeySettings(), starter: 0)
    @Published private(set) var rack = RackLayout()
    @Published private(set) var selected: Tile?
    @Published private(set) var isHumanTurn = false
    @Published private(set) var isDealing = false
    @Published private(set) var results: [OkeyPlayerResult]?
    /// Oyunu kazanınca keseye giren markalar.
    @Published private(set) var reward: Reward?
    @Published private(set) var toast: Toast?
    @Published private(set) var announcement: Announcement?
    @Published private(set) var yazboz = Yazboz(columns: names, totals: [0, 0, 0, 0])
    /// Istakada yan yana duran geçerli perler.
    @Published private(set) var seriesOnRack: [MeldShape] = []
    @Published private(set) var pairsOnRack: [MeldShape] = []

    @Published var appearance: Appearance {
        didSet {
            table.apply(appearance)
            store.appearance = appearance
        }
    }
    @Published var volume: Double {
        didSet {
            sound.setVolume(volume)
            talk.volume = Float(volume)
            store.volume = volume
        }
    }
    @Published var voices: Bool {
        didSet {
            store.voices = voices
            talk.isVoiceOn = voices
        }
    }

    let table: OkeyScene
    let talk = TableTalk(names: names)
    /// Bekleme süresi çarpanı; testler akışı hızlandırmak için küçültür.
    var tempo = 1.0

    let desk: KantinDesk
    private let sound: SoundPlayer
    private let store: SettingsStore
    private var rng = SystemRandomNumberGenerator()
    private var botRacks = [RackLayout](repeating: RackLayout(), count: 4)
    private var heldByBot: Tile?
    private var history: [[Int]] = []
    private var handledEvents = 0
    /// Yardımlı modda cezalı hamle ikinci denemede yapılır; ilk denemede uyarılır.
    private var warnedMove: OkeyTarget?
    private var warnedTile: Tile?

    /// Oyuncunun çift tıklayıp çevirdiği taşlar.
    private var turned: Set<Tile> = []
    private var lastTap: (tile: Tile, at: Date)?
    @Published private(set) var isWorking = false

    private var gameTask: Task<Void, Never>?
    private var ambientTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var announcementTask: Task<Void, Never>?
    private var turnDone: CheckedContinuation<Void, Error>?
    private var nextHand: CheckedContinuation<Void, Error>?

    init(store: SettingsStore = SettingsStore(), wallet: Wallet? = nil) {
        self.store = store
        appearance = store.appearance
        volume = store.volume
        voices = store.voices
        table = OkeyScene(appearance: store.appearance, names: Self.names)
        sound = SoundPlayer()
        desk = KantinDesk(wallet: wallet ?? Wallet(defaults: store.defaults), table: table.kantin, sound: sound)
        sound.setVolume(store.volume)
        talk.volume = Float(store.volume)
        talk.isVoiceOn = store.voices
        table.yazboz.show(yazboz)
        desk.rivals = { [weak self] in self.map { $0.isRunning ? $0.talk.seats : [] } ?? [] }
        desk.onOrder = { [weak self] in self?.react(toOrder: $0) }
    }

    private func react(toOrder item: KantinItem) {
        if item == .round {
            for (i, seat) in talk.seats.shuffled().enumerated() { talk.say(seat, Muhabbet.treated, after: 0.8 + Double(i) * 0.4) }
        } else if isRunning {
            talk.someone(Muhabbet.orderedAlone, chance: 0.8, after: 0.8)
        }
    }

    var isAssisted: Bool { engine.settings.isAssisted }
    var seriesPoints: Int { seriesOnRack.map(\.points).reduce(0, +) }
    var myOpenKind: OpenKind? { engine.openKinds[0] }
    var canPlay: Bool { isHumanTurn && engine.phase == .play }
    var canDraw: Bool { isHumanTurn && engine.phase == .draw }
    var canReturn: Bool { canPlay && engine.takenTile != nil }
    /// Seçili taşın işlenebileceği ilk per (yalnızca yardımlı modda kullanılır).
    var targetForSelected: Int? {
        guard isAssisted, canPlay, myOpenKind != nil, let selected else { return nil }
        return OkeyBot.target(for: selected, engine.melds, engine.rules)
    }

    /// Perlerin dışında kalan ve yerdeki bir pere uyan taş; okey elde kalır, son taş atmaya saklanır.
    private var nextWork: (tile: Tile, meld: Int)? {
        guard isAssisted, let kind = myOpenKind, rack.tiles.count > 1 else { return nil }
        let rules = engine.rules, kept = Set((kind == .series ? seriesOnRack : pairsOnRack).flatMap(\.tiles))
        for tile in rack.tiles.filter({ !kept.contains($0) && !rules.isOkey($0) }).sorted(by: { rules.value($0) > rules.value($1) }) {
            if let meld = OkeyBot.target(for: tile, engine.melds, rules) { return (tile, meld) }
        }
        return nil
    }
    var canAutoWork: Bool { !isWorking && canPlay && nextWork != nil }

    /// Taş ıstakada ters mi duruyor? Yardımlı oyunda okey kendiliğinden ters durur, her taş çift tıklamayla çevrilir.
    private func isFlipped(_ tile: Tile) -> Bool { (isAssisted && engine.rules.isOkey(tile)) != turned.contains(tile) }

    func playVolumeSample() { sound.tileRow() }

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
            showsSetup = true
        }
    }

    // MARK: - Oyun başlatma

    func startGame() {
        gameTask?.cancel()
        ambientTask?.cancel()
        turnDone?.resume(throwing: CancellationError())
        turnDone = nil
        nextHand?.resume(throwing: CancellationError())
        nextHand = nil
        talk.clear()

        engine = OkeyEngine(settings: settings, starter: Int.random(in: 0..<4, using: &rng))
        history = []
        selected = nil
        isHumanTurn = false
        results = nil
        reward = nil
        desk.startGame()
        toast = nil
        announcement = nil
        showsSetup = false
        showsYazboz = false
        isRunning = true
        updateYazboz()
        gameTask = Task { try? await playGame() }
    }

    func continueToNextHand() {
        nextHand?.resume()
        nextHand = nil
    }

    private func playGame() async throws {
        while true {
            try await deal()
            while !engine.isHandOver {
                if engine.current == 0 { try await humanTurn() } else { try await botTurn() }
            }
            isHumanTurn = false
            table.highlight(seat: nil, targets: [])
            try await pause(engine.finisher == nil ? 1.2 : 2.6)
            let finished = engine.finishHand()
            history.append(engine.sides.map { side in side.map { finished[$0].penalty }.reduce(0, +) })
            if engine.isGameOver { isRunning = false }
            updateYazboz()
            // Beraberlikte kimse marka almaz.
            if engine.isGameOver, engine.leaders.count == 1, engine.leaders[0].contains(0) {
                let prize = Reward.okey(hands: engine.settings.hands)
                reward = prize
                desk.wallet.earn(prize.total)
                sound.coins()
            }
            results = finished
            if engine.isGameOver { return }
            try await withCheckedThrowingContinuation { nextHand = $0 }
            try Task.checkCancellation()
            results = nil
        }
    }

    private func deal() async throws {
        isDealing = true
        selected = nil
        turned = []
        heldByBot = nil
        rack = RackLayout()
        botRacks = Array(repeating: RackLayout(), count: 4)
        engine.startHand(using: &rng)
        handledEvents = 0
        clearWarning()
        updateYazboz()
        table.highlight(seat: nil, targets: [])
        table.setTints([:])
        talk.someone(except: [], OkeyLines.handStart, chance: 0.75, after: 0.6)

        sound.tileShuffle()
        try await table.scatter()

        // Önce 106 taş istiflenir, sonra dağıtım sırasıyla ıstakalara gider.
        let order = (0..<85).map { i -> Tile in engine.hands[(engine.starter + i) % 4][i / 4] }
        var state = tableState
        state.stock = engine.stock + order.reversed() + [engine.indicator]
        state.indicator = nil
        table.sync(state, duration: 0.45)
        sound.tileRow(count: 9)
        try await pause(0.75)

        rack.arrange([], rest: engine.hands[0])
        for seat in 1..<4 { botRacks[seat].arrange([], rest: engine.hands[seat]) }
        let delays = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1.id, 0.15 + Double($0) * 0.022) })
        table.sync(tableState, duration: 0.36, delays: delays)
        for _ in 0..<4 {
            sound.tileRow(count: 6)
            try await pause(0.52)
        }
        try await pause(0.4)
        isDealing = false
        refresh()
    }

    // MARK: - Botların turu

    /// Gerçek bir rakip gibi: bakar, çeker, taşını ıstakada dizer, düşünür, perleri tek tek indirir.
    private func botTurn() async throws {
        let player = engine.current
        table.highlight(seat: player, targets: [])
        if engine.stock.count == 4, engine.openKinds[player] == nil { talk.say(player, OkeyLines.fewTiles, chance: 0.6, isIdle: true) }

        if engine.phase == .draw {
            let wants = OkeyBot.wantsDiscard(engine.view(for: player))
            try await think(player, 0.9...1.9)
            if wants {
                try await think(player, 0.4...0.9)
                try engine.takeDiscard()
                talk.say(player, OkeyLines.tookDiscard, chance: 0.75, after: 0.2)
                talk.say(OkeyEngine.previous(player), OkeyLines.myDiscardTaken, chance: 0.45, after: 1.2)
            } else {
                try engine.drawFromStock()
            }
            sound.tile()
            refresh()
            try await think(player, 0.6...1.1)
        }

        for _ in 0..<Int.random(in: 1...3) {
            guard tidyRack(of: player) else { break }
            try await think(player, 0.35...0.75)
        }
        let view = engine.view(for: player)
        let points = HandSolver(rules: view.rules).bestSeries(view.hand).map(\.points).reduce(0, +)
        if view.openKind == nil, (80..<view.seriesBar).contains(points) {   // baraja yakınken durup düşünür
            talk.say(player, OkeyLines.thinking, chance: 0.5, isIdle: true)
            try await think(player, 1.0...2.2)
        } else {
            talk.say(player, OkeyLines.thinking, chance: 0.08, isIdle: true)
            try await think(player, 0.5...1.6)
        }

        while true {
            switch OkeyBot.nextAction(engine.view(for: player), using: &rng) {
            case .lay(let shapes):
                try engine.lay(shapes)
                handleEvents()
                try await animateLaying(shapes)
                try await think(player, 0.5...1.0)
            case .work(let tile, let meld):
                heldByBot = tile
                refresh()
                try await think(player, 0.35...0.7)
                heldByBot = nil
                try engine.work(meld: meld, with: tile)
                sound.tile()
                handleEvents()
                refresh()
                try await think(player, 0.45...0.9)
            case .discard(let tile):
                heldByBot = tile
                refresh()
                try await think(player, 0.4...0.9)
                heldByBot = nil
                try engine.discard(tile)
                sound.tile(volume: 1)
                handleEvents()
                refresh()
                try await pause(0.45)
                return
            }
        }
    }

    private func think(_ player: Int, _ range: ClosedRange<Double>) async throws {
        try await pause(.random(in: range) * Self.paces[player])
    }

    /// Perler masaya teker teker, taşları tıkırdayarak iner.
    private func animateLaying(_ shapes: [MeldShape]) async throws {
        var delays: [Int: Double] = [:]
        for (i, shape) in shapes.enumerated() {
            for (j, tile) in shape.tiles.enumerated() { delays[tile.id] = (Double(i) * 0.5 + Double(j) * 0.05) * tempo }
        }
        refresh(delays: delays)
        for shape in shapes {
            sound.tileRow(count: shape.tiles.count)
            try await pause(0.5)
        }
    }

    /// Bot ıstakasında tek bir taşı olması gereken yere taşır; her şey yerindeyse false.
    @discardableResult
    private func tidyRack(of seat: Int) -> Bool {
        let hand = botRacks[seat].tiles
        let groups = HandSolver(rules: engine.rules).bestSeries(hand).map(\.tiles)
        var goal = botRacks[seat]
        goal.arrange(groups, rest: looseTiles(hand, besides: groups))
        guard let tile = hand.filter({ goal.slot(of: $0) != botRacks[seat].slot(of: $0) }).randomElement(),
              let slot = goal.slot(of: tile) else { return false }
        botRacks[seat].move(tile, to: slot)
        sound.tile(volume: 0.22)
        refresh()
        return true
    }

    // MARK: - Oyuncunun turu

    private func humanTurn() async throws {
        isHumanTurn = true
        clearWarning()
        refresh()
        ambientTask?.cancel()
        ambientTask = Task { try? await keepTableAlive() }
        defer { ambientTask?.cancel() }
        try await withCheckedThrowingContinuation { turnDone = $0 }
        try Task.checkCancellation()
        try await pause(0.3)
    }

    /// Oyuncu düşünürken rakipler taşlarıyla oynar, çok beklenirse söylenir.
    private func keepTableAlive() async throws {
        var waited = 0.0, nextNag = 18.0
        while true {
            let gap = Double.random(in: 1.8...4.5)
            try await pause(gap)
            waited += gap
            tidyRack(of: Int.random(in: 1...3))
            guard acceptsPointer else { continue }
            if waited > nextNag {
                talk.someone(except: [], OkeyLines.waiting)
                nextNag += 25
            } else if waited > 6 {
                talk.chat(Muhabbet.sohbet, Muhabbet.solo)
            }
        }
    }

    /// Hamleyi dener; kurala aykırıysa nedenini gösterir ve hiçbir şey değişmez.
    @discardableResult
    private func attempt(_ move: () throws -> Void) -> Bool {
        guard isHumanTurn else { return false }
        do {
            try move()
            handleEvents()
            clearWarning()
            refresh()
            return true
        } catch {
            show((error as? OkeyError)?.message ?? "Olmadı.")
            refresh()
            return false
        }
    }

    /// Yardımlı modda cezalı hamleyi bir kez uyarır; aynı hamle tekrarlanırsa izin verir.
    private func isWarned(_ move: OkeyTarget, _ tile: Tile?, _ text: String) -> Bool {
        guard isAssisted, warnedMove != move || warnedTile != tile else { return false }
        warnedMove = move
        warnedTile = tile
        show(text)
        refresh()
        return true
    }

    private func clearWarning() {
        warnedMove = nil
        warnedTile = nil
    }

    func drawFromStock() {
        if attempt({ try engine.drawFromStock() }) { sound.tile() }
    }

    func takeDiscard() {
        if canDraw, engine.view(for: 0).offered != nil, !engine.hasReturned, !OkeyBot.wantsDiscard(engine.view(for: 0)),
           isWarned(.takeDiscard, nil, "Bu taşla açamazsın, geri koyarsan 101 yersin. Yine de alacaksan bir daha dokun.") { return }
        if attempt({ try engine.takeDiscard() }) {
            sound.tile()
            talk.say(3, OkeyLines.myDiscardTaken, chance: 0.5, after: 0.5)
        }
    }

    func returnDiscard() {
        if attempt({ try engine.returnDiscard() }) { sound.tile() }
    }

    func laySeries() { lay(seriesOnRack) }
    func layPairs() { lay(pairsOnRack) }

    private func lay(_ shapes: [MeldShape]) {
        guard isHumanTurn else { return }
        do {
            try engine.lay(shapes)
            handleEvents()
            Task { try? await animateLaying(shapes) }
        } catch {
            show((error as? OkeyError)?.message ?? "Olmadı.")
        }
    }

    func workSelected(meld: Int? = nil) {
        guard let selected, let meld = meld ?? targetForSelected else { return }
        work(selected, meld)
    }

    private func work(_ tile: Tile, _ meld: Int) {
        if attempt({ try engine.work(meld: meld, with: tile) }) { sound.tile() }
    }

    /// İşlek taşların hepsini, büyükten küçüğe, teker teker işler.
    func autoWork() {
        guard canAutoWork else { return }
        isWorking = true
        selected = nil
        Task {
            defer { isWorking = false }
            while canPlay, let next = nextWork {
                work(next.tile, next.meld)
                do { try await pause(0.3) } catch { return }
            }
        }
    }

    func discardSelected() {
        if let selected { discard(selected) }
    }

    private func discard(_ tile: Tile) {
        if canPlay, engine.takenTile == nil, rack.tiles.count > 1 {
            if engine.rules.isOkey(tile), isWarned(.ownDiscard, tile, "Okey atıyorsun, 101 yersin. Eminsen bir daha at.") { return }
            if engine.isWorkable(tile), isWarned(.ownDiscard, tile, "Bu taş işlek, 101 yersin. Eminsen bir daha at.") { return }
        }
        guard attempt({ try engine.discard(tile) }) else { return }
        sound.tile(volume: 1)
        isHumanTurn = false
        turnDone?.resume()
        turnDone = nil
    }

    // MARK: - Masadaki olaylar

    /// Motorun yeni olaylarını bildirim, ses ve lafa çevirir.
    private func handleEvents() {
        for event in engine.events[handledEvents...] { react(to: event) }
        handledEvents = engine.events.count
        updateYazboz()
    }

    private func react(to event: OkeyEvent) {
        let foul = OkeyEngine.foul
        switch event {
        case .opened(let player, let kind, let value):
            if player == 0 {
                talk.someone(except: [], OkeyLines.youOpened, chance: 0.8, after: 0.9)
            } else {
                let how = kind == .series ? "\(value) ile açtım!" : "\(value) çiftle açtım!"
                talk.say(player, [TableTalk.Line(how, "Açtım!")] + (kind == .pairs ? OkeyLines.openedPairs : []))
                talk.someone(except: [player], OkeyLines.othersOpened, chance: 0.6, after: 1.4)
            }
        case .workableDiscard(let player, _):
            announce("İŞLEK TAŞ!", "\(Self.names[player])  +\(foul) CEZA", .penalty)
            reactToFoul(player, OkeyLines.youFouled)
        case .okeyDiscard(let player):
            announce("OKEY ATTI!", "\(Self.names[player])  +\(foul) CEZA", .penalty)
            reactToFoul(player, OkeyLines.youFouled)
        case .returnedTaken(let player):
            announce("GERİ KOYDU!", "\(Self.names[player])  +\(foul) CEZA", .penalty)
            reactToFoul(player, OkeyLines.youReturned)
        case .finished(let player, let byHand, let withOkey, let pairs):
            let doubles = [byHand, withOkey, pairs].filter { $0 }.count
            let title = withOkey ? (byHand ? "ELDEN OKEY VURDU!" : "OKEY VURDU!") : byHand ? "ELDEN BİTTİ!" : pairs ? "ÇİFTTEN BİTTİ!" : "BİTTİ!"
            announce(title, "\(Self.names[player])  \(OkeyEngine.finishReward * (1 << doubles))", .glory)
            sound.pisti(withJack: doubles > 0)
            if withOkey {
                sound.slam(big: true)
                table.jolt()
            }
            talk.say(player, doubles > 0 ? OkeyLines.wonBig + OkeyLines.won : OkeyLines.won, after: 0.6)
            for (i, seat) in talk.seats.filter({ $0 != player }).enumerated() {
                talk.say(seat, OkeyLines.lost, chance: 0.8, after: 1.3 + Double(i) * 0.8)
            }
        case .tilesRanOut:
            talk.someone(except: [], OkeyLines.ranOut, after: 0.3)
        }
    }

    private func reactToFoul(_ player: Int, _ lines: [TableTalk.Line]) {
        sound.penalty()
        if player == 0 { talk.someone(except: [], lines, after: 0.5) } else { talk.say(player, OkeyLines.foul, after: 0.4) }
    }

    private func announce(_ title: String, _ detail: String, _ tone: Announcement.Tone) {
        announcement = Announcement(title: title, detail: detail, tone: tone)
        announcementTask?.cancel()
        announcementTask = Task {
            try? await Task.sleep(nanoseconds: 2_100_000_000)
            if !Task.isCancelled { announcement = nil }
        }
    }

    /// Kâğıttaki sayılar: biten eller, bu elde yenen cezalar ve toplam.
    private func updateYazboz() {
        let sides = engine.sides
        var next = Yazboz(columns: engine.settings.isTeam ? ["Biz", "Onlar"] : Self.names, rows: history,
                          totals: sides.map(engine.total))
        if history.count < engine.handNumber {
            let live = sides.map { side in side.map { engine.instantPenalties[$0] }.reduce(0, +) }
            next.live = live
            next.totals = zip(next.totals, live).map(+)
        } else if engine.isGameOver, engine.handNumber > 0 {
            let leaders = engine.leaders
            next.winners = Set(sides.indices.filter { leaders.contains(sides[$0]) })
        }
        guard next != yazboz else { return }
        yazboz = next
        table.yazboz.show(next)
    }

    // MARK: - Istaka (yalnızca yardımlı modda kendiliğinden dizilir)

    func sortSeries() {
        guard isAssisted else { return }
        arrange(HandSolver(rules: engine.rules).bestSeries(rack.tiles).map(\.tiles))
    }

    func sortPairs() {
        guard isAssisted else { return }
        arrange(HandSolver(rules: engine.rules).bestPairs(rack.tiles).map(\.tiles))
    }

    private func arrange(_ groups: [[Tile]]) {
        guard !isDealing, !rack.tiles.isEmpty else { return }
        rack.arrange(groups, rest: looseTiles(rack.tiles, besides: groups))
        sound.tileRow(count: 7)
        refresh()
    }

    /// Perlere girmeyen taşlar: renk ve sayı sırasında, okeyler sonda.
    private func looseTiles(_ hand: [Tile], besides groups: [[Tile]]) -> [Tile] {
        let grouped = Set(groups.flatMap { $0 }), rules = engine.rules
        return hand.filter { !grouped.contains($0) }.sorted { a, b in
            let x = rules.face(a), y = rules.face(b)
            if rules.isOkey(a) != rules.isOkey(b) { return rules.isOkey(b) }
            return (x.color.rawValue, x.number, a.id) < (y.color.rawValue, y.number, b.id)
        }
    }

    private func moveOnRack(_ tile: Tile, to slot: Int) {
        rack.move(tile, to: slot)
        sound.tile(volume: 0.55)
        refresh()
    }

    // MARK: - Fare

    private var acceptsPointer: Bool { !showsSetup && !showsSettings && !showsYazboz && !desk.isOpen && results == nil && !isDealing }

    /// Istakada sürüklenebilecek taş.
    func tile(at ray: Ray) -> Tile? {
        guard acceptsPointer, case .rack(let slot) = table.pick(ray) else { return nil }
        return rack[slot]
    }

    func click(_ ray: Ray) {
        guard acceptsPointer, let target = table.pick(ray) else { return }
        switch target {
        case .rack(let slot):
            if let tile = rack[slot] {
                let isDouble = lastTap.map { $0.tile == tile && Date().timeIntervalSince($0.at) < 0.35 } ?? false
                lastTap = isDouble ? nil : (tile, Date())
                if isDouble { turned.formSymmetricDifference([tile]) }
                selected = isDouble || selected == tile ? nil : tile
                sound.tile(volume: 0.3)
                refresh()
            } else if let selected {
                self.selected = nil
                moveOnRack(selected, to: slot)
            }
        case .stock: if isHumanTurn { drawFromStock() }
        case .takeDiscard: if isHumanTurn { takeDiscard() }
        case .ownDiscard: discardSelected()
        case .meld(let id): if isHumanTurn { workSelected(meld: id) }
        case .yazboz: showsYazboz = true
        case .treat: desk.nibble()
        }
    }

    func drag(_ tile: Tile, along ray: Ray) {
        guard rack.slot(of: tile) != nil else { return }
        table.drag(tile, isFlipped: isFlipped(tile), along: ray)
    }

    func drop(_ tile: Tile, at ray: Ray) {
        table.endDrag()
        guard acceptsPointer, rack.slot(of: tile) != nil else { return refresh() }
        switch table.pick(ray) {
        case .rack(let slot):
            selected = nil
            moveOnRack(tile, to: slot)
        case .ownDiscard where isHumanTurn: discard(tile)
        case .meld(let id) where isHumanTurn: work(tile, id)
        default: refresh()
        }
    }

    // MARK: - Görünümü güncelleme

    private var tableState: OkeyTableState {
        OkeyTableState(stock: engine.stock, indicator: engine.indicator, racks: [rack] + botRacks[1...],
                       discards: engine.discards, melds: engine.melds, raised: Set([selected, heldByBot].compactMap { $0 }),
                       flipped: Set(rack.tiles.filter(isFlipped)))
    }

    private func refresh(delays: [Int: TimeInterval] = [:]) {
        rack.sync(with: engine.hands[0])
        for seat in 1..<4 { botRacks[seat].sync(with: engine.hands[seat]) }
        if let tile = selected, rack.slot(of: tile) == nil { selected = nil }
        seriesOnRack = rack.series(engine.rules)
        pairsOnRack = rack.pairs(engine.rules)
        table.sync(tableState, delays: delays)
        table.setTints(tints)
        if isHumanTurn {
            table.highlight(seat: 0, targets: engine.phase == .draw ? [.stock, .takeDiscard] : [.ownDiscard])
        }
    }

    /// Yardımlı modda: okeyler altın, açılabilecek perler yeşil, işlek taşlar mavi.
    private var tints: [Int: TileTint] {
        guard isAssisted else { return [:] }
        var tints: [Int: TileTint] = [:]
        for tile in rack.tiles where OkeyBot.target(for: tile, engine.melds, engine.rules) != nil { tints[tile.id] = .playable }
        // Seriyle açmaya uzak ama çifte yakınsa çiftler vurgulanır.
        let prefersPairs = myOpenKind == .pairs || (myOpenKind == nil && pairsOnRack.count >= 4 && seriesPoints < engine.seriesBar)
        for shape in prefersPairs ? pairsOnRack : seriesOnRack {
            for tile in shape.tiles { tints[tile.id] = .meld }
        }
        for tile in rack.tiles where engine.rules.isOkey(tile) { tints[tile.id] = .okey }
        return tints
    }

    private func show(_ text: String) {
        toast = Toast(text: text)
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: UInt64((1.8 + Double(text.count) * 0.035) * 1e9))
            if !Task.isCancelled { toast = nil }
        }
    }

    private func pause(_ seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(seconds * tempo * 1_000_000_000))
        try Task.checkCancellation()
    }
}
