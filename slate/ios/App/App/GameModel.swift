import SwiftUI

/// Runs a game on screen: turns the rules' instant steps into the paced, animated sequence the player sees, with the
/// matching haptics, and handles what happens when a game ends (stats, Game Shelf, Game Center, the reminder).
@MainActor
final class GameModel: ObservableObject {
    enum Flash { case right, wrong, notAWord }
    enum Screen: Equatable { case playing, finished }

    @Published private(set) var game: Game
    @Published var selected: Spot?
    @Published private(set) var flash: [Int: Flash] = [:]
    /// When each newly shown letter should chalk in, so a cascade ripples instead of appearing at once.
    @Published private(set) var appearDelay: [Spot: Double] = [:]
    @Published private(set) var toast: Toast?
    @Published private(set) var busy = false
    @Published var showFinish = false
    @Published private(set) var celebrate = 0
    @Published private(set) var standing: GameCenter.Standing?
    @Published private(set) var savedForShelf = false

    /// A message. With `detail` it is a big card in the middle of the screen (a checked word that was wrong), so the
    /// difference between a made-up word (free) and a wrong real word (+1) can't be missed.
    struct Toast: Equatable, Identifiable { let id = UUID(); let text: String; let tone: Tone; var detail: String? = nil; enum Tone { case info, good, bad } }

    let store: Store
    private let haptics = Haptics.shared
    private var toastTask: Task<Void, Never>?
    private var depth = 0
    /// The last square a letter went into, for Delete when nothing is picked.
    private var lastTyped: Spot?

    init(store: Store, today: DayKey = GameModel.startDay) {
        self.store = store
        if let done = store.finishedGame(for: today) {
            game = done
        } else if let g = store.gameInProgress(for: today) {
            game = g
        } else {
            game = .daily(today, mode: store.mode)
        }
        savedForShelf = ShelfStore.has(today)
    }

    /// Today, or a fixed day for the automatic tap test (debug builds only).
    nonisolated static var startDay: DayKey {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-SlateDay"), i + 1 < args.count, let d = DayKey(string: args[i + 1]) { return d }
        #endif
        return .today
    }

    var isPractice: Bool { game.practice }
    var hasStarted: Bool { game.consonantCount > 0 || game.wordsCompleted > 0 || game.cells.joined().contains { $0.kind == .guess } }

    /// A new day began while the app was open: move to it unless a game is under way.
    func refreshDay() {
        let today = GameModel.startDay
        guard !isPractice, game.day != today, game.over || !hasStarted else { return }
        load(.daily(today, mode: store.mode))
    }

    func load(_ g: Game) {
        game = g; selected = nil; flash = [:]; appearDelay = [:]; showFinish = false; standing = nil
        savedForShelf = ShelfStore.has(g.day)
    }

    func startPractice(_ day: DayKey) { load(.daily(day, mode: store.mode, practice: true)) }

    func backToToday() {
        let today = GameModel.startDay
        load(store.finishedGame(for: today) ?? store.gameInProgress(for: today) ?? .daily(today, mode: store.mode))
    }

    // MARK: Opening from the Game Shelf app

    /// The link the Game Shelf app opens Slate with: gameshelf-slate://today (servicehouse ios-apps.md section 11).
    nonisolated static let linkScheme = "gameshelf-slate"

    nonisolated static func opensToday(_ url: URL) -> Bool {
        url.scheme?.lowercased() == linkScheme && url.host?.lowercased() == "today"
    }

