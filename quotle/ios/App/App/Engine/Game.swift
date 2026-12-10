import Foundation

enum Mode: String, Codable, CaseIterable, Identifiable, Sendable {
    case easy, hard
    var id: String { rawValue }
    var label: String { self == .easy ? "Easy" : "Hard" }
}

/// One guess and what it told you, the website's showFeedback.
struct Guess: Codable, Equatable, Hashable, Sendable {
    let author: String
    let correct: Bool
    let gender: String
    /// The category shown: the answer's when this person has any quote in it, else their own.
    let category: String
    let period: String
    let genderMatch: Bool
    let categoryMatch: Bool
    let periodMatch: Bool
}

/// A game of Quotle: the rules only, no screen. The same as gameshelf.co/quotle (submitGuess, filterAuthorDropdown,
/// filterByPeriod, the quills, give up), so it can be tested on any quote.
struct Game: Codable, Equatable, Sendable {
    let day: DayKey
    let quote: Quote
    let mode: Mode
    let practice: Bool
    private(set) var guesses: [Guess] = []
    /// Who's still in the list. Nil means everyone. Easy mode trims it after each miss; the "five" quill sets it.
    private(set) var eligible: [String]?
    private(set) var firstLetterUsed = false
    private(set) var narrowUsed = false
    private(set) var narrowList: [String]?
    private(set) var gaveUp = false
    /// Famous mix-ups guessed (they don't use a try).
    private(set) var mixupsSpotted: [String] = []

    init(day: DayKey, quote: Quote, mode: Mode, practice: Bool = false) {
        self.day = day; self.quote = quote; self.mode = mode; self.practice = practice
    }

    static func daily(_ day: DayKey, library: Library, mode: Mode, practice: Bool = false) -> Game {
        Game(day: day, quote: library.quote(for: day), mode: mode, practice: practice)
    }

    var misses: Int { guesses.filter { !$0.correct }.count }
    var triesLeft: Int { gaveUp ? 0 : Quotle.tries - guesses.count }
    var won: Bool { guesses.last?.correct == true }
    var over: Bool { won || gaveUp || guesses.count >= Quotle.tries }
    var hasStarted: Bool { !guesses.isEmpty || firstLetterUsed || narrowUsed || !mixupsSpotted.isEmpty }
    /// Tries used, as the website counts them: a give-up counts all four.
    var attempts: Int { gaveUp ? Quotle.tries : guesses.count }

    // MARK: Free clues (Easy mode only)

    /// After the second miss: the quote's fun fact.
    var showsFact: Bool { mode == .easy && misses >= 2 && quote.hint != nil }
    /// After the third miss: where and when they lived.
    var showsPlace: Bool { mode == .easy && misses >= 3 && quote.location != nil }
    var placeLine: String? {
        guard let loc = quote.location else { return nil }
        return "This person lived in \(loc) in the \(quote.year ?? quote.period)"
    }
    var firstLetter: String? { firstLetterUsed ? quote.author.first.map { String($0).uppercased() } : nil }

    // MARK: Guessing

    enum Outcome: Equatable {
        case over
        case alreadyGuessed(String)
        /// A documented mix-up: no try used, and a clue.
        case mixup(String)
        case wrong(Guess)
        case right(Guess)
    }

    func candidates(_ library: Library) -> [String] { eligible ?? library.authors }

    func alreadyGuessed(_ author: String) -> Bool { guesses.contains { $0.author == author } }

    /// `mixups` are the people quotle.info's fact-check says this quote gets wrongly credited to (Story.mixupNames).
    mutating func guess(_ author: String, library: Library, mixups: [String] = []) -> Outcome {
        guard !over else { return .over }
        if alreadyGuessed(author) { return .alreadyGuessed(author) }
        if author != quote.author && mixups.contains(author) {
            if !mixupsSpotted.contains(author) { mixupsSpotted.append(author) }
            return .mixup(author)
        }
        guard let them = library.profile(of: author) else { return .over }
        let correct = author == quote.author
        let categoryMatch = library.author(author, hasCategory: quote.category)
        let g = Guess(author: author, correct: correct, gender: them.gender,
                      category: categoryMatch ? quote.category : them.category, period: them.period,
                      genderMatch: them.gender == quote.gender, categoryMatch: categoryMatch, periodMatch: them.period == quote.period)
        guesses.append(g)
        if correct { return .right(g) }
        if mode == .easy && triesLeft > 0 {
            // The website's order: after the third miss the list keeps only the answer's era, then the clues trim it.
            let answer = quote
            if triesLeft == 1 && answer.location != nil { keepOnly(library) { library.profile(of: $0)?.period == answer.period } }
            trim(by: them, library: library)
        }
        return .wrong(g)
    }

    /// filterAuthorDropdown: keep only people who match on everything this guess matched.
    private mutating func trim(by them: Quote, library: Library) {
        let quote = self.quote
        let genderMatch = them.gender == quote.gender
        let categoryMatch = library.author(them.author, hasCategory: quote.category)
        let periodMatch = them.period == quote.period
        keepOnly(library) { a in
            guard let p = library.profile(of: a) else { return false }
            if genderMatch && p.gender != quote.gender { return false }
            if categoryMatch && !library.author(a, hasCategory: quote.category) { return false }
            if periodMatch && p.period != quote.period { return false }
            return true
        }
    }

    private mutating func keepOnly(_ library: Library, _ keep: (String) -> Bool) {
        eligible = (eligible ?? library.authors).filter(keep)
    }

    // MARK: Quills (the website's tokens)

    static let firstLetterCost = 1
    static let narrowCost = 2

    mutating func useFirstLetter() -> Bool {
        guard !over, !firstLetterUsed else { return false }
        firstLetterUsed = true
        return true
    }

    /// "It's one of these five": four other people, picked at random, and the answer.
    mutating func useNarrow(library: Library, using rng: inout some RandomNumberGenerator) -> Bool {
        guard !over, !narrowUsed else { return false }
        narrowUsed = true
        let others = library.authors.filter { $0 != quote.author }.shuffled(using: &rng).prefix(4)
        let five = (Array(others) + [quote.author]).shuffled(using: &rng)
        narrowList = five
        eligible = five
        return true
    }

    mutating func giveUp() {
        guard !over else { return }
        gaveUp = true
    }

    // MARK: Results, in the website's Game Shelf shapes (reportToGameShelf)

    /// 🟥 per wrong try, 🟩 for the right one, ⬜ unused. A give-up is four 🟥.
    var grid: String {
        (0..<Quotle.tries).map { i in
            if i < attempts - 1 { return "🟥" }
            if i == attempts - 1 { return won ? "🟩" : "🟥" }
            return "⬜"
        }.joined()
    }

    var scoreLine: String {
        if won { return "\(attempts)/\(Quotle.tries)" }
        if gaveUp { return "🏳️ \(guesses.count)/\(Quotle.tries)" }
        return "X/\(Quotle.tries)"
    }

    var resultEmoji: String { won ? (attempts == 1 ? "🎯" : "✅") : (gaveUp ? "🏳️" : "❌") }

    func shareText(streak: Int) -> String {
        var s = "💬 Quotle #\(quote.number) \(resultEmoji)\n\(scoreLine) \(grid)"
        s += "\nDifficulty: \(quote.difficulty)/10"
        s += "\n\(mode == .hard ? "💪" : "📖") \(mode.label) Mode"
        if streak > 1 { s += " · 🔥\(streak)" }
        s += "\n\n\(Quotle.gameURL.absoluteString)"
        return s
    }

    var hintsUsed: Int { (firstLetterUsed ? 1 : 0) + (narrowUsed ? 1 : 0) }
}
