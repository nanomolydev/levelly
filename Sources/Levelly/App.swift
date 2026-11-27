import SwiftUI

@main
struct LevellyApp: App {
    @StateObject private var engine = MixerEngine()

    var body: some Scene {
        MenuBarExtra("Levelly", systemImage: "slider.horizontal.3") {
            MixerView(engine: engine)
        }
        .menuBarExtraStyle(.window)
    }
}
