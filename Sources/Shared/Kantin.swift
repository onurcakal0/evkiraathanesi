import Foundation

/// Kantinde satılanlar. Fiyatlar kazanılan "marka" ile ödenir; gerçek parayla ilgisi yoktur.
enum KantinItem: String, CaseIterable, Identifiable, Codable {
    // Yenip içilenler: masaya gelir, tıkladıkça biter.
    case tea, oralet, simit, coffee, gazoz, toast
    // Rakiplere ikram
    case round
    // Demirbaşlar: bir kez alınır, hep masada durur.
    case nazar, tespih, sugarBowl, samovar

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tea: return "İnce Belli Çay"
        case .oralet: return "Oralet"
        case .simit: return "Simit"
        case .coffee: return "Türk Kahvesi"
        case .gazoz: return "Gazoz"
        case .toast: return "Kaşarlı Tost"
        case .round: return "Masaya Çay"
        case .nazar: return "Nazar Boncuğu"
        case .tespih: return "Kehribar Tespih"
        case .sugarBowl: return "Pirinç Şekerlik"
        case .samovar: return "Kendi Semaverin"
        }
    }

    var detail: String {
        switch self {
        case .tea: return "Tavşan kanı, demi yerinde"
        case .oralet: return "Portakallı, çocukluğun tadı"
        case .simit: return "Susamı bol, çıtır çıtır"
        case .coffee: return "Orta şekerli, köpüklü"
        case .gazoz: return "Buz gibi, şişede"
        case .toast: return "Kaşarı uzar, elini yakar"
        case .round: return "Rakiplere ikram, gönül alır"
        case .nazar: return "Pişti yiyene birebir"
        case .tespih: return "Sıra beklerken çekersin"
        case .sugarBowl: return "Ustaların masasında durur"
        case .samovar: return "Mahallede bir tek sende"
        }
    }

    var price: Int {
        switch self {
        case .tea: return 3
        case .oralet: return 4
        case .simit: return 5
        case .coffee, .gazoz: return 6
        case .toast: return 9
        case .round: return 10
        case .nazar: return 25
        case .tespih: return 45
        case .sugarBowl: return 70
        case .samovar: return 150
        }
    }

    /// Demirbaş mı, yoksa yenip içilen mi?
    var isKeepsake: Bool { [.nazar, .tespih, .sugarBowl, .samovar].contains(self) }
    var isDrink: Bool { [.tea, .oralet, .coffee, .gazoz].contains(self) }

    /// Kaç tıklamada biter.
    static let portions = 4
}

/// Kazanılan markaların hesabı.
struct Reward: Equatable {
    /// "Oyunu aldın" gibi kalemler ve karşılığı.
    let parts: [Part]
    var total: Int { parts.map(\.amount).reduce(0, +) }

    struct Part: Equatable {
        let title: String
        let amount: Int
    }

    /// Pişti: uzun oyun ve kalabalık masa daha çok kazandırır, her pişti bahşiş getirir.
    static func pisti(target: Int, playerCount: Int, pistis: Int, jackPistis: Int) -> Reward {
        var parts = [Part(title: "Oyunu aldın", amount: pistiWin(target: target, playerCount: playerCount))]
        if pistis > 0 { parts.append(Part(title: "\(pistis) pişti bahşişi", amount: pistis)) }
        if jackPistis > 0 { parts.append(Part(title: "\(jackPistis) valeli pişti bahşişi", amount: jackPistis * 3)) }
        return Reward(parts: parts)
    }

    static func pistiWin(target: Int, playerCount: Int) -> Int { target / 10 * (playerCount == 4 ? 2 : 1) }

    /// 101: el başına 4 marka.
    static func okeyWin(hands: Int) -> Int { hands * 4 }
    static func okey(hands: Int) -> Reward { Reward(parts: [Part(title: "\(hands) elin sonunda masa senin", amount: okeyWin(hands: hands))]) }
}

/// Oyuncunun kesesi: markalar ve demirbaşlar. İki oyun ve ana ekran aynı keseyi kullanır.
@MainActor
final class Wallet: ObservableObject {
    /// İlk açılışta çaycının ikramı.
    static let welcome = 10

    @Published private(set) var balance: Int
    @Published private(set) var keepsakes: Set<KantinItem>

    private static let balanceKey = "marka"
    private static let keepsakesKey = "demirbas"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        balance = defaults.object(forKey: Self.balanceKey) as? Int ?? Self.welcome
        keepsakes = Set((defaults.stringArray(forKey: Self.keepsakesKey) ?? []).compactMap(KantinItem.init))
    }

    func canAfford(_ item: KantinItem) -> Bool { balance >= item.price }

    func earn(_ amount: Int) {
        balance += max(0, amount)
        save()
    }

    /// Ödemeyi yapar. Marka yetmiyorsa veya demirbaş zaten varsa hiçbir şey değişmez.
    func buy(_ item: KantinItem) -> Bool {
        guard canAfford(item), !keepsakes.contains(item) else { return false }
        balance -= item.price
        if item.isKeepsake { keepsakes.insert(item) }
        save()
        return true
    }

    private func save() {
        defaults.set(balance, forKey: Self.balanceKey)
        defaults.set(keepsakes.map(\.rawValue).sorted(), forKey: Self.keepsakesKey)
    }
}
