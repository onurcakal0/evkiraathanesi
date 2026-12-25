import SwiftUI

let gold = Color(red: 0.93, green: 0.77, blue: 0.40)

struct GoldButtonStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(filled ? Color(red: 0.2, green: 0.12, blue: 0.02) : gold)
            .padding(.horizontal, 18).padding(.vertical, 8)
            .background(Capsule().fill(filled ? gold : .black.opacity(0.35)))
            .overlay(Capsule().stroke(gold, lineWidth: filled ? 0 : 1.2))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// Seçeneklerden biri; seçili olan altın dolgulu görünür.
struct ChoiceChip: View {
    let title: String
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(isOn ? Color(red: 0.2, green: 0.12, blue: 0.02) : .white)
                .frame(maxWidth: .infinity).frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(isOn ? gold : .white.opacity(0.13)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// İki oyunun üst çubuğu: solda düğmeler, sağda kısa bilgi.
struct TableTopBar<Info: View>: View {
    let desk: KantinDesk
    let goToLobby: () -> Void
    let newGame: () -> Void
    let customize: () -> Void
    @ViewBuilder let info: () -> Info

    var body: some View {
        HStack(alignment: .top) {
            HStack(spacing: 8) {
                icon("house.fill", "Ana Menü", action: goToLobby)
                icon("arrow.counterclockwise", "Yeni Oyun", action: newGame)
                icon("gearshape.fill", "Özelleştir", action: customize)
                WalletButton(wallet: desk.wallet, action: desk.open)
            }
            Spacer()
            HStack(spacing: 14, content: info)
                .font(.system(size: 14, weight: .semibold, design: .serif)).monospacedDigit()
                .foregroundStyle(.white.opacity(0.9))
                .padding(.horizontal, 15).padding(.vertical, 9)
                .background(Capsule().fill(.black.opacity(0.5)))
        }
    }

    private func icon(_ name: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(gold)
                .frame(width: 36, height: 36)
                .background(Circle().fill(.black.opacity(0.5)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }
}
