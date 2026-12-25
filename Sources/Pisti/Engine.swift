import Foundation

// Oyunun saf kuralları. Bu dosya SceneKit/SwiftUI bilmez; bu sayede tek başına test edilebilir.

enum Suit: Int, CaseIterable {
    case clubs, diamonds, hearts, spades   // Sinek, Karo, Kupa, Maça

    var isRed: Bool { self == .diamonds || self == .hearts }
}

enum Rank: Int, CaseIterable {
    case ace = 1, two, three, four, five, six, seven, eight, nine, ten, jack, queen, king

    var label: String {
        switch self {
        case .ace: return "A"
        case .jack: return "J"
        case .queen: return "Q"
        case .king: return "K"
        default: return String(rawValue)
        }
    }
}

struct Card: Hashable {
    let suit: Suit
    let rank: Rank

    static let clubTwo = Card(suit: .clubs, rank: .two)
    static let diamondTen = Card(suit: .diamonds, rank: .ten)

    /// As 1, Vale 1, Sinek 2'lisi 2, Karo 10'lusu 3 puan.
    var points: Int {
        if self == .clubTwo { return 2 }
        if self == .diamondTen { return 3 }
        return rank == .ace || rank == .jack ? 1 : 0
    }

    static let fullDeck: [Card] = Suit.allCases.flatMap { suit in
        Rank.allCases.map { Card(suit: suit, rank: $0) }
    }
}

enum CaptureKind {
    case normal, pisti, jackPisti

    var bonus: Int {
        switch self {
        case .normal: return 0
        case .pisti: return 10
        case .jackPisti: return 20
        }
    }
}

struct Move {
    let player: Int
    let card: Card
    /// nil ise kart yerde kaldı.
    let capture: CaptureKind?
    /// Alınan kartlar, alttan üste; atılan kart sondadır.
    let captured: [Card]
}

struct HandScore {
    var aces = 0
    var jacks = 0
    var hasClubTwo = false
    var hasDiamondTen = false
    var pistis = 0
    var jackPistis = 0
    var cardCount = 0
    var hasMostCards = false

    var total: Int {
        aces + jacks + (hasClubTwo ? 2 : 0) + (hasDiamondTen ? 3 : 0)
            + pistis * CaptureKind.pisti.bonus + jackPistis * CaptureKind.jackPisti.bonus
            + (hasMostCards ? 3 : 0)
    }
}

struct HandResult {
    let scores: [HandScore]
    let leftovers: [Card]
    let leftoverOwner: Int?
}

struct GameEngine {
    static let targetChoices = [51, 101, 151, 201]
    static let cardsPerDeal = 4

    let playerCount: Int
    /// Oyun bu puana ulaşılınca biter.
    let target: Int
    private(set) var totals: [Int]
    private(set) var handNumber = 0
    private(set) var starter: Int
    private(set) var current: Int

    /// Son eleman destenin en üstüdür.
    private(set) var deck: [Card] = []
    /// Son eleman yerdeki en üst karttır. El başında ilk 3 kart kapalıdır.
    private(set) var pile: [Card] = []
    private(set) var hands: [[Card]]
    private(set) var captured: [[Card]]
    private(set) var pistis: [Int]
    private(set) var jackPistis: [Int]
    private(set) var lastCapturer: Int?

    init(playerCount: Int, starter: Int, target: Int = 101) {
        precondition(playerCount == 2 || playerCount == 4)
        self.playerCount = playerCount
        self.starter = starter
        self.target = target
        current = starter
        totals = Array(repeating: 0, count: playerCount)
        hands = Array(repeating: [], count: playerCount)
        captured = hands
        pistis = totals
        jackPistis = totals
    }

    var needsDeal: Bool { hands.allSatisfy(\.isEmpty) && !deck.isEmpty }
    var isHandOver: Bool { hands.allSatisfy(\.isEmpty) && deck.isEmpty }

    /// Hedefe ulaşanlar içinde en yüksek puanlı oyuncu. Tepede eşitlik varsa nil döner ve bir el daha oynanır.
    var winner: Int? {
        guard let best = totals.max(), best >= target else { return nil }
        let leaders = totals.indices.filter { totals[$0] == best }
        return leaders.count == 1 ? leaders[0] : nil
    }

    mutating func startHand<G: RandomNumberGenerator>(using rng: inout G) {
        var cards = Card.fullDeck
        fisherYatesShuffle(&cards, using: &rng)
        startHand(deck: cards)
    }

    /// Verilen sıradaki desteyle el başlatır (testler de bunu kullanır).
    mutating func startHand(deck cards: [Card]) {
        if handNumber > 0 { starter = (starter + 1) % playerCount }
        handNumber += 1
        current = starter
        deck = cards
        hands = Array(repeating: [], count: playerCount)
        captured = hands
        pistis = Array(repeating: 0, count: playerCount)
        jackPistis = pistis
        lastCapturer = nil
        pile = (0..<4).map { _ in deck.removeLast() }
    }

