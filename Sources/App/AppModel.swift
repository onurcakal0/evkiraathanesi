import Foundation
import SwiftUI

/// Hangi ekranın açık olduğunu tutar. Oyunlar ilk girişte kurulur ve lobiye dönünce kaybolmaz.
@MainActor
final class AppModel: ObservableObject {
    enum Screen { case lobby, pisti, okey }

    @Published private(set) var screen = Screen.lobby
    let lobby = LobbyScene()
    let wallet: Wallet
    private let store: SettingsStore
    private(set) lazy var pisti = GameModel(store: store, wallet: wallet)
    private(set) lazy var okey = OkeyModel(store: store, wallet: wallet)
    private lazy var lobbySound = SoundPlayer()

    init(store: SettingsStore = SettingsStore()) {
        self.store = store
        wallet = Wallet(defaults: store.defaults)
        Task { await KantinArt.prepare() }
    }

    /// Ana ekrandan demirbaş alır.
    func buyFromLobby(_ item: KantinItem) -> Bool {
        guard item.isKeepsake, wallet.buy(item) else { return false }
        lobbySound.setVolume(store.volume)
        lobbySound.coins()
        return true
    }

    func open(_ next: Screen) {
        guard next != screen else { return }
        switch screen {
        case .lobby: break
        case .pisti: pisti.setActive(false)
        case .okey: okey.setActive(false)
        }
        switch next {
        case .lobby: break
        case .pisti: pisti.setActive(true)
        case .okey: okey.setActive(true)
        }
        screen = next
    }

    func newGame() {
        switch screen {
        case .lobby: break
        case .pisti: pisti.showsMenu = true
        case .okey: okey.showsSetup = true
        }
    }

    func toggleSettings() {
        switch screen {
        case .lobby: break
        case .pisti: pisti.showsSettings.toggle()
        case .okey: okey.showsSettings.toggle()
        }
    }
}
