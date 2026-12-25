import Foundation

struct OkeySettings: Equatable {
    static let handChoices = [3, 5, 7, 9, 11]

    var hands = 5
    var isTeam = false
    var isAssisted = true
    var isFolding = false
}

enum OpenKind { case series, pairs }

/// Masaya açılmış per.
struct TableMeld: Identifiable, Equatable {
    let id: Int
    let owner: Int
    var shape: MeldShape
}

enum OkeyError: Error, Equatable {
    case wrongPhase, emptyStock, noDiscard, tileNotInHand, invalidMeld
    case seriesTooLow(needed: Int), tooFewPairs(needed: Int)
    case mustUseTaken, mustKeepOne, notOpened, wrongOpenKind, doesNotFit

    var message: String {
        switch self {
        case .wrongPhase: return "Şimdi sırası değil."
        case .emptyStock: return "Ortada taş kalmadı."
        case .noDiscard: return "Yanda alacak taş yok."
        case .tileNotInHand: return "O taş sende değil."
        case .invalidMeld: return "Istakada açacak bir şey yok."
        case .seriesTooLow(let needed): return "Olmadı, baraj \(needed). Perlerin tutmuyor."
        case .tooFewPairs(let needed): return "Çifte gidiyorsan en az \(needed) çift lazım."
        case .mustUseTaken: return "Yandan aldığını ya kullan ya geri koy."
        case .mustKeepOne: return "Hepsini indirme, atacak bir taş kalsın."
        case .notOpened: return "Önce elini aç, sonra işlersin."
        case .wrongOpenKind: return "Seriden açan seri, çiftten açan çift indirir."
        case .doesNotFit: return "O taş oraya gitmez."
        }
    }
}

/// Masada herkesin gördüğü önemli anlar; arayüz bildirimleri ve bot tepkileri bunlardan üretilir.
enum OkeyEvent: Equatable {
    case opened(player: Int, kind: OpenKind, value: Int)
    case workableDiscard(player: Int, tile: Tile)
    case okeyDiscard(player: Int)
    case returnedTaken(player: Int)
    case finished(player: Int, byHand: Bool, withOkey: Bool, pairs: Bool)
    case tilesRanOut
}

struct OkeyPlayerResult: Equatable {
    let isFinisher: Bool
    let didOpen: Bool
    /// Bitiş ödülü veya elde kalanların cezası (katlamalar dahil).
    let base: Int
    /// Elde kalan okeylerin cezası.
    let okeyPenalty: Int
    /// El sırasında anında yenen cezalar (işlek, okey atma, taşı geri koyma).
    let instantPenalty: Int

    var penalty: Int { base + okeyPenalty + instantPenalty }
}

/// 101 Okey'in kuralları ve durumu. Sıra 0 → 1 → 2 → 3 (saat yönünün tersi); eşler 0-2 ve 1-3'tür.
struct OkeyEngine {
    enum Phase { case draw, play, over }

    static let playerCount = 4
    static let notOpenedPenalty = 202
    static let finishReward = -101
    /// İşlek taş, okey atma, yandan alıp açamama ve elde kalan her okey için.
    static let foul = 101

    let settings: OkeySettings
    private(set) var totals = [0, 0, 0, 0]
    private(set) var handNumber = 0
    private(set) var starter: Int
    private(set) var current: Int
    private(set) var phase = Phase.over

    /// Son eleman çekilecek ilk taştır.
    private(set) var stock: [Tile] = []
    private(set) var indicator = Tile.with(.red, 1)
    private(set) var rules = OkeyRules(indicator: TileFace(color: .red, number: 1))
    private(set) var hands: [[Tile]] = [[], [], [], []]
    private(set) var discards: [[Tile]] = [[], [], [], []]
    private(set) var melds: [TableMeld] = []
    private(set) var openKinds: [OpenKind?] = [nil, nil, nil, nil]
    private(set) var seriesBar = OkeyRules.baseSeries
    private(set) var pairsBar = OkeyRules.basePairs
    /// Yandan alınıp henüz masada kullanılmamış taş.
    private(set) var takenTile: Tile?
    private(set) var finisher: Int?
    private(set) var finishedWithOkey = false
    /// Hiç açmamışken tek turda açıp bitirme.
    private(set) var finishedByHand = false
    /// Bu elde anında yenen cezalar; el sonunda toplama eklenir.
    private(set) var instantPenalties = [0, 0, 0, 0]
    private(set) var events: [OkeyEvent] = []
    private var openedThisTurn = false
    /// Yandaki taşı geri koyan oyuncu aynı turda onu yeniden alamaz.
    private(set) var hasReturned = false

    init(settings: OkeySettings, starter: Int) {
        self.settings = settings
        self.starter = starter
        current = starter
    }

