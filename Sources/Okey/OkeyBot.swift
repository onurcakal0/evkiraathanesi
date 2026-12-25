import Foundation

/// Botun görebildiği her şey: kendi taşları ve masadaki açık bilgiler.
/// Yığın ve rakip eller bu yapıda yer almaz.
struct OkeyView {
    let hand: [Tile]
    let rules: OkeyRules
    let melds: [TableMeld]
    let openKind: OpenKind?
    let seriesBar: Int
    let pairsBar: Int
    let takenTile: Tile?
    /// Yandan alınabilecek taş.
    let offered: Tile?
    /// Rakiplerin attığı, herkesin gördüğü taşlar.
    let visibleDiscards: [Tile]
}

extension OkeyEngine {
    func view(for player: Int) -> OkeyView {
        OkeyView(hand: hands[player], rules: rules, melds: melds, openKind: openKinds[player],
                 seriesBar: seriesBar, pairsBar: pairsBar, takenTile: player == current ? takenTile : nil,
                 offered: discards[Self.previous(player)].last, visibleDiscards: discards.flatMap { $0 })
    }
}

/// Botun bir turda sırayla yapacağı tek hamle.
enum OkeyAction: Equatable {
    case lay([MeldShape])
    case work(Tile, meld: Int)
    case discard(Tile)
}

enum OkeyBot {
    // MARK: Çekme kararı

    /// Yandaki taşı ancak hemen kullanabilecekse alır; aksi 101 cezadır.
    static func wantsDiscard(_ view: OkeyView) -> Bool {
        guard let tile = view.offered else { return false }
        if view.openKind != nil, target(for: tile, view.melds, view.rules) != nil { return true }
        return layPlan(view.hand + [tile], view, required: tile).contains { $0.tiles.contains(tile) }
    }

    // MARK: Tur kararı

    /// Sıradaki hamle. Her hamleden sonra yeniden sorulur, çünkü masa değişmiştir.
    static func nextAction<G: RandomNumberGenerator>(_ view: OkeyView, using rng: inout G) -> OkeyAction {
        // Önce bitirme: okey vurma, sonra normal bitiş (hiç açmamışsa ikisi de elden sayılır).
        if let action = finishingAction(view) { return action }

        let plan = layPlan(view.hand, view, required: view.takenTile)
        // Yandan alınan taş yeni bir pere girecekse, o perin taşları işlemeye harcanmadan önce indirilir.
        if let taken = view.takenTile, target(for: taken, view.melds, view.rules) == nil, !plan.isEmpty { return .lay(plan) }
        if view.openKind != nil, let (tile, meld) = usefulWork(view) { return .work(tile, meld: meld) }
        if !plan.isEmpty { return .lay(plan) }
        return .discard(chooseDiscard(view, using: &rng))
    }

    /// Elini açmış bot için: önce yandan alınan taş, sonra büyükten küçüğe işleme.
    private static func usefulWork(_ view: OkeyView) -> (Tile, Int)? {
        let naturals = view.hand.filter { !view.rules.isOkey($0) }.sorted { view.rules.value($0) > view.rules.value($1) }
        if let taken = view.takenTile, let meld = target(for: taken, view.melds, view.rules) { return (taken, meld) }
        guard view.hand.count > 1 else { return nil }
        for tile in naturals {
            if let meld = target(for: tile, view.melds, view.rules) { return (tile, meld) }
        }
        return nil
    }

    /// Taşın ucuna işlenebileceği ilk per.
    static func target(for tile: Tile, _ melds: [TableMeld], _ rules: OkeyRules) -> Int? {
        melds.first { rules.extend($0.shape, with: tile) != nil }?.id
    }

    // MARK: Bitirme

