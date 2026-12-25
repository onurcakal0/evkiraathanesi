import Foundation

// Kese ve kazanç kuralları. Çalıştırma: ./build.sh --test

var failures = 0
func check(_ condition: Bool, _ message: String, line: Int = #line) {
    if !condition {
        failures += 1
        print("HATA (satır \(line)): \(message)")
    }
}

// Pişti kazancı bitiş puanı ve kişi sayısıyla büyür, pişti bahşişi eklenir.
check([51, 101, 151, 201].map { Reward.pistiWin(target: $0, playerCount: 2) } == [5, 10, 15, 20], "1'e 1 kazancı")
check(Reward.pistiWin(target: 101, playerCount: 4) == 20, "4 kişilik iki katı")
check(Reward.pisti(target: 101, playerCount: 4, pistis: 3, jackPistis: 1).total == 26, "bahşişler")
check(Reward.pisti(target: 51, playerCount: 2, pistis: 0, jackPistis: 0).parts.count == 1, "pişti yoksa bahşiş kalemi yok")
check([3, 5, 11].map { Reward.okey(hands: $0).total } == [12, 20, 44], "101 kazancı")
check(KantinItem.allCases.allSatisfy { $0.price > 0 } && Set(KantinItem.allCases.map(\.title)).count == KantinItem.allCases.count, "fiyat ve adlar")

MainActor.assumeIsolated {
    let suite = "evkiraathanesi.test.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    let wallet = Wallet(defaults: defaults)
    check(wallet.balance == Wallet.welcome, "ilk ikram")
    check(wallet.buy(.tea) && wallet.balance == 7, "çay 3 marka")
    check(!wallet.buy(.nazar) && wallet.balance == 7 && wallet.keepsakes.isEmpty, "yetmeyen kese değişmez")
    wallet.earn(50)
    check(wallet.buy(.nazar) && wallet.balance == 32 && wallet.keepsakes == [.nazar], "demirbaş alınır")
    check(!wallet.buy(.nazar) && wallet.balance == 32, "aynı demirbaş ikinci kez satılmaz")
    wallet.earn(-10)
    check(wallet.balance == 32, "eksi kazanç yok")
    check(wallet.buy(.tea) && wallet.buy(.tea), "çay tekrar alınır")

    let reopened = Wallet(defaults: defaults)
    check(reopened.balance == 26 && reopened.keepsakes == [.nazar], "kese kapanıp açılınca durur")
    while reopened.buy(.tea) {}
    check(reopened.balance == 2, "kese eksiye düşmez")
    check(Wallet(defaults: defaults).balance == 2, "boş kese yeniden ikram almaz")
}

print(failures == 0 ? "Kantin testleri geçti." : "\(failures) hata var.")
exit(failures == 0 ? 0 : 1)
