import SwiftUI

struct RootView: View {
    @ObservedObject var app: AppModel

    var body: some View {
        ZStack {
            switch app.screen {
            case .lobby: LobbyView(scene: app.lobby, wallet: app.wallet, buy: app.buyFromLobby, open: app.open).transition(.opacity)
            case .pisti: PistiView(game: app.pisti) { app.open(.lobby) }.transition(.opacity)
            case .okey: OkeyGameView(game: app.okey) { app.open(.lobby) }.transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: app.screen)
        .frame(minWidth: 960, minHeight: 640)
        .preferredColorScheme(.dark)
    }
}
