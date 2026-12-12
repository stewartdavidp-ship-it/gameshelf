import Foundation

/// One game of Rungs: the rules only, no UI, so the tests can play made-up boards. The same rules as the website's
/// stackSelected, unstackSelected, moveStackItem, swapPairWords, validateStack, guessLadder and showHint.
struct Game: Codable, Equatable {
    enum Mode: String, Codable { case daily, practice, tutorial }

    /// What a climb found, rung by rung (bottom first).
    struct Climb: Codable, Equatable {
        /// Which puzzle pair each rung holds, nil when its two words aren't a pair.
        let pairOnRung: [Int?]
        var allPairs: Bool { pairOnRung.allSatisfy { $0 != nil } }
        let inPlace: Int
        let won: Bool
    }

    let day: DayKey
    let puzzleNumber: Int
    /// The puzzle's place in the website's list; -1 for the tutorial puzzle.
    let puzzleIndex: Int
    let mode: Mode
    let puzzle: Puzzle
    /// The 8 words in the order they're dealt (the website's shuffle).
    let dealt: [Int]

    /// The four rungs, bottom first. A rung holds two word ids, or nothing.
    private(set) var rungs: [[Int]?] = Array(repeating: nil, count: Rungs.rungCount)
    private(set) var attemptsUsed = 0
    /// All four pairs were right once: the key words light up.
    private(set) var pairsFound = false
    /// The player named the hidden ladder (free, once the pairs are right).
    private(set) var ladderFound = false
    /// The player used the Hint (how today's ladder hides).
    private(set) var hintUsed = false
    private(set) var over = false
    private(set) var won = false
    /// Ladder choices already guessed wrong (index into `choiceNames`).
    private(set) var wrongChoices: [Int] = []
    /// What the latest climb said about each pair, by its two words: right or wrong. Shown on the rungs until the next climb.
    private(set) var checked: [String: Bool] = [:]
    private(set) var lastClimb: Climb?

    var practice: Bool { mode == .practice }
    var tutorial: Bool { mode == .tutorial }
    var counts: Bool { mode == .daily }

    // MARK: Making a game

    init(day: DayKey, puzzleNumber: Int, puzzleIndex: Int, mode: Mode, puzzle: Puzzle) {
        self.day = day
        self.puzzleNumber = puzzleNumber
        self.puzzleIndex = puzzleIndex
        self.mode = mode
        self.puzzle = puzzle
        // The website's renderPuzzle: seed = the day as YYYYMMDD + the puzzle's place in the list.
        dealt = Schedule.shuffle(puzzle.items, seed: day.seed + puzzleIndex).map(\.id)
    }

    static func daily(_ day: DayKey, practice: Bool = false, book: PuzzleBook = .shared, calendar: Calendar = .current) -> Game {
        let i = Schedule.index(for: day, book: book, calendar: calendar)
        return Game(day: day, puzzleNumber: Schedule.number(for: day, book: book, calendar: calendar), puzzleIndex: i,
                    mode: practice ? .practice : .daily, puzzle: book.puzzles[i])
    }

    /// The first-launch practice ladder ("Sizes"). The website seeds it with index -1 (PUZZLES.indexOf finds nothing).
    static func tutorial(_ day: DayKey, book: PuzzleBook = .shared) -> Game {
        Game(day: day, puzzleNumber: 0, puzzleIndex: -1, mode: .tutorial, puzzle: book.tutorial)
    }

    // MARK: What's where

    var stacked: Set<Int> { Set(rungs.compactMap { $0 }.flatMap { $0 }) }
    /// Words still in the pool, in dealt order.
    var free: [Int] { dealt.filter { !stacked.contains($0) } }
    var filledCount: Int { rungs.filter { $0 != nil }.count }
    var full: Bool { filledCount == Rungs.rungCount }
    var canClimb: Bool { full && !over }
    var hasStarted: Bool { filledCount > 0 || attemptsUsed > 0 || hintUsed }
    var triesLeft: Int { Rungs.maxAttempts - attemptsUsed }

    static func pairKey(_ pair: [Int]) -> String { pair.sorted().map(String.init).joined(separator: "-") }

    /// Whether the latest climb found this rung's pair right (true), wrong (false) or hasn't checked it (nil).
    func mark(_ rung: Int) -> Bool? {
        guard let pair = rungs[rung] else { return nil }
        return checked[Game.pairKey(pair)]
    }

    // MARK: Moves (each returns false and changes nothing when it isn't allowed)

    /// Pairs two words from the pool onto the lowest open rung. Returns that rung.
    @discardableResult
    mutating func pair(_ a: Int, _ b: Int) -> Int? {
        guard !over, a != b, free.contains(a), free.contains(b), let slot = rungs.firstIndex(where: { $0 == nil }) else { return nil }
        rungs[slot] = [a, b]
        return slot
    }

