import UIKit

/// What Word Boxing keeps on the phone: the record and the last choices made.
@MainActor
final class Store: ObservableObject {
    private let defaults: UserDefaults

    @Published var stats: Stats { didSet { put(stats, "wordboxingStats") } }
    @Published var level: Bot.Level { didSet { defaults.set(level.rawValue, forKey: "wordboxingLevel") } }
    @Published var mode: Mode { didSet { defaults.set(mode.rawValue, forKey: "wordboxingMode") } }
    @Published var redName: String { didSet { defaults.set(redName, forKey: "wordboxingRedName") } }
    @Published var blueName: String { didSet { defaults.set(blueName, forKey: "wordboxingBlueName") } }
    @Published var seenHowTo: Bool { didSet { defaults.set(seenHowTo, forKey: "wordboxingSeenHowTo") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-WordBoxingReset"), let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
            Keychain.delete("com.runmast.wordboxing.guest")
        }
        #endif
        stats = Self.get(defaults, "wordboxingStats") ?? Stats()
        level = Bot.Level(rawValue: defaults.string(forKey: "wordboxingLevel") ?? "") ?? .rookie
        mode = Mode(rawValue: defaults.string(forKey: "wordboxingMode") ?? "") ?? .beginner
        redName = defaults.string(forKey: "wordboxingRedName") ?? "Red"
        blueName = defaults.string(forKey: "wordboxingBlueName") ?? "Blue"
        seenHowTo = defaults.bool(forKey: "wordboxingSeenHowTo")
    }

    private func put<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    private static func get<T: Decodable>(_ d: UserDefaults, _ key: String) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

enum AppInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    /// What to call what the player is holding: "iPad" or "phone".
    @MainActor static var device: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "phone" }
    static var versionLine: String { "Version \(version) (\(build))" }
}
