import Foundation

/// What Rungs keeps on the phone: stats, settings, the game in progress and today's finished game.
@MainActor
final class Store: ObservableObject {
    private let defaults: UserDefaults
    private let enc = JSONEncoder()

    @Published var stats: Stats { didSet { put(stats, "rungsStats") } }
    @Published var practiceStats: PracticeStats { didSet { put(practiceStats, "rungsPracticeStats") } }
    @Published var tutorialDone: Bool { didSet { defaults.set(tutorialDone, forKey: "rungsTutorialDone") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-RungsReset"), let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
        }
        #endif
        stats = Self.get(defaults, "rungsStats") ?? Stats()
        practiceStats = Self.get(defaults, "rungsPracticeStats") ?? PracticeStats()
        tutorialDone = defaults.bool(forKey: "rungsTutorialDone")
    }

    /// The daily game in progress, if it's for `day` and still today's puzzle (the website's loadGameState).
    func gameInProgress(for day: DayKey, puzzle: Puzzle) -> Game? {
        guard let g: Game = Self.get(defaults, "rungsGameInProgress"), g.day == day, !g.over, g.counts,
              g.puzzle.stackName == puzzle.stackName else { return nil }
        return g
    }

    func saveInProgress(_ game: Game?) {
        if let game, game.counts, !game.over { put(game, "rungsGameInProgress") }
        else { defaults.removeObject(forKey: "rungsGameInProgress") }
    }

    /// Today's finished daily game, kept so the app can show the ladder again.
    func finishedGame(for day: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "rungsTodayGame"), g.day == day else { return nil }
        return g
    }

    func saveFinished(_ game: Game) {
        guard game.counts else { return }
        put(game, "rungsTodayGame")
        defaults.removeObject(forKey: "rungsGameInProgress")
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
