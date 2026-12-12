import Foundation

/// A day, as the games write it: "yyyy-MM-dd" in the phone's own time zone.
struct DayKey: Hashable, Comparable, Codable, CustomStringConvertible {
    let year: Int, month: Int, day: Int

    init(year: Int, month: Int, day: Int) { self.year = year; self.month = month; self.day = day }

    init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 2000, month: c.month ?? 1, day: c.day ?? 1)
    }

    init?(_ text: String) {
        let parts = text.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let d = DayKey(text) else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a day: \(text)")) }
        self = d
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    var date: Date { Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date() }

    func adding(days: Int) -> DayKey {
        DayKey(Calendar.current.date(byAdding: .day, value: days, to: date) ?? date)
    }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }

    /// Today, unless a debug build was started with -GSDay yyyy-MM-dd (the tap test's fixed day).
    static var today: DayKey {
        #if DEBUG
        if let i = ProcessInfo.processInfo.arguments.firstIndex(of: "-GSDay"),
           i + 1 < ProcessInfo.processInfo.arguments.count,
           let d = DayKey(ProcessInfo.processInfo.arguments[i + 1]) { return d }
        #endif
        return DayKey(Date())
    }
}

/// One finished game on one day. From a game app's results file (source "ios-app"), or pasted into Game Shelf
/// (source "paste"). The games' files are the website's Game Shelf payload: see slate/ios/App/App/Services/ShelfStore.swift
/// and its siblings in parity/, rungs/ and quotle/.
struct ShelfResult: Codable, Hashable, Identifiable {
    var gameId: String
    var gameName: String?
    var gameIcon: String?
    var day: DayKey
    var puzzleId: String?
    var puzzleNumber: Int?
    var won: Bool
    var score: Int?
    var attempts: Int?
    var maxAttempts: Int?
    var hintsUsed: Int?
    var gaveUp: Bool
    var perfect: Bool
    /// Parity writes one result per level a day ("easy daily", "hard daily"); the others write one.
    var mode: String?
    var difficulty: String?
    var grid: String?
    /// A short line for the result ("3/6", "2 consonants"). The games' `scoreLine`, or the website parser's `score`.
    var scoreLine: String?
    var shareText: String?
    var source: String
    var timestamp: String?
    /// The streak the game itself reported, if any. Game Shelf works out its own from the history.
    var reportedStreak: Int?

    var id: String { "\(gameId)|\(day)|\(mode ?? "")" }

    /// The line shown under the game's name.
    var summary: String {
        if let s = scoreLine, !s.isEmpty, s.count <= 40, !s.contains("\n") { return s }
        if gaveUp { return "Gave up" }
        if let a = attempts, let m = maxAttempts { return won ? "\(a)/\(m)" : "X/\(m)" }
        if let s = score { return "Score \(s)" }
        return won ? "Solved" : "Not solved"
    }
}

/// Reads the results files every runMast game app writes into the shared App Group:
/// <group>/GameShelf/results/<game>.json = { "latest": payload, "history": [payload, …] }.
/// The four games differ in small ways (streak as a number or {current, max}, difficulty as text or a number, missing
/// grid or puzzle number), so this reads plain JSON and takes what's there rather than one strict shape.
enum ResultsReader {
    static func results(in folder: URL) -> [ShelfResult] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        var out: [String: ShelfResult] = [:]
        for file in files where file.pathExtension == "json" {
            for r in results(fileAt: file) where out[r.id] == nil { out[r.id] = r }
        }
        return out.values.sorted { ($0.day, $0.gameId) > ($1.day, $1.gameId) }
    }

    static func results(fileAt url: URL) -> [ShelfResult] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return results(fileData: data, fallbackGameId: url.deletingPathExtension().lastPathComponent)
    }

    /// Every result in one file, newest first, one per game, day and mode.
    static func results(fileData data: Data, fallbackGameId: String) -> [ShelfResult] {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        var payloads = (root["history"] as? [[String: Any]]) ?? []
        if let latest = root["latest"] as? [String: Any] { payloads.insert(latest, at: 0) }
        var seen = Set<String>(), out: [ShelfResult] = []
        for p in payloads {
            guard let r = result(payload: p, fallbackGameId: fallbackGameId), !seen.contains(r.id) else { continue }
            seen.insert(r.id)
            out.append(r)
        }
        return out
    }

    /// One payload. Nil if it has no usable day.
    static func result(payload p: [String: Any], fallbackGameId: String) -> ShelfResult? {
        let res = p["result"] as? [String: Any] ?? [:]
        let meta = p["meta"] as? [String: Any] ?? [:]
        // `date` is the local day in every game. Rungs' puzzleId is the UTC date (tomorrow, some evenings), so the day
        // comes from `date` first.
        guard let day = (string(p["date"]).flatMap(DayKey.init)) ?? (string(p["puzzleId"]).flatMap(DayKey.init)) else { return nil }
        var streak: Int?
        if let s = p["streak"] as? [String: Any] { streak = int(s["current"]) } else { streak = int(p["streak"]) }
        return ShelfResult(
            gameId: string(p["gameId"]) ?? fallbackGameId,
            gameName: string(p["gameName"]),
            gameIcon: string(p["gameIcon"]),
            day: day,
            puzzleId: string(p["puzzleId"]),
            puzzleNumber: int(p["puzzleNumber"]),
            won: bool(res["won"]) ?? true,
            score: int(res["score"]),
            attempts: int(res["attempts"]),
            maxAttempts: int(res["maxAttempts"]),
            hintsUsed: int(res["hintsUsed"]),
            gaveUp: bool(res["gaveUp"]) ?? false,
            perfect: bool(res["perfect"]) ?? false,
            mode: string(meta["mode"]),
            difficulty: string(meta["difficulty"]),
            grid: nonEmpty(string(p["grid"])),
            scoreLine: nonEmpty(string(p["scoreLine"])),
            shareText: nonEmpty(string(p["shareText"])),
            source: string(p["source"]) ?? "web",
            timestamp: string(p["timestamp"]),
            reportedStreak: streak)
    }

    static func string(_ v: Any?) -> String? {
        switch v {
        case let s as String: return s
        case let n as NSNumber: return n.stringValue
        default: return nil
        }
    }

    static func int(_ v: Any?) -> Int? {
        switch v {
        case let n as NSNumber: return CFGetTypeID(n) == CFBooleanGetTypeID() ? nil : n.intValue
        case let s as String: return Int(s)
        default: return nil
        }
    }

    static func bool(_ v: Any?) -> Bool? {
        switch v {
        case let n as NSNumber: return n.boolValue
        case let s as String: return s == "true" ? true : s == "false" ? false : nil
        default: return nil
        }
    }

    private static func nonEmpty(_ s: String?) -> String? { (s?.isEmpty ?? true) ? nil : s }
}
