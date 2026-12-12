import Foundation

/// One square on the board.
struct Cell: Codable, Equatable {
    enum Kind: String, Codable {
        case vowel      // given at the start
        case empty      // waiting for a consonant
        case guess      // the player's own letter: free, and can be changed until the word is checked
        case fixed      // shown by the game: a keyboard reveal (+1) or, in Easy, a solved word's letter
        case solved     // part of a solved word
        case failed     // the answer, shown after the game is lost
    }
    var kind: Kind
    var letter: String   // "" when empty
}

struct Spot: Hashable, Codable { let row: Int; let col: Int }

/// The state of one game of Slate, and its rules. The rules are the website's (slate/index.html: fillSquareWithConsonant,
/// revealConsonantGlobally, checkWord, completeWord, updateDisplay). Timing and animation are the view's job: each step
/// here is instant and says what changed.
struct Game: Codable, Equatable {
    let day: DayKey
    let mode: Mode
    let practice: Bool
    private(set) var words: [String]
    private(set) var cells: [[Cell]]
    /// Each solved row's word score, in the order they were solved.
    private(set) var solvedRows: [Int] = []
    private(set) var rowScores: [Int: Int] = [:]
    /// Word Cost: keyboard reveals plus wrong valid-word guesses.
    private(set) var consonantCount = 0
    private(set) var revealCount = 0
    private(set) var penaltyCount = 0
    private(set) var score = 0
    /// Letters the keyboard can no longer place: revealed with the keyboard, or (Easy) freed by a solved word.
    private(set) var revealed: Set<String> = []
    private(set) var over = false
    private(set) var won = false
    private(set) var lossReason: String?

    init(day: DayKey, mode: Mode, practice: Bool = false, words: [String]) {
        precondition(words.count == Slate.wordCount && words.allSatisfy { $0.count == Slate.wordLength })
        self.day = day; self.mode = mode; self.practice = practice; self.words = words
        cells = words.map { w in w.map { Slate.isVowel($0) ? Cell(kind: .vowel, letter: String($0)) : Cell(kind: .empty, letter: "") } }
    }

    static func daily(_ day: DayKey, mode: Mode, practice: Bool = false, lexicon: Lexicon = .shared) -> Game {
        Game(day: day, mode: mode, practice: practice, words: Puzzle.words(for: day, lexicon: lexicon))
    }

    var wordsCompleted: Int { solvedRows.count }
    var puzzleNumber: Int { Puzzle.number(for: day) }
    func answer(_ row: Int) -> [Character] { Array(words[row]) }
    func isSolved(_ row: Int) -> Bool { rowScores[row] != nil }

    // MARK: Moves

    /// A square the player may fill: empty, or holding their own letter, in an unsolved word.
    func canSelect(_ s: Spot) -> Bool {
        guard !over, !isSolved(s.row) else { return false }
        let k = cells[s.row][s.col].kind
        return k == .empty || k == .guess
    }

    /// Whether the keyboard may place this letter (the website grays out revealed letters).
    func canPlace(_ letter: Character) -> Bool { !over && !revealed.contains(String(letter)) }

    /// Puts the player's letter in a square. Free. Returns true when that word is now full and should be checked.
    @discardableResult
    mutating func place(_ letter: Character, at s: Spot) -> Bool {
        guard canSelect(s), canPlace(letter), !Slate.isVowel(letter) else { return false }
        cells[s.row][s.col] = Cell(kind: .guess, letter: String(letter))
        return isFull(s.row)
    }

    /// Shows a consonant in every unsolved word for +1 Word Cost. Returns the squares it filled, or nil if it can't.
    mutating func reveal(_ letter: Character) -> [Spot]? {
        let l = String(letter)
        guard !over, !Slate.isVowel(letter), !revealed.contains(l) else { return nil }
        consonantCount += 1
        revealCount += 1
        revealed.insert(l)
        var filled: [Spot] = []
        for r in 0..<Slate.wordCount where !isSolved(r) {
            for c in 0..<Slate.wordLength where answer(r)[c] == letter {
                let k = cells[r][c].kind
                if k == .empty || k == .guess {   // overwrites a wrong guess too, as the website does
                    cells[r][c] = Cell(kind: .fixed, letter: l)
                    filled.append(Spot(row: r, col: c))
                }
            }
        }
        checkLimit()
        return filled
    }

    func isFull(_ row: Int) -> Bool { cells[row].allSatisfy { !$0.letter.isEmpty } }

    /// Unsolved rows that are full and waiting to be checked.
    var fullRows: [Int] { (0..<Slate.wordCount).filter { !isSolved($0) && isFull($0) } }

    enum Verdict: Equatable { case right, notAWord, wrong }

    /// Checks a full word. If the guess is another unsolved row's answer with the same vowels, the player couldn't know
    /// which row it belonged to: the two answers swap, as on the website, when that keeps every shown letter true.
    mutating func check(_ row: Int, lexicon: Lexicon = .shared) -> Verdict {
        guard !over, !isSolved(row), isFull(row) else { return .notAWord }
        let guess = cells[row].map(\.letter).joined()
        var word = words[row]
        if guess != word {
            for other in 0..<Slate.wordCount where other != row && !isSolved(other) && words[other] == guess {
                let safe = (0..<Slate.wordLength).allSatisfy { i in
                    let cell = cells[other][i]
                    return cell.kind != .fixed || cell.letter == String(answer(row)[i])
                }
                if !safe { continue }
                words[other] = word
                words[row] = guess
                word = guess
                break
            }
        }
        if guess == word { return .right }
        return lexicon.valid.contains(guess) ? .wrong : .notAWord
    }