    /// Her oyuncuya sırayla birer birer 4 kart dağıtır; dağıtım sırasını döndürür.
    mutating func dealRound() -> [(player: Int, card: Card)] {
        var order: [(player: Int, card: Card)] = []
        for _ in 0..<Self.cardsPerDeal {
            for offset in 0..<playerCount where !deck.isEmpty {
                let player = (starter + offset) % playerCount
                let card = deck.removeLast()
                hands[player].append(card)
                order.append((player, card))
            }
        }
        return order
    }

    mutating func play(_ card: Card) -> Move {
        let player = current
        guard let index = hands[player].firstIndex(of: card) else {
            preconditionFailure("Oyuncunun elinde olmayan kart oynanamaz")
        }
        hands[player].remove(at: index)
        current = (current + 1) % playerCount

        var kind: CaptureKind?
        if let top = pile.last, top.rank == card.rank || card.rank == .jack {
            if pile.count == 1 && top.rank == card.rank {
                kind = card.rank == .jack ? .jackPisti : .pisti
            } else {
                kind = .normal
            }
        }

        pile.append(card)
        guard let kind else { return Move(player: player, card: card, capture: nil, captured: []) }

        let taken = pile
        pile = []
        captured[player] += taken
        lastCapturer = player
        if kind == .pisti { pistis[player] += 1 }
        if kind == .jackPisti { jackPistis[player] += 1 }
        return Move(player: player, card: card, capture: kind, captured: taken)
    }

    /// Yerde kalanları son alana verir, puanları hesaplar ve toplama ekler.
    mutating func finishHand() -> HandResult {
        let leftovers = pile
        if let owner = lastCapturer { captured[owner] += leftovers }
        pile = []

        var scores = (0..<playerCount).map { p in
            HandScore(
                aces: captured[p].filter { $0.rank == .ace }.count,
                jacks: captured[p].filter { $0.rank == .jack }.count,
                hasClubTwo: captured[p].contains(.clubTwo),
                hasDiamondTen: captured[p].contains(.diamondTen),
                pistis: pistis[p],
                jackPistis: jackPistis[p],
                cardCount: captured[p].count)
        }
        // Kart sayısında eşitlik varsa +3 kimseye yazılmaz.
        let most = scores.map(\.cardCount).max() ?? 0
        let leaders = scores.indices.filter { scores[$0].cardCount == most }
        if most > 0 && leaders.count == 1 { scores[leaders[0]].hasMostCards = true }

        for p in 0..<playerCount { totals[p] += scores[p].total }
        return HandResult(scores: scores, leftovers: leftovers, leftoverOwner: lastCapturer)
    }
}

/// Bot yalnızca parametre olarak verilenleri görür: kendi eli, yerdeki açık kart ve yerdeki kart sayısı.
/// Desteye, rakip ellere veya geçmiş kartlara erişimi yoktur.
enum Bot {
    static func choose<G: RandomNumberGenerator>(
        hand: [Card], top: Card?, pileCount: Int, using rng: inout G
    ) -> Card {
        precondition(!hand.isEmpty)

        if let top {
            // Aynı değerde kart varsa al; birden fazlaysa puanlı olanı garantiye al.
            if let match = hand.filter({ $0.rank == top.rank }).max(by: { $0.points < $1.points }) {
                return match
            }
            // Vale'yi az kart için harcamaya isteksiz, kalabalık veya puanlı yer için istekli.
            if let jack = hand.first(where: { $0.rank == .jack }) {
                var desire = [0.05, 0.05, 0.25, 0.5][min(pileCount, 3)]
                if pileCount >= 4 { desire = 0.85 }
                if top.points > 0 { desire += 0.35 }
                if Double.random(in: 0..<1, using: &rng) < desire { return jack }
            }
        }

        // Alamıyorsa en az pişman olacağı kartı atar.
        var best = hand[0]
        var bestCost = Double.infinity
        for card in hand {
            var cost = Double.random(in: 0..<1, using: &rng)
            if card.rank == .jack {
                cost += 100
            } else {
                cost += Double(card.points) * 2.5 * (1 + 0.1 * Double(pileCount))
                // Eşi elimde olan kartı rakibin tutturma ihtimali düşük, benim geri alma ihtimalim yüksek.
                let twins = hand.filter { $0.rank == card.rank }.count - 1
                cost -= Double(twins) * (pileCount == 0 ? 2.0 : 1.2)
            }
            if cost < bestCost {
                best = card
                bestCost = cost
            }
        }
        return best
    }
}
