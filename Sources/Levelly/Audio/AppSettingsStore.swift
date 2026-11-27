import Foundation

/// Persists per-app mixer settings (keyed by bundle id) across launches.
enum AppSettingsStore {
    struct Settings: Codable {
        var volume: Float = 1.0
        var isMuted: Bool = false
        var normalizeEnabled: Bool = false
    }

    private static let defaultsKey = "com.emil.levelly.appSettings"

    private static func loadAll() -> [String: Settings] {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode([String: Settings].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private static func saveAll(_ all: [String: Settings]) {
        guard let data = try? JSONEncoder().encode(all) else { return }
        UserDefaults.standard.set(data, forKey: defaultsKey)
    }

    static func settings(forBundleID bundleID: String?) -> Settings {
        guard let bundleID else { return Settings() }
        return loadAll()[bundleID] ?? Settings()
    }

    static func save(_ settings: Settings, forBundleID bundleID: String?) {
        guard let bundleID else { return }
        var all = loadAll()
        all[bundleID] = settings
        saveAll(all)
    }
}
