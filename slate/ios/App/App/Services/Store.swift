import Foundation

/// What Slate keeps on the phone: stats, settings, the game in progress and today's finished game.
@MainActor
final class Store: ObservableObject {
    private let defaults: UserDefaults
    private let enc = JSONEncoder()
    private let dec = JSONDecoder()

    @Published var stats: Stats { didSet { put(stats, "slateStats") } }
    @Published var practiceStats: PracticeStats { didSet { put(practiceStats, "slatePracticeStats") } }
    @Published var mode: Mode { didSet { defaults.set(mode.rawValue, forKey: "slateDifficulty") } }
    @Published var tutorialDone: Bool { didSet { defaults.set(tutorialDone, forKey: "slateTutorialDone") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SlateReset"), let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
        }
        #endif
        stats = Self.get(defaults, "slateStats") ?? Stats()
        practiceStats = Self.get(defaults, "slatePracticeStats") ?? PracticeStats()
        mode = Mode(rawValue: defaults.string(forKey: "slateDifficulty") ?? "") ?? .easy
        tutorialDone = defaults.bool(forKey: "slateTutorialDone")
    }

    /// The daily game in progress, if it's for `day`.
    func gameInProgress(for day: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "slateGameInProgress"), g.day == day, !g.over, !g.practice else { return nil }
        return g
    }

    func saveInProgress(_ game: Game?) {
        if let game, !game.practice, !game.over { put(game, "slateGameInProgress") }
        else { defaults.removeObject(forKey: "slateGameInProgress") }
    }

    /// Today's finished daily game, kept so the app can show the board again.
    func finishedGame(for day: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "slateTodayGame"), g.day == day else { return nil }
        return g
    }

    func saveFinished(_ game: Game) {
        guard !game.practice else { return }
        put(game, "slateTodayGame")
        defaults.removeObject(forKey: "slateGameInProgress")
    }

    private func put<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? enc.encode(value) { defaults.set(data, forKey: key) }
    }

    private static func get<T: Decodable>(_ d: UserDefaults, _ key: String) -> T? {
        guard let data = d.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}

enum AppInfo {
    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }
    static var build: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?" }
    static var versionLine: String { "Version \(version) (\(build))" }
}
