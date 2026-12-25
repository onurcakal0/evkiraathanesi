import SwiftUI

@main
struct EvKiraathanesiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var app = AppModel()

    var body: some Scene {
        Window("Ev Kıraathanesi", id: "main") {
            RootView(app: app)
        }
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Özelleştir…") { app.toggleSettings() }
                    .keyboardShortcut(",").disabled(app.screen == .lobby)
            }
            CommandGroup(replacing: .newItem) {
                Button("Yeni Oyun") { app.newGame() }
                    .keyboardShortcut("n").disabled(app.screen == .lobby)
                Button("Ana Menü") { app.open(.lobby) }
                    .keyboardShortcut("l").disabled(app.screen == .lobby)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
