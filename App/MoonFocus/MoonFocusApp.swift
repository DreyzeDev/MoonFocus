import SwiftUI

@main
struct MoonFocusApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .tint(model.settings.accent.color)
                // The full-screen player is artwork on a dark backdrop in every theme.
                .preferredColorScheme(model.isPlayerPresented ? .dark : model.settings.theme.colorScheme)
                .onChange(of: scenePhase) { _, phase in model.scenePhaseChanged(phase) }
        }
    }
}
