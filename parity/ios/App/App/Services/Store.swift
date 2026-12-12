import Foundation

/// What Parity keeps on the phone: the record, the level, settings, the board in progress and today's finished boards.
@MainActor
final class Store: ObservableObject {
    private let defaults: UserDefaults
    private let enc = JSONEncoder()

    @Published var stats: Stats { didSet { put(stats, "parityStats") } }
    @Published var level: Level { didSet { defaults.set(level.rawValue, forKey: "parityLevel") } }
    /// Free play's board length (the website's slider, 3 to the level's longest).
    @Published var freeTarget: Int { didSet { defaults.set(freeTarget, forKey: "parityFreeTarget") } }
    @Published var lessonsDone: Bool { didSet { defaults.set(lessonsDone, forKey: "parityLessonsDone") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ParityReset"), let id = Bundle.main.bundleIdentifier {
            defaults.removePersistentDomain(forName: id)
        }
        #endif
        let saved: Stats? = Self.get(defaults, "parityStats")
        stats = saved ?? Stats()
        // New players start on Starter, as on the website.
        level = Level(rawValue: defaults.string(forKey: "parityLevel") ?? "") ?? .starter
        freeTarget = defaults.object(forKey: "parityFreeTarget") as? Int ?? 25
        lessonsDone = defaults.bool(forKey: "parityLessonsDone")
    }

    /// The board in progress, if there is one worth resuming (a daily only on its own day).
    func gameInProgress(today: DayKey) -> Game? {
        guard let g: Game = Self.get(defaults, "parityGame"), !g.over, !g.kind.isLesson else { return nil }
        if let d = g.kind.day, d != today { return nil }
        return g
    }

    func saveInProgress(_ game: Game?) {
        if let game, !game.over, !game.kind.isLesson { put(game, "parityGame") }
        else { defaults.removeObject(forKey: "parityGame") }
    }

    /// Today's finished daily board for these rules, kept so the result can be shown again.
    func finishedDaily(_ day: DayKey, _ rules: Rules) -> Game? {
        guard let g: Game = Self.get(defaults, "parityDaily.\(rules.rawValue)"), g.kind.day == day else { return nil }
        return g
    }

    func saveFinishedDaily(_ game: Game) {
        guard game.kind.isDaily, game.over else { return }
        put(game, "parityDaily.\(game.rules.rawValue)")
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
