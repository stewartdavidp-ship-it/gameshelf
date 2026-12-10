import Foundation

/// Results for Game Shelf, in the App Group that every runMast game app shares. The Game Shelf app reads them by itself,
/// so nobody copies and pastes. The format is the website's Game Shelf payload (quotle/index.html: _buildPayload, fed by reportToGameShelf), plus
/// `source`, so one reader handles the website and the apps alike.
///
/// The file: <group container>/GameShelf/results/quotle.json = { "latest": payload, "history": [payload, …] } (newest first).
enum ShelfStore {
    static let group = "group.com.runmast.gameshelf"
    static let gameId = "quotle"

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
            var difficulty: Int?
            var mode: String
            var category: String?
            var period: String?
            var quoteDifficulty: Int?
        }
        var gameId = ShelfStore.gameId
        var gameName = "Quotle"
        var gameIcon = "💬"
        var gameUrl = Quotle.gameURL.absoluteString
        var gameVersion: String
        var source = "ios-app"
        var timestamp: String
        var date: String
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

    static func payload(for game: Game, stats: Stats, version: String, now: Date = Date()) -> Payload {
        Payload(
            gameVersion: version,
            timestamp: ISO8601DateFormatter().string(from: now),
            date: game.day.description,
            puzzleId: game.day.description,
            puzzleNumber: game.quote.number,
            result: .init(won: game.won, score: game.attempts, attempts: game.attempts, maxAttempts: Quotle.tries,
                          hintsUsed: game.hintsUsed, gaveUp: game.gaveUp, perfect: game.won && game.attempts == 1),
            streak: .init(current: stats.currentStreak, max: stats.maxStreak),
            meta: .init(difficulty: game.quote.difficulty, mode: game.mode.rawValue, category: game.quote.category,
                        period: game.quote.period, quoteDifficulty: game.quote.difficulty),
            grid: game.grid,
            scoreLine: game.scoreLine,
            shareText: game.shareText(streak: stats.currentStreak))
    }

    /// Saves one finished daily game. Returns false when there's no shared folder or the write failed.
    @discardableResult
    static func save(_ payload: Payload) -> Bool {
        guard let url = fileURL else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var file = read() ?? File(latest: nil, history: [])
            file.history.removeAll { $0.puzzleId == payload.puzzleId }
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

    /// Whether today's result is really in the shared folder (what "Saved for Game Shelf ✓" promises).
    static func has(_ day: DayKey) -> Bool { read()?.history.contains { $0.puzzleId == day.description } ?? false }
}
