import SwiftUI

/// Runs a game on screen: turns the rules' instant steps into the paced sequence the player sees, with the matching
/// haptics, and handles what happens when a game ends (stats, quills, Game Shelf, Game Center, the reminder).
@MainActor
final class GameModel: ObservableObject {
    @Published private(set) var game: Game
    @Published private(set) var toast: Toast?
    @Published var showFinish = false
    @Published var showPicker = false
    /// What's typed in the list's search box and who's picked there. Kept here, not in the list, so turning an iPad
    /// (which moves the list from its sheet to beside the quote) loses neither.
    @Published var query = ""
    @Published private(set) var chosen: String?
    /// What was typed when `chosen` was picked: once it changes, Return picks again instead of guessing.
    private var chosenFor = ""
    @Published var mixup: String?
    /// The newest guess whose clue tiles are turning over, and how many have turned.
    @Published private(set) var flipping: (guess: Guess, shown: Int)?
    @Published private(set) var celebrate = 0
    @Published private(set) var standing: GameCenter.Standing?
    @Published private(set) var savedForShelf = false
    @Published private(set) var quillsEarned = 0
    @Published private(set) var story: Story?
    @Published private(set) var storyLoading = false
    /// Bumped when a new quote should ink in word by word.
    @Published private(set) var inkKey = 0
    /// The quote that has already been written in, so turning an iPad doesn't write it in again.
    var inkedKey = -1

    struct Toast: Equatable, Identifiable { let id = UUID(); let text: String; let tone: Tone; enum Tone { case info, good, bad } }

    let store: Store
    let source: QuoteSource
    private let haptics = Haptics.shared
    private var toastTask: Task<Void, Never>?
    private var rng = SystemRandomNumberGenerator()

    init(store: Store, source: QuoteSource, today: DayKey = GameModel.startDay) {
        self.store = store
        self.source = source
        if let done = store.finishedGame(for: today) {
            game = done
        } else if let g = store.gameInProgress(for: today) {
            game = g
        } else {
            game = .daily(today, library: source.library, mode: store.mode)
        }
        savedForShelf = ShelfStore.has(today)
        Task { await loadStory() }
    }

    /// Today, or a fixed day for the automatic tap test (debug builds only).
    nonisolated static var startDay: DayKey {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-QuotleDay"), i + 1 < args.count, let d = DayKey(string: args[i + 1]) { return d }
        #endif
        return .today
    }

    var library: Library { source.library }
    var isPractice: Bool { game.practice }
    var hasStarted: Bool { game.hasStarted }
    /// The quote's own page on quotle.info, once the game is over (it names the answer).
    var finishedQuotePage: URL? {
        guard game.over, let slug = game.quote.slug ?? library.quote(number: game.quote.number)?.slug else { return nil }
        return Quotle.pageURL(slug: slug)
    }
    var streak: Int { store.stats.liveStreak() }
    var shareText: String { game.shareText(streak: game.practice ? 0 : store.stats.currentStreak) }

    /// gameshelf-quotle://today, from the Game Shelf app: today's quote, wherever you were (a practice day, another day).
    func openToday() {
        let today = GameModel.startDay
        showPicker = false
        guard isPractice || game.day != today else { return }
        if let done = store.finishedGame(for: today) { load(done) }
        else if let g = store.gameInProgress(for: today) { load(g) }
        else { load(.daily(today, library: library, mode: store.mode)) }
    }

    /// A new day began while the app was open: move to it unless a game is under way.
    func refreshDay() {
        let today = GameModel.startDay
        guard !isPractice, game.day != today, game.over || !game.hasStarted else { return }
        load(.daily(today, library: library, mode: store.mode))
    }

    func load(_ g: Game) {
        game = g; showFinish = false; standing = nil; mixup = nil; flipping = nil; quillsEarned = 0; story = nil
        savedForShelf = ShelfStore.has(g.day)
        clearPick()
        inkKey += 1
        Task { await loadStory() }
    }

    func startPractice(_ day: DayKey) { load(.daily(day, library: library, mode: store.mode, practice: true)) }

    func backToToday() {
        let today = GameModel.startDay
        load(store.finishedGame(for: today) ?? store.gameInProgress(for: today) ?? .daily(today, library: library, mode: store.mode))
    }

    /// Changes Easy/Hard for a game nobody has touched yet.
    func setMode(_ m: Mode) {
        store.mode = m
        if !game.hasStarted && !game.over { game = Game.daily(game.day, library: library, mode: m, practice: game.practice) }
    }

    private func loadStory() async {
        let q = game.quote
        storyLoading = true
        let s = await source.story(for: q)
        if game.quote == q { story = s; storyLoading = false }
    }

    // MARK: Guessing

    func openPicker() {
        guard !game.over else { showFinish = true; return }
        haptics.select()
        clearPick()
        showPicker = true
    }

    struct Era: Identifiable { let id: String; let names: [String] }

    /// Everyone the list shows for what's typed, in its order: by era, then by name.
    var listed: [Era] {
        let typed = query.trimmingCharacters(in: .whitespaces)
        let all = game.candidates(library)
        let shown = typed.isEmpty ? all : all.filter { $0.localizedStandardContains(typed) }
        let groups = Dictionary(grouping: shown) { library.profile(of: $0)?.period ?? "2000s" }
        return Theme.eras.compactMap { era in groups[era].map { Era(id: era, names: $0) } }
    }

    private func clearPick() { query = ""; chosen = nil; chosenFor = "" }

    /// Tapping someone in the list picks them; tapping again unpicks.
    func pick(_ name: String) {
        guard !game.alreadyGuessed(name) else { say("You already guessed \(name).", .info); haptics.nudge(); return }
        chosen = chosen == name ? nil : name
        chosenFor = query
        haptics.select()
    }

