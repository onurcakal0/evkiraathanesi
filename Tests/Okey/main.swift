import Foundation

// Çalıştırma: ./build.sh --test

setvbuf(stdout, nil, _IOLBF, 0)
var failures = 0
func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if !condition {
        failures += 1
        if failures < 30 { print("HATA (satır \(line)): \(message)") }
    }
}
func throwsError(_ expected: OkeyError, line: Int = #line, _ body: () throws -> Void) {
    do { try body(); check(false, "\(expected) bekleniyordu", line: line) }
    catch { check(error as? OkeyError == expected, "\(expected) yerine \(error)", line: line) }
}
func t(_ c: TileColor, _ n: Int, _ copy: Int = 0) -> Tile { .with(c, n, copy: copy) }

// MARK: Taşlar ve perler. Gösterge kırmızı 4, okey kırmızı 5.
let rules = OkeyRules(indicator: TileFace(color: .red, number: 4))
let joker = t(.red, 5), joker2 = t(.red, 5, 1), fake = Tile(id: 104)

check(Dictionary(grouping: Tile.fullSet.compactMap(\.printed), by: { $0 }).allSatisfy { $1.count == 2 }, "her yüzden iki taş")
check(Set(Tile.fullSet.compactMap(\.printed)).count == 52 && Tile.fullSet.filter(\.isFakeOkey).count == 2, "106 taş")
check(OkeyRules(indicator: TileFace(color: .blue, number: 13)).okey == TileFace(color: .blue, number: 1), "13 göstergesinde okey 1")

check(rules.series([t(.blue, 3), t(.blue, 4), t(.blue, 5)])?.points == 12, "seri")
check(rules.series([t(.blue, 4), t(.blue, 3), t(.blue, 5)])?.points == 12, "karışık sıralı seri")
check(rules.series([t(.blue, 12), t(.blue, 13), t(.blue, 1)]) == nil, "13'ten sonra 1 gelmez")
check(rules.series([t(.blue, 3), t(.black, 4), t(.blue, 5)]) == nil, "renk karışık seri")
check(rules.series([t(.blue, 3), t(.blue, 4)]) == nil, "iki taş per değildir")
check(rules.series([t(.red, 9), t(.blue, 9), t(.black, 9), t(.yellow, 9)])?.points == 36, "dörtlü grup")
check(rules.series([t(.red, 9), t(.blue, 9), t(.blue, 9, 1)]) == nil, "grupta aynı renk")
check(rules.series([t(.blue, 3), joker, t(.blue, 5)])?.numbers == [3, 4, 5], "okey ortada")
check(rules.series([t(.blue, 12), t(.blue, 13), joker])?.numbers == [11, 12, 13], "okey 13'ten sonra başa geçer")
check(rules.series([joker, t(.blue, 13), joker2])?.points == 39, "iki okeyle grup")
check(rules.series([fake, t(.red, 6), t(.red, 7)])?.points == 18, "sahte okey, okeyin değerini alır")
check(rules.series([t(.blue, 4), t(.blue, 5), t(.red, 5)])?.points == 15, "gerçek okey jokerdir")
check(rules.pair([t(.blue, 3), t(.blue, 3, 1)]) != nil && rules.pair([t(.blue, 3), joker]) != nil, "çift")
check(rules.pair([t(.blue, 3), t(.red, 3)]) == nil, "farklı renk çift değildir")

func e2e(_ tiles: [Tile]) -> MeldShape { rules.series(tiles)! }
let run = rules.series([t(.blue, 3), t(.blue, 4), t(.blue, 5)])!
check(rules.extend(run, with: t(.blue, 6))?.numbers == [3, 4, 5, 6], "üste işleme")
check(rules.extend(run, with: t(.blue, 2))?.numbers == [2, 3, 4, 5], "alta işleme")
check(rules.extend(run, with: t(.blue, 7)) == nil && rules.extend(run, with: t(.black, 6)) == nil, "uymayan işleme")
let trio = rules.series([t(.red, 9), t(.blue, 9), joker])!
check(rules.extend(trio, with: t(.black, 9)) != nil && rules.extend(trio, with: t(.red, 9, 1)) == nil, "gruba işleme")
check(rules.extend(rules.pair([t(.blue, 3), t(.blue, 3, 1)])!, with: joker) == nil, "çifte işlenmez")

