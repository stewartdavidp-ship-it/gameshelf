import Foundation
import JavaScriptCore

/// Reads pasted share text ("Wordle 1,234 3/6 …") with the website's own parsers: Resources/parsers.js is the PARSERS
/// array copied out of app/index.html by tools/gen-data.mjs, run here by JavaScriptCore. So a result reads the same on
/// the phone as on gameshelf.co, for all 40-odd games, and a parser fixed on the website is fixed here by copying it.
@MainActor
final class Parser {
    static let shared = Parser()
    private let context: JSContext?

    private init() {
        guard let url = Bundle.main.url(forResource: "parsers", withExtension: "js"),
              let source = try? String(contentsOf: url, encoding: .utf8),
              let ctx = JSContext() else { context = nil; return }
        ctx.evaluateScript(source)
        context = ctx.objectForKeyedSubscript("gameShelfParse")?.isUndefined == false ? ctx : nil
    }

    var ready: Bool { context != nil }

    /// Every result found in the text, dated `day`. Empty when nothing matched.
    func parse(_ text: String, day: DayKey = .today, now: Date = Date()) -> [ShelfResult] {
        guard let fn = context?.objectForKeyedSubscript("gameShelfParse"),
              let json = fn.call(withArguments: [text])?.toString(),
              let data = json.data(using: .utf8),
              let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { return [] }
        return list.compactMap { Self.result($0, text: text, day: day, now: now) }
    }

    /// One parser result ({gameId, puzzleNumber, score, won, grid, meta}) as a ShelfResult.
    static func result(_ r: [String: Any], text: String, day: DayKey, now: Date) -> ShelfResult? {
        guard let id = ResultsReader.string(r["gameId"]), !id.isEmpty else { return nil }
        let meta = r["meta"] as? [String: Any] ?? [:]
        let score = ResultsReader.string(r["score"])
        // "3/6" style scores give tries, so the per-game chart can count them.
        var attempts: Int?, maxAttempts: Int?
        if let s = score, let m = s.range(of: #"^([1-9X])/(\d+)$"#, options: .regularExpression) {
            let parts = s[m].split(separator: "/")
            attempts = Int(parts[0]); maxAttempts = Int(parts[1])
        }
        let won = ResultsReader.bool(r["won"]) ?? true
        return ShelfResult(
            gameId: id, gameName: nil, gameIcon: nil, day: day, puzzleId: nil,
            puzzleNumber: ResultsReader.int(r["puzzleNumber"]),
            won: won, score: nil, attempts: won ? attempts : nil, maxAttempts: maxAttempts, hintsUsed: ResultsReader.int(meta["hints"]),
            gaveUp: false, perfect: ResultsReader.bool(meta["perfect"]) ?? false, mode: nil, difficulty: nil,
            grid: (r["grid"] as? String).flatMap { $0.isEmpty ? nil : $0 },
            scoreLine: score, shareText: text.trimmingCharacters(in: .whitespacesAndNewlines),
            source: "paste", timestamp: ISO8601DateFormatter().string(from: now), reportedStreak: nil)
    }
}
