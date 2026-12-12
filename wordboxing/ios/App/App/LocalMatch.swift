import SwiftUI

/// A match played on this phone: against the computer (you're Red, it's Blue) or Pass & Play (two people, one phone).
/// Drives the Duel engine, the computer's moves, the hand-offs, and the record when it ends.
@MainActor
final class LocalMatch: ObservableObject {
    enum Kind: Equatable { case computer(Bot.Level), passPlay }

    enum Stage: Equatable {
        /// A corner picks its word (or plans three).
        case pick(Corner)
        /// "Pass to Blue. Eyes away." Then the stage to show once the next player holds to reveal.
        case handoff(to: Corner, then: Next)
        case fight
        case roundOver
        case matchOver
    }
    enum Next: Equatable { case pick, fight }

    /// What the last move did, for the screen to animate and announce.
    struct Beat: Equatable {
        var by: Corner
        var letter: Character?
        var hit: [Int]
        var id = UUID()
    }

    let kind: Kind
    @Published private(set) var duel: Duel
    @Published private(set) var stage: Stage
    @Published private(set) var beat: Beat?
    /// Pass & Play: after a move, the board waits for "Pass to …" so the next player doesn't see this one's word.
    @Published private(set) var waitingToPass = false
    @Published private(set) var result: MatchResult?
    @Published private(set) var savedToShelf = false
    /// Someone quit (in Pass & Play, either player).
    @Published private(set) var forfeited = false
    @Published private(set) var thinking = false

    private let store: Store
    private var bot: Bot?
    private var rng: SeededRNG
    private var oneLetterKO = false
    private var botTask: Task<Void, Never>?

    init(kind: Kind, mode: Mode, store: Store, seed: UInt64 = UInt64.random(in: 1...UInt64.max)) {
        self.kind = kind
        self.store = store
        rng = SeededRNG(seed: seed)
        switch kind {
        case .computer(let level):
            duel = Duel(mode: mode, red: "You", blue: level.name)
            bot = Bot(level: level)
        case .passPlay:
            duel = Duel(mode: mode, red: store.redName, blue: store.blueName)
        }
        stage = .pick(.red)
        if let bot { botPicks(bot) }
    }

    deinit { botTask?.cancel() }

    var isPassPlay: Bool { kind == .passPlay }
    /// Whose eyes the screen is for: always Red against the computer; the player whose turn it is in Pass & Play.
    var viewer: Corner {
        switch stage {
        case .pick(let c): return c
        case .handoff(let c, _): return c
        default: return isPassPlay ? duel.turn : .red
        }
    }

    // MARK: Picking

    func submit(word: String, for c: Corner) -> Bool {
        guard duel.pick(c, word) else { return false }
        afterPick(c)
        return true
    }

    func submit(plan: [String], for c: Corner) -> Bool {
        guard duel.plan(c, plan) else { return false }
        afterPick(c)
        return true
    }

    private func afterPick(_ c: Corner) {
        if duel.phase == .fight { startFight(); return }
        // Pass & Play: Blue's turn to pick, after a hand-off.
        if isPassPlay { stage = .handoff(to: c.other, then: .pick) }
    }

    private func botPicks(_ bot: Bot) {
        if duel.mode == .advanced && duel.round == 1 {
            _ = duel.plan(.blue, bot.pickPlan(using: &rng))
        } else if duel.blue.word.isEmpty {
            _ = duel.pick(.blue, bot.pickWord(using: &rng))
        }
    }

    private func startFight() {
        beat = nil
        waitingToPass = false
        if isPassPlay {
            stage = .handoff(to: duel.turn, then: .fight)
        } else {
            stage = .fight
            Haptics.shared.bell(); Sound.shared.bell()
            scheduleBot()
        }
    }

    func revealed() {
        guard case .handoff(let c, let next) = stage else { return }
        switch next {
        case .pick: stage = .pick(c)
        case .fight:
            stage = .fight
            if duel.guessCount == 0 { Haptics.shared.bell(); Sound.shared.bell() } else { Haptics.shared.yourTurn() }
        }
    }

    // MARK: Fighting

