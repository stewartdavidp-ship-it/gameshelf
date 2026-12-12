import Foundation

/// What Quotle keeps on the phone: stats, settings, the game in progress and today's finished game.
@MainActor
final class Store: ObservableObject {
    private let defaults: UserDefaults
    private let enc = JSONEncoder()
    private let dec = JSONDecoder()

    @Published var stats: Stats { didSet { put(stats, "quotleStats") } }
    @Published var practiceStats: PracticeStats { didSet { put(practiceStats, "quotlePracticeStats") } }
    @Published var mode: Mode { didSet { defaults.set(mode.rawValue, forKey: "quotleDifficulty") } }
    @Published var tutorialDone: Bool { didSet { defaults.set(tutorialDone, forKey: "quotleTutorialDone") } }
    /// Quills (the website's tokens), spent on clues.
    @Published var quills: Int { didSet { defaults.set(max(0, quills), forKey: "quotleQuills") } }
    /// Read the quote aloud with sound on.
    @Published var soundOn: Bool { didSet { defaults.set(soundOn, forKey: "quotleSound") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-QuotleReset"), let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
        }
        #endif
        stats = Self.get(defaults, "quotleStats") ?? Stats()
        practiceStats = Self.get(defaults, "quotlePracticeStats") ?? PracticeStats()
        mode = Mode(rawValue: defaults.string(forKey: "quotleDifficulty") ?? "") ?? .easy
        tutorialDone = defaults.bool(forKey: "quotleTutorialDone")
        quills = defaults.object(forKey: "quotleQuills") as? Int ?? Quills.starting
        soundOn = defaults.bool(forKey: "quotleSound")
    }

    /// The daily game in progress, if it's for `day`.
    func gameInProgress(for day: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "quotleGameInProgress"), g.day == day, !g.over, !g.practice else { return nil }
        return g
    }

    func saveInProgress(_ game: Game?) {
        if let game, !game.practice, !game.over { put(game, "quotleGameInProgress") }
        else { defaults.removeObject(forKey: "quotleGameInProgress") }
    }

    /// Today's finished daily game, kept so the app can show the board again.
    func finishedGame(for day: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "quotleTodayGame"), g.day == day else { return nil }
        return g
    }

    func saveFinished(_ game: Game) {
        guard !game.practice else { return }
        put(game, "quotleTodayGame")
        defaults.removeObject(forKey: "quotleGameInProgress")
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