    var isHandOver: Bool { phase == .over }
    var isGameOver: Bool { phase == .over && handNumber >= settings.hands }

    /// Eldeki oyuncunun taş alabileceği komşu (bir önce oynayan).
    static func previous(_ player: Int) -> Int { (player + 3) % 4 }

    // MARK: El başlangıcı

    mutating func startHand<G: RandomNumberGenerator>(using rng: inout G) {
        var tiles = Tile.fullSet
        fisherYatesShuffle(&tiles, using: &rng)
        startHand(tiles: tiles)
    }

    /// Sondan başa: gösterge, sonra başlayandan itibaren birer birer dağıtım (testler de kullanır).
    mutating func startHand(tiles: [Tile]) {
        if handNumber > 0 { starter = (starter + 1) % 4 }
        handNumber += 1
        current = starter
        stock = tiles
        hands = [[], [], [], []]
        discards = hands
        melds = []
        openKinds = [nil, nil, nil, nil]
        seriesBar = OkeyRules.baseSeries
        pairsBar = OkeyRules.basePairs
        takenTile = nil
        finisher = nil
        finishedWithOkey = false
        finishedByHand = false
        instantPenalties = [0, 0, 0, 0]
        events = []
        openedThisTurn = false
        hasReturned = false

        // Sahte okey gösterge olamaz; üstteki ilk renkli taş gösterge olur.
        let index = stock.lastIndex { !$0.isFakeOkey }!
        indicator = stock.remove(at: index)
        rules = OkeyRules(indicator: indicator.printed!)

        for i in 0..<(21 * 4 + 1) { hands[(starter + i) % 4].append(stock.removeLast()) }
        phase = .play   // başlayan 22 taşla oturur, çekmeden atar
    }

    // MARK: Hamleler

    @discardableResult
    mutating func drawFromStock() throws -> Tile {
        guard phase == .draw else { throw OkeyError.wrongPhase }
        guard let tile = stock.popLast() else { throw OkeyError.emptyStock }
        hands[current].append(tile)
        phase = .play
        return tile
    }

    @discardableResult
    mutating func takeDiscard() throws -> Tile {
        guard phase == .draw else { throw OkeyError.wrongPhase }
        guard !hasReturned, let tile = discards[Self.previous(current)].popLast() else { throw OkeyError.noDiscard }
        hands[current].append(tile)
        takenTile = tile
        phase = .play
        return tile
    }

    /// Yandan alınan taşla açılamadı veya işlenemedi: taş yerine konur, 101 ceza yazılır, oyuncu ortadan çeker.
    mutating func returnDiscard() throws {
        guard phase == .play, let tile = takenTile else { throw OkeyError.wrongPhase }
        hands[current].removeAll { $0 == tile }
        discards[Self.previous(current)].append(tile)
        takenTile = nil
        hasReturned = true
        phase = .draw
        instantPenalties[current] += Self.foul
        events.append(.returnedTaken(player: current))
    }

    /// Eli açar veya açılmış ele yeni perler ekler. Şekiller burada yeniden doğrulanır.
    mutating func lay(_ shapes: [MeldShape]) throws {
        guard phase == .play else { throw OkeyError.wrongPhase }
        guard !shapes.isEmpty else { throw OkeyError.invalidMeld }
        let kind: OpenKind = shapes[0].kind == .pair ? .pairs : .series
        let checked = try shapes.map { shape -> MeldShape in
            guard let valid = kind == .pairs ? rules.pair(shape.tiles) : rules.series(shape.tiles) else {
                throw OkeyError.invalidMeld
            }
            return valid
        }
        let used = checked.flatMap(\.tiles)
        guard Set(used).count == used.count, used.allSatisfy(hands[current].contains) else {
            throw OkeyError.tileNotInHand
        }
        if let opened = openKinds[current] {
            guard opened == kind else { throw OkeyError.wrongOpenKind }
        } else {
            let total = checked.map(\.points).reduce(0, +)
            if kind == .series, total < seriesBar { throw OkeyError.seriesTooLow(needed: seriesBar) }
            if kind == .pairs, checked.count < pairsBar { throw OkeyError.tooFewPairs(needed: pairsBar) }
            if let takenTile, !used.contains(takenTile) { throw OkeyError.mustUseTaken }
        }
        guard hands[current].count > used.count else { throw OkeyError.mustKeepOne }

        if openKinds[current] == nil {
            let value = kind == .series ? checked.map(\.points).reduce(0, +) : checked.count
            openKinds[current] = kind
            openedThisTurn = true
            events.append(.opened(player: current, kind: kind, value: value))
            if settings.isFolding {
                if kind == .series { seriesBar = value + 1 } else { pairsBar = value + 1 }
            }
        }
        hands[current].removeAll(where: used.contains)
        if let takenTile, used.contains(takenTile) { self.takenTile = nil }
        for shape in checked { melds.append(TableMeld(id: melds.count, owner: current, shape: shape)) }
    }

