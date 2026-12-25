import Foundation

// Kullanıcının seçebildiği görünüm seçenekleri. Renkler 0xRRGGBB biçimindedir.

protocol AppearanceOption: CaseIterable, Codable, Hashable, Identifiable {
    var title: String { get }
}

extension AppearanceOption {
    var id: Self { self }
}

enum FeltColor: String, AppearanceOption {
    case green, burgundy, navy, purple, teal, charcoal

    var title: String {
        switch self {
        case .green: return "Yeşil"
        case .burgundy: return "Bordo"
        case .navy: return "Lacivert"
        case .purple: return "Mor"
        case .teal: return "Turkuaz"
        case .charcoal: return "Antrasit"
        }
    }

    var hex: UInt32 {
        switch self {
        case .green: return 0x10703E
        case .burgundy: return 0x7A1426
        case .navy: return 0x173A78
        case .purple: return 0x4C2370
        case .teal: return 0x0C6A70
        case .charcoal: return 0x3C4046
        }
    }
}

enum WoodKind: String, AppearanceOption {
    case walnut, mahogany, oak, ebony

    var title: String {
        switch self {
        case .walnut: return "Ceviz"
        case .mahogany: return "Maun"
        case .oak: return "Meşe"
        case .ebony: return "Abanoz"
        }
    }

    var base: UInt32 {
        switch self {
        case .walnut: return 0x5A3218
        case .mahogany: return 0x6A1F12
        case .oak: return 0xA8743C
        case .ebony: return 0x241C19
        }
    }

    var darkGrain: UInt32 {
        switch self {
        case .walnut: return 0x2C1507
        case .mahogany: return 0x340A05
        case .oak: return 0x6B4119
        case .ebony: return 0x0A0706
        }
    }

    var lightGrain: UInt32 {
        switch self {
        case .walnut: return 0xA8662F
        case .mahogany: return 0xB04A2C
        case .oak: return 0xDDB072
        case .ebony: return 0x5E4A40
        }
    }
}

enum BackPattern: String, AppearanceOption {
    case classic, star, scales, plain

    var title: String {
        switch self {
        case .classic: return "Klasik"
        case .star: return "Selçuklu"
        case .scales: return "Dalga"
        case .plain: return "Sade"
        }
    }
}

enum BackColor: String, AppearanceOption {
    case red, blue, green, purple, black

    var title: String {
        switch self {
        case .red: return "Kırmızı"
        case .blue: return "Mavi"
        case .green: return "Yeşil"
        case .purple: return "Mor"
        case .black: return "Siyah"
        }
    }

    var base: UInt32 {
        switch self {
        case .red: return 0x9C1420
        case .blue: return 0x1B3F86
        case .green: return 0x14603A
        case .purple: return 0x55287A
        case .black: return 0x2A2A30
        }
    }

    var dark: UInt32 {
        switch self {
        case .red: return 0x5E0810
        case .blue: return 0x0C1F4A
        case .green: return 0x08341E
        case .purple: return 0x2D1145
        case .black: return 0x0E0E11
        }
    }
}

enum FaceStyle: String, AppearanceOption {
    case classic, large, fourColor

    var title: String {
        switch self {
        case .classic: return "Klasik"
        case .large: return "Büyük Rakam"
        case .fourColor: return "Dört Renk"
        }
    }
}

struct Appearance: Codable, Equatable {
    var felt = FeltColor.green
    var wood = WoodKind.walnut
    var backPattern = BackPattern.classic
    var backColor = BackColor.red
    var face = FaceStyle.classic
}

/// Ayarları uygulama kapanınca da saklar.
struct SettingsStore {
    private static let appearanceKey = "appearance"
    private static let volumeKey = "volume"
    private static let voicesKey = "voices"
    private static let pistiTargetKey = "pistiTarget"
    var defaults = UserDefaults.standard

    var appearance: Appearance {
        get {
            defaults.data(forKey: Self.appearanceKey)
                .flatMap { try? JSONDecoder().decode(Appearance.self, from: $0) } ?? Appearance()
        }
        nonmutating set { defaults.set(try? JSONEncoder().encode(newValue), forKey: Self.appearanceKey) }
    }

    var volume: Double {
        get { defaults.object(forKey: Self.volumeKey) as? Double ?? 0.8 }
        nonmutating set { defaults.set(newValue, forKey: Self.volumeKey) }
    }
    /// Rakiplerin "tüh", "hay aksi" gibi sesleri.
    var voices: Bool {
        get { defaults.object(forKey: Self.voicesKey) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: Self.voicesKey) }
    }

    var pistiTarget: Int {
        get { defaults.object(forKey: Self.pistiTargetKey) as? Int ?? 101 }
        nonmutating set { defaults.set(newValue, forKey: Self.pistiTargetKey) }
    }
}
