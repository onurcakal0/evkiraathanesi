import Foundation

// 101 Okey taşları ve per kuralları. Arayüzden bağımsızdır, tek başına test edilebilir.

enum TileColor: Int, CaseIterable, Hashable {
    case red, black, blue, yellow
}

struct TileFace: Hashable {
    let color: TileColor
    let number: Int
}

/// 106 taştan biri. `id` 0-103 renkli taşlar, 104-105 sahte okeylerdir.
struct Tile: Hashable, Identifiable {
    let id: Int

    var isFakeOkey: Bool { id >= 104 }

    /// Taşın üzerinde basılı olan yüz; sahte okeyde yoktur.
    var printed: TileFace? {
        isFakeOkey ? nil : TileFace(color: TileColor(rawValue: id / 26)!, number: id % 26 / 2 + 1)
    }

    static let fullSet = (0..<106).map(Tile.init)

    static func with(_ color: TileColor, _ number: Int, copy: Int = 0) -> Tile {
        Tile(id: color.rawValue * 26 + (number - 1) * 2 + copy)
    }
}

enum MeldKind {
    case run     // aynı renk ardışık
    case group   // aynı sayı farklı renk
    case pair    // birbirinin aynısı iki taş
}

/// Doğrulanmış per. `numbers` her taşın perde temsil ettiği sayıdır (okey yerine geçtiği sayıyı alır).
struct MeldShape: Equatable {
    let kind: MeldKind
    let tiles: [Tile]
    let numbers: [Int]

    var points: Int { numbers.reduce(0, +) }
}

struct OkeyRules {
    static let baseSeries = 101
    static let basePairs = 5

    /// Göstergenin bir üstü; bu yüzdeki gerçek taşlar jokerdir.
    let okey: TileFace

    init(indicator: TileFace) {
        okey = TileFace(color: indicator.color, number: indicator.number == 13 ? 1 : indicator.number + 1)
    }

    func isOkey(_ tile: Tile) -> Bool { tile.printed == okey }

    /// Taşın gerçek değeri: sahte okey, okey taşının yerine geçer.
    func face(_ tile: Tile) -> TileFace { tile.printed ?? okey }

    /// Elde kalan taşın ceza değeri.
    func value(_ tile: Tile) -> Int { face(tile).number }

    // MARK: Per doğrulama

    /// Seri veya grup. Birden çok yorum mümkünse (iki okeyli perler) puanı yüksek olan seçilir.
    func series(_ tiles: [Tile]) -> MeldShape? {
        guard tiles.count >= 3 else { return nil }
        let run = orderedRun(tiles) ?? sortedRun(tiles)
        return [run, group(tiles)].compactMap { $0 }.max { $0.points < $1.points }
    }

    func pair(_ tiles: [Tile]) -> MeldShape? {
        guard tiles.count == 2 else { return nil }
        let naturals = tiles.filter { !isOkey($0) }
        guard Set(naturals.map(face)).count <= 1 else { return nil }
        let number = naturals.first.map(value) ?? okey.number
        return MeldShape(kind: .pair, tiles: tiles, numbers: [number, number])
    }

    private func group(_ tiles: [Tile]) -> MeldShape? {
        let naturals = tiles.filter { !isOkey($0) }.map(face)
        guard (3...4).contains(tiles.count), let number = naturals.first?.number,
              naturals.allSatisfy({ $0.number == number }),
              Set(naturals.map(\.color)).count == naturals.count else { return nil }
        return MeldShape(kind: .group, tiles: tiles, numbers: tiles.map { _ in number })
    }

    /// Taşlar verildikleri sırada seri oluşturuyor mu? 13'ten sonra 1 gelmez.
    private func orderedRun(_ tiles: [Tile]) -> MeldShape? {
        guard let anchor = tiles.firstIndex(where: { !isOkey($0) }) else { return nil }
        let color = face(tiles[anchor]).color
        let first = value(tiles[anchor]) - anchor
        guard first >= 1, first + tiles.count - 1 <= 13 else { return nil }
        for (i, tile) in tiles.enumerated() where !isOkey(tile) {
            guard face(tile) == TileFace(color: color, number: first + i) else { return nil }
        }
        return MeldShape(kind: .run, tiles: tiles, numbers: tiles.indices.map { first + $0 })
    }

