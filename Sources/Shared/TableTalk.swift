import AVFoundation
import SwiftUI

/// Masadaki rakiplerin olaylara tepkisi: baloncuk ve kısa ünlemler ("tüh", "of").
@MainActor
final class TableTalk: ObservableObject {
    struct Bubble: Equatable {
        let text: String
        let id = UUID()
    }

    /// Kaydı olan laf bütünüyle seslendirilir. Kaydı yoksa sistem sesi yalnızca `voice` ünlemini söyler.
    struct Line {
        let text: String
        var voice: String?
        /// Yalnızca bu rakip söyler; nil ise kaydı kimdeyse o.
        var speaker: String?
        /// Kahve argosu; ayarlardan kapatılabilir.
        var isArgo = false
        /// Açık küfür; ayrı bir ayarı vardır.
        var isSwearing = false
        init(_ text: String, _ voice: String? = nil, by speaker: String? = nil, argo: Bool = false, kufur: Bool = false) {
            self.text = text
            self.voice = voice
            self.speaker = speaker
            isArgo = argo
            isSwearing = kufur
        }
    }

    @Published private(set) var bubbles: [Int: Bubble] = [:]
    var isVoiceOn = true
    var volume: Float = 0.8

    /// Ayarlar panelindeki anahtarla aynı kayıt; seçilmemişse açıktır.
    static let argoKey = "argo", swearingKey = "kufur"

    private func isAllowed(_ line: Line) -> Bool {
        let isOn = { (key: String) in UserDefaults.standard.object(forKey: key) as? Bool ?? true }
        return (!line.isArgo || isOn(Self.argoKey)) && (!line.isSwearing || isOn(Self.swearingKey))
    }

    private let names: [Int: String]
    private let synthesizer = AVSpeechSynthesizer()
    /// Kayıtsız rakipler için sistemdeki en iyi Türkçe ses.
    private let turkish = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == "tr-TR" }
        .max { $0.quality.rawValue < $1.quality.rawValue }
    private var players: [Int: AVAudioPlayer] = [:]
    /// İsim → söylenen metin → kayıt dosyası (Tools/sesler.py üretir).
    private static let recordings: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "sesler", withExtension: "json", subdirectory: "Voices"),
              let data = try? Data(contentsOf: url) else { return [:] }
        return (try? JSONDecoder().decode([String: [String: String]].self, from: data)) ?? [:]
    }()
    /// Son söylenenler, eskiden yeniye. Oyunlar arasında da hatırlanır ki aynı laf hemen dönmesin.
    private static var recent: [String] = []
    private var conversation: Task<Void, Never>?
    private var tasks: [UUID: Task<Void, Never>] = [:]
    private var lastSpoken = Date.distantPast
    /// Şu anki konuşmanın biteceği an; kimse kimsenin lafını kesmez.
    private var busyUntil = Date.distantPast

    /// Oturma yeri → isim. Oyuncunun kendisi (0) konuşmaz.
    init(names: [String]) {
        self.names = Dictionary(uniqueKeysWithValues: names.enumerated().filter { $0.offset > 0 }.map { ($0.offset, $0.element) })
    }

    var seats: [Int] { names.keys.sorted() }

    /// `chance` ihtimalle rastgele bir söz söyletir. Sıradan laflar masa yeni konuştuysa atlanır.
    func say(_ seat: Int, _ lines: [Line], chance: Double = 1, after delay: Double = 0, isIdle: Bool = false) {
        guard let name = names[seat], Double.random(in: 0..<1) < chance else { return }
        if isIdle, Date().timeIntervalSince(lastSpoken) < 7 { return }
        conversation?.cancel()   // masada bir şey oldu, sohbet yarım kalır
        // Herkes önce kendi sesiyle kaydedilmiş laflarını kullanır.
        let mine = lines.filter { ($0.speaker == nil || $0.speaker == name) && isAllowed($0) }
        let recorded = mine.filter { clip(for: $0, seat) != nil }
        guard let line = freshest(recorded.isEmpty ? mine : recorded) else { return }
        speakUp(seat, line, after: delay)
    }

    /// Yakında söylenmemiş rastgele bir laf; hepsi söylendiyse en eskisi.
    private func freshest(_ pool: [Line]) -> Line? {
        pool.filter { !Self.recent.contains($0.text) }.randomElement()
            ?? pool.min { Self.recent.firstIndex(of: $0.text)! < Self.recent.firstIndex(of: $1.text)! }
    }

    private func remember(_ line: Line) {
        Self.recent.removeAll { $0 == line.text }
        Self.recent = (Self.recent + [line.text]).suffix(70)
    }

    /// Lafı sıraya koyar ve biteceği anı döndürür; sırası çok geç gelecekse söylemez.
    @discardableResult
    private func speakUp(_ seat: Int, _ line: Line, after delay: Double) -> Date? {

        let start = max(Date().addingTimeInterval(delay), busyUntil)
        let wait = start.timeIntervalSinceNow
        guard wait < delay + 5 else { return nil }   // sıra gelene kadar laf bayatlar
        remember(line)
        lastSpoken = start
        let length = isVoiceOn && volume > 0 ? clip(for: line, seat)?.duration : nil
        busyUntil = start.addingTimeInterval(length.map { $0 + 0.25 } ?? 0)

        let bubble = Bubble(text: line.text)
        tasks[bubble.id] = Task {
            defer { tasks[bubble.id] = nil }
            do {
                try await Task.sleep(nanoseconds: UInt64(max(0, wait) * 1e9))
                bubbles[seat] = bubble
                let spoken = speak(line, seat)
                let reading = 1.7 + Double(line.text.count) * 0.045
                try await Task.sleep(nanoseconds: UInt64(max(reading, spoken + 0.4) * 1e9))
            } catch { return }
            if bubbles[seat] == bubble { bubbles[seat] = nil }
        }
        return start.addingTimeInterval(length ?? 1.2 + Double(line.text.count) * 0.045)
    }

    /// Masa sakinse sohbet açar: ya karşılıklı konuşma ya da birinin kendi kendine lafı.
    /// Bu sırada oyunda bir olay olursa sohbet orada kesilir.
    func chat(_ dialogues: [[Line]], _ solo: [Line]) {
        let now = Date()
        guard now > busyUntil, now.timeIntervalSince(lastSpoken) > 6, bubbles.isEmpty else { return }
        let seated = Set(names.values)
        let options = (dialogues + solo.map { [$0] }).filter { $0.allSatisfy { seated.contains($0.speaker ?? "") && isAllowed($0) } }
        // Karşılıklı konuşmalar azınlıkta kalmasın diye önce türü seçilir.
        let fresh = options.filter { !Self.recent.contains($0[0].text) }
        let wantsDialogue = Bool.random()
        guard let talk = fresh.filter({ ($0.count > 1) == wantsDialogue }).randomElement() ?? fresh.randomElement()
                ?? options.min(by: { Self.recent.firstIndex(of: $0[0].text)! < Self.recent.firstIndex(of: $1[0].text)! }) else { return }
        conversation?.cancel()
        conversation = Task {
            for line in talk {
                guard !Task.isCancelled, let seat = names.first(where: { $0.value == line.speaker })?.key,
                      let end = speakUp(seat, line, after: 0.1) else { return }
                try? await Task.sleep(nanoseconds: UInt64(max(0, end.timeIntervalSinceNow + 0.35) * 1e9))
            }
        }
    }

    /// Verilen oyuncu dışındaki botlardan biri tepki verir.
    func someone(except seats: Set<Int> = [], _ lines: [Line], chance: Double = 1, after delay: Double = 0, isIdle: Bool = false) {
        guard let seat = self.seats.filter({ !seats.contains($0) }).randomElement() else { return }
        say(seat, lines, chance: chance, after: delay, isIdle: isIdle)
    }

    func clear() {
        conversation?.cancel()
        tasks.values.forEach { $0.cancel() }
        tasks = [:]
        bubbles = [:]
        synthesizer.stopSpeaking(at: .immediate)
        players.values.forEach { $0.stop() }
        players = [:]
        busyUntil = .distantPast
    }

    /// Lafı seslendirir ve biliniyorsa süresini döndürür.
    private func speak(_ line: Line, _ seat: Int) -> TimeInterval {
        guard isVoiceOn, volume > 0 else { return 0 }
        if let player = clip(for: line, seat) {
            player.volume = volume
            players[seat] = player
            player.play()
            return player.duration
        }
        if let voice = line.voice { synthesize(voice, seat) }
        return 0
    }

    /// Lafın bu oyuncunun sesiyle kaydı.
    private func clip(for line: Line, _ seat: Int) -> AVAudioPlayer? {
        guard let name = names[seat], let clips = Self.recordings[name],
              let file = clips[line.text] ?? line.voice.flatMap({ clips[$0] }),
              let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Voices") else { return nil }
        return try? AVAudioPlayer(contentsOf: url)
    }

    private func synthesize(_ text: String, _ seat: Int) {
        guard let turkish else { return }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = turkish
        utterance.volume = volume
        switch names[seat] {
        case "Elif":
            utterance.pitchMultiplier = 1.22
            utterance.rate = 0.5
        case "Kemal":
            utterance.pitchMultiplier = 0.62
            utterance.rate = 0.47
        default:
            utterance.pitchMultiplier = 0.76
            utterance.rate = 0.42
        }
        synthesizer.speak(utterance)
    }
}

