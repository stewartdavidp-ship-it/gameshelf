import Foundation

enum Mode: String, Codable, CaseIterable, Identifiable {
    case easy, hard
    var id: String { rawValue }
    var label: String { self == .easy ? "Easy" : "Hard" }
}

/// The puzzle's own difficulty (1 to 5 stars), the website's analyzePuzzleDifficulty step for step.
/// The order of every sum matters: the parity test compares the score with the website's for every day.
struct Difficulty: Equatable {
    let stars: Int
    let label: String
    let score: Int

    static func analyze(_ words: [String], mode: Mode, lexicon: Lexicon = .shared) -> Difficulty {
        // Consonants of each word, in first-seen order (the greedy step below breaks ties by this order).
        func cons(_ w: String) -> [Character] {
            var seen: [Character] = []
            for c in w where !Slate.isVowel(c) && !seen.contains(c) { seen.append(c) }
            return seen
        }
        let wordCons = words.map(cons)
        var allCons: [Character] = []
        for list in wordCons { for c in list where !allCons.contains(c) { allCons.append(c) } }

        let ambiguities = words.map { lexicon.patternCounts[Lexicon.pattern($0)] ?? 1 }
        let avgAmbiguity = Double(ambiguities.reduce(0, +)) / 8

        var totalOverlap = 0
        for i in 0..<8 { for j in (i + 1)..<8 { totalOverlap += wordCons[i].filter { wordCons[j].contains($0) }.count } }
        let avgOverlap = Double(totalOverlap) / 28

        // Largest chain of free solves that one solved word sets off (Easy mode).
        var maxCascade = 0
        for s in 0..<8 {
            var rev = Set(wordCons[s])
            var done: Set<Int> = [s]
            var changed = true
            while changed {
                changed = false
                for i in 0..<8 where !done.contains(i) && wordCons[i].allSatisfy({ rev.contains($0) }) {
                    done.insert(i); rev.formUnion(wordCons[i]); changed = true
                }
            }
            maxCascade = max(maxCascade, done.count)
        }

        // Fewest keyboard reveals, greedily.
        var simRev = Set<Character>(), simDone = Set<Int>(), kbUsed = 0
        while simDone.count < 8 {
            var changed = true
            while changed {
                changed = false
                for i in 0..<8 where !simDone.contains(i) && wordCons[i].allSatisfy({ simRev.contains($0) }) {
                    simDone.insert(i); simRev.formUnion(wordCons[i]); changed = true
                }
            }
            if simDone.count >= 8 { break }
            var best: Character? = nil, bestN = 0
            for c in allCons where !simRev.contains(c) {
                var n = 0
                for i in 0..<8 where !simDone.contains(i) && wordCons[i].contains(c) { n += 1 }
                if n > bestN { bestN = n; best = c }
            }
            guard let b = best else { break }
            simRev.insert(b); kbUsed += 1
        }

        let uniqueCons = Double(allCons.count)
        let cs = min(1, (uniqueCons - 8) / 8) * 20
        let ascore = min(1, avgAmbiguity / 30) * 20
        let os = max(0, 1 - avgOverlap / 2) * 20
        let cas = max(0, 1 - Double(maxCascade - 1) / 4) * 20
        let ks = min(1, Double(kbUsed) / 12) * 20
        // Hard mode has no cascades, so overlap and cascade don't count there: the rest is scaled to 100.
        let raw = mode == .hard ? (cs + ascore + ks) * (100.0 / 60.0) : cs + ascore + os + cas + ks

        let (stars, label): (Int, String)
        switch raw {
        case ...40: (stars, label) = (1, "Easy")
        case ...55: (stars, label) = (2, "Moderate")
        case ...68: (stars, label) = (3, "Tricky")
        case ...80: (stars, label) = (4, "Hard")
        default: (stars, label) = (5, "Brutal")
        }
        // JavaScript's Math.round rounds halves up.
        return Difficulty(stars: stars, label: label, score: Int((raw + 0.5).rounded(.down)))
    }
}

/// The finish rating, per mode (Easy's free letters make low scores routine, so its bands are tighter).
struct Rating: Equatable {
    let max: Int
    let key: String
    let name: String
    let emoji: String

    static let easy: [Rating] = [
        Rating(max: 0, key: "Perfect", name: "PERFECT!", emoji: "🏆"),
        Rating(max: 2, key: "Master", name: "MASTER", emoji: "⭐⭐⭐"),
        Rating(max: 5, key: "Expert", name: "EXPERT", emoji: "⭐⭐"),
        Rating(max: 9, key: "Skilled", name: "SKILLED", emoji: "⭐"),
        Rating(max: 14, key: "Proficient", name: "PROFICIENT", emoji: "✨"),
        Rating(max: 20, key: "Competent", name: "COMPETENT", emoji: "👍"),
        Rating(max: 30, key: "Developing", name: "DEVELOPING", emoji: "📚"),
        Rating(max: .max, key: "Completed", name: "COMPLETED", emoji: "✓"),
    ]
    static let hard: [Rating] = [
        Rating(max: 0, key: "Perfect", name: "PERFECT!", emoji: "🏆"),
        Rating(max: 8, key: "Master", name: "MASTER", emoji: "⭐⭐⭐"),
        Rating(max: 16, key: "Expert", name: "EXPERT", emoji: "⭐⭐"),
        Rating(max: 24, key: "Skilled", name: "SKILLED", emoji: "⭐"),
        Rating(max: 32, key: "Proficient", name: "PROFICIENT", emoji: "✨"),
        Rating(max: 40, key: "Competent", name: "COMPETENT", emoji: "👍"),
        Rating(max: 48, key: "Developing", name: "DEVELOPING", emoji: "📚"),
        Rating(max: .max, key: "Completed", name: "COMPLETED", emoji: "✓"),
    ]
    static let keys = easy.map(\.key)

    static func scale(_ mode: Mode) -> [Rating] { mode == .easy ? easy : hard }
    static func of(score: Int, mode: Mode) -> Rating { scale(mode).first { score <= $0.max }! }

    static let messages: [String: String] = [
        "Perfect": "Impossible! You guessed every word from vowels alone!",
        "Master": "Outstanding performance! You're a word wizard!",
        "Expert": "Excellent work! Very impressive solving!",
        "Skilled": "Great job! You have strong word skills!",
        "Proficient": "Well done! Solid performance!",
        "Competent": "Good effort! You completed all the words!",
        "Developing": "Nice work! Keep practicing!",
        "Completed": "You finished the puzzle just under the limit!",
    ]
}