    /// The viewer jabs with a letter.
    func guess(_ letter: Character) {
        let c = duel.turn
        guard stage == .fight, !waitingToPass, isPassPlay || c == .red, let hit = duel.guess(c, letter) else { Haptics.shared.nope(); return }
        beat = Beat(by: c, letter: letter, hit: hit)
        if hit.isEmpty { Haptics.shared.whiff(); Sound.shared.whiff() } else { Haptics.shared.landed(hit.count); Sound.shared.hit() }
        if isPassPlay { waitingToPass = true } else { scheduleBot() }
    }

    /// The viewer throws the knockout.
    func solve(_ word: String) {
        let c = duel.turn
        guard stage == .fight, !waitingToPass, isPassPlay || c == .red else { return }
        let shown = duel[c].revealed.filter { $0 }.count
        guard let right = duel.solve(c, word) else { return }
        if right && shown <= 1 && c == .red { oneLetterKO = true }
        roundEnded(right ? c : c.other)
    }

    /// Pass & Play: hand the phone to the other corner.
    func pass() {
        guard waitingToPass else { return }
        waitingToPass = false
        stage = .handoff(to: duel.turn, then: .fight)
    }

    private func scheduleBot() {
        guard let bot, stage == .fight, duel.turn == .blue else { return }
        thinking = true
        botTask?.cancel()
        let delay = UInt64(Double.random(in: 0.9...1.6, using: &rng) * 1_000_000_000)
        botTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: ProcessInfo.processInfo.arguments.contains("-WordBoxingFast") ? 150_000_000 : delay)
            guard let self, !Task.isCancelled else { return }
            self.botMove(bot)
        }
    }

    private func botMove(_ bot: Bot) {
        thinking = false
        guard stage == .fight, duel.turn == .blue else { return }
        let move = bot.move(view: duel.view(of: .blue), guessed: duel.blue.guessed, mine: duel.blue.word,
                            danger: duel.damage(to: .blue), using: &rng)
        switch move {
        case .guess(let l):
            guard let hit = duel.guess(.blue, l) else { return }
            beat = Beat(by: .blue, letter: l, hit: hit)
            if !hit.isEmpty { Haptics.shared.hitTaken(); Sound.shared.taken() }
            Haptics.shared.yourTurn()
        case .solve(let w):
            guard let right = duel.solve(.blue, w) else { return }
            beat = Beat(by: .blue, letter: nil, hit: [])
            roundEnded(right ? .blue : .red)
        }
    }

    private func roundEnded(_ winner: Corner) {
        botTask?.cancel()
        thinking = false
        let mine = isPassPlay || winner == .red
        if mine { Haptics.shared.knockout(); Sound.shared.knockout() } else { Haptics.shared.lowTap(); Sound.shared.down() }
        if duel.over { finish() } else { stage = .roundOver }
    }

    func nextRound() {
        guard stage == .roundOver else { return }
        duel.nextRound()
        if duel.phase == .fight { startFight(); return }
        if let bot { botPicks(bot) }
        stage = isPassPlay ? .handoff(to: .red, then: .pick) : .pick(.red)
    }

    func forfeit() {
        botTask?.cancel()
        forfeited = true
        duel.forfeit(isPassPlay ? duel.turn : .red)
        finish(forfeit: true)
    }

    // MARK: The end

    private func finish(forfeit: Bool = false) {
        stage = .matchOver
        guard result == nil else { return }
        let won = duel.winner == .red
        let r = MatchResult(kind: kind == .passPlay ? .passPlay : .computer(bot!.level), mode: duel.mode, won: won,
                            myWins: duel.red.wins, theirWins: duel.blue.wins, opponent: duel.blue.name,
                            forfeit: forfeit && !won, oneLetterKO: oneLetterKO)
        result = r
        store.stats.record(r)
        let payload = ShelfStore.payload(for: r, stats: store.stats, version: AppInfo.version)
        savedToShelf = ShelfStore.save(payload) && ShelfStore.has(payload)
        GameCenter.shared.report(r, stats: store.stats, rating: nil)
    }

    /// A rematch with the same corners and mode.
    func rematch() -> LocalMatch { LocalMatch(kind: kind, mode: duel.mode, store: store) }
}

extension Duel {
    var guessCount: Int { red.guessed.count + blue.guessed.count }
}
