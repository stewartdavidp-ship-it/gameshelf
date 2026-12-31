#if DEBUG
import Foundation

/// Debug-only launch switches for the tap test and screenshots (release builds have none of this):
///   -GSReset           start fresh: no pasted results, default shelf, no reminder asked
///   -GSFixtures        (simulator only) write made-up results for the four game apps, in each one's real file format
///   -GSDay yyyy-MM-dd  pretend today is that day
///   -GSNoGameCenter, -GSNoOpen, -GSOffline
///   -GSNameCard <name> show the one-time Game Center name card with a made-up name
///   -GSNarrow <points> draw the app that wide (DebugNarrow in GameShelfApp.swift); -GSKeyProbe says what keys arrived
///   -GSShots           (with -GSFixtures) App Store screenshots: only Game Shelf's own games on the shelf, Rungs played today
enum DebugSetup {
    static func apply() {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-GSReset") {
            PastedStore.save([])
            ShelfSettings.reset()
            for key in UserDefaults.standard.dictionaryRepresentation().keys { UserDefaults.standard.removeObject(forKey: key) }
            if let hub = SharedFolder.hub { try? FileManager.default.removeItem(at: hub) }
        }
        #if targetEnvironment(simulator)
        if args.contains("-GSFixtures") { writeFixtures(today: .today, rungsToday: args.contains("-GSShots")) }
        if args.contains("-GSShots") { ShelfSettings.shelf = Original.all.map(\.id) }
        #endif
    }

    /// Made-up results for the last few weeks: every game most days, a gap 9 days ago, nothing yet today for Rungs.
    static func writeFixtures(today: DayKey, rungsToday: Bool = false) {
        guard let folder = SharedFolder.results else { return }
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let days = (0..<24).map { today.adding(days: -$0) }.filter { $0 != today.adding(days: -9) }
        func write(_ game: String, _ payloads: [[String: Any]]) {
            let file: [String: Any] = ["latest": payloads.first as Any, "history": payloads]
            if let data = try? JSONSerialization.data(withJSONObject: file, options: [.prettyPrinted, .sortedKeys]) {
                try? data.write(to: folder.appendingPathComponent("\(game).json"))
            }
        }
        write("slate", days.enumerated().map { i, d in
            let score = [2, 0, 5, 3, 1, 8, 2][i % 7], won = i % 11 != 4
            return base("slate", "Slate", "🪨", d, number: 142 - i) + [
                "result": ["won": won, "score": score, "hintsUsed": 0, "gaveUp": false, "perfect": won && score == 0],
                "streak": ["current": 12, "max": 20],
                "meta": ["mode": "easy", "consonantCount": score, "wordsCompleted": won ? 8 : 6, "rating": won ? "🟢" : "💀"],
                "grid": "⬛🟩🟩⬛🟩\n🟩🟩🟩🟩🟩", "scoreLine": won ? "\(score) consonants" : "6 of 8",
                "shareText": "Slate #\(142 - i) 🪨 \(score)"]
        })
        write("parity", days.flatMap { d -> [[String: Any]] in
            ["easy", "hard"].map { level in
                base("parity", "Parity", "🔢", d, number: nil) + [
                    "result": ["won": true, "score": level == "easy" ? 7 : 9, "attempts": level == "easy" ? 7 : 9, "hintsUsed": 0, "gaveUp": false, "perfect": true],
                    "streak": 12,
                    "meta": ["difficulty": level == "easy" ? 7 : 9, "mode": "\(level) daily"],
                    "shareText": "Parity \(d) \(level)"]
            }
        })
        write("rungs", (rungsToday ? Array(days) : Array(days.dropFirst())).enumerated().map { i, d in
            base("rungs", "Rungs", "🪜", d, number: 300 - i) + [
                "puzzleId": d.adding(days: 1).description,   // the UTC date, as Rungs writes it in the evening
                "gameUrl": "rungs.game",
                "result": ["won": i % 6 != 2, "attempts": 3 + i % 3, "maxAttempts": 6, "hintsUsed": 0, "gaveUp": false, "perfect": false],
                "streak": ["current": 0, "max": 9],
                "meta": ["difficulty": "medium", "ladderHint": false, "hint": false, "stackName": "Kitchen"],
                "grid": "🟩🟩🟨⬜", "scoreLine": "Climbed in \(3 + i % 3)", "shareText": "Rungs #\(300 - i)"]
        })
        write("quotle", days.enumerated().map { i, d in
            let tries = [2, 3, 3, 1, 4, 2, 5][i % 7], won = i % 9 != 7
            return base("quotle", "Quotle", "💬", d, number: 318 - i) + [
                "result": ["won": won, "score": tries, "attempts": tries, "maxAttempts": 6, "hintsUsed": 0, "gaveUp": !won, "perfect": won && tries == 1],
                "streak": ["current": 7, "max": 19],
                "meta": ["difficulty": 2, "mode": "daily", "category": "Wit", "period": "1900s", "quoteDifficulty": 2],
                "grid": String(repeating: "🟥", count: tries - 1) + (won ? "🟩" : "🟥"), "scoreLine": won ? "\(tries)/6" : "X/6",
                "shareText": "Quotle #\(318 - i) \(won ? "\(tries)" : "X")/6"]
        })
    }

    private static func base(_ id: String, _ name: String, _ icon: String, _ d: DayKey, number: Int?) -> [String: Any] {
        var p: [String: Any] = ["gameId": id, "gameName": name, "gameIcon": icon, "gameUrl": "https://gameshelf.co/\(id)/",
                                "gameVersion": "1.0.0", "source": "ios-app", "timestamp": "\(d)T20:15:00Z",
                                "date": d.description, "puzzleId": d.description]
        if let number { p["puzzleNumber"] = number }
        return p
    }
}

private func + (a: [String: Any], b: [String: Any]) -> [String: Any] { a.merging(b) { $1 } }
#endif