    /// Karışık verilmiş taşları sıralar; okeyler önce boşlukları, sonra üst ucu, sonra alt ucu doldurur.
    private func sortedRun(_ tiles: [Tile]) -> MeldShape? {
        var jokers = tiles.filter(isOkey)
        let naturals = tiles.filter { !isOkey($0) }.sorted { value($0) < value($1) }
        guard let first = naturals.first else { return nil }
        var row = [first]
        for tile in naturals.dropFirst() {
            var next = value(first) + row.count
            while next < value(tile), !jokers.isEmpty {
                row.append(jokers.removeLast())
                next += 1
            }
            guard next == value(tile) else { return nil }
            row.append(tile)
        }
        while let joker = jokers.popLast() {
            if value(first) + row.count <= 13 { row.append(joker) } else { row.insert(joker, at: 0) }
        }
        return orderedRun(row)
    }

    /// Yerdeki pere bir taş işler; uymuyorsa nil. Çiftlere taş işlenmez.
    func extend(_ shape: MeldShape, with tile: Tile) -> MeldShape? {
        switch shape.kind {
        case .pair:
            return nil
        case .group:
            return group(shape.tiles + [tile])
        case .run:
            let low = shape.numbers[0], high = shape.numbers[shape.numbers.count - 1]
            // Rengi, perdeki okey olmayan herhangi bir taş belirler.
            guard let color = shape.tiles.first(where: { !isOkey($0) }).map({ face($0).color }) else { return nil }
            let fits = { (n: Int) in self.isOkey(tile) || self.face(tile) == TileFace(color: color, number: n) }
            if high < 13, fits(high + 1) {
                return MeldShape(kind: .run, tiles: shape.tiles + [tile], numbers: shape.numbers + [high + 1])
            }
            if low > 1, fits(low - 1) {
                return MeldShape(kind: .run, tiles: [tile] + shape.tiles, numbers: [low - 1] + shape.numbers)
            }
            return nil
        }
    }
}

// MARK: - Elden per çıkarma

/// Bir elden, taşları çakışmayan en iyi per kümesini bulur (tam arama, ara sonuçlar saklanır).
struct HandSolver {
    let rules: OkeyRules

    private struct Candidate {
        let mask: UInt32
        let shape: MeldShape
        let score: Int
    }

    enum Goal {
        /// En yüksek per toplamı (el açmak için).
        case points
        /// Elde en az taş bırakmak (bitmek için).
        case coverage
    }

    /// En iyi seri/grup kümesi. `required` verilirse o taşı içeren çözümler önceliklidir.
    func bestSeries(_ hand: [Tile], required: Tile? = nil, goal: Goal = .points) -> [MeldShape] {
        precondition(hand.count <= 32)
        // Okeyler sona konur; böylece her adayın en düşük biti gerçek bir taştır.
        let tiles = hand.filter { !rules.isOkey($0) } + hand.filter(rules.isOkey)
        let byLowest = candidates(tiles, required: required, goal: goal)

        var memo: [UInt32: (score: Int, pick: Int)] = [:]
        func best(_ mask: UInt32) -> Int {
            if mask == 0 { return 0 }
            if let known = memo[mask] { return known.score }
            let low = mask.trailingZeroBitCount
            var result = (score: best(mask & (mask - 1)), pick: -1)
            for (i, c) in byLowest[low].enumerated() where c.mask & ~mask == 0 {
                let score = c.score + best(mask & ~c.mask)
                if score > result.score { result = (score, i) }
            }
            memo[mask] = result
            return result.score
        }

        var mask = tiles.isEmpty ? 0 : UInt32.max >> UInt32(32 - tiles.count)
        _ = best(mask)
        var shapes: [MeldShape] = []
        while mask != 0 {
            let low = mask.trailingZeroBitCount
            let pick = memo[mask]?.pick ?? -1
            if pick < 0 {
                mask &= mask - 1
            } else {
                shapes.append(byLowest[low][pick].shape)
                mask &= ~byLowest[low][pick].mask
            }
        }
        return shapes
    }

