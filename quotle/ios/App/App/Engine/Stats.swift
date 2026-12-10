import Foundation

/// Lifetime stats for the daily quote, the website's quotleStats rules (endGame), plus each day's result for the calendar.
struct Stats: Codable, Equatable {
    var gamesPlayed = 0
    var gamesWon = 0
    var currentStreak = 0
    var maxStreak = 0
    /// Wins by tries used, "1" to "4" (the website's guessDistribution).
    var guessDistribution: [String: Int] = ["1": 0, "2": 0, "3": 0, "4": 0]
    var lastPlayedDate: String?
    var hardModeWins = 0
    var categoryWins: [String: Int] = [:]
    var periodWins: [String: Int] = [:]
    var mixupsSpotted = 0
    var history: [String: DayResult] = [:]

    var winPercent: Int { gamesPlayed == 0 ? 0 : Int((Double(gamesWon) / Double(gamesPlayed) * 100).rounded()) }
    var firstTryWins: Int { guessDistribution["1"] ?? 0 }

    /// Records a finished daily game once; a second finish on the same day doesn't count, as on the website.
    mutating func record(_ game: Game) {
        let today = game.day.description
        guard !game.practice, lastPlayedDate != today else { return }
        gamesPlayed += 1
        if game.won {
            gamesWon += 1
            guessDistribution["\(game.attempts)", default: 0] += 1
            if let last = lastPlayedDate.flatMap(DayKey.init(string:)), last.days(to: game.day) == 1 {
                currentStreak += 1
            } else {
                currentStreak = 1
            }
            maxStreak = max(maxStreak, currentStreak)
            if game.mode == .hard { hardModeWins += 1 }
            categoryWins[game.quote.category, default: 0] += 1
            periodWins[game.quote.period, default: 0] += 1
        } else {
            currentStreak = 0
        }
        if !game.mixupsSpotted.isEmpty { mixupsSpotted += 1 }
        lastPlayedDate = today
        history[today] = DayResult(game: game)
    }

    /// The streak as it stands today: one whose last game was before yesterday has already lapsed.
    func liveStreak(today: DayKey = .today) -> Int {
        guard let last = lastPlayedDate.flatMap(DayKey.init(string:)) else { return 0 }
        return last.days(to: today) <= 1 ? currentStreak : 0
    }
}

struct DayResult: Codable, Equatable {
    var won: Bool
    var attempts: Int
    var gaveUp: Bool
    var mode: Mode
    var quoteNumber: Int
    var author: String

    init(game: Game) {
        won = game.won; attempts = game.attempts; gaveUp = game.gaveUp; mode = game.mode
        quoteNumber = game.quote.number; author = game.quote.author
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

/// Quills, the website's tokens: start with 3, earn them by winning the daily game, spend them on clues.
enum Quills {
    static let starting = 3

    /// The website's reward: 3 for a first-try win, 2 for a second, 1 after that, and 1 more on a 7-day streak.
    static func reward(for game: Game, streak: Int) -> Int {
        guard game.won, !game.practice else { return 0 }
        let base = game.attempts == 1 ? 3 : game.attempts <= 2 ? 2 : 1
        return base + (streak >= 7 ? 1 : 0)
    }
}