// MARK: Çözücü, kaba kuvvetle karşılaştırılır.
func bruteForce(_ hand: [Tile]) -> Int {
    guard let first = hand.first else { return 0 }
    let rest = Array(hand.dropFirst())
    var best = bruteForce(rest)
    for mask in 1..<(1 << rest.count) where (2...4).contains(mask.nonzeroBitCount) {
        let chosen = rest.indices.filter { mask >> $0 & 1 == 1 }.map { rest[$0] }
        guard let shape = rules.series([first] + chosen) else { continue }
        best = max(best, shape.points + bruteForce(rest.filter { !chosen.contains($0) }))
    }
    return best
}
var rng = SystemRandomNumberGenerator()
let solver = HandSolver(rules: rules)
for round in 0..<60 {
    // Per çıkma ihtimali yüksek olsun diye dar bir havuzdan 9 taş.
    var pool = Tile.fullSet.filter { ($0.printed?.number ?? 1) <= 6 && $0 != joker && $0 != joker2 }
    fisherYatesShuffle(&pool, using: &rng)
    let hand = Array(pool.prefix(round % 3 == 0 ? 9 : 8)) + (round % 3 == 1 ? [joker] : [])
    let shapes = solver.bestSeries(hand)
    let used = shapes.flatMap(\.tiles)
    check(Set(used).count == used.count && used.allSatisfy(hand.contains), "çözüm taşları")
    check(shapes.allSatisfy { rules.series($0.tiles)?.points ?? 0 >= $0.points }, "çözüm perleri geçerli")
    let mine = shapes.map(\.points).reduce(0, +), brute = bruteForce(hand)
    check(mine == brute, "çözücü \(mine), kaba kuvvet \(brute)")
}

// MARK: Istaka
do {
    var rack = RackLayout()
    let hand = [t(.blue, 3), t(.blue, 4), t(.blue, 5), t(.red, 9), t(.blue, 9), t(.black, 9), t(.yellow, 1)]
    rack.sync(with: hand)
    check(Set(rack.tiles) == Set(hand), "eşitleme")
    rack.arrange([Array(hand[0..<3]), Array(hand[3..<6])], rest: [hand[6]])
    check(rack.series(rules).map(\.points).reduce(0, +) == 39, "ıstakadaki perler")
    rack.move(hand[6], to: 0)   // dolu göz: diğerleri kayar
    check(rack[0] == hand[6] && rack[1] == hand[0] && Set(rack.tiles) == Set(hand), "araya sokma")
    check(rack.series(rules).map(\.points).reduce(0, +) == 39, "bitişik taş peri bozmaz")
    // Dolu ıstakada rastgele taşımalar taş kaybetmez.
    let many = Array(Tile.fullSet.prefix(22))
    rack.sync(with: many)
    for _ in 0..<2000 {
        rack.move(many.randomElement()!, to: Int.random(in: 0..<RackLayout.size))
        if Set(rack.tiles) != Set(many) || rack.tiles.count != 22 { check(false, "taşımada taş kayboldu"); break }
    }
    for _ in 0..<500 {
        let random = Array(Tile.fullSet.shuffled().prefix(22))
        rack.sync(with: random)
        let shapes = solver.bestSeries(random), used = Set(shapes.flatMap(\.tiles))
        rack.arrange(shapes.map(\.tiles), rest: random.filter { !used.contains($0) })
        check(Set(rack.tiles) == Set(random) && rack.tiles.count == 22, "seri dizme taş korur")
        check(rack.series(rules).map(\.points).reduce(0, +) >= shapes.map(\.points).reduce(0, +), "seri dizme puanı korur")
        let pairs = solver.bestPairs(random), inPairs = Set(pairs.flatMap(\.tiles))
        rack.arrange(pairs.map(\.tiles), rest: random.filter { !inPairs.contains($0) })
        check(rack.pairs(rules).count >= pairs.count && rack.tiles.count == 22, "çift dizme")
    }
}

