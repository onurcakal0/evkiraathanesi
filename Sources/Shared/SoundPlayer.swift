import AVFoundation

/// Ses efektleri: taş sesleri gerçek kayıt, diğerleri açılışta örnek örnek üretilir.
@MainActor
final class SoundPlayer {
    private let engine = AVAudioEngine()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var voices: [(player: AVAudioPlayerNode, varispeed: AVAudioUnitVarispeed)] = []
    private var nextVoice = 0

    private let collectBuffer: AVAudioPCMBuffer
    private let shuffleBuffer: AVAudioPCMBuffer
    private let pistiBuffer: AVAudioPCMBuffer
    private let jackPistiBuffer: AVAudioPCMBuffer
    private let slamBuffers: [AVAudioPCMBuffer]
    private let penaltyBuffer: AVAudioPCMBuffer
    private let coinsBuffer: AVAudioPCMBuffer
    private let sipBuffer: AVAudioPCMBuffer
    private let biteBuffer: AVAudioPCMBuffer
    private let serveBuffer: AVAudioPCMBuffer
    /// Gerçek kayıtlardan kesilmiş taş vuruşları (Resources/Sounds).
    private let tileBuffers: [AVAudioPCMBuffer]
    private let tileShuffleBuffer: AVAudioPCMBuffer?

    init() {
        let format = self.format
        collectBuffer = Self.buffer(format, Synth.collect())
        shuffleBuffer = Self.buffer(format, Synth.shuffle())
        pistiBuffer = Self.buffer(format, Synth.fanfare(notes: [523.25, 659.25, 783.99, 1046.5]))
        jackPistiBuffer = Self.buffer(format, Synth.fanfare(notes: [392, 523.25, 659.25, 783.99, 1046.5, 1318.5]))
        penaltyBuffer = Self.buffer(format, Synth.penalty())
        coinsBuffer = Self.buffer(format, Synth.coins())
        sipBuffer = Self.buffer(format, Synth.sip())
        biteBuffer = Self.buffer(format, Synth.bite())
        serveBuffer = Self.buffer(format, Synth.serve())
        slamBuffers = [1.1, 1.9].map { Self.buffer(format, Synth.slam(gain: $0)) }
        tileBuffers = (1...6).compactMap { Self.recording("tas\($0)", format) }
        tileShuffleBuffer = Self.recording("karistirma", format)
        for _ in 0..<14 {
            let player = AVAudioPlayerNode(), varispeed = AVAudioUnitVarispeed()
            engine.attach(player)
            engine.attach(varispeed)
            engine.connect(player, to: varispeed, format: format)
            engine.connect(varispeed, to: engine.mainMixerNode, format: format)
            voices.append((player, varispeed))
        }
    }

    /// 0 (sessiz) ile 1 arası.
    func setVolume(_ volume: Double) { engine.mainMixerNode.outputVolume = Float(volume) }

    func collect() { play(collectBuffer) }
    func shuffle() { play(shuffleBuffer) }
    func pisti(withJack: Bool) { play(withJack ? jackPistiBuffer : pistiBuffer) }
    func penalty() { play(penaltyBuffer) }
    /// Kesenin şıkırtısı.
    func coins() { play(coinsBuffer) }
    func sip() { play(sipBuffer, rate: .random(in: 0.93...1.07)) }
    func bite() { play(biteBuffer, rate: .random(in: 0.92...1.08)) }
    /// Bardağın tabağıyla masaya konması.
    func serve() { play(serveBuffer, after: 0.40) }
    func slam(big: Bool) { play(slamBuffers[big ? 1 : 0]) }

    func tile(volume: Float = 0.8, after delay: TimeInterval = 0) {
        guard let buffer = tileBuffers.randomElement() else { return }
        play(buffer, volume: volume * .random(in: 0.8...1), rate: .random(in: 0.94...1.07), after: delay)
    }

    /// Yan yana dizilen taşlar: tek tek vuruşlar, eşit olmayan aralıklarla.
    func tileRow(count: Int = 5) {
        var time = 0.0
        for _ in 0..<count {
            tile(volume: .random(in: 0.35...0.7), after: time)
            time += .random(in: 0.05...0.11)
        }
    }

