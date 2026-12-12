import Foundation

/// The levels, as on the website: Starter is the Easy rules on short boards, one rung per win.
enum Level: String, Codable, CaseIterable, Identifiable {
    case starter, easy, hard
    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var rules: Rules { self == .hard ? .hard : .easy }
    var blurb: String {
        switch self {
        case .starter: return "short boards"
        case .easy: return "5 jumps home"
        case .hard: return "no 5 power"
        }
    }
    /// Starter's ladder of board lengths (the website's STARTER). 10 is Monday's daily, so the ladder hands straight on.
    static let starterLadder = [3, 4, 5, 6, 8]
}

/// Which kind of board this is.
enum Kind: Codable, Equatable, Hashable {
    case daily(DayKey)
    case free
    /// A Starter board at rung `step` of the ladder (past the top: practice).
    case starter(step: Int)
    /// One of the first-launch lessons.
    case lesson(Int)

    var isDaily: Bool { if case .daily = self { return true }; return false }
    var day: DayKey? { if case .daily(let d) = self { return d }; return nil }
    var isStarter: Bool { if case .starter = self { return true }; return false }
    var isLesson: Bool { if case .lesson = self { return true }; return false }
}

/// One board being played. Pure rules and bookkeeping; the screen lives in GameModel.
///
/// The moves you've made are a line of boards. Going back along it (undo) and forward again (redo) is free, as Undo is
/// on the website: your move count is where you stand on the line. A new move from an earlier point drops the moves
/// after it.
struct Game: Codable, Equatable {
    let kind: Kind
    let rules: Rules
    let par: Int
    private(set) var line: [[Int]]
    /// Distance to home of each board on the line.
    private(set) var dists: [Int]
    private(set) var cursor = 0
    private(set) var hintsUsed = 0
    private(set) var backSteps = 0
    /// The answer was played for you (any of it): the board can't count as solved.
    private(set) var shown = false

    init(kind: Kind, rules: Rules, deal: Deal) {
        self.kind = kind; self.rules = rules; par = deal.par
        line = [deal.board]; dists = [deal.par]
    }

    var board: [Int] { line[cursor] }
    var moves: Int { cursor }
    var distance: Int { dists[cursor] }
    var start: [Int] { line[0] }
    var over: Bool { Parity.isHome(board) }
    var won: Bool { over && !shown }
    var overPar: Int { moves - par }
    var perfect: Bool { won && moves == par }
    /// The distances up to where you stand (what the path strip draws solid).
    var path: [Int] { Array(dists[0...cursor]) }
    /// Moves you can step forward again.
    var redoable: Int { line.count - 1 - cursor }
    var lineLength: Int { line.count - 1 }
    /// The nearest to home anywhere on the line, and where.
    var best: Int { dists.min() ?? par }
    var bestIndex: Int { dists.firstIndex(of: best) ?? 0 }
    /// How far you've wandered from your best (the website's "Adrift").
    var adrift: Int { distance - best }
    var puzzleNumber: Int? { kind.day.map(Daily.number(for:)) }

    func legalSwaps() -> [Swap] { Parity.legalSwaps(board, rules) }
    func partners(of i: Int) -> [Swap] { Parity.partners(of: i, in: board, rules) }

    /// Makes a move. Returns the change in distance (-1 closer, +1 further), or nil if the swap isn't legal now.
    @discardableResult
    mutating func play(_ swap: Swap, table: Table, shown byAnswer: Bool = false) -> Int? {
        guard !over, legalSwaps().contains(where: { ($0.a, $0.b) == (swap.a, swap.b) || ($0.a, $0.b) == (swap.b, swap.a) }) else { return nil }
        let next = swap.applied(to: board)
        let d = table.distance(next)
        line.removeSubrange((cursor + 1)...)
        dists.removeSubrange((cursor + 1)...)
        line.append(next); dists.append(d)
        cursor += 1
        if byAnswer { shown = true }
        return d - dists[cursor - 1]
    }

    /// Steps to a point on the line (0 = the starting board). Returns whether anything changed.
    @discardableResult
    mutating func step(to i: Int) -> Bool {
        let target = min(max(i, 0), line.count - 1)
        guard target != cursor, !over else { return false }
        if target < cursor { backSteps += cursor - target }
        cursor = target
        return true
    }

    mutating func undo() -> Bool { step(to: cursor - 1) }
    mutating func redo() -> Bool { step(to: cursor + 1) }

    mutating func noteHint() { hintsUsed += 1 }
    mutating func markShown() { shown = true }

    /// The website's share text, for a daily board.
    var shareText: String {
        let over = overPar
        return "🔢 Parity #\(puzzleNumber ?? 0) · \(rules.label)\n"
            + "\(moves) moves · par \(par)\(over == 0 ? " 🌟 perfect" : " (+\(over))")\n"
            + "Nine tiles, three rules, a new board every day.\n"
            + "Try it: \(Parity.gameURL.absoluteString)"
    }

    /// The headline when the board is finished (the website's wording).
    var headline: String {
        if shown { return "Shown, not solved" }
        return overPar == 0 ? "Perfect" : overPar <= 2 ? "Solved" : "Home at last"
    }

    /// The results-chart row this board adds to.
    var distRow: String {
        if shown { return "shown" }
        return overPar == 0 ? "par" : overPar <= 2 ? "1-2" : overPar <= 5 ? "3-5" : "6+"
    }
}

/// The first-launch lessons: one finger, one rule at a time. Each is a short scripted board.
enum Lessons {
    struct Step { let move: (Int, Int); let tell: String }
    struct Lesson { let title: String; let text: String; let board: [Int]; let steps: [Step] }

    static let all: [Lesson] = [
        Lesson(title: "Odd tiles slide sideways",
               text: "Drag the 3 onto the 2 beside it. Side by side, tiles that differ by 1 can swap.",
               board: [1, 3, 2, 4, 5, 6, 7, 8, 9],
               steps: [Step(move: (1, 2), tell: "Drag the 3 onto the 2.")]),
        Lesson(title: "Even tiles move up and down",
               text: "Drag the 4 down onto the 3. One above the other, tiles that differ by 1 can swap.",
               board: [1, 2, 4, 6, 5, 3, 7, 8, 9],
               steps: [Step(move: (2, 5), tell: "Drag the 4 down onto the 3."),
                       Step(move: (3, 5), tell: "6 and 4 add up to 10, so they trade from anywhere. Drag one onto the other.")]),
        Lesson(title: "Easy mode: the 5 jumps home",
               text: "The 5 can jump to the center from anywhere, trading with whatever is there. Drag it.",
               board: [5, 2, 3, 4, 1, 6, 7, 8, 9],
               steps: [Step(move: (0, 4), tell: "Drag the 5 to the center.")]),
    ]
}