// MARK: - Baloncuklar

/// Baloncukları oturma yerinin ekrandaki noktasının üstünde gösterir.
struct BubbleLayer: View {
    @ObservedObject var talk: TableTalk
    /// Soldaki tabelayla çakışmasın diye baloncuk merkezinin en küçük x değeri.
    var minX: CGFloat = 130
    let position: (_ seat: Int, _ size: CGSize) -> CGPoint

    var body: some View {
        GeometryReader { geometry in
            ForEach(talk.seats, id: \.self) { seat in
                if let bubble = talk.bubbles[seat] {
                    let point = position(seat, geometry.size)
                    SpeechBubble(text: bubble.text)
                        .id(bubble.id)
                        .alignmentGuide(.leading) { $0.width / 2 }
                        .position(x: min(max(point.x, minX), geometry.size.width - 130), y: max(point.y - 34, 40))
                        .transition(.scale(scale: 0.4, anchor: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.62), value: talk.bubbles)
        .allowsHitTesting(false)
    }
}

private struct SpeechBubble: View {
    let text: String

    var body: some View {
        VStack(spacing: -1) {
            Text(text)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.16, green: 0.10, blue: 0.05))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 15).padding(.vertical, 9)
                .frame(maxWidth: 236)
                .background(RoundedRectangle(cornerRadius: 17).fill(Color(red: 1, green: 0.98, blue: 0.92)))
            Triangle().fill(Color(red: 1, green: 0.98, blue: 0.92)).frame(width: 18, height: 11)
        }
        .fixedSize()
        .shadow(color: .black.opacity(0.45), radius: 7, y: 4)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX - 3, y: rect.maxY))
            p.closeSubpath()
        }
    }
}
