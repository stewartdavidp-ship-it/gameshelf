import Foundation

/// The computer opponent. It picks everyday words and guesses the way a person would, by what it can see: the letters
/// uncovered so far, the letters that missed, and the fact that a hidden letter can't be one of its own word's letters
/// (those would have shown for free). No peeking at your word.
struct Bot {
    enum Level: String, Codable, CaseIterable, Identifiable {
        case rookie, contender, champ
        var id: String { rawValue }
        var name: String { switch self { case .rookie: "Rookie"; case .contender: "Contender"; case .champ: "Champ" } }
        var blurb: String {
            switch self {
            case .rookie: "Guesses common letters and rarely takes a chance."
            case .contender: "Thinks about which letter tells it most."
            case .champ: "Narrows your word down with every letter, and knows when to go for it."
            }
        }
    }

    enum Move: Equatable { case guess(Character), solve(String) }

    let level: Level

    /// Letters by how often they appear in English five-letter words, most common first.
    static let common = Array("EASRIOTLNUDCYPMHGBKFWVZJXQ")

    // MARK: Picking words

    func pickWord<R: RandomNumberGenerator>(using rng: inout R) -> String {
        let pool = Words.everyday
        guard !pool.isEmpty else { return "BOXER" }
        switch level {
        case .rookie, .contender:
            return pool.randomElement(using: &rng)!
        case .champ:
            // Harder words: rarer letters and no repeats, from the hardest third.
            let ranked = pool.sorted { hardness($0) > hardness($1) }
            return ranked.prefix(max(1, ranked.count / 3)).randomElement(using: &rng)!
        }
    }

    /// Advanced mode: three everyday words that share no letter (the website's rule).
    func pickPlan<R: RandomNumberGenerator>(using rng: inout R) -> [String] {
        for _ in 0..<400 {
            var words: [String] = []
            var used = Set<Character>()
            for w in Words.everyday.shuffled(using: &rng) where Set(w).isDisjoint(with: used) {
                words.append(w); used.formUnion(w)
                if words.count == 3 { break }
            }
            if words.count == 3, Rules.checkPlan(words).ok { return words }
        }
        return ["JUMPS", "CRATE", "FLING"] // only if the word file is missing
    }

    private func hardness(_ w: String) -> Double {
        let letters = Set(w)
        let rarity = letters.reduce(0.0) { $0 + Double(Self.common.firstIndex(of: $1) ?? 26) }
        return rarity + Double(letters.count) * 2
    }

    // MARK: Fighting

    /// The words their secret word could still be.
    static func candidates(view: [Character?], guessed: [Character], mine: String) -> [String] {
        let ruledOut = Set(guessed).union(mine).union(view.compactMap { $0 })
        return Words.list.filter { w in
            for (i, c) in w.enumerated() {
                if let v = view[i] { if c != v { return false } } else if ruledOut.contains(c) { return false }
            }
            return true
        }
    }

    /// The computer's move. `danger` is how many letters of its own word you've uncovered (0 to 5).
    func move<R: RandomNumberGenerator>(view: [Character?], guessed: [Character], mine: String, danger: Int, using rng: inout R) -> Move {
        let cands = Self.candidates(view: view, guessed: guessed, mine: mine)
        let open = Self.common.filter { !guessed.contains($0) && !Set(mine).contains($0) && !view.contains($0) }
        // Everything uncovered: take the knockout.
        if !view.contains(nil) { return .solve(String(view.map { $0! })) }
        guard !cands.isEmpty, !open.isEmpty else {
            return .solve(cands.first ?? String(view.map { $0 ?? "E" }))
        }
        let best = cands.filter { Words.everydaySet.contains($0) }.first ?? cands[0]

        switch level {
        case .rookie:
            if cands.count == 1 && view.compactMap({ $0 }).count >= 3 { return .solve(best) }
            // Common letters in order, now and then skipping one.
            let skip = Int.random(in: 0...2, using: &rng) == 0 ? 1 : 0
            return .guess(open[min(skip, open.count - 1)])
        case .contender:
            if cands.count == 1 { return .solve(best) }
            if cands.count <= 3 && danger >= 4 { return .solve(cands.randomElement(using: &rng)!) }
            return .guess(mostTelling(cands, open: open, view: view))
        case .champ:
            if cands.count == 1 { return .solve(best) }
            let everyday = cands.filter { Words.everydaySet.contains($0) }
            if everyday.count == 1 && (danger >= 3 || cands.count <= 4) { return .solve(everyday[0]) }
            if cands.count == 2 && danger >= 4 { return .solve(best) }
            return .guess(splitter(cands, open: open, view: view))
        }
    }

    /// The letter found in the most candidate words' hidden places.
    private func mostTelling(_ cands: [String], open: [Character], view: [Character?]) -> Character {
        var count: [Character: Int] = [:]
        for w in cands {
            let hidden = Set(w.enumerated().compactMap { view[$0.offset] == nil ? $0.element : nil })
            for c in hidden { count[c, default: 0] += 1 }
        }
        return open.max { (count[$0] ?? 0) < (count[$1] ?? 0) } ?? open[0]
    }

    /// The letter whose answer splits the candidates most evenly (fewest words left on average), counting everyday
    /// words three times, since people pick them more.
    private func splitter(_ cands: [String], open: [Character], view: [Character?]) -> Character {
        var best = open[0]
        var bestScore = Double.infinity
        let weight: (String) -> Double = { Words.everydaySet.contains($0) ? 3 : 1 }
        let total = cands.reduce(0) { $0 + weight($1) }
        for letter in open {
            var groups: [String: Double] = [:]
            for w in cands {
                let pattern = String(w.enumerated().map { view[$0.offset] == nil && $0.element == letter ? "1" : "0" })
                groups[pattern, default: 0] += weight(w)
            }
            let expected = groups.values.reduce(0) { $0 + $1 * $1 } / total
            if expected < bestScore - 0.0001 { bestScore = expected; best = letter }
        }
        return best
    }
}

/// A seeded random number generator, so a match against the computer can be replayed in tests.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed == 0 ? 0x9E3779B97F4A7C15 : seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}