    /// With two words left, the website stacks them by itself (stackSelected). Returns the rung they went to.
    @discardableResult
    mutating func stackLastPair() -> Int? {
        let left = free
        guard left.count == 2 else { return nil }
        return pair(left[0], left[1])
    }

    /// Takes a rung apart: its words go back to the pool and the rungs above drop down.
    @discardableResult
    mutating func unstack(_ rung: Int) -> Bool {
        guard !over, rungs.indices.contains(rung), rungs[rung] != nil else { return false }
        rungs.remove(at: rung)
        rungs.append(nil)
        return true
    }

    /// Moves a filled rung to another filled position; the rungs between shift by one.
    @discardableResult
    mutating func move(_ from: Int, to: Int) -> Bool {
        guard !over, from != to, rungs.indices.contains(from), rungs.indices.contains(to),
              rungs[from] != nil, rungs[to] != nil else { return false }
        let r = rungs.remove(at: from)
        rungs.insert(r, at: to)
        return true
    }

    /// Flips the two words on a rung (COAT ⇄ PEA). Never affects the answer; it's so the rung reads as the phrase.
    @discardableResult
    mutating func flip(_ rung: Int) -> Bool {
        guard !over, rungs.indices.contains(rung), let p = rungs[rung] else { return false }
        rungs[rung] = [p[1], p[0]]
        return true
    }

    /// Every word back to the pool.
    @discardableResult
    mutating func reset() -> Bool {
        guard !over, filledCount > 0 else { return false }
        rungs = Array(repeating: nil, count: Rungs.rungCount)
        return true
    }

    // MARK: Climbing (the website's validateStack)

    @discardableResult
    mutating func climb() -> Climb? {
        guard canClimb else { return nil }
        let found = rungs.map { puzzle.pairIndex(of: $0!) }
        let allPairs = found.allSatisfy { $0 != nil }
        if allPairs { pairsFound = true }
        let inPlace = allPairs ? found.enumerated().filter { $0.element == puzzle.order[$0.offset] }.count : 0
        let success = allPairs && inPlace == Rungs.rungCount
        checked = [:]
        for (i, r) in rungs.enumerated() { checked[Game.pairKey(r!)] = found[i] != nil }
        if success {
            won = true
            over = true
        } else {
            attemptsUsed += 1
            if attemptsUsed >= Rungs.maxAttempts { over = true }
        }
        let c = Climb(pairOnRung: found, inPlace: inPlace, won: success)
        lastClimb = c
        return c
    }

    // MARK: The hidden ladder

    /// The ladder's name and its three decoys as the website lists them; `choiceOrder` is the order they're shown.
    var choiceNames: [String] { [puzzle.stackName] + puzzle.decoys }
    /// The website's ladderQuestionHTML: shuffled with the day's seed + 3.
    var choiceOrder: [Int] { Schedule.shuffle(Array(choiceNames.indices), seed: day.seed + 3) }
    /// The question is open once the pairs are right, until it's answered or the game ends.
    var canGuessLadder: Bool { pairsFound && !ladderFound && !over }

    /// A guess at the ladder. Free: it never uses a try. Returns whether it was right.
    @discardableResult
    mutating func guessLadder(_ choice: Int) -> Bool {
        guard canGuessLadder, choiceNames.indices.contains(choice), !wrongChoices.contains(choice) else { return false }
        if choice == 0 { ladderFound = true; return true }
        wrongChoices.append(choice)
        return false
    }

    /// The Hint: says how today's ladder hides. Marks the result "with a hint".
    @discardableResult
    mutating func useHint() -> Bool {
        guard !over, !hintUsed else { return false }
        hintUsed = true
        return true
    }

    // MARK: The result (the website's generateShareText and reportToGameShelf)

    /// Tries used, as the result counts them: a win on the 2nd try is 2; a loss is 4.
    var tries: Int { won ? attemptsUsed + 1 : Rungs.maxAttempts }
    var usedHelp: Bool { ladderFound || hintUsed }
    var perfect: Bool { won && tries == 1 && !usedHelp }

    var grid: String { won ? String(repeating: "🟩", count: tries) + String(repeating: "⬛", count: Rungs.maxAttempts - tries) : "🟥🟥🟥🟥" }

    func scoreLine(streak: Int) -> String {
        var s = won ? "\(tries)/\(Rungs.maxAttempts)" : "X/\(Rungs.maxAttempts)"
        if usedHelp { s += " · 💡" }
        if streak > 1 { s += " · 🔥\(streak)" }
        return s
    }

    func shareText(streak: Int) -> String {
        """
        🪜 Rungs #\(puzzleNumber) \(won ? "✅" : "❌")
        \(grid) \(scoreLine(streak: streak))
        Pair the words, find the hidden ladder.
        Try it: \(Rungs.gameURL.absoluteString)
        """
    }
}