    func tileShuffle() {
        if let tileShuffleBuffer { play(tileShuffleBuffer) }
    }

    private func play(_ buffer: AVAudioPCMBuffer, volume: Float = 1, rate: Float = 1, after delay: TimeInterval = 0) {
        // Kulaklık takılıp çıkarılınca motor durur; ses çıkışı hiç yoksa oyun sessiz devam eder.
        if !engine.isRunning { try? engine.start() }
        guard engine.isRunning else { return }
        let (player, varispeed) = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        player.stop()
        player.volume = volume
        varispeed.rate = rate
        player.scheduleBuffer(buffer, at: nil)
        if delay > 0 {
            player.play(at: AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: delay)))
        } else {
            player.play()
        }
    }

    private static func recording(_ name: String, _ format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav", subdirectory: "Sounds"),
              let file = try? AVAudioFile(forReading: url),
              file.processingFormat == format,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
              (try? file.read(into: buffer)) != nil else { return nil }
        return buffer
    }

    private static func buffer(_ format: AVAudioFormat, _ samples: [Float]) -> AVAudioPCMBuffer {
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count))!
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer {
            buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count)
        }
        return buffer
    }
}

/// Örnek üreten saf fonksiyonlar (44.1 kHz, mono).
enum Synth {
    static let rate: Float = 44_100

    /// Bant geçiren süzgeçten geçmiş, hızla sönen gürültü: kâğıt sürtünmesi.
    private static func addSwish(to out: inout [Float], at start: Float, length: Float,
                                 low: Float, high: Float, gain: Float) {
        let first = Int(start * rate), count = Int(length * rate)
        let a = 1 - exp(-2 * .pi * high / rate), b = 1 - exp(-2 * .pi * low / rate)
        var fast: Float = 0, slow: Float = 0
        for i in 0..<count where first + i < out.count {
            let t = Float(i) / Float(count)
            let noise = Float.random(in: -1...1)
            fast += a * (noise - fast)
            slow += b * (fast - slow)
            let envelope = min(1, t * 12) * pow(1 - t, 2.2)
            out[first + i] += (fast - slow) * envelope * gain
        }
    }

