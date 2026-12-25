import Foundation

/// Bir oyuncunun iki katlı ıstakası: 2 sıra x 15 göz. İlk 15 göz üst sıradır.
struct RackLayout: Equatable {
    static let columns = 15
    static let size = columns * 2

    private(set) var slots: [Tile?] = Array(repeating: nil, count: size)

    var tiles: [Tile] { slots.compactMap { $0 } }

    subscript(slot: Int) -> Tile? { slots[slot] }

    func slot(of tile: Tile) -> Int? { slots.firstIndex(of: tile) }

    mutating func remove(_ tile: Tile) {
        if let i = slot(of: tile) { slots[i] = nil }
    }

    /// Eldeki taşlarla eşitler: gidenleri kaldırır, yenileri boş bir göze koyar.
    mutating func sync(with hand: [Tile]) {
        for tile in tiles where !hand.contains(tile) { remove(tile) }
        for tile in hand where slot(of: tile) == nil { add(tile) }
    }

    /// Yeni taş, mevcut perlere karışmasın diye önce iki yanı boş bir göze konur.
    private mutating func add(_ tile: Tile) {
        let order: [Int] = Array((Self.columns..<Self.size).reversed()) + Array((0..<Self.columns).reversed())
        let isLonely = { (i: Int) in
            (i % Self.columns == 0 || self.slots[i - 1] == nil)
                && (i % Self.columns == Self.columns - 1 || self.slots[i + 1] == nil)
        }
        let free = order.filter { slots[$0] == nil }
        slots[free.first(where: isLonely) ?? free[0]] = tile
    }

    /// Taşı göze taşır. Göz doluysa sıradakileri en yakın boşluğa doğru kaydırır; sıra doluysa yer değiştirir.
    mutating func move(_ tile: Tile, to target: Int) {
        guard let source = slot(of: tile), source != target else { return }
        slots[source] = nil
        guard slots[target] != nil else {
            slots[target] = tile
            return
        }
        let row = target / Self.columns * Self.columns
        let free = (row..<row + Self.columns).filter { slots[$0] == nil }
        guard let gap = free.min(by: { abs($0 - target) < abs($1 - target) }) else {
            slots[source] = slots[target]
            slots[target] = tile
            return
        }
        for i in stride(from: gap, to: target, by: gap < target ? 1 : -1) {
            slots[i] = slots[gap < target ? i + 1 : i - 1]
        }
        slots[target] = tile
    }

    /// Verilen perleri aralarında boşlukla dizer, kalan taşları boş gözlere sırayla koyar.
    mutating func arrange(_ groups: [[Tile]], rest: [Tile]) {
        for spacing in [1, 0] {
            var next: [Tile?] = Array(repeating: nil, count: Self.size)
            var used = [0, 0]
            var fits = true
            for group in groups {
                guard let row = [0, 1].first(where: { used[$0] + group.count <= Self.columns }) else {
                    fits = false
                    break
                }
                for (i, tile) in group.enumerated() { next[row * Self.columns + used[row] + i] = tile }
                used[row] += group.count + spacing
            }
            guard fits else { continue }
            // Kalanlar önce sığabildikleri sıranın devamına, sonra herhangi bir boşluğa.
            var free = (min(used[1], Self.columns)..<Self.columns).map { $0 + Self.columns } + Array(min(used[0], Self.columns)..<Self.columns)
            if free.count < rest.count { free += next.indices.filter { next[$0] == nil && !free.contains($0) } }
            for (tile, slot) in zip(rest, free) { next[slot] = tile }
            slots = next
            return
        }
    }

    // MARK: Perleri okuma

    /// Yan yana duran taş öbekleri, soldan sağa.
    private var segments: [[Tile]] {
        (0..<2).flatMap { row in
            slots[row * Self.columns..<(row + 1) * Self.columns]
                .split(whereSeparator: { $0 == nil }).map { $0.compactMap { $0 } }
        }
    }

    func series(_ rules: OkeyRules) -> [MeldShape] {
        segments.flatMap { Self.split($0, lengths: 3...13, make: rules.series) { $0.points } }
    }

    func pairs(_ rules: OkeyRules) -> [MeldShape] {
        segments.flatMap { Self.split($0, lengths: 2...2, make: rules.pair) { _ in 1 } }
    }

    /// Öbeği, toplam değeri en yüksek olacak şekilde yan yana perlere böler.
    private static func split(_ tiles: [Tile], lengths: ClosedRange<Int>, make: ([Tile]) -> MeldShape?,
                              score: (MeldShape) -> Int) -> [MeldShape] {
        var best: [(score: Int, shapes: [MeldShape])] = [(0, [])]
        for end in 1...max(1, tiles.count) where end <= tiles.count {
            var option = best[end - 1]
            for length in lengths where length <= end {
                guard let shape = make(Array(tiles[end - length..<end])) else { continue }
                let previous = best[end - length]
                if previous.score + score(shape) > option.score {
                    option = (previous.score + score(shape), previous.shapes + [shape])
                }
            }
            best.append(option)
        }
        return best[tiles.count].shapes
    }
}