    /// Elini açmış oyuncu, kimin olduğuna bakmadan masadaki bir pere taş işler.
    /// Perdeki okey yerinde kalır, alınamaz.
    mutating func work(meld id: Int, with tile: Tile) throws {
        guard phase == .play else { throw OkeyError.wrongPhase }
        guard openKinds[current] != nil else { throw OkeyError.notOpened }
        guard hands[current].contains(tile) else { throw OkeyError.tileNotInHand }
        guard melds.indices.contains(id), let shape = rules.extend(melds[id].shape, with: tile) else {
            throw OkeyError.doesNotFit
        }
        guard hands[current].count > 1 else { throw OkeyError.mustKeepOne }
        melds[id].shape = shape
        hands[current].removeAll { $0 == tile }
        if takenTile == tile { takenTile = nil }
    }

    /// Masadaki bir perin ucuna eklenebilen taş işlektir. Okey her yere uyduğu için burada sayılmaz.
    func isWorkable(_ tile: Tile) -> Bool {
        !rules.isOkey(tile) && melds.contains { rules.extend($0.shape, with: tile) != nil }
    }

    /// Taş atar ve sırayı geçirir. Son taşını atan eli bitirir; ortada taş kalmadıysa el bitensiz kapanır.
    /// Bitiriş dışında işlek taş veya okey atan anında 101 ceza yer.
    mutating func discard(_ tile: Tile) throws {
        guard phase == .play else { throw OkeyError.wrongPhase }
        guard takenTile == nil else { throw OkeyError.mustUseTaken }
        guard let index = hands[current].firstIndex(of: tile) else { throw OkeyError.tileNotInHand }
        hands[current].remove(at: index)
        discards[current].append(tile)
        if hands[current].isEmpty {
            finisher = current
            finishedWithOkey = rules.isOkey(tile)
            finishedByHand = openedThisTurn
            phase = .over
            events.append(.finished(player: current, byHand: finishedByHand, withOkey: finishedWithOkey,
                                    pairs: openKinds[current] == .pairs))
            return
        }
        if rules.isOkey(tile) {
            instantPenalties[current] += Self.foul
            events.append(.okeyDiscard(player: current))
        } else if isWorkable(tile) {
            instantPenalties[current] += Self.foul
            events.append(.workableDiscard(player: current, tile: tile))
        }
        if stock.isEmpty {
            phase = .over
            events.append(.tilesRanOut)
        } else {
            current = (current + 1) % 4
            phase = .draw
            openedThisTurn = false
            hasReturned = false
        }
    }

    // MARK: Puanlama

    /// El bitince ceza puanlarını toplama ekler.
    ///
    /// Bitiren -101 alır; elden, okeyle ve çiftten bitişin her biri bunu ikiye katlar.
    /// Diğerleri: açmayan 202, açan elinde kalanların toplamı (çift açmışsa iki katı). Elden bitiş ve
    /// okey vurma bu cezayı ayrı ayrı ikiye katlar. Elde kalan her okey ve anlık cezalar katlanmadan eklenir.
    mutating func finishHand() -> [OkeyPlayerResult] {
        precondition(phase == .over)
        let factor = (finishedByHand ? 2 : 1) * (finishedWithOkey ? 2 : 1)
        let results = (0..<4).map { player -> OkeyPlayerResult in
            let isPairs = openKinds[player] == .pairs
            if player == finisher {
                return OkeyPlayerResult(isFinisher: true, didOpen: true, base: Self.finishReward * factor * (isPairs ? 2 : 1),
                                        okeyPenalty: 0, instantPenalty: instantPenalties[player])
            }
            let okeys = hands[player].filter(rules.isOkey).count
            let left = hands[player].filter { !rules.isOkey($0) }.map(rules.value).reduce(0, +)
            let base = openKinds[player] == nil ? Self.notOpenedPenalty : left * (isPairs ? 2 : 1)
            return OkeyPlayerResult(isFinisher: false, didOpen: openKinds[player] != nil, base: base * factor,
                                    okeyPenalty: okeys * Self.foul, instantPenalty: instantPenalties[player])
        }
        for player in 0..<4 { totals[player] += results[player].penalty }
        return results
    }

    /// Sıralamadaki taraflar: tekli oyunda oyuncular, eşli oyunda takımlar.
    var sides: [[Int]] { settings.isTeam ? [[0, 2], [1, 3]] : [[0], [1], [2], [3]] }

    func total(of side: [Int]) -> Int { side.map { totals[$0] }.reduce(0, +) }

    /// En düşük cezalı taraf(lar); eşitlikte birden fazla olabilir.
    var leaders: [[Int]] {
        let best = sides.map(total).min()!
        return sides.filter { total(of: $0) == best }
    }
}
