import Foundation

/// Lifetime stats for the daily puzzle, the website's slateStats (updateStats) rules.
struct Stats: Codable, Equatable {
    var gamesPlayed = 0
    var gamesWon = 0
    var currentStreak = 0
    var maxStreak = 0
    var totalScore = 0
    var bestScore: Int?
    var lastPlayedDate: String?
    var ratingDistribution: [String: Int] = Dictionary(uniqueKeysWithValues: Rating.keys.map { ($0, 0) })
    /// Every daily game's result by date, for the calendar and the widget.
    var history: [String: DayResult] = [:]

    var winPercent: Int { gamesPlayed == 0 ? 0 : Int((Double(gamesWon) / Double(gamesPlayed) * 100).rounded()) }
    var averageScore: Double? { gamesWon == 0 ? nil : Double(totalScore) / Double(gamesWon) }

    /// Records today's finished daily game once. Replays the same day don't count, as on the website.
    mutating func record(_ game: Game) {
        let today = game.day.description
        guard !game.practice, lastPlayedDate != today else { return }
        gamesPlayed += 1
        if game.won {
            gamesWon += 1
            totalScore += game.score
            if bestScore == nil || game.score < bestScore! { bestScore = game.score }
            ratingDistribution[Rating.of(score: game.score, mode: game.mode).key, default: 0] += 1
            if let last = lastPlayedDate.flatMap(DayKey.init(string:)), last.days(to: game.day) == 1 {
                currentStreak += 1
            } else {
                currentStreak = 1
            }
            maxStreak = max(maxStreak, currentStreak)
        } else {
            currentStreak = 0
        }
        lastPlayedDate = today
        history[today] = DayResult(game: game)
    }

    /// The streak as it stands today: a streak whose last win was before yesterday has already lapsed.
    func liveStreak(today: DayKey = .today) -> Int {
        guard let last = lastPlayedDate.flatMap(DayKey.init(string:)) else { return 0 }
        return last.days(to: today) <= 1 ? currentStreak : 0
    }
}

struct DayResult: Codable, Equatable {
    var won: Bool
    var score: Int
    var wordsCompleted: Int
    var mode: Mode
    var revealCount: Int
    var penaltyCount: Int

    init(game: Game) {
        won = game.won; score = game.score; wordsCompleted = game.wordsCompleted; mode = game.mode
        revealCount = game.revealCount; penaltyCount = game.penaltyCount
    }
}

struct PracticeStats: Codable, Equatable {
    var played = 0
    var won = 0
    var history: [String: DayResult] = [:]

    mutating func record(_ game: Game) {
        let d = game.day.description
        guard game.practice, history[d] == nil else { return }
        played += 1
        if game.won { won += 1 }
        history[d] = DayResult(game: game)
    }
}