    /// Opens today's puzzle for gameshelf-slate://today. Already on it: leaves it as it is (a game under way keeps going).
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard Self.opensToday(url) else { return false }
        if isPractice || game.day != GameModel.startDay { backToToday() }
        return true
    }

    /// Changes Easy/Hard for a game nobody has touched yet.
    func setMode(_ m: Mode) {
        store.mode = m
        if !hasStarted && !game.over { load(Game.daily(game.day, mode: m, practice: game.practice)) }
    }

    // MARK: Input

    func tap(_ s: Spot) {
        guard !busy else { return }
        if game.canSelect(s), game.cells[s.row][s.col].kind == .guess {
            // Tapping a letter you placed takes it back out, and picks that square for the next letter.
            game.erase(at: s)
            selected = game.canSelect(s) ? s : nil
            haptics.select()
            persist()
        } else if game.canSelect(s) {
            selected = (selected == s) ? nil : s
            haptics.select()
        } else if game.over {
            showFinish = true
        }
    }

    func tapKey(_ letter: Character) {
        guard !busy, !game.over else { return }
        guard game.canPlace(letter) else { say("\(letter) is already showing.", .info); haptics.nudge(); return }
        guard let s = selected else { say("Pick a square first, or hold \(letter) to show it everywhere.", .info); haptics.nudge(); return }
        let full = game.place(letter, at: s)
        lastTyped = s
        appearDelay[s] = 0
        haptics.place()
        selected = nextSquare(after: s)
        if full { selected = nil; Task { await settle(s.row) } } else { persist() }
    }

    func holdKey(_ letter: Character) {
        guard !busy, !game.over else { return }
        guard let filled = game.reveal(letter) else { say("\(letter) is already showing.", .info); return }
        haptics.reveal()
        if let s = selected, filled.contains(s) { selected = nil }
        ripple(filled, start: 0.05)
        say(filled.isEmpty ? "Word Cost +1 · no \(letter) left to show" : "Word Cost +1 · showed \(filled.count) × \(letter)", .bad)
        if game.over { finish(); return }
        persist()
        Task {
            try? await Task.sleep(for: .milliseconds(300 + 60 * filled.count))
            for r in game.fullRows { await settle(r) }
        }
    }

    // MARK: A hardware keyboard (GameView.keyPress)

    /// A typed letter: fills the gold square, picking the first open square when none is picked. With `clue` (Shift),
    /// shows it in every word, as holding its key does.
    func keyLetter(_ letter: Character, clue: Bool) {
        guard !busy, !game.over else { return }
        if Slate.isVowel(letter) { say("The vowels are already on the board.", .info); return }
        if clue { holdKey(letter); return }
        if selected == nil { selected = firstOpen(from: 0) }
        tapKey(letter)
    }

    /// Delete: takes the last letter typed in this word back out, and picks its square.
    func keyErase() {
        guard !busy, !game.over else { return }
        let row = selected?.row ?? lastTyped?.row
        guard let row else { return }
        let before = (selected?.row == row ? selected!.col : Slate.wordLength) - 1
        let cols = Array(stride(from: before, through: 0, by: -1)) + Array(stride(from: Slate.wordLength - 1, to: before, by: -1))
        guard let c = cols.first(where: { game.cells[row][$0].kind == .guess }) else { return }
        let s = Spot(row: row, col: c)
        game.erase(at: s)
        selected = s
        haptics.select()
        persist()
    }

    /// Return: the first open square of the next word that isn't solved. Once the game is over, the results.
    func keyReturn() {
        guard !busy else { return }
        if game.over { showFinish = true; return }
        selected = firstOpen(from: (selected?.row ?? -1) + 1) ?? selected
    }

    /// The arrow keys: move the gold square to the next square that can take a letter, that way.
    func keyMove(rows dr: Int, cols dc: Int) {
        guard !busy, !game.over else { return }
        guard var s = selected ?? firstOpen(from: 0) else { return }
        if selected == nil { selected = s; return }
        for _ in 0..<(Slate.wordCount * Slate.wordLength) {
            s = Spot(row: (s.row + dr + Slate.wordCount) % Slate.wordCount, col: (s.col + dc + Slate.wordLength) % Slate.wordLength)
            if game.canSelect(s) { selected = s; haptics.select(); return }
        }
    }

    /// The first empty square of the first unsolved word from `row` on, wrapping round.
    private func firstOpen(from row: Int) -> Spot? {
        for i in 0..<Slate.wordCount {
            let r = (row + i) % Slate.wordCount
            for c in 0..<Slate.wordLength where game.canSelect(Spot(row: r, col: c)) && game.cells[r][c].kind == .empty {
                return Spot(row: r, col: c)
            }
        }
        return nil
    }

    /// The next square to fill in the same word, so letters can be typed one after another.
    private func nextSquare(after s: Spot) -> Spot? {
        for c in (s.col + 1)..<Slate.wordLength where game.canSelect(Spot(row: s.row, col: c)) && game.cells[s.row][c].kind == .empty {
            return Spot(row: s.row, col: c)
        }
        for c in 0..<s.col where game.canSelect(Spot(row: s.row, col: c)) && game.cells[s.row][c].kind == .empty {
            return Spot(row: s.row, col: c)
        }
        return nil
    }

    // MARK: Checking words, paced for the eye

    private func settle(_ row: Int) async {
        guard !game.over, !game.isSolved(row), game.isFull(row) else { return }
        depth += 1
        busy = true
        defer { depth -= 1; busy = depth > 0 }
        switch game.check(row) {
        case .right:
            flash[row] = .right
            haptics.solved()
            try? await Task.sleep(for: .milliseconds(380))
            let wordScore = game.consonantCount
            let freed = game.complete(row)
            flash[row] = nil
            ripple(freed, start: 0.15)
            say("\(game.words[row]) solved · +\(wordScore)", .good)
            if game.over { finish(); return }
            persist()
            if !freed.isEmpty { try? await Task.sleep(for: .milliseconds(450 + 60 * freed.count)) }
            for r in game.fullRows { await settle(r) }
        case .wrong:
            game.penalize(row)
            flash[row] = .wrong
            haptics.wrong()
            say("Real word, wrong answer", .bad, detail: "Word Cost +1")
            try? await Task.sleep(for: .milliseconds(800))
            flash[row] = nil
            if game.over { finish(); return }
            game.clearGuesses(row)
            persist()
            for r in game.fullRows { await settle(r) }
        case .notAWord:
            flash[row] = .notAWord
            haptics.notAWord()
            say("Not a real word", .info, detail: "No cost. Try another word.")
            try? await Task.sleep(for: .milliseconds(800))
            flash[row] = nil
            game.clearGuesses(row)
            persist()
            for r in game.fullRows { await settle(r) }
        }
    }

    private func ripple(_ spots: [Spot], start: Double) {
        let ordered = spots.sorted { ($0.row, $0.col) < ($1.row, $1.col) }
        for (i, s) in ordered.enumerated() {
            let delay = start + Double(i) * 0.06
            appearDelay[s] = delay
            Task { try? await Task.sleep(for: .seconds(delay)); haptics.tick(i) }
        }
    }

    // MARK: The end

    private func finish() {
        selected = nil
        if game.practice {
            store.practiceStats.record(game)
        } else {
            store.stats.record(game)
            store.saveFinished(game)
            savedForShelf = ShelfStore.save(ShelfStore.payload(for: game, stats: store.stats, version: AppInfo.version))
            // Game Center signs in once the results sheet is up (resultsShown), not now: Apple's sign-in screen
            // presented first would stop the sheet from appearing. The score goes once signed in.
            let finished = game, stats = store.stats
            pendingGameCenter = { [weak self] in
                GameCenter.shared.report(finished, stats: stats)
                Task { self?.standing = await GameCenter.shared.todayStanding(mode: finished.mode) }
            }
            Task { await Reminders.shared.reschedule(playedToday: true, streak: store.stats.currentStreak) }
        }
        if game.won {
            haptics.win()
            celebrate += 1
            Task { try? await Task.sleep(for: .milliseconds(900)); showFinish = true }
        } else {
            haptics.lose()
            say(game.lossReason ?? "Game over", .bad)
            Task { try? await Task.sleep(for: .milliseconds(2500)); showFinish = true }
        }
    }

    private var pendingGameCenter: (() -> Void)?

    /// Called when the results sheet appears: signs in to Game Center (Apple's screen and the name card then show
    /// over the results) and sends the finished game.
    func resultsShown() {
        guard let send = pendingGameCenter else { return }
        pendingGameCenter = nil
        Task {
            try? await Task.sleep(for: .milliseconds(600))   // let the sheet finish sliding up
            GameCenter.shared.signIn(then: send)
        }
    }

    var streak: Int { store.stats.liveStreak() }

    var shareText: String { game.shareText(streak: game.practice ? 0 : store.stats.currentStreak) }

    #if DEBUG
    /// Debug-only, for App Store screenshots: solves `before` words, shows `clues` letters, then solves `after` more, as a player would.
    func playDemo(before: Int, clues: Int, after: Int) {
        func solve(_ n: Int) {
            var done = 0
            for r in 0..<Slate.wordCount where done < n && !game.isSolved(r) && !game.over {
                for c in 0..<Slate.wordLength where game.cells[r][c].kind == .empty {
                    game.place(game.answer(r)[c], at: Spot(row: r, col: c))
                }
                if game.isFull(r), game.check(r) == .right { _ = game.complete(r); done += 1 }
            }
        }
        solve(before)
        var shown = 0
        for r in 0..<Slate.wordCount where !game.isSolved(r) {
            for ch in game.words[r] where shown < clues && !Slate.isVowel(ch) {
                if let spots = game.reveal(ch), !spots.isEmpty { shown += 1 }
            }
        }
        solve(after)
        // A signed build saves for Game Shelf; the unsigned screenshot build can't reach the shared folder.
        if game.over { finish(); savedForShelf = true } else { persist() }
    }
    #endif

    private func persist() { if !game.practice { store.saveInProgress(game) } }

    func say(_ text: String, _ tone: Toast.Tone, detail: String? = nil) {
        toast = Toast(text: text, tone: tone, detail: detail)
        toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(for: .seconds(2.4)); if !Task.isCancelled { toast = nil } }
    }
}
