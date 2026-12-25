import SwiftUI

/// Bir masanın kantinle ilişkisi: ne söylendi, ne kadarı kaldı, rakiplere çay gitti mi.
@MainActor
final class KantinDesk: ObservableObject {
    @Published var isOpen = false
    /// Çaycının son sözü.
    @Published private(set) var message = KantinDesk.greeting
    @Published private(set) var treat: KantinItem?
    @Published private(set) var portion = 0
    @Published private(set) var hasServedRound = false

    static let greeting = "Hoş geldin, ne içersin?"

    let wallet: Wallet
    private let table: KantinTable
    private let sound: SoundPlayer
    /// Masadaki rakiplerin yerleri; oyun yoksa boştur.
    var rivals: () -> [Int] = { [] }
    /// Sipariş verilince rakipler laf atsın diye haber verilir.
    var onOrder: (KantinItem) -> Void = { _ in }

    init(wallet: Wallet, table: KantinTable, sound: SoundPlayer) {
        self.wallet = wallet
        self.table = table
        self.sound = sound
        table.showKeepsakes(wallet.keepsakes)
    }

    func open() {
        message = Self.greeting
        isOpen = true
    }

    /// Ana ekrandan alınan demirbaşlar da masaya gelsin.
    func refresh() { table.showKeepsakes(wallet.keepsakes) }

    func startGame() {
        isOpen = false
        hasServedRound = false
        table.clearRivals()
    }

    /// Alınamıyorsa nedenini döndürür, alınabiliyorsa nil.
    func obstacle(_ item: KantinItem) -> String? {
        if wallet.keepsakes.contains(item) { return "O zaten masanda duruyor." }
        if item == .round {
            if rivals().isEmpty { return "Önce masaya otur, kime ısmarlayacaksın?" }
            if hasServedRound { return "Çayları taze götürdüm, içsinler." }
        } else if !item.isKeepsake, portion > 0 {
            return "Önündekini bitir, tazesi gelir."
        }
        return wallet.canAfford(item) ? nil : "Kesen yetmedi. Bir oyun al da gel."
    }

    func order(_ item: KantinItem) {
        if let obstacle = obstacle(item) {
            message = obstacle
            return
        }
        guard wallet.buy(item) else { return }
        sound.coins()
        if item.isKeepsake {
            table.showKeepsakes(wallet.keepsakes)
            message = "Hayırlı olsun, güle güle kullan!"
            return
        }
        sound.serve()
        if item == .round {
            hasServedRound = true
            table.serveRivals(rivals())
            message = "Masaya çaylar geliyor, kesene bereket!"
        } else {
            treat = item
            portion = KantinItem.portions
            table.showTreat(item, portion: portion, isNew: true)
            message = "\(item.title) masanda. Tıkladıkça \(item.isDrink ? "içersin" : "yersin")."
        }
        onOrder(item)
    }

    /// Masadaki ikramdan bir yudum veya bir lokma.
    func nibble() {
        guard let treat, portion > 0 else { return }
        portion -= 1
        if treat.isDrink { sound.sip() } else { sound.bite() }
        table.showTreat(treat, portion: portion, isNew: false)
    }
}
