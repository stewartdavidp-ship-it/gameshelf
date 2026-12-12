import Foundation

/// Word Boxing's rules, ported from wordboxing/index.html with no UI, so tests can run them on made-up words. The word
/// list and letter points come from the website itself (tools/gen-fixture.mjs), and the parity test checks every rule
/// here against the website's own functions.
enum Words {
    private struct File: Decodable { let values: [String: Int]; let valid: [String]; let blocked: [String]; let bot: [String] }

    private static let file: File = {
        guard let url = Bundle(for: BundleToken.self).url(forResource: "wordboxing-words", withExtension: "json"),
              let data = try? Data(contentsOf: url), let f = try? JSONDecoder().decode(File.self, from: data) else {
            return File(values: [:], valid: [], blocked: [], bot: [])
        }
        return f
    }()

    /// Every word a player may pick or solve with (the website's VALID_WORDS).
    static let valid: Set<String> = Set(file.valid)
    /// Words a player may not pick or plan as their secret word, because the other boxer sees it (the website's
    /// BLOCKED_WORDS: slurs, sexual and crude words). They are still words: a knockout guess may be one, and simply misses.
    static let blocked: Set<String> = Set(file.blocked)
    /// The same words in the website's order, for the computer's search.
    static let list: [String] = file.valid
    /// Everyday words the computer picks from: Word Boxing's list and Slate's everyday-word list together.
    static let everyday: [String] = file.bot
    static let everydaySet: Set<String> = Set(file.bot)
    /// Scrabble-style points per letter (the website's LETTER_VALUES).
    static let points: [Character: Int] = Dictionary(uniqueKeysWithValues: file.values.compactMap { k, v in k.first.map { ($0, v) } })

    static func isWord(_ w: String) -> Bool { valid.contains(w) }
    /// A word a player may pick or plan as their secret word.
    static func canPick(_ w: String) -> Bool { isWord(w) && !blocked.contains(w) }
}

private final class BundleToken {}

enum Corner: String, Codable, CaseIterable {
    case red, blue
    var other: Corner { self == .red ? .blue : .red }
    var name: String { self == .red ? "Red" : "Blue" }
}

enum Mode: String, Codable, CaseIterable, Identifiable {
    case beginner, advanced
    var id: String { rawValue }
    var label: String { self == .beginner ? "Beginner" : "Advanced" }
    var blurb: String {
        self == .beginner ? "Pick a new word each round." : "Plan all three words up front. No letter can appear in two of them."
    }
}

enum Rules {
    static let length = 5
    static let winsNeeded = 2
    static let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    /// calculateWordScore: the sum of the letters' points.
    static func score(_ word: String) -> Int { word.reduce(0) { $0 + (Words.points[$1] ?? 0) } }

    /// triggerBattleStart: the lower-scoring word swings first; red on a tie.
    static func firstTurn(red: String, blue: String) -> Corner { score(red) <= score(blue) ? .red : .blue }

    /// setupBattleUI's free reveals: a letter of their word that is also anywhere in mine shows from the start.
    static func freeReveals(mine: String, theirs: String) -> [Bool] {
        let have = Set(mine)
        return theirs.map { have.contains($0) }
    }

    /// guessLetter: every hidden copy of the letter in their word is uncovered. Returns the positions uncovered.
    static func reveal(_ letter: Character, in theirs: String, revealed: inout [Bool]) -> [Int] {
        var hit: [Int] = []
        for (i, c) in theirs.enumerated() where c == letter && !revealed[i] { revealed[i] = true; hit.append(i) }
        return hit
    }

    /// secretWordProblem: why a five-letter word can't be a player's secret word, in the website's words; nil if it can.
    static func secretWordProblem(_ word: String) -> String? {
        if !Words.isWord(word) { return "\"\(word)\" is not a valid word" }
        if Words.blocked.contains(word) { return "\"\(word)\" isn't allowed. Pick another word." }
        return nil
    }

    /// validateWord: Beginner mode's word. The message (only for a blocked word) and Submit's state are the website's own.
    struct PickCheck: Equatable {
        var message: String
        var ok: Bool
    }

    static func checkPick(_ word: String) -> PickCheck {
        guard word.count == length else { return PickCheck(message: "", ok: false) }
        if Words.canPick(word) { return PickCheck(message: "", ok: true) }
        return PickCheck(message: Words.blocked.contains(word) ? secretWordProblem(word) ?? "" : "", ok: false)
    }

    /// validatePlan: Advanced mode's three words. The message and Submit's state are the website's own.
    struct PlanCheck: Equatable {
        var message: String
        var ok: Bool
        /// Words (0 to 2) that are five letters but not a word, or a blocked word.
        var badWords: [Int]
        /// Letters that appear in more than one of the words.
        var repeated: [Character]
    }

    static func checkPlan(_ words: [String]) -> PlanCheck {
        var errors: [String] = []
        var bad: [Int] = []
        var lettersByWord: [[Character]] = []
        for (i, word) in words.enumerated() {
            var unique: [Character] = []
            for c in word where !unique.contains(c) { unique.append(c) }
            lettersByWord.append(unique)
            if word.count == length, let problem = secretWordProblem(word) {
                errors.append(problem)
                bad.append(i)
            }
        }
        // Letters in the order the website's object first meets them.
        var order: [Character] = []
        var count: [Character: Int] = [:]
        for letters in lettersByWord {
            for c in letters {
                if count[c] == nil { order.append(c) }
                count[c, default: 0] += 1
            }
        }
        let repeated = order.filter { (count[$0] ?? 0) > 1 }
        if !repeated.isEmpty {
            errors.append("Letters used in multiple words: \(repeated.map(String.init).joined(separator: ", "))")
        }
        if let first = errors.first { return PlanCheck(message: first, ok: false, badWords: bad, repeated: repeated) }
        if words.contains(where: { $0.count < length }) {
            return PlanCheck(message: "Enter all 3 words", ok: false, badWords: bad, repeated: repeated)
        }
        return PlanCheck(message: "✓ All words valid! No letters repeated across words.", ok: true, badWords: bad, repeated: repeated)
    }
}

/// The online rating: the website's Elo (calculateNewRating) and rank names (RANK_TIERS).
enum Elo {
    static let k = 32.0
    static let kProvisional = 48.0
    static let provisionalGames = 10
    static let starting = 1200
    static let forfeitPenalty = 25

    static func expected(_ mine: Int, _ theirs: Int) -> Double { 1 / (1 + pow(10, Double(theirs - mine) / 400)) }

    static func newRating(_ mine: Int, _ theirs: Int, won: Bool, gamesPlayed: Int) -> Int {
        let kk = gamesPlayed < provisionalGames ? kProvisional : k
        return Int(jsRound(Double(mine) + kk * ((won ? 1 : 0) - expected(mine, theirs))))
    }

    /// recordForfeitResult: a loss, less 25 more if moves had been made, never below 100.
    static func forfeitRating(_ mine: Int, _ theirs: Int, gamesPlayed: Int, penalty: Bool) -> Int {
        let r = newRating(mine, theirs, won: false, gamesPlayed: gamesPlayed)
        return penalty ? max(100, r - forfeitPenalty) : r
    }

    /// JavaScript's Math.round: halves go up, also for negatives.
    static func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

    static func rank(_ rating: Int) -> (name: String, icon: String) {
        switch rating {
        case ..<1000: return ("Rookie", "🥉")
        case 1000..<1200: return ("Contender", "🥈")
        case 1200..<1400: return ("Fighter", "🥇")
        case 1400..<1600: return ("Champion", "🏆")
        default: return ("Legend", "👑")
        }
    }
}
