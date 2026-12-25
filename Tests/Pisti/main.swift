import Foundation

// Çalıştırma: ./build.sh --test

var failures = 0
func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if !condition {
        failures += 1
        print("HATA (satır \(line)): \(message)")
    }
}

func c(_ s: Suit, _ r: Rank) -> Card { Card(suit: s, rank: r) }

/// İstenen yer kartları (alttan üste) ve dağıtım sırasıyla 2 kişilik el kurar.
func rigged(pile: [Card], deal: [Card]) -> GameEngine {
    let front = pile + deal
    let rest = Card.fullDeck.filter { !front.contains($0) }
    var engine = GameEngine(playerCount: 2, starter: 0)
    engine.startHand(deck: rest + front.reversed())
    _ = engine.dealRound()
    return engine
}

let closed = [c(.clubs, .three), c(.clubs, .four), c(.clubs, .five)]

// Eşleşme 4 kartı alır ama pişti değildir.
do {
    var e = rigged(pile: closed + [c(.hearts, .nine)], deal: [c(.spades, .nine), c(.hearts, .two)])
    check(e.pile == closed + [c(.hearts, .nine)], "başlangıç yeri")
    let m = e.play(c(.spades, .nine))
    check(m.capture == .normal && m.captured.count == 5 && e.pile.isEmpty, "normal alma")
    // Boş yere atılan kart, sonra eşi: pişti.
    let a = e.play(c(.hearts, .two))
    check(a.capture == nil && e.pile.count == 1, "boş yere atma")
}

// Pişti, valeyle tek kart alma, valeli pişti, boş yere vale.
do {
    let deal = [
        c(.spades, .nine), c(.hearts, .two),      // tur 1: oyuncu 0 alır, 1 boş yere 2 atar
        c(.spades, .two), c(.hearts, .jack),      // tur 2: 0 pişti; 1 boş yere vale
        c(.spades, .jack), c(.hearts, .seven),    // tur 3: 0 valeli pişti; 1 boş yere 7
        c(.clubs, .jack), c(.hearts, .eight),     // tur 4: 0 valeyle tek kart alır (pişti değil)
    ]
    var e = rigged(pile: closed + [c(.hearts, .nine)], deal: deal)
    let kinds = deal.map { e.play($0).capture }
    check(kinds == [.normal, nil, .pisti, nil, .jackPisti, nil, .normal, nil], "alma türleri: \(kinds)")
    check(e.pistis == [1, 0] && e.jackPistis == [1, 0], "pişti sayıları")
    check(e.needsDeal, "yeniden dağıtım gerekir")
}

// Eşleşmeyen kart yerde kalır.
do {
    var e = rigged(pile: closed + [c(.hearts, .nine)], deal: [c(.spades, .king)])
    check(e.play(c(.spades, .king)).capture == nil && e.pile.count == 5, "eşleşmeyen kart")
}

check(Card.fullDeck.map(\.points).reduce(0, +) == 13, "destedeki kart puanı 13 olmalı")
check(Set(Card.fullDeck).count == 52, "52 farklı kart")

// Karıştırma: kart kaybetmez ve her kart her konuma yaklaşık eşit sıklıkta düşer.
do {
    var rng = SystemRandomNumberGenerator()
    let n = 52_000
    var firstPositions = [Int](repeating: 0, count: 52)
    let probe = Card.fullDeck[0]
    for _ in 0..<n {
        var d = Card.fullDeck
        fisherYatesShuffle(&d, using: &rng)
        firstPositions[d.firstIndex(of: probe)!] += 1
        if Set(d).count != 52 { check(false, "karıştırma kart kaybetti"); break }
    }
    let chi = firstPositions.map { pow(Double($0) - 1000, 2) / 1000 }.reduce(0, +)
    check(chi < 110, "karıştırma dağılımı düzgün değil, ki-kare \(chi)")   // sd=51, p≈0.000003
}

// Botlarla tam oyunlar: değişmezler her hamlede korunur.
for playerCount in [2, 4] {
    var rng = SystemRandomNumberGenerator()
    var hands = 0, pistis = 0, jackPistis = 0
    var wins = [Int](repeating: 0, count: playerCount)
    for game in 0..<2000 {
        var e = GameEngine(playerCount: playerCount, starter: game % playerCount)
        while e.winner == nil {
            let before = e.totals
            e.startHand(using: &rng)
            while !e.isHandOver {
                if e.needsDeal {
                    _ = e.dealRound()
                    check(e.hands.allSatisfy { $0.count == 4 }, "herkese 4 kart")
                }
                let card = Bot.choose(hand: e.hands[e.current], top: e.pile.last,
                                      pileCount: e.pile.count, using: &rng)
                _ = e.play(card)
                let all = e.deck + e.pile + e.hands.flatMap { $0 } + e.captured.flatMap { $0 }
                if all.count != 52 || Set(all).count != 52 { check(false, "kart korunumu") }
            }
            let r = e.finishHand()
            hands += 1
            pistis += e.pistis.reduce(0, +)
            jackPistis += e.jackPistis.reduce(0, +)
            let bonus = e.pistis.reduce(0, +) * 10 + e.jackPistis.reduce(0, +) * 20
            let most = r.scores.contains(where: \.hasMostCards) ? 3 : 0
            if r.leftoverOwner != nil {
                check(r.scores.map(\.total).reduce(0, +) == 13 + bonus + most, "el puanı toplamı")
                check(r.scores.map(\.cardCount).reduce(0, +) == 52, "52 kart paylaşıldı")
            }
            check(zip(before, e.totals).enumerated().allSatisfy { $1.1 - $1.0 == r.scores[$0].total }, "toplam")
        }
        check(e.totals[e.winner!] >= 101, "kazanan 101'e ulaşmalı")
        wins[e.winner!] += 1
    }
    print("\(playerCount) kişilik: 2000 oyun, \(hands) el, \(pistis) pişti, \(jackPistis) valeli pişti, galibiyetler \(wins)")
}

// Seçilen bitiş puanı uygulanır.
for target in GameEngine.targetChoices {
    var rng = SystemRandomNumberGenerator()
    for _ in 0..<200 {
        var e = GameEngine(playerCount: 2, starter: 0, target: target)
        while e.winner == nil {
            check(e.totals.max()! < target || e.totals[0] == e.totals[1], "hedefe ulaşan oyun sürmemeli")
            e.startHand(using: &rng)
            while !e.isHandOver {
                if e.needsDeal { _ = e.dealRound() }
                _ = e.play(Bot.choose(hand: e.hands[e.current], top: e.pile.last, pileCount: e.pile.count, using: &rng))
            }
            _ = e.finishHand()
        }
        check(e.totals[e.winner!] >= target, "bitiş puanı \(target)")
    }
}

print(failures == 0 ? "Tüm testler geçti." : "\(failures) hata var.")
exit(failures == 0 ? 0 : 1)