    /// Bu tur bitebiliyorsa ilk hamleyi verir. Son taş olarak önce okey denenir ("okey vurma").
    static func finishingAction(_ view: OkeyView) -> OkeyAction? {
        let rules = view.rules
        if view.hand.count == 1 { return .discard(view.hand[0]) }
        var tried = Set<TileFace>()
        let finals = view.hand.filter(rules.isOkey).prefix(1)
            + view.hand.filter { !rules.isOkey($0) && $0 != view.takenTile }.sorted { rules.value($0) > rules.value($1) }
        for final in finals {
            guard rules.isOkey(final) || tried.insert(rules.face(final)).inserted else { continue }
            if let action = clear(view.hand.filter { $0 != final }, view) { return action }
        }
        return nil
    }

    /// `tiles` içindeki her taş bu tur masaya inebiliyorsa ilk hamleyi döndürür.
    private static func clear(_ tiles: [Tile], _ view: OkeyView) -> OkeyAction? {
        let solver = HandSolver(rules: view.rules)
        func leftover(_ shapes: [MeldShape], _ from: [Tile]) -> [Tile] {
            let used = Set(shapes.flatMap(\.tiles))
            return from.filter { !used.contains($0) }
        }
        func opens(_ shapes: [MeldShape], _ kind: OpenKind) -> Bool {
            if let opened = view.openKind { return opened == kind }
            if let taken = view.takenTile, !shapes.contains(where: { $0.tiles.contains(taken) }) { return false }
            return kind == .series ? shapes.map(\.points).reduce(0, +) >= view.seriesBar : shapes.count >= view.pairsBar
        }

        for kind in [OpenKind.series, .pairs] where view.openKind == nil || view.openKind == kind {
            let make = { (hand: [Tile]) in kind == .series ? solver.bestSeries(hand, goal: .coverage) : solver.bestPairs(hand) }
            // 1) Önce perler, kalanlar masaya işlenir.
            let shapes = make(tiles)
            if !shapes.isEmpty, opens(shapes, kind),
               works(leftover(shapes, tiles), on: view.melds.map(\.shape) + shapes, view.rules) != nil {
                return .lay(shapes)
            }
            // 2) Açık elde önce işlenebilenler, kalanlardan per.
            if view.openKind != nil {
                var table = view.melds.map(\.shape), rest = tiles
                var first: OkeyAction?
                while let (index, meld, shape) = rest.enumerated().lazy.compactMap({ i, tile in
                    table.indices.lazy.compactMap { m in view.rules.extend(table[m], with: tile).map { (i, m, $0) } }.first
                }).first {
                    if first == nil { first = .work(rest[index], meld: view.melds[meld].id) }
                    table[meld] = shape
                    rest.remove(at: index)
                }
                if let first, leftover(make(rest), rest).isEmpty { return first }
            }
        }
        return nil
    }

    /// Taşların hepsi verilen perlere sırayla işlenebiliyorsa işleme sırası, değilse nil.
    private static func works(_ tiles: [Tile], on shapes: [MeldShape], _ rules: OkeyRules) -> [Tile]? {
        var table = shapes, rest = tiles, order: [Tile] = []
        while !rest.isEmpty {
            guard let (i, m, shape) = rest.indices.lazy.compactMap({ i in
                table.indices.lazy.compactMap { m in rules.extend(table[m], with: rest[i]).map { (i, m, $0) } }.first
            }).first else { return nil }
            table[m] = shape
            order.append(rest.remove(at: i))
        }
        return order
    }

    // MARK: Açma

    /// Masaya indirilecek perler; açma şartı sağlanmıyorsa boştur.
    static func layPlan(_ hand: [Tile], _ view: OkeyView, required: Tile?) -> [MeldShape] {
        let solver = HandSolver(rules: view.rules)
        func isEnough(_ shapes: [MeldShape], _ kind: OpenKind) -> Bool {
            if view.openKind != nil { return !shapes.isEmpty }
            if let required, !shapes.contains(where: { $0.tiles.contains(required) }) { return false }
            return kind == .series ? shapes.map(\.points).reduce(0, +) >= view.seriesBar : shapes.count >= view.pairsBar
        }
        if view.openKind != .pairs {
            let shapes = keepOne(solver.bestSeries(hand, required: required), hand, view.rules, required) { isEnough($0, .series) }
            if let shapes { return shapes }
        }
        if view.openKind != .series {
            let shapes = keepOne(solver.bestPairs(hand, required: required), hand, view.rules, required) { isEnough($0, .pairs) }
            if let shapes { return shapes }
        }
        return []
    }