    /// Eşleri ve okeyle tamamlanan çiftleri bulur; okeyler en yüksek tek taşlara verilir.
    func bestPairs(_ hand: [Tile], required: Tile? = nil) -> [MeldShape] {
        var jokers = hand.filter(rules.isOkey)
        var pairs: [[Tile]] = []
        var singles: [Tile] = []
        for (_, same) in Dictionary(grouping: hand.filter { !rules.isOkey($0) }, by: rules.face) {
            var rest = same.sorted { $0.id < $1.id }
            while rest.count >= 2 { pairs.append([rest.removeFirst(), rest.removeFirst()]) }
            singles += rest
        }
        singles.sort { a, b in
            if (a == required) != (b == required) { return a == required }
            return (rules.value(a), a.id) > (rules.value(b), b.id)
        }
        while !jokers.isEmpty, !singles.isEmpty { pairs.append([singles.removeFirst(), jokers.removeLast()]) }
        if jokers.count == 2 { pairs.append(jokers) }
        return pairs.compactMap(rules.pair).sorted { ($0.points, $0.tiles[0].id) > ($1.points, $1.tiles[0].id) }
    }

    /// 3-5'lik seriler ve 3-4'lü gruplar; daha uzun seriler bunların birleşimidir.
    private func candidates(_ tiles: [Tile], required: Tile?, goal: Goal) -> [[Candidate]] {
        var positions: [TileFace: [Int]] = [:]
        var jokers: [Int] = []
        for (i, tile) in tiles.enumerated() {
            if rules.isOkey(tile) { jokers.append(i) } else { positions[rules.face(tile), default: []].append(i) }
        }
        var result = [[Candidate]](repeating: [], count: tiles.count)

        func add(_ picked: [Int], _ kind: MeldKind, _ numbers: [Int]) {
            guard picked.contains(where: { !rules.isOkey(tiles[$0]) }) else { return }
            let mask = picked.reduce(UInt32(0)) { $0 | 1 << UInt32($1) }
            let shape = MeldShape(kind: kind, tiles: picked.map { tiles[$0] }, numbers: numbers)
            // Eşit puanda az okey harcayan çözüm kazansın diye okey başına küçük bir kesinti yapılır.
            let used = picked.filter { rules.isOkey(tiles[$0]) }.count
            let bonus = required.map { shape.tiles.contains($0) ? 1_000_000 : 0 } ?? 0
            result[mask.trailingZeroBitCount].append(
                Candidate(mask: mask, shape: shape, score: shape.points * 10 - used + bonus + (goal == .coverage ? picked.count * 10_000 : 0)))
        }

        func fill(_ wanted: [TileFace], _ kind: MeldKind, _ picked: [Int], _ usedJokers: Int) {
            guard picked.count < wanted.count else {
                add(picked, kind, wanted.map(\.number))
                return
            }
            if let options = positions[wanted[picked.count]] {
                for option in options { fill(wanted, kind, picked + [option], usedJokers) }
            } else if usedJokers < jokers.count {
                fill(wanted, kind, picked + [jokers[usedJokers]], usedJokers + 1)
            }
        }

        for color in TileColor.allCases {
            for length in 3...5 {
                for first in 1...(14 - length) {
                    fill((0..<length).map { TileFace(color: color, number: first + $0) }, .run, [], 0)
                }
            }
        }
        for number in 1...13 {
            for skipped in [nil] + TileColor.allCases.map(Optional.some) {
                fill(TileColor.allCases.filter { $0 != skipped }.map { TileFace(color: $0, number: number) }, .group, [], 0)
            }
        }
        return result
    }
}
