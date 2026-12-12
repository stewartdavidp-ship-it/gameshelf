import Foundation

/// Results for Game Shelf, in the App Group that every runMast game app shares. The Game Shelf app reads them by itself,
/// so nobody copies and pastes. The format is the website's Game Shelf payload (parity/index.html: finish() calls
/// reportComplete, which _buildPayload shapes), plus `source`, so one reader handles the website and the apps alike.
///
/// The file: <group container>/GameShelf/results/parity.json = { "latest": payload, "history": [payload, …] } (newest first).
enum ShelfStore {
    static let group = "group.com.runmast.gameshelf"
    static let gameId = "parity"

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
        struct Meta: Codable, Equatable {
            var difficulty: Int?
            var mode: String
            var category: String?
        }
        var gameId = ShelfStore.gameId
        var gameName = "Parity"
        var gameIcon = "🔢"
        var gameUrl = "gameshelf.co/parity"
        var gameVersion: String
        var source = "ios-app"
        var timestamp: String
        var date: String
        var puzzleId: String
        var puzzleNumber: Int?
        var result: Result
        /// The website sends the streak as a plain number.
        var streak: Int?
        var meta: Meta
        var grid: String?
        var scoreLine: String?
        var shareText: String
    }

    struct File: Codable { var latest: Payload?; var history: [Payload] }

    /// Where the shared folder is. Nil when the app wasn't signed with the App Group: then nothing is shared.
    static var container: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) }

    static var fileURL: URL? { container?.appendingPathComponent("GameShelf/results/\(gameId).json") }

    /// The payload for a solved daily board, as the website's reportComplete would build it.
    static func payload(for game: Game, streak: Int, version: String, now: Date = Date()) -> Payload? {
        guard let day = game.kind.day, game.won else { return nil }
        return Payload(
            gameVersion: version,
            timestamp: ISO8601DateFormatter().string(from: now),
            date: day.description,
            puzzleId: day.description,
            puzzleNumber: game.puzzleNumber,
            result: .init(won: true, score: game.moves, attempts: game.moves, maxAttempts: nil, hintsUsed: game.hintsUsed,
                          gaveUp: false, perfect: game.perfect),
            streak: streak > 0 ? streak : nil,
            meta: .init(difficulty: game.par, mode: "\(game.rules.rawValue) daily", category: nil),
            grid: nil, scoreLine: nil,
            shareText: game.shareText)
    }

    /// Saves one finished daily board. Returns false when there's no shared folder or the write failed.
    @discardableResult
    static func save(_ payload: Payload) -> Bool {
        guard let url = fileURL else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var file = read() ?? File(latest: nil, history: [])
            file.history.removeAll { $0.puzzleId == payload.puzzleId && $0.meta.mode == payload.meta.mode }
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

    /// Whether this day's result for these rules is really in the shared folder (what "Saved ✓" promises).
    static func has(_ day: DayKey, _ rules: Rules) -> Bool {
        read()?.history.contains { $0.puzzleId == day.description && $0.meta.mode == "\(rules.rawValue) daily" } ?? false
    }
}
