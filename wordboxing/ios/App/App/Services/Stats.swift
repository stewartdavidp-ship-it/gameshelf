import Foundation

/// How a finished match was played.
enum MatchKind: Codable, Equatable {
    case computer(Bot.Level)
    case passPlay
    case online(rated: Bool)

    var matchType: String { if case .online = self { return "online" }; return "local" }
    var label: String {
        switch self {
        case .computer(let l): return "vs \(l.name)"
        case .passPlay: return "Pass & Play"
        case .online: return "Online"
        }
    }
}

/// One finished match, from this phone's player's side (Pass & Play: from Red's side).
struct MatchResult: Codable, Equatable {
    var kind: MatchKind
    var mode: Mode
    var won: Bool
    var myWins: Int
    var theirWins: Int
    var opponent: String
    var forfeit = false
    /// Rounds this player won by knocking out with only one letter of their word uncovered.
    var oneLetterKO = false
    var code: String?
    var date = Date()

    var flawless: Bool { won && theirWins == 0 }
}

/// The record kept on the phone. The win streak counts matches against the computer and online, in a row; Pass & Play
/// doesn't touch it (both players are on this phone).
struct Stats: Codable, Equatable {
    var played = 0
    var wins = 0
    var losses = 0
    var streak = 0
    var bestStreak = 0
    var flawless = 0
    var passPlay = 0
    var onlineWins = 0
    var advancedWins = 0
    /// Wins against the computer, by level.
    var beat: [String: Int] = [:]
    var recent: [MatchResult] = []

    mutating func record(_ r: MatchResult) {
        played += 1
        recent = Array(([r] + recent).prefix(30))
        if r.kind == .passPlay { passPlay += 1; return }
        if r.won {
            wins += 1; streak += 1; bestStreak = max(bestStreak, streak)
            if r.flawless { flawless += 1 }
            if r.mode == .advanced { advancedWins += 1 }
            if case .online = r.kind { onlineWins += 1 }
            if case .computer(let l) = r.kind { beat[l.rawValue, default: 0] += 1 }
        } else {
            losses += 1; streak = 0
        }
    }
}
