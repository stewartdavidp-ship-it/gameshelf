import Foundation
import SwiftUI

/// The shared App Group that every runMast game app writes its results into.
enum SharedFolder {
    static let group = "group.com.runmast.gameshelf"

    /// The group's folder. A debug build that wasn't signed with the group (the simulator tap test) uses a folder of its own.
    static var root: URL? {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) { return url }
        #if DEBUG
        return FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?.appendingPathComponent("GroupFallback")
        #else
        return nil
        #endif
    }

    /// Where the games write: GameShelf/results/<game>.json.
    static var results: URL? { root?.appendingPathComponent("GameShelf/results", isDirectory: true) }
    /// Game Shelf's own files: results pasted in, kept beside the games' so the widget sees them too.
    static var hub: URL? { root?.appendingPathComponent("GameShelf/hub", isDirectory: true) }
    static var pastedFile: URL? { hub?.appendingPathComponent("pasted.json") }

    /// Settings both the app and the widget read (the shelf, the goal).
    static var defaults: UserDefaults { UserDefaults(suiteName: group) ?? .standard }
}

/// The five Game Shelf Originals. Each has its own iPhone app; four of them write results the hub reads by themselves.
struct Original: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    let web: URL
    /// The game app's link scheme (gameshelf-<id>://), declared by each game's app. Opened when the app is installed.
    var scheme: URL { URL(string: "gameshelf-\(id)://today")! }
    /// The game's app writes its results into the App Group, so they arrive here with no taps. Word Boxing's doesn't yet.
    let hasApp: Bool
    /// The game's App Store page, opened when its app isn't installed. nil: no listing yet, so its website opens instead.
    let appStore: URL?

    static let all: [Original] = [
        Original(id: "slate", name: "Slate", icon: "🪨", color: Color(red: 0.24, green: 0.30, blue: 0.36), web: URL(string: "https://gameshelf.co/slate/")!, hasApp: true, appStore: URL(string: "https://apps.apple.com/app/id6845263993")),
        Original(id: "parity", name: "Parity", icon: "🔢", color: Color(red: 0.15, green: 0.22, blue: 0.45), web: URL(string: "https://gameshelf.co/parity/")!, hasApp: true, appStore: URL(string: "https://apps.apple.com/app/id6845325909")),
        Original(id: "rungs", name: "Rungs", icon: "🪜", color: Color(red: 0.50, green: 0.31, blue: 0.12), web: URL(string: "https://gameshelf.co/rungs/")!, hasApp: true, appStore: URL(string: "https://apps.apple.com/app/id6845321189")),
        Original(id: "quotle", name: "Quotle", icon: "💬", color: Color(red: 0.36, green: 0.20, blue: 0.43), web: URL(string: "https://gameshelf.co/quotle/")!, hasApp: true, appStore: URL(string: "https://apps.apple.com/app/id6845327835")),
        Original(id: "wordboxing", name: "Word Boxing", icon: "🥊", color: Color(red: 0.48, green: 0.13, blue: 0.17), web: URL(string: "https://gameshelf.co/wordboxing/")!, hasApp: false, appStore: URL(string: "https://apps.apple.com/app/id6845359416")),
    ]

    static func find(_ id: String) -> Original? { all.first { $0.id == id } }
    static var appGames: [Original] { all.filter(\.hasApp) }
}

/// What the shelf looks like for one game: enough to draw it anywhere, the widget included.
struct ShelfGame: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let color: Color
    let url: URL?

    /// A color for a game that isn't one of ours, steady across launches.
    static func color(for id: String) -> Color {
        let palette: [Color] = [
            Color(red: 0.18, green: 0.35, blue: 0.19), Color(red: 0.35, green: 0.29, blue: 0.10), Color(red: 0.12, green: 0.30, blue: 0.38),
            Color(red: 0.38, green: 0.16, blue: 0.30), Color(red: 0.25, green: 0.25, blue: 0.40), Color(red: 0.40, green: 0.22, blue: 0.14),
        ]
        let sum = id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
        return palette[sum % palette.count]
    }
}

/// The player's choices, in the App Group so the widget sees the same shelf.
enum ShelfSettings {
    static let defaultShelf = ["slate", "parity", "rungs", "quotle", "wordboxing", "wordle", "connections", "strands"]

    static var shelf: [String] {
        get { SharedFolder.defaults.stringArray(forKey: "shelf") ?? defaultShelf }
        set { SharedFolder.defaults.set(newValue, forKey: "shelf") }
    }

    /// How many games a day counts as a full day. 0 means the whole shelf.
    static var goal: Int {
        get { SharedFolder.defaults.integer(forKey: "goal") }
        set { SharedFolder.defaults.set(newValue, forKey: "goal") }
    }

    static func goalCount(shelfSize: Int) -> Int { goal > 0 ? goal : max(1, shelfSize) }