// MARK: Kurallar, hazırlanmış ellerle
/// Oyuncu 0 başlar ve `hand` (22 taş) ile oturur; gösterge kırmızı 4.
func rigged(_ hand: [Tile], next: [Tile] = [], folding: Bool = false) -> OkeyEngine {
    var rest = Tile.fullSet.filter { !hand.contains($0) && !next.contains($0) && $0 != t(.red, 4) }
    var mine = hand, second = next, order: [Tile] = []
    for i in 0..<85 {
        if i % 4 == 0 { order.append(mine.removeFirst()) }
        else if i % 4 == 1, !second.isEmpty { order.append(second.removeFirst()) }
        else { order.append(rest.removeFirst()) }
    }
    var e = OkeyEngine(settings: OkeySettings(hands: 3, isTeam: false, isAssisted: true, isFolding: folding), starter: 0)
    e.startHand(tiles: rest + order.reversed() + [t(.red, 4)])
    return e
}
let high: [[Tile]] = [
    [t(.blue, 10), t(.blue, 11), t(.blue, 12), t(.blue, 13)],     // 46
    [t(.black, 10), t(.black, 11), t(.black, 12), t(.black, 13)], // 46
    [t(.yellow, 1), t(.yellow, 2), t(.yellow, 3)],                // 6
    [t(.yellow, 4), t(.yellow, 5), t(.yellow, 6)],                // 15 -> 113
]
let filler = [t(.black, 1), t(.black, 3), t(.red, 1), t(.red, 7), t(.blue, 2), t(.blue, 14 - 9), t(.red, 11), joker]
do {
    var e = rigged(high.flatMap { $0 } + filler)
    check(e.hands.map(\.count) == [22, 21, 21, 21] && e.stock.count == 20, "dağıtım")
    check(e.phase == .play && e.rules.okey == TileFace(color: .red, number: 5), "başlayan çekmeden oynar")
    let shapes = high.compactMap(e.rules.series)
    throwsError(.wrongPhase) { try e.drawFromStock() }
    throwsError(.seriesTooLow(needed: 101)) { try e.lay(Array(shapes[0...2])) }                     // 98
    throwsError(.notOpened) { try e.work(meld: 0, with: joker) }
    throwsError(.tooFewPairs(needed: 5)) { try e.lay([e.rules.pair([t(.black, 1), joker])!]) }
    do { try e.lay(shapes) } catch { check(false, "113 ile açılmalı: \(error)") }
    check(e.hands[0].count == 8 && e.melds.count == 4 && e.seriesBar == 101, "katlamasızda baraj değişmez")
    throwsError(.wrongOpenKind) { try e.lay([e.rules.pair([t(.black, 1), joker])!]) }
    throwsError(.doesNotFit) { try e.work(meld: 0, with: t(.red, 7)) }
    do { try e.discard(t(.red, 11)) } catch { check(false, "atma") }
    check(e.current == 1 && e.phase == .draw, "sıra geçer")
    // Yandan alınan taş kullanılmadan atılamaz, geri verilebilir.
    try! e.takeDiscard()
    throwsError(.mustUseTaken) { try e.discard(e.hands[1][0]) }
    try! e.returnDiscard()
    check(e.phase == .draw && e.discards[0].last == t(.red, 11) && e.hands[1].count == 21, "geri verme")
    try! e.drawFromStock()
    check(e.hands[1].count == 22 && e.stock.count == 19, "çekme")
}
do {   // katlamalı: sonraki 113'ün üstünde açmalı
    let second = [t(.blue, 10, 1), t(.blue, 11, 1), t(.blue, 12, 1), t(.blue, 13, 1),
                  t(.black, 10, 1), t(.black, 11, 1), t(.black, 12, 1), t(.black, 13, 1),
                  t(.yellow, 6, 1), t(.yellow, 7, 1), t(.yellow, 8, 1), t(.red, 1, 1), t(.red, 2), t(.red, 3)]
    var e = rigged(high.flatMap { $0 } + filler, next: second, folding: true)
    try! e.lay(high.compactMap(e.rules.series))
    check(e.seriesBar == 114, "katlamalı baraj 114")
    try! e.discard(t(.red, 11))
    try! e.drawFromStock()
    throwsError(.seriesTooLow(needed: 114)) {
        try e.lay([e.rules.series(Array(second[0..<4]))!, e.rules.series(Array(second[4..<8]))!, e.rules.series(Array(second[8..<11]))!])  // 113
    }
}
do {   // çift açma ve puanlama
    let pairs = (1...5).map { [t(.blue, $0), t(.blue, $0, 1)] }
    var e = rigged(pairs.flatMap { $0 } + (6...13).map { t(.black, $0) } + [t(.yellow, 2), t(.yellow, 9), t(.red, 9), t(.red, 13)])
    throwsError(.tooFewPairs(needed: 5)) { try e.lay(pairs.prefix(4).compactMap(e.rules.pair)) }
    try! e.lay(pairs.compactMap(e.rules.pair))
    check(e.openKinds[0] == .pairs, "çift açtı")
    throwsError(.wrongOpenKind) { try e.lay([e.rules.series([t(.black, 6), t(.black, 7), t(.black, 8)])!]) }
}
// MARK: Bitişler ve cezalar
let runs = [(1...7).map { t(.blue, $0) }, (7...13).map { t(.black, $0) }, (7...13).map { t(.yellow, $0) }]
do {   // elden + okey vurma: 21 taş per, son taş okey
    var e = rigged(runs.flatMap { $0 } + [joker])
    check(OkeyBot.finishingAction(e.view(for: 0)) != nil, "bot elden okey vurmayı görmeli")
    try! e.lay(runs.compactMap(e.rules.series))
    throwsError(.mustKeepOne) { try e.work(meld: 0, with: joker) }
    try! e.discard(joker)
    check(e.events.last == .finished(player: 0, byHand: true, withOkey: true, pairs: false), "bitiş olayı")
    let r = e.finishHand()
    check(r[0].penalty == -404, "elden ve okeyle -404")
    for p in 1..<4 {
        let okeys = e.hands[p].filter(e.rules.isOkey).count
        check(r[p].base == 808 && r[p].okeyPenalty == okeys * 101 && r[p].penalty == 808 + okeys * 101, "açmayana 202x2x2")
    }
    check(e.leaders == [[0]], "en düşük ceza kazanır")
}
do {   // elden bitme, okeysiz
    var e = rigged(runs.flatMap { $0 } + [t(.red, 9)])
    try! e.lay(runs.compactMap(e.rules.series))
    try! e.discard(t(.red, 9))
    let r = e.finishHand()
    check(e.finishedByHand && !e.finishedWithOkey && r[0].penalty == -202, "elden -202")
    check(r[1...].allSatisfy { $0.base == 404 }, "elden bitişte açmayana 404")
}
/// Bir sonraki sefer oyuncu 0'a gelene kadar diğerleri çeker ve zararsız bir taş atar.
func passOthers(_ e: inout OkeyEngine) {
    while e.current != 0 && !e.isHandOver {
        try! e.drawFromStock()
        let safe = e.hands[e.current].first { !e.rules.isOkey($0) && !e.isWorkable($0) }!
        try! e.discard(safe)
    }
}
do {   // işlek ceza, okey atma cezası, elde kalan okey
    var e = rigged(high.flatMap { $0 } + filler)
    try! e.lay(high.compactMap(e.rules.series))   // mavi 10-13, siyah 10-13, sarı 1-3, sarı 4-6
    check(!e.isWorkable(joker) && !e.isWorkable(t(.red, 7)), "işlek olmayan")
    try! e.discard(joker)                          // oyun ortasında okey atma
    check(e.instantPenalties == [101, 0, 0, 0] && e.events.last == .okeyDiscard(player: 0), "okey atana 101")
    try! e.drawFromStock()
    if let workable = e.hands[1].first(where: e.isWorkable) {
        try! e.discard(workable)
        check(e.instantPenalties[1] == 101 && e.events.last == .workableDiscard(player: 1, tile: workable), "işlek atana 101")
    } else { check(false, "işlek taş bulunamadı") }
    passOthers(&e)
    try! e.drawFromStock()
    try! e.discard(t(.red, 7))
    check(e.instantPenalties == [101, 101, 0, 0], "zararsız taş ceza getirmez")
}
do {   // yerdeki okey alınmaz; elde kalan okey +101
    let withOkey: [[Tile]] = [
        [t(.blue, 11), joker, t(.blue, 13)], [t(.black, 13), t(.yellow, 13), t(.red, 13)],
        [t(.black, 10), t(.black, 11), t(.black, 12)],   // 36 + 39 + 33 = 108
    ]
    var e = rigged(withOkey.flatMap { $0 } + [t(.blue, 12), t(.red, 1), t(.red, 2), t(.black, 2), t(.black, 4), t(.yellow, 4),
                                              t(.yellow, 6), t(.yellow, 8), t(.red, 8), t(.blue, 2), joker2, t(.red, 10), t(.black, 7)])
    try! e.lay(withOkey.compactMap(e.rules.series))
    throwsError(.doesNotFit) { try e.work(meld: 0, with: t(.blue, 12)) }
    check(e.melds[0].shape.tiles.contains(joker), "okey yerinde kalır")
    while !e.isHandOver {
        if e.phase == .draw { try! e.drawFromStock() }
        let hand = e.hands[e.current].filter { !e.rules.isOkey($0) }
        try! e.discard(hand.first { !e.isWorkable($0) } ?? hand[0])
    }
    check(e.finishHand()[0].okeyPenalty == 101, "elde kalan okey +101")
}
do {   // bot: işlek olmayanı seçer, yalnızca işlek kaldıysa mecburen onu atar, okeyi atmaz
    let shapes = [e2e([t(.blue, 3), t(.blue, 4), t(.blue, 5)]), e2e([t(.red, 9), t(.blue, 9), t(.black, 9)])]
    let melds = shapes.enumerated().map { TableMeld(id: $0.offset, owner: 1, shape: $0.element) }
    func pick(_ hand: [Tile]) -> Tile {
        OkeyBot.chooseDiscard(OkeyView(hand: hand, rules: rules, melds: melds, openKind: nil, seriesBar: 101, pairsBar: 5,
                                       takenTile: nil, offered: nil, visibleDiscards: []), using: &rng)
    }
    for _ in 0..<50 {
        check(pick([t(.blue, 6), t(.yellow, 9), t(.black, 13), joker]) == t(.black, 13), "işlek olmayanı atmalı")
        check([t(.blue, 6), t(.yellow, 9)].contains(pick([t(.blue, 6), t(.yellow, 9), joker])), "mecburi işlek")
    }
}
do {   // yandan alıp geri koyma
    var e = rigged(high.flatMap { $0 } + filler)
    try! e.discard(t(.red, 11))
    try! e.takeDiscard()
    try! e.returnDiscard()
    check(e.instantPenalties == [0, 101, 0, 0] && e.events.last == .returnedTaken(player: 1), "geri koyana 101")
    throwsError(.noDiscard) { try e.takeDiscard() }
    try! e.drawFromStock()
}
do {   // çift açan bitemezse iki katı, çiftten biten -202
    let pairs = (1...10).map { [t(.blue, $0), t(.blue, $0, 1)] }
    var e = rigged(pairs.flatMap { $0 } + [t(.red, 13), t(.yellow, 13)])
    try! e.lay(pairs.compactMap(e.rules.pair))
    try! e.discard(t(.yellow, 13))
    var still = e
    while !still.isHandOver {
        try! still.drawFromStock()
        let hand = still.hands[still.current]
        let tile = still.current == 0 ? hand.last! : hand.first { !still.rules.isOkey($0) }!
        try! still.discard(tile)
    }
    let left = still.finishHand()[0]
    check(still.hands[0] == [t(.red, 13)] && left.base == 26, "çift açanın eli iki kat: \(left)")
    passOthers(&e)
    try! e.drawFromStock()
    let drawn = e.hands[0].last!
    if e.rules.pair([t(.red, 13), drawn]) == nil {
        check(e.hands[0].count == 2, "çiftçinin elinde iki taş")
    }
}
do {   // çift + sonraki tur bitiş: -202
    let pairs = (6...13).map { [t(.blue, $0), t(.blue, $0, 1)] }
    let extra = [t(.black, 2), t(.black, 3), t(.black, 4), t(.yellow, 9), t(.red, 9), t(.red, 11)]
    var e = rigged(pairs.flatMap { $0 } + extra)
    try! e.lay(pairs.compactMap(e.rules.pair))
    throwsError(.wrongOpenKind) { try e.lay([e.rules.series([t(.black, 2), t(.black, 3), t(.black, 4)])!]) }
}