    static func collect() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.62 * rate))
        for i in 0..<7 {
            let p = Float(i) / 6
            addSwish(to: &out, at: 0.05 * Float(i), length: 0.075, low: 900 + 700 * p, high: 4200 + 2600 * p,
                     gain: 0.45 + 0.25 * p)
        }
        addSwish(to: &out, at: 0.36, length: 0.24, low: 500, high: 3000, gain: 0.7)
        return out
    }

    static func shuffle() -> [Float] {
        var out = [Float](repeating: 0, count: Int(1.35 * rate))
        for pass in 0..<2 {
            for i in 0..<20 {
                addSwish(to: &out, at: 0.17 + Float(pass) * 0.62 + Float(i) * 0.015, length: 0.024,
                         low: 1200, high: 5200 + Float.random(in: -700...700), gain: 0.55)
            }
        }
        return out
    }

    /// Kısa, sönen metal veya porselen tınısı.
    private static func addClink(to out: inout [Float], at start: Float, _ partials: [Float], decay: Float, gain: Float) {
        for i in Int(start * rate)..<out.count {
            let t = Float(i) / rate - start
            var tone: Float = 0
            for (k, f) in partials.enumerated() { tone += sin(2 * .pi * f * t) * exp(-t * decay * (1 + 0.5 * Float(k))) / Float(k + 1) }
            out[i] += tone * min(1, t * 3000) * gain
        }
    }

    static func coins() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.8 * rate))
        for start in [0, 0.07, 0.12, 0.21, 0.27] as [Float] {
            let f = Float.random(in: 2700...3500)
            addClink(to: &out, at: start, [f, f * 1.51, f * 2.13], decay: 16, gain: 0.16)
        }
        return out
    }

    static func sip() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.75 * rate))
        for i in 0..<9 { addSwish(to: &out, at: 0.03 * Float(i), length: 0.05, low: 900 + 90 * Float(i), high: 3200 + 260 * Float(i), gain: 0.5) }
        addClink(to: &out, at: 0.52, [2100, 3460, 5120], decay: 34, gain: 0.12)
        return out
    }

    static func bite() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.55 * rate))
        for i in 0..<11 {
            addSwish(to: &out, at: 0.02 + 0.018 * Float(i) + .random(in: 0...0.01), length: 0.016, low: 700, high: .random(in: 3000...7000), gain: 1.2)
        }
        for start in [0.28, 0.41] as [Float] { addSwish(to: &out, at: start, length: 0.07, low: 300, high: 2200, gain: 0.6) }
        return out
    }

    static func serve() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.5 * rate))
        addClink(to: &out, at: 0, [1850, 2980, 4470], decay: 26, gain: 0.24)
        addClink(to: &out, at: 0.06, [2240, 3610, 5300], decay: 30, gain: 0.13)
        addSwish(to: &out, at: 0, length: 0.05, low: 150, high: 1400, gain: 0.8)
        return out
    }

    /// Ceza: iki basık, inen nota.
    static func penalty() -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.85 * rate))
        for (start, frequency, length) in [(0, 233.1, 0.2), (0.22, 155.6, 0.55)] as [(Float, Float, Float)] {
            for i in Int(start * rate)..<min(out.count, Int((start + length) * rate)) {
                let t = Float(i) / rate - start
                let envelope = min(1, t * 90) * min(1, (length - t) * 14)
                var tone: Float = 0
                for harmonic in 1...7 { tone += sin(2 * .pi * frequency * Float(harmonic) * t) / Float(harmonic) }
                out[i] += tone * envelope * 0.3
            }
        }
        return out
    }

    /// Avucun masaya inmesi: tok gövde, tahta tınısı ve şaplak.
    static func slam(gain: Float) -> [Float] {
        var out = [Float](repeating: 0, count: Int(0.75 * rate))
        for i in out.indices {
            let t = Float(i) / rate
            let drop = 58 + 95 * exp(-t * 38)
            var value = sin(2 * .pi * drop * t) * exp(-t * 11) * 1.1
            value += sin(2 * .pi * 187 * t) * exp(-t * 24) * 0.45
            value += sin(2 * .pi * 342 * t) * exp(-t * 34) * 0.28
            out[i] = value * min(1, t * 2500)
        }
        addSwish(to: &out, at: 0, length: 0.085, low: 350, high: 5200, gain: 2.6)
        addSwish(to: &out, at: 0.045, length: 0.2, low: 200, high: 1500, gain: 0.6)
        return out.map { tanh($0 * gain) * 0.95 }
    }

    /// Yükselen çan arpeji ve sonda tutulan akor.
    static func fanfare(notes: [Float]) -> [Float] {
        let step: Float = 0.095
        let chordStart = step * Float(notes.count)
        var out = [Float](repeating: 0, count: Int((chordStart + 1.5) * rate))
        func bell(_ frequency: Float, at start: Float, decay: Float, gain: Float) {
            let first = Int(start * rate)
            for i in first..<out.count {
                let t = Float(i - first) / rate
                let tone = sin(2 * .pi * frequency * t)
                    + 0.45 * sin(2 * .pi * frequency * 2 * t) * exp(-t * 4)
                    + 0.22 * sin(2 * .pi * frequency * 3.01 * t) * exp(-t * 8)
                out[i] += tone * exp(-t * decay) * min(1, t * 400) * gain
            }
        }
        for (i, note) in notes.enumerated() { bell(note, at: step * Float(i), decay: 6, gain: 0.2) }
        for note in notes.suffix(3) { bell(note, at: chordStart, decay: 2.6, gain: 0.13) }
        bell(notes[0] / 2, at: chordStart, decay: 3, gain: 0.16)
        for i in 0..<10 {   // parıltı
            bell(2093 * pow(2, Float([0, 4, 7, 12][i % 4]) / 12), at: chordStart + 0.06 * Float(i), decay: 14, gain: 0.03)
        }
        let peak = out.map(abs).max() ?? 1
        return out.map { $0 / max(1, peak / 0.9) }
    }
}
