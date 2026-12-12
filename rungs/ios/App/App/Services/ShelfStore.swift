import Foundation

/// Results for Game Shelf, in the App Group that every runMast game app shares. The Game Shelf app reads them by itself,
/// so nobody copies and pastes. The format is the website's Game Shelf payload (rungs/index.html: reportToGameShelf and
/// _buildPayload), plus `source`, so one reader handles the website and the apps alike.
///
/// The file: <group container>/GameShelf/results/rungs.json = { "latest": payload, "history": [payload, …] } (newest first).
enum ShelfStore {
    static let group = "group.com.runmast.gameshelf"
    static let gameId = "rungs"

    struct Payload: Codable, Equatable {
        struct Result: Codable, Equatable {
            var won: Bool
            var score: Int?
            var attempts: Int?
            var maxAttempts: Int?
            var hintsUsed: Int
            var gaveUp: Bool
            var perfect: Bool
        }
        struct Streak: Codable, Equatable { var current: Int; var max: Int }
        struct Meta: Codable, Equatable {
            var difficulty: String?
            var mode: String?
            var category: String?
            var ladderHint: Bool
            var hint: Bool
            var stackName: String
        }
        var gameId = ShelfStore.gameId
        var gameName = "Rungs"
        var gameIcon = "🪜"
        /// The website sends "rungs.game" here (its init config), so the apps do too.
        var gameUrl = "rungs.game"
        var gameVersion: String
        var source = "ios-app"
        var timestamp: String
        var date: String
        /// The website's puzzleId is the UTC date (`new Date().toISOString().split('T')[0]`), which can be tomorrow's date
        /// in the evening in the Americas. Kept the same so Game Shelf sees one result per game whichever sent it.
        var puzzleId: String
        var puzzleNumber: Int
        var result: Result
        var streak: Streak
        var meta: Meta
        var grid: String
        var scoreLine: String
        var shareText: String
    }

    struct File: Codable { var latest: Payload?; var history: [Payload] }

    /// Where the shared folder is. Nil when the app wasn't signed with the App Group: then nothing is shared.
    static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }

    static var fileURL: URL? {
        container?.appendingPathComponent("GameShelf/results/\(gameId).json")
    }

    static func utcDate(_ now: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: now)
    }

    static func payload(for game: Game, stats: Stats, version: String, now: Date = Date()) -> Payload {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return Payload(
            gameVersion: version,
            timestamp: iso.string(from: now),
            date: game.day.description,
            puzzleId: utcDate(now),
            puzzleNumber: game.puzzleNumber,
            result: .init(won: game.won, score: nil, attempts: game.tries, maxAttempts: Rungs.maxAttempts, hintsUsed: 0,
                          gaveUp: false, perfect: game.perfect),
            streak: .init(current: stats.currentStreak, max: stats.maxStreak),
            meta: .init(difficulty: game.puzzle.difficulty, mode: nil, category: nil, ladderHint: game.ladderFound,
                        hint: game.hintUsed, stackName: game.puzzle.stackName),
            grid: game.grid,
            scoreLine: game.scoreLine(streak: stats.currentStreak),
            shareText: game.shareText(streak: stats.currentStreak))
    }

    /// Saves one finished daily game. Returns false when there's no shared folder or the write failed.
    @discardableResult
    static func save(_ payload: Payload) -> Bool {
        guard let url = fileURL else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var file = read() ?? File(latest: nil, history: [])
            file.history.removeAll { $0.date == payload.date }
            file.history.insert(payload, at: 0)
            file.history = Array(file.history.prefix(400))
            file.latest = payload
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(file).write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func read() -> File? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(File.self, from: data)
    }

    /// Whether this day's result is really in the shared folder (what "Saved for Game Shelf ✓" promises).
    static func has(_ day: DayKey) -> Bool { read()?.history.contains { $0.date == day.description } ?? false }
}
