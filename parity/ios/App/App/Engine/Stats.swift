import Foundation

/// Lifetime record and level progress: the website's save.stats and its level counters, with one fix. The website's
/// streak adds one for every daily solved on a new day and never resets; here it counts days in a row.
struct Stats: Codable, Equatable {
    var played = 0
    var solved = 0
    var perfect = 0
    var streak = 0
    var maxStreak = 0
    /// The last day a daily board was solved.
    var lastDaily: String?
    /// Finished boards by how far over par: par, 1-2, 3-5, 6+, shown.
    var dist: [String: Int] = [:]
    /// Daily results, keyed "date|easy" or "date|hard".
    var history: [String: DayResult] = [:]

    // Level progress (the website's starterStep, starterSolves, easySolves and the two snoozes).
    var starterStep = 0
    var starterSolves = 0
    var snoozeStarter = 0
    var easySolves = 0
    var snoozeEasy = 0

    static let distRows: [(key: String, label: String)] = [("par", "Par"), ("1-2", "+1–2"), ("3-5", "+3–5"), ("6+", "+6 or more"), ("shown", "Shown")]
    static let easyToHard = 5
    static let snooze = 5

    var starterDone: Bool { starterStep >= Level.starterLadder.count }

    static func key(_ day: DayKey, _ rules: Rules) -> String { "\(day)|\(rules.rawValue)" }

    func result(_ day: DayKey, _ rules: Rules) -> DayResult? { history[Self.key(day, rules)] }

    /// Counts a finished board once. `level` is the level it was played at.
    mutating func record(_ game: Game, level: Level) {
        dist[game.distRow, default: 0] += 1
        guard game.won else {
            if let day = game.kind.day { history[Self.key(day, game.rules)] = DayResult(game) }
            return
        }
        solved += 1
        if game.overPar == 0 { perfect += 1 }
        if let day = game.kind.day {
            history[Self.key(day, game.rules)] = DayResult(game)
            let last = lastDaily.flatMap(DayKey.init(string:))
            if last != day {
                streak = (last.map { $0.days(to: day) == 1 } ?? false) ? streak + 1 : 1
                maxStreak = max(maxStreak, streak)
                lastDaily = day.description
            }
        }
        switch game.kind {
        case .starter:
            starterSolves += 1
            if starterStep < Level.starterLadder.count { starterStep += 1 }
        case .daily, .free:
            if level == .easy && game.rules == .easy { easySolves += 1 }
        case .lesson:
            break
        }
    }

    /// The streak as it stands today: one whose last solve was before yesterday has lapsed.
    func liveStreak(today: DayKey = .today) -> Int {
        guard let last = lastDaily.flatMap(DayKey.init(string:)) else { return 0 }
        return last.days(to: today) <= 1 ? streak : 0
    }

    func playedDaily(_ day: DayKey) -> Bool { Rules.allCases.contains { history[Self.key(day, $0)] != nil } }

    /// A nudge up, never a push (the website's suggestion()).
    func suggestion(after game: Game, level: Level) -> Suggestion? {
        if level == .starter, game.kind.isStarter, starterDone, starterSolves >= snoozeStarter {
            return Suggestion(to: .easy, text: "You’ve got the moves. Ready for the daily board?", yes: "Try today’s Easy board", no: "More practice")
        }
        if level == .easy, game.rules == .easy, !game.kind.isStarter, easySolves >= Self.easyToHard, easySolves >= snoozeEasy {
            return Suggestion(to: .hard, text: "That’s \(easySolves) Easy boards solved. Ready for Hard? Same tiles, but the 5 can’t jump home.",
                              yes: "Try Hard", no: "Not yet")
        }
        return nil
    }

    mutating func snooze(_ s: Suggestion) {
        if s.to == .easy { snoozeStarter = starterSolves + 3 } else { snoozeEasy = easySolves + Self.snooze }
    }
}

struct Suggestion: Equatable { let to: Level; let text: String; let yes: String; let no: String }

struct DayResult: Codable, Equatable {
    var won: Bool
    var moves: Int
    var par: Int
    var hints: Int

    init(_ g: Game) { won = g.won; moves = g.moves; par = g.par; hints = g.hintsUsed }
}
