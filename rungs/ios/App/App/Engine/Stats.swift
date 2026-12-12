import Foundation

/// Lifetime stats for the daily puzzle, the website's rungsStats (updateStats) rules.
struct Stats: Codable, Equatable {
    var gamesPlayed = 0
    var gamesWon = 0
    var currentStreak = 0
    var maxStreak = 0
    var totalAttempts = 0
    var lastPlayedDate: String?
    /// How many games were won in 1, 2, 3 or 4 tries, and lost ("X").
    var dist: [String: Int] = ["1": 0, "2": 0, "3": 0, "4": 0, "X": 0]
    /// Every daily game's result by date, for the Past climbs calendar.
    var history: [String: DayResult] = [:]
    /// The puzzle kinds the player has climbed, for the "All six kinds" achievement.
    var kindsClimbed: [String] = []

    static let rows = ["1", "2", "3", "4", "X"]

    var winPercent: Int { gamesPlayed == 0 ? 0 : Int((Double(gamesWon) / Double(gamesPlayed) * 100).rounded()) }
    var averageTries: Double? { gamesWon == 0 ? nil : Double(totalAttempts) / Double(gamesWon) }

    /// Records a finished daily game once. A second finish on the same day doesn't count, as on the website.
    mutating func record(_ game: Game) {
        let today = game.day.description
        guard game.counts, game.over, lastPlayedDate != today else { return }
        gamesPlayed += 1
        dist[game.won ? "\(game.tries)" : "X", default: 0] += 1
        if game.won {
            gamesWon += 1
            totalAttempts += game.tries
            if let last = lastPlayedDate.flatMap(DayKey.init(string:)), last.days(to: game.day) == 1 {
                currentStreak += 1
            } else {
                currentStreak = 1
            }
            maxStreak = max(maxStreak, currentStreak)
            let k = game.puzzle.kindValue.rawValue
            if !kindsClimbed.contains(k) { kindsClimbed.append(k) }
        } else {
            currentStreak = 0
        }
        lastPlayedDate = today
        history[today] = DayResult(game: game)
    }

    /// The streak as it stands today: one whose last win was before yesterday has already lapsed.
    func liveStreak(today: DayKey = .today) -> Int {
        guard let last = lastPlayedDate.flatMap(DayKey.init(string:)) else { return 0 }
        return last.days(to: today) <= 1 ? currentStreak : 0
    }
}

struct DayResult: Codable, Equatable {
    var won: Bool
    var tries: Int
    var help: Bool
    var puzzleNumber: Int

    init(game: Game) { won = game.won; tries = game.tries; help = game.usedHelp; puzzleNumber = game.puzzleNumber }
}

/// Past puzzles played for practice: never in the streak, the stats or Game Center (the website's rungsPracticeStats).
struct PracticeStats: Codable, Equatable {
    var played = 0
    var won = 0
    var history: [String: DayResult] = [:]

    mutating func record(_ game: Game) {
        let d = game.day.description
        guard game.practice, game.over, history[d] == nil else { return }
        played += 1
        if game.won { won += 1 }
        history[d] = DayResult(game: game)
    }
}