    /// Atacak taş kalmıyorsa uzun bir perden uç taşı, olmazsa bir peri elde tutar.
    private static func keepOne(_ shapes: [MeldShape], _ hand: [Tile], _ rules: OkeyRules, _ required: Tile?,
                                isEnough: ([MeldShape]) -> Bool) -> [MeldShape]? {
        guard isEnough(shapes) else { return nil }
        guard shapes.map(\.tiles.count).reduce(0, +) == hand.count else { return shapes }
        for (i, shape) in shapes.enumerated() where shape.tiles.count > 3 {
            for tiles in [Array(shape.tiles.dropFirst()), Array(shape.tiles.dropLast())] {
                guard let shorter = rules.series(tiles) else { continue }
                var trial = shapes
                trial[i] = shorter
                if isEnough(trial) { return trial }
            }
        }
        for (i, shape) in shapes.enumerated().sorted(by: { $0.element.points < $1.element.points })
        where !shape.tiles.contains(where: { $0 == required }) {
            var trial = shapes
            trial.remove(at: i)
            if isEnough(trial) { return trial }
        }
        return nil
    }

    // MARK: Atma

    /// İşlek olmayan en gereksiz taşı seçer. Elde yalnızca işlek taş varsa mecburen onu atar; okeyi en sona bırakır.
    static func chooseDiscard<G: RandomNumberGenerator>(_ view: OkeyView, using rng: inout G) -> Tile {
        let rules = view.rules
        let naturals = view.hand.filter { !rules.isOkey($0) }
        guard !naturals.isEmpty else { return view.hand[0] }
        let safe = naturals.filter { tile in !view.melds.contains { rules.extend($0.shape, with: tile) != nil } }
        let loose = safe.isEmpty ? naturals : safe

        // Açmış oyuncu elindeki cezayı azaltır: en büyük taşı atar.
        // Açmamış oyuncu perlerine en az katkısı olan taşı atar.
        let solver = HandSolver(rules: rules)
        let melded = Set(solver.bestSeries(view.hand).flatMap(\.tiles))
        let pairs = solver.bestPairs(view.hand)
        let seriesPoints = solver.bestSeries(view.hand).map(\.points).reduce(0, +)
        let goesForPairs = view.openKind == .pairs || (view.openKind == nil && pairs.count >= 4 && seriesPoints < 60)
        let paired = Set(pairs.flatMap(\.tiles))
        let seen = view.visibleDiscards + view.melds.flatMap(\.shape.tiles)

        var best = loose[0]
        var lowest = Double.infinity
        for tile in loose {
            let face = rules.face(tile)
            var worth = Double.random(in: 0..<0.8, using: &rng)
            if goesForPairs {
                if paired.contains(tile) { worth += 40 }
                worth -= Double(seen.filter { rules.face($0) == face }.count) * 6
            } else {
                if melded.contains(tile) { worth += 40 }
                for other in view.hand where other != tile && !rules.isOkey(other) {
                    let o = rules.face(other)
                    if o.color == face.color {
                        let distance = abs(o.number - face.number)
                        worth += distance == 1 ? 3 : distance == 2 ? 2 : 0
                    } else if o.number == face.number {
                        worth += 2.5
                    }
                }
            }
            if view.openKind == nil {
                worth += Double(face.number) * 0.22
            } else {
                worth -= Double(face.number)
            }
            if worth < lowest {
                lowest = worth
                best = tile
            }
        }
        return best
    }
}