    /// A wrong real word: +1 Word Cost. The view shows the letters in red, then calls `clearGuesses`.
    mutating func penalize(_ row: Int) {
        guard !over else { return }
        consonantCount += 1
        penaltyCount += 1
        checkLimit()
    }

    /// Takes one of the player's own letters back out (tapping a square that holds it). Free.
    @discardableResult
    mutating func erase(at s: Spot) -> Bool {
        guard canSelect(s), cells[s.row][s.col].kind == .guess else { return false }
        cells[s.row][s.col] = Cell(kind: .empty, letter: "")
        refillRevealed()
        return true
    }

    /// Takes the player's own letters back out of a word (after a wrong or made-up word).
    mutating func clearGuesses(_ row: Int) {
        guard !over, !isSolved(row) else { return }
        for c in 0..<Slate.wordLength where cells[row][c].kind == .guess {
            cells[row][c] = Cell(kind: .empty, letter: "")
        }
        refillRevealed()
    }

    /// Solves a row. Its score is the Word Cost right now. In Easy, its consonants appear free in the other words.
    /// Returns the squares that filled in for free.
    @discardableResult
    mutating func complete(_ row: Int) -> [Spot] {
        guard !over, !isSolved(row) else { return [] }
        let wordScore = consonantCount
        rowScores[row] = wordScore
        solvedRows.append(row)
        score += wordScore
        for c in 0..<Slate.wordLength { cells[row][c] = Cell(kind: .solved, letter: String(answer(row)[c])) }

        var freed: [Spot] = []
        if mode == .easy {
            let letters = Set(answer(row).filter { !Slate.isVowel($0) }.map(String.init))
            revealed.formUnion(letters)
            freed = refillRevealed()
        }
        if wordsCompleted == Slate.wordCount {
            over = true
            won = true
        } else {
            checkLimit()
        }
        return freed
    }

    /// Every empty square whose letter is already shown elsewhere fills in. The website does this when a word is solved
    /// (Easy) and on a keyboard reveal. Running it again after a wrong word's letters come out also fixes a square the
    /// website can leave stuck: emptied, needing a letter its keyboard has grayed out.
    @discardableResult
    private mutating func refillRevealed() -> [Spot] {
        var filled: [Spot] = []
        for r in 0..<Slate.wordCount where !isSolved(r) {
            for c in 0..<Slate.wordLength where cells[r][c].kind == .empty {
                let l = String(answer(r)[c])
                if revealed.contains(l) {
                    cells[r][c] = Cell(kind: .fixed, letter: l)
                    filled.append(Spot(row: r, col: c))
                }
            }
        }
        return filled
    }

    /// The 50-point limit: over it, or unable to stay under it, ends the game (website: updateDisplay).
    private mutating func checkLimit() {
        guard !over, wordsCompleted < Slate.wordCount else { return }
        let remaining = Slate.wordCount - wordsCompleted
        if score >= Slate.pointLimit {
            lose("You reached the \(Slate.pointLimit)-point limit.")
        } else if consonantCount > 0, score + remaining * consonantCount > Slate.pointLimit {
            lose("\(remaining) words × \(consonantCount) points would pass \(Slate.pointLimit).")
        }
    }

    private mutating func lose(_ reason: String) {
        over = true
        won = false
        lossReason = reason
        for r in 0..<Slate.wordCount where !isSolved(r) {
            for c in 0..<Slate.wordLength { cells[r][c] = Cell(kind: .failed, letter: String(answer(r)[c])) }
        }
    }

    // MARK: Results

    var rating: Rating? { won ? Rating.of(score: score, mode: mode) : nil }
    var difficulty: Difficulty { Difficulty.analyze(words, mode: mode) }

    /// The website's emoji grid: 🟨 vowels, 🟩 consonants, 🟥 unsolved rows after a loss.
    var emojiGrid: String {
        (0..<Slate.wordCount).map { r in
            answer(r).map { ch in (!won && !isSolved(r)) ? "🟥" : (Slate.isVowel(ch) ? "🟨" : "🟩") }.joined()
        }.joined(separator: "\n")
    }

    var scoreLine: String {
        won ? "Score: \(score) \(rating!.emoji)" : "DNF (\(wordsCompleted)/8) 💀"
    }

    /// The share text, the same as the website's, so Game Shelf reads it the same way.
    func shareText(streak: Int) -> String {
        let result = won ? (score == 0 ? "🎯" : "✅") : "❌"
        var modeLine = mode == .easy ? "🟢 Easy" : "🔴 Hard"
        if streak > 1 { modeLine += " · 🔥\(streak)" }
        let d = difficulty
        return "🪨 Slate #\(puzzleNumber) \(result)\n\(emojiGrid)\n\(scoreLine)\n\(modeLine)\n🧩 \(String(repeating: "⭐", count: d.stars)) \(d.label)\nTry it: \(Slate.gameURL.absoluteString)"
    }
}
