import SwiftUI

struct SettingsPanel: View {
    @AppStorage(TableTalk.argoKey) private var isArgoOn = true
    @AppStorage(TableTalk.swearingKey) private var isSwearingOn = true
    @Binding var appearance: Appearance
    @Binding var volume: Double
    @Binding var voices: Bool
    /// Kart seçenekleri yalnızca iskambil oyununda gösterilir.
    let showsCards: Bool
    let playSample: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("Özelleştir").font(.system(size: 24, weight: .bold, design: .serif)).foregroundStyle(gold)
                Spacer()
                Button("Bitti", action: close)
                    .buttonStyle(GoldButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if showsCards { CardPreview(appearance: appearance) }
                    section("Masa Rengi", selected: appearance.felt.title) {
                        ForEach(FeltColor.allCases) { option in
                            swatch(option.title, hex: option.hex, isOn: appearance.felt == option) {
                                appearance.felt = option
                            }
                        }
                    }
                    section("Masa Kenarı", selected: appearance.wood.title) {
                        ForEach(WoodKind.allCases) { option in
                            swatch(option.title, hex: option.base, isOn: appearance.wood == option) {
                                appearance.wood = option
                            }
                        }
                    }
                    if showsCards { cardSections }
                    section("Ses", selected: volume == 0 ? "Kapalı" : "%\(Int((volume * 100).rounded()))") {
                        Image(systemName: volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill")
                            .foregroundStyle(gold).frame(width: 24)
                        Slider(value: $volume, in: 0...1) { isEditing in
                            if !isEditing { playSample() }
                        }
                        .tint(gold)
                        .accessibilityLabel("Ses düzeyi")
                    }
                    Toggle("Rakipler sesli konuşsun", isOn: $voices)
                        .font(.system(size: 13))
                        .toggleStyle(.checkbox)
                    Toggle("Kahve argosu olsun", isOn: $isArgoOn)
                        .font(.system(size: 13))
                        .toggleStyle(.checkbox)
                    Toggle("Küfür de olsun (18+)", isOn: $isSwearingOn)
                        .font(.system(size: 13))
                        .toggleStyle(.checkbox)
                    Button("Görünümü Sıfırla") { appearance = Appearance() }
                        .buttonStyle(GoldButtonStyle(filled: false))
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 4)
                .padding(.bottom, 4)
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(width: 330)
        .background(RoundedRectangle(cornerRadius: 18).fill(.black.opacity(0.8)))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(gold.opacity(0.5)))
    }

    @ViewBuilder private var cardSections: some View {
        section("Kart Arkası Deseni", selected: appearance.backPattern.title) {
            ForEach(BackPattern.allCases) { option in
                cardButton(option.title, isOn: appearance.backPattern == option) {
                    appearance.backPattern = option
                } label: {
                    CardThumbnail(source: .back(option, appearance.backColor))
                }
            }
        }
        section("Kart Arkası Rengi", selected: appearance.backColor.title) {
            ForEach(BackColor.allCases) { option in
                swatch(option.title, hex: option.base, isOn: appearance.backColor == option) {
                    appearance.backColor = option
                }
            }
        }
        section("Kart Yüzü", selected: appearance.face.title) {
            ForEach(FaceStyle.allCases) { option in
                cardButton(option.title, isOn: appearance.face == option) {
                    appearance.face = option
                } label: {
                    CardThumbnail(source: .face(Card(suit: .diamonds, rank: .seven), option))
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, selected: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).font(.system(size: 14, weight: .semibold))
                Spacer()
                Text(selected).font(.system(size: 13)).foregroundStyle(.white.opacity(0.65))
            }
            HStack(spacing: 11) { content() }
        }
    }

    private func swatch(_ title: String, hex: UInt32, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                            blue: Double(hex & 0xFF) / 255))
                .overlay(Circle().stroke(.white.opacity(0.35), lineWidth: 1))
                .frame(width: 30, height: 30)
                .padding(4)
                .overlay(Circle().stroke(isOn ? gold : .clear, lineWidth: 2.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func cardButton<Label: View>(_ title: String, isOn: Bool, action: @escaping () -> Void,
                                         @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) {
            label()
                .frame(width: 54)
                .padding(4)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(isOn ? gold : .clear, lineWidth: 2.5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Seçimin nasıl duracağını gösteren küçük yelpaze.
private struct CardPreview: View {
    let appearance: Appearance

    var body: some View {
        let sources: [CardThumbnail.Source] = [
            .back(appearance.backPattern, appearance.backColor),
            .face(Card(suit: .clubs, rank: .jack), appearance.face),
            .face(Card(suit: .diamonds, rank: .ten), appearance.face),
            .face(Card(suit: .hearts, rank: .ace), appearance.face),
        ]
        HStack(spacing: -14) {
            ForEach(sources.indices, id: \.self) { i in
                CardThumbnail(source: sources[i])
                    .frame(width: 80)
                    .rotationEffect(.degrees(Double(i) * 6 - 9))
                    .offset(y: abs(Double(i) - 1.5) * 5)
                    .shadow(color: .black.opacity(0.5), radius: 4, y: 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .accessibilityHidden(true)
    }
}

/// Girdisi değişmedikçe SwiftUI yeniden çizmez.
struct CardThumbnail: View {
    enum Source {
        case back(BackPattern, BackColor)
        case face(Card, FaceStyle)
    }

    let source: Source

    var body: some View {
        Image(decorative: image, scale: 1)
            .resizable()
            .interpolation(.high)
            .aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 5))
    }

    private var image: CGImage {
        switch source {
        case let .back(pattern, color): return CardArt.back(pattern, color)
        case let .face(card, style): return CardArt.face(card, style)
        }
    }
}
