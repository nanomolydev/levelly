import AppKit
import SwiftUI

@main
struct LevellyApp: App {
    @StateObject private var engine = MixerEngine()

    var body: some Scene {
        MenuBarExtra {
            MixerView(engine: engine)
        } label: {
            Image(nsImage: MenuBarIcon.image)
        }
        .menuBarExtraStyle(.window)
    }
}

enum MenuBarIcon {
    static let image: NSImage = {
        guard let url = Bundle.module.url(forResource: "MenuBarIcon@2x", withExtension: "png"),
              let image = NSImage(contentsOf: url) else {
            let fallback = NSImage(systemSymbolName: "slider.horizontal.3", accessibilityDescription: "Levelly")
                ?? NSImage()
            fallback.isTemplate = true
            return fallback
        }
        image.size = NSSize(width: 18, height: 18)
        image.isTemplate = true
        return image
    }()
}
