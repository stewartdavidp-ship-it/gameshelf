import Foundation

/// Results for Game Shelf, in the App Group that every runMast game app shares. The Game Shelf app reads them by itself.
/// The format is the website's Game Shelf payload (wordboxing/index.html: reportToGameShelf calls reportComplete, which
/// _buildPayload shapes), plus `source`, so one reader handles the website and the apps alike.
///
/// The file: <group container>/GameShelf/results/wordboxing.json = { "latest": payload, "history": [payload, …] } (newest first).
enum ShelfStore {
    static let group = "group.com.runmast.gameshelf"
    static let gameId = "wordboxing"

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
        /// The website sends the win streak as an object.
        struct Streak: Codable, Equatable { var current: Int; var max: Int }
        struct Meta: Codable, Equatable {
            var difficulty: String?
            var mode: String
            var category: String?
            var opponent: String
            var matchType: String
            var isRated: Bool
        }
        var gameId = ShelfStore.gameId
        var gameName = "Word Boxing"
        var gameIcon = "🥊"
        var gameUrl = "gameshelf.co/wordboxing"
        var gameVersion: String
        var source = "ios-app"
        var timestamp: String
        var date: String
        var puzzleId: String
        var puzzleNumber: Int?
        var result: Result
        var streak: Streak?
        var meta: Meta
        var grid: String?
        var scoreLine: String?
        var shareText: String
    }

    struct File: Codable { var latest: Payload?; var history: [Payload] }

    static var container: URL? {
        if let c = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { return c }
        #if DEBUG
        // App Store screenshots run an unsigned simulator build, which has no App Group. Save to the app's own folder
        // instead, so the finish screen shows what a signed build shows (debug builds only).
        if ProcessInfo.processInfo.arguments.contains("-WordBoxingStoreShots") {
            return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        }
        #endif
        return nil
    }
    static var fileURL: URL? { container?.appendingPathComponent("GameShelf/results/\(gameId).json") }

    /// The website's grid: a green square per round won, red per round lost, white for a round not needed.
    static func grid(_ mine: Int, _ theirs: Int) -> String {
        String(repeating: "🟩", count: mine) + String(repeating: "🟥", count: theirs) + String(repeating: "⬜", count: max(0, 3 - mine - theirs))
    }

    static func shareText(_ r: MatchResult, streak: Int) -> String {
        let grid = grid(r.myWins, r.theirWins)
        let line: String
        if r.kind == .passPlay {
            line = "\(r.won ? "Red" : "Blue") wins \(max(r.myWins, r.theirWins))-\(min(r.myWins, r.theirWins))"
        } else {
            line = r.won ? "Victory \(r.myWins)-\(r.theirWins)" : "Defeat \(r.myWins)-\(r.theirWins)"
        }
        var modeLine = r.mode == .advanced ? "🎯 Advanced" : "👶 Beginner"
        modeLine += " · \(r.kind.label)"
        if streak > 1 { modeLine += " · 🔥\(streak)" }
        return "🥊 Word Boxing \(r.won ? "🏆" : "😤")\n\(grid)\n\(line)\n\(modeLine)\nTry it: https://gameshelf.co/wordboxing/"
    }

    static func payload(for r: MatchResult, stats: Stats, version: String, now: Date = Date()) -> Payload {
        let day = DateFormatter()
        day.calendar = Calendar(identifier: .gregorian)
        day.locale = Locale(identifier: "en_US_POSIX")
        day.dateFormat = "yyyy-MM-dd"
        let level: String? = { if case .computer(let l) = r.kind { return l.rawValue }; return nil }()
        let rated: Bool = { if case .online(let x) = r.kind { return x }; return false }()
        return Payload(
            gameVersion: version,
            timestamp: ISO8601DateFormatter().string(from: now),
            date: day.string(from: now),
            puzzleId: r.code ?? String(Int(now.timeIntervalSince1970 * 1000)),
            result: .init(won: r.won, score: r.myWins, attempts: nil, maxAttempts: nil, hintsUsed: 0, gaveUp: r.forfeit,
                          perfect: r.flawless),
            streak: .init(current: stats.streak, max: stats.bestStreak),
            meta: .init(difficulty: level, mode: r.mode.rawValue, category: nil, opponent: r.opponent,
                        matchType: r.kind.matchType, isRated: rated),
            grid: grid(r.myWins, r.theirWins),
            scoreLine: r.kind == .passPlay ? "Red \(r.myWins)-\(r.theirWins) Blue" : (r.won ? "Victory" : "Defeat") + " \(r.myWins)-\(r.theirWins)",
            shareText: shareText(r, streak: stats.streak))
    }

    /// Saves one finished match. Returns false when there's no shared folder or the write failed.
    @discardableResult
    static func save(_ payload: Payload) -> Bool {
        guard let url = fileURL else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var file = read() ?? File(latest: nil, history: [])
            file.history.removeAll { $0.puzzleId == payload.puzzleId && $0.timestamp == payload.timestamp }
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

    /// Whether this match is really in the shared folder (what "Saved ✓" promises).
    static func has(_ payload: Payload) -> Bool {
        read()?.history.contains { $0.puzzleId == payload.puzzleId && $0.timestamp == payload.timestamp } ?? false
    }
}
