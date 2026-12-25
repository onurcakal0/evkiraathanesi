import Foundation

/// Fisher-Yates: sondan başa gidilir, her öğe kendisi dahil önündeki rastgele bir öğeyle değiştirilir.
func fisherYatesShuffle<Item, G: RandomNumberGenerator>(_ items: inout [Item], using rng: inout G) {
    guard items.count > 1 else { return }
    for i in stride(from: items.count - 1, through: 1, by: -1) {
        items.swapAt(i, Int.random(in: 0...i, using: &rng))
    }
}