    // MARK: A hardware keyboard. The search box is the system's own, so letters and Delete need nothing from us.

    /// Return: picks the first match for what's typed, and guesses once someone is picked.
    func keyReturn() {
        if mixup != nil { mixup = nil; return }
        guard !game.over, flipping == nil else { return }
        let open = listed.flatMap(\.names).filter { !game.alreadyGuessed($0) }
        if let chosen, chosenFor == query { guess(chosen); return }
        guard !query.trimmingCharacters(in: .whitespaces).isEmpty, let first = open.first else { haptics.nudge(); return }
        chosen = first; chosenFor = query
        haptics.select()
    }

    /// Up and down arrows: move the pick through the list, past anyone already guessed.
    func keyMove(_ step: Int) {
        let open = listed.flatMap(\.names).filter { !game.alreadyGuessed($0) }
        guard !open.isEmpty else { return }
        if let chosen, let i = open.firstIndex(of: chosen) { self.chosen = open[min(open.count - 1, max(0, i + step))] }
        else { chosen = step > 0 ? open.first : open.last }
        chosenFor = query
        haptics.select()
    }

    func guess(_ author: String) {
        guard flipping == nil else { return }
        showPicker = false
        clearPick()
        switch game.guess(author, library: library, mixups: source.mixups(for: game.quote)) {
        case .over:
            showFinish = true
        case .alreadyGuessed(let a):
            haptics.nudge(); say("You already guessed \(a).", .info)
        case .mixup(let a):
            haptics.mixup()
            persist()
            Task { try? await Task.sleep(for: .milliseconds(350)); mixup = a }
        case .wrong(let g):
            haptics.pick()
            persist()
            Task { await turnTiles(g) }
        case .right(let g):
            haptics.pick()
            Task { await turnTiles(g); finish() }
        }
    }

    /// The three clue tiles turn over one by one, each with its own feel.
    private func turnTiles(_ g: Guess) async {
        flipping = (g, 0)
        for (i, match) in [g.genderMatch, g.categoryMatch, g.periodMatch].enumerated() {
            try? await Task.sleep(for: .milliseconds(i == 0 ? 250 : 330))
            withAnimation(.spring(duration: 0.45)) { flipping = (g, i + 1) }
            haptics.clue(g.correct || match)
        }
        try? await Task.sleep(for: .milliseconds(300))
        flipping = nil
        if !g.correct {
            haptics.wrong()
            if game.over { finish(); return }
            if game.showsPlace && game.misses == 3 { say("New clue: where they lived", .info) }
            else if game.showsFact && game.misses == 2 { say("New clue: a fact about them", .info) }
            else { say("\(game.triesLeft) \(game.triesLeft == 1 ? "try" : "tries") left", .bad) }
        }
    }

    // MARK: Quills

    func spendFirstLetter() {
        guard store.quills >= Game.firstLetterCost else { haptics.nudge(); say("Not enough quills. Win a day to earn more.", .info); return }
        guard game.useFirstLetter() else { return }
        store.quills -= Game.firstLetterCost
        haptics.spend()
        persist()
    }

    func spendNarrow() {
        guard store.quills >= Game.narrowCost else { haptics.nudge(); say("Not enough quills. Win a day to earn more.", .info); return }
        guard game.useNarrow(library: library, using: &rng) else { return }
        store.quills -= Game.narrowCost
        if let chosen, !game.candidates(library).contains(chosen) { clearPick() }
        haptics.spend()
        persist()
    }

    func giveUp() {
        game.giveUp()
        finish()
    }

    // MARK: The end

    /// What to send Game Center once the results are on screen (set by finish, run by resultsShown).
    private var pendingGameCenter: (() -> Void)?

    /// The results sheet appeared: now Game Center may sign in (and show Apple's screen, if it needs to).
    func resultsShown() {
        guard let pending = pendingGameCenter else { return }
        pendingGameCenter = nil
        Task { try? await Task.sleep(for: .milliseconds(600)); pending() }
    }

    private func finish() {
        showPicker = false
        if game.practice {
            store.practiceStats.record(game)
            let g = game, stats = store.stats
            pendingGameCenter = { GameCenter.shared.finished(g, stats: stats) }  // signs in; a practice game sends no score
        } else {
            store.stats.record(game)
            store.saveFinished(game)
            quillsEarned = Quills.reward(for: game, streak: store.stats.currentStreak)
            store.quills += quillsEarned
            savedForShelf = ShelfStore.save(ShelfStore.payload(for: game, stats: store.stats, version: AppInfo.version))
            Task { await Reminders.shared.reschedule(playedToday: true, streak: store.stats.currentStreak) }
            let mode = game.mode
            // Game Center signs in after the first finished game, not at launch (David, 2026-12-09), and only once the
            // results are up: Apple's sign-in screen shown first would stop SwiftUI showing them (Rungs; Slate PR 73).
            let g = game, stats = store.stats
            pendingGameCenter = { [weak self] in
                GameCenter.shared.finished(g, stats: stats) {
                    Task { self?.standing = await GameCenter.shared.todayStanding(mode: mode) }
                }
            }
        }
        if game.won {
            haptics.win(firstTry: game.attempts == 1)
            celebrate += 1
            Task { try? await Task.sleep(for: .milliseconds(1400)); showFinish = true }
        } else {
            haptics.lose()
            Task { try? await Task.sleep(for: .milliseconds(1200)); showFinish = true }
        }
    }

    private func persist() { if !game.practice { store.saveInProgress(game) } }

    func say(_ text: String, _ tone: Toast.Tone) {
        toast = Toast(text: text, tone: tone)
        toastTask?.cancel()
        toastTask = Task { try? await Task.sleep(for: .seconds(2.4)); if !Task.isCancelled { toast = nil } }
    }
}