// MARK: Botlarla tam oyunlar
let settingsList = [(false, false), (true, false), (false, true), (true, true)]
var slowest = 0.0
for (isTeam, isFolding) in settingsList {
    var hands = 0, opened = 0, pairOpens = 0, finished = 0, okeyFinishes = 0, exhausted = 0, taken = 0, byHand = 0, forced = 0, wins = [0, 0, 0, 0]
    for game in 0..<40 {
        var e = OkeyEngine(settings: OkeySettings(hands: 5, isTeam: isTeam, isAssisted: false, isFolding: isFolding), starter: game % 4)
        while !e.isGameOver {
            e.startHand(using: &rng)
            check(e.hands[e.starter].count == 22 && e.hands.map(\.count).reduce(0, +) == 85 && !e.indicator.isFakeOkey, "dağıtım")
            var lastBar = 100
            while !e.isHandOver {
                let p = e.current
                let began = Date()
                do {
                    if e.phase == .draw {
                        if OkeyBot.wantsDiscard(e.view(for: p)) { try e.takeDiscard(); taken += 1 } else { try e.drawFromStock() }
                    }
                    var steps = 0
                    acting: while true {
                        steps += 1
                        if steps > 60 { check(false, "bot turu bitmiyor"); break }
                        let view = e.view(for: p)
                        switch OkeyBot.nextAction(view, using: &rng) {
                        case .lay(let shapes):
                            let wasOpen = e.openKinds[p] != nil
                            try e.lay(shapes)
                            if !wasOpen {
                                opened += 1
                                if e.openKinds[p] == .pairs { pairOpens += 1 } else {
                                    let total = shapes.map(\.points).reduce(0, +)
                                    check(total > (isFolding ? lastBar : 100), "baraj")
                                    lastBar = max(lastBar, total)
                                }
                            }
                        case .work(let tile, let meld): try e.work(meld: meld, with: tile)
                        case .discard(let tile):
                            let hand = e.hands[p]
                            if hand.count > 1 {
                                check(!e.rules.isOkey(tile) || hand.allSatisfy(e.rules.isOkey), "bot ortada okey atmamalı")
                                if e.isWorkable(tile) {
                                    forced += 1
                                    check(hand.allSatisfy { e.rules.isOkey($0) || e.isWorkable($0) }, "başka taş varken işlek attı")
                                }
                            }
                            try e.discard(tile)
                            break acting
                        }
                    }
                } catch {
                    check(false, "bot geçersiz hamle: \(error), el \(e.hands[p].map { e.rules.face($0) }), açış \(String(describing: e.openKinds[p]))")
                    print(e.takenTile as Any, OkeyBot.nextAction(e.view(for: p), using: &rng), e.melds.map(\.shape))
                    exit(1)
                }
                slowest = max(slowest, Date().timeIntervalSince(began))
                var all: [Tile] = e.stock + [e.indicator]
                for player in 0..<4 { all += e.hands[player] + e.discards[player] }
                for meld in e.melds { all += meld.shape.tiles }
                if all.count != 106 || Set(all).count != 106 { check(false, "taş korunumu \(all.count)"); break }
                for meld in e.melds {
                    let tiles = meld.shape.tiles
                    let valid = meld.shape.kind == .pair ? e.rules.pair(tiles) : e.rules.series(tiles)
                    check(valid != nil, "masadaki perler geçerli")
                }
            }
            let before = e.totals
            let r = e.finishHand()
            hands += 1
            check(!e.events.contains { if case .returnedTaken = $0 { return true } else { return false } }, "bot aldığı taşı kullanmalı")
            if let f = e.finisher {
                finished += 1
                if e.finishedWithOkey { okeyFinishes += 1 }
                if e.finishedByHand { byHand += 1 }
                let doubles = [e.finishedWithOkey, e.finishedByHand, e.openKinds[f] == .pairs].filter { $0 }.count
                check(r[f].base == -101 << doubles, "bitiş puanı")
            }
            else { exhausted += 1; check(e.stock.isEmpty, "bitensiz el yığın bitince olur") }
            check((0..<4).allSatisfy { e.totals[$0] == before[$0] + r[$0].penalty }, "toplam")
        }
        check(e.handNumber == 5, "5 el")
        for side in e.leaders { for p in side { wins[p] += 1 } }
    }
    print("eşli \(isTeam) katlamalı \(isFolding): \(hands) el, \(opened) açış (\(pairOpens) çift)")
    print("   \(finished) biten (\(okeyFinishes) okeyle, \(byHand) elden), \(forced) mecburi işlek, \(exhausted) taş tükendi, \(taken) yandan alma, galibiyet \(wins)")
}
print("en yavaş bot turu: \(Int(slowest * 1000)) ms")
print(failures == 0 ? "Okey testleri geçti." : "\(failures) hata var.")
exit(failures == 0 ? 0 : 1)
