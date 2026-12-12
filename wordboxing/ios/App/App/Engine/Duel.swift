import Foundation

/// One corner of a match.
struct Side: Codable, Equatable {
    var name: String
    /// This round's secret word ("" until picked).
    var word = ""
    /// Advanced mode: the three words, one per round.
    var plan: [String] = []
    /// What this corner has uncovered in the OTHER corner's word, by position.
    var revealed = [Bool](repeating: false, count: Rules.length)
    /// Letters this corner has guessed this round, in order.
    var guessed: [Character] = []
    var wins = 0

    enum CodingKeys: String, CodingKey { case name, word, plan, revealed, guessed, wins }
    init(name: String) { self.name = name }
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        word = try c.decode(String.self, forKey: .word)
        plan = try c.decode([String].self, forKey: .plan)
        revealed = try c.decode([Bool].self, forKey: .revealed)
        guessed = Array(try c.decode(String.self, forKey: .guessed))
        wins = try c.decode(Int.self, forKey: .wins)
    }
    func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name); try c.encode(word, forKey: .word); try c.encode(plan, forKey: .plan)
        try c.encode(revealed, forKey: .revealed); try c.encode(String(guessed), forKey: .guessed); try c.encode(wins, forKey: .wins)
    }
}

/// How a round ended.
enum RoundEnd: String, Codable { case solved, wrongSolve, forfeit }

/// A whole match played on this phone (against the computer, or Pass & Play): best of three rounds. Corner-based, like
/// the website's Firebase game, so the same rules serve every way to play. No UI.
struct Duel: Codable, Equatable {
    enum Phase: Codable, Equatable {
        /// Words are being picked: one or both corners still need theirs.
        case picking
        case fight
        case roundOver(winner: Corner, how: RoundEnd)
        case matchOver(winner: Corner, how: RoundEnd)
    }

    var mode: Mode
    var round = 1
    var red: Side
    var blue: Side
    var phase: Phase = .picking
    /// Whose swing it is during a fight.
    var turn: Corner = .red

    init(mode: Mode, red: String, blue: String) {
        self.mode = mode
        self.red = Side(name: red)
        self.blue = Side(name: blue)
    }

    subscript(c: Corner) -> Side {
        get { c == .red ? red : blue }
        set { if c == .red { red = newValue } else { blue = newValue } }
    }

    var over: Bool { if case .matchOver = phase { return true }; return false }
    var winner: Corner? {
        switch phase { case .matchOver(let w, _), .roundOver(let w, _): return w; default: return nil }
    }

    func needsWord(_ c: Corner) -> Bool {
        guard phase == .picking else { return false }
        return mode == .advanced && round == 1 ? self[c].plan.count < 3 : self[c].word.isEmpty
    }

    // MARK: Picking

    /// Beginner: a corner's word for this round. Returns false if it isn't a word or is a blocked word.
    @discardableResult
    mutating func pick(_ c: Corner, _ word: String) -> Bool {
        let w = word.uppercased()
        guard phase == .picking, Words.canPick(w) else { return false }
        self[c].word = w
        startIfReady()
        return true
    }

    /// Advanced: a corner's three words. Returns false if the plan breaks a rule.
    @discardableResult
    mutating func plan(_ c: Corner, _ words: [String]) -> Bool {
        let ws = words.map { $0.uppercased() }
        guard phase == .picking, ws.count == 3, Rules.checkPlan(ws).ok else { return false }
        self[c].plan = ws
        self[c].word = ws[round - 1]
        startIfReady()
        return true
    }

    private mutating func startIfReady() {
        guard !red.word.isEmpty, !blue.word.isEmpty else { return }
        red.revealed = Rules.freeReveals(mine: red.word, theirs: blue.word)
        blue.revealed = Rules.freeReveals(mine: blue.word, theirs: red.word)
        red.guessed = []; blue.guessed = []
        turn = Rules.firstTurn(red: red.word, blue: blue.word)
        phase = .fight
    }

    // MARK: Fighting

    /// The corner whose turn it is guesses a letter. Returns the positions uncovered (empty for a miss), or nil if the
    /// guess isn't allowed (not this corner's turn, or the letter was already tried).
    @discardableResult
    mutating func guess(_ c: Corner, _ letter: Character) -> [Int]? {
        let l = Character(letter.uppercased())
        guard phase == .fight, c == turn, Rules.alphabet.contains(l), !self[c].guessed.contains(l) else { return nil }
        self[c].guessed.append(l)
        var rev = self[c].revealed
        let hit = Rules.reveal(l, in: self[c.other].word, revealed: &rev)
        self[c].revealed = rev
        turn = c.other
        return hit
    }

    /// The corner whose turn it is throws the knockout. Right: it wins the round. Wrong: it loses the round.
    @discardableResult
    mutating func solve(_ c: Corner, _ word: String) -> Bool? {
        guard phase == .fight, c == turn, word.count == Rules.length else { return nil }
        let right = word.uppercased() == self[c.other].word
        endRound(winner: right ? c : c.other, how: right ? .solved : .wrongSolve)
        return right
    }

    /// A corner gives up the match.
    mutating func forfeit(_ c: Corner) {
        guard !over else { return }
        self[c].wins = 0
        self[c.other].wins = Rules.winsNeeded
        phase = .matchOver(winner: c.other, how: .forfeit)
    }

    private mutating func endRound(winner: Corner, how: RoundEnd) {
        self[winner].wins += 1
        phase = self[winner].wins >= Rules.winsNeeded ? .matchOver(winner: winner, how: how) : .roundOver(winner: winner, how: how)
    }

    /// After a round's result: the next round. Beginner asks both corners for new words; Advanced uses the plan.
    mutating func nextRound() {
        guard case .roundOver = phase else { return }
        round += 1
        for c in Corner.allCases {
            self[c].revealed = [Bool](repeating: false, count: Rules.length)
            self[c].guessed = []
            self[c].word = mode == .advanced && self[c].plan.count >= round ? self[c].plan[round - 1] : ""
        }
        phase = .picking
        startIfReady()
    }

    // MARK: What a corner sees

    /// Their word as this corner sees it: the letter where uncovered, nil where hidden.
    func view(of c: Corner) -> [Character?] {
        let w = Array(self[c.other].word)
        return (0..<Rules.length).map { i in i < w.count && self[c].revealed[i] ? w[i] : nil }
    }

    /// Positions of their word this corner got free (shared letters), as opposed to uncovered by guessing.
    func free(for c: Corner) -> [Bool] {
        guard !self[c].word.isEmpty, !self[c.other].word.isEmpty else { return [Bool](repeating: false, count: Rules.length) }
        return Rules.freeReveals(mine: self[c].word, theirs: self[c.other].word)
    }

    /// How many letters of this corner's own word the other corner has uncovered.
    func damage(to c: Corner) -> Int { self[c.other].revealed.filter { $0 }.count }
}