    static func reset() {
        for key in ["shelf", "goal"] { SharedFolder.defaults.removeObject(forKey: key) }
    }
}

/// Results pasted into Game Shelf (Wordle and the other games without an app of ours).
enum PastedStore {
    static func load() -> [ShelfResult] {
        guard let url = SharedFolder.pastedFile, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([ShelfResult].self, from: data)) ?? []
    }

    @discardableResult
    static func save(_ list: [ShelfResult]) -> Bool {
        guard let url = SharedFolder.pastedFile else { return false }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(list).write(to: url, options: .atomic)
            return true
        } catch { return false }
    }

    /// Adds results, replacing any earlier paste of the same game on the same day. Returns how many were new.
    @discardableResult
    static func add(_ new: [ShelfResult]) -> Int {
        var list = load()
        var added = 0
        for r in new {
            if !list.contains(where: { $0.id == r.id }) { added += 1 }
            list.removeAll { $0.id == r.id }
            list.insert(r, at: 0)
        }
        save(Array(list.prefix(2000)))
        return added
    }

    static func remove(_ r: ShelfResult) {
        save(load().filter { $0.id != r.id })
    }
}

/// Everything known, from the games' files and from pasting, with the numbers worked out from it.
struct ShelfHistory {
    let results: [ShelfResult]
    let byDay: [DayKey: [ShelfResult]]

    init(results: [ShelfResult]) {
        // A game's own file wins over a paste of the same game, day and mode.
        var seen = Set<String>(), keep: [ShelfResult] = []
        for r in results.sorted(by: { ($0.source == "paste" ? 1 : 0) < ($1.source == "paste" ? 1 : 0) }) where !seen.contains(r.id) {
            seen.insert(r.id); keep.append(r)
        }
        self.results = keep.sorted { ($0.day, $0.gameId) > ($1.day, $1.gameId) }
        self.byDay = Dictionary(grouping: self.results, by: \.day)
    }

    /// Reads the games' files and the pasted results.
    static func load() -> ShelfHistory {
        var all = SharedFolder.results.map(ResultsReader.results(in:)) ?? []
        all += PastedStore.load()
        return ShelfHistory(results: all)
    }

    func results(on day: DayKey) -> [ShelfResult] { byDay[day] ?? [] }
    func results(for game: String) -> [ShelfResult] { results.filter { $0.gameId == game } }
    func played(_ game: String, on day: DayKey) -> Bool { results(on: day).contains { $0.gameId == game } }
    func gamesPlayed(on day: DayKey) -> Set<String> { Set(results(on: day).map(\.gameId)) }

    /// Days in a row with anything played, ending today (or yesterday, while today is still open).
    func shelfStreak(today: DayKey) -> Int { Streaks.current(days: Set(byDay.keys), today: today) }
    func bestShelfStreak(today: DayKey) -> Int { Streaks.best(days: Set(byDay.keys)) }

    func stats(for game: String, today: DayKey) -> GameStats { GameStats(results: results(for: game), today: today) }
}

enum Streaks {
    /// The website's rule: playing counts (a loss too); a streak ends after a day with nothing.
    static func current(days: Set<DayKey>, today: DayKey) -> Int {
        var day = days.contains(today) ? today : today.adding(days: -1)
        var n = 0
        while days.contains(day) { n += 1; day = day.adding(days: -1) }
        return n
    }

    static func best(days: Set<DayKey>) -> Int {
        var best = 0, run = 0
        var previous: DayKey?
        for d in days.sorted() {
            run = (previous.map { $0.adding(days: 1) == d } ?? false) ? run + 1 : 1
            best = max(best, run)
            previous = d
        }
        return best
    }
}

/// One game's record.
struct GameStats {
    let played: Int          // days played
    let won: Int             // days with a win
    let current: Int
    let best: Int
    /// Tries to solve, for games that count them (1…max, then the misses).
    let tries: [Int: Int]
    let misses: Int
    let maxTries: Int?

    var winPercent: Int { played == 0 ? 0 : Int((Double(won) / Double(played) * 100).rounded()) }

    init(results: [ShelfResult], today: DayKey) {
        let days = Dictionary(grouping: results, by: \.day)
        played = days.count
        won = days.values.filter { $0.contains(where: \.won) }.count
        current = Streaks.current(days: Set(days.keys), today: today)
        best = Streaks.best(days: Set(days.keys))
        let counted = results.filter { $0.attempts != nil && $0.maxAttempts != nil }
        maxTries = counted.compactMap(\.maxAttempts).max()
        var t: [Int: Int] = [:]
        var m = 0
        for r in counted {
            if r.won, let a = r.attempts { t[a, default: 0] += 1 } else { m += 1 }
        }
        tries = t
        misses = m
    }
}
