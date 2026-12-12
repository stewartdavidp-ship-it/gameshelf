import SwiftUI

/// Runs a game on screen: turns the rules' instant steps into the paced, animated sequence the player sees, with the
/// matching haptics, and handles what happens when a game ends (stats, Game Shelf, Game Center, the reminder).
@MainActor
final class GameModel: ObservableObject {
    enum Flash: Equatable { case right, wrong }

    @Published private(set) var game: Game
    /// The word picked in the pool, waiting for its partner.
    @Published var selected: Int?
    /// The rung the climb's light is on right now.
    @Published private(set) var light: Int?
    @Published private(set) var flash: [Int: Flash] = [:]
    /// Bumped for each cracked rung, so its shake plays.
    @Published private(set) var cracks: [Int: Int] = [:]
    /// What the last climb said, under the ladder until the next move.
    @Published private(set) var note: String?
    @Published private(set) var toast: Toast?
    @Published private(set) var busy = false
    @Published var showFinish = false
    /// The picture being held up big, while a finger rests on its tile.
    @Published var peek: String?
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
    @Published var showLadderQuestion = false
    @Published private(set) var celebrate = 0
    @Published private(set) var standing: GameCenter.Standing?
    @Published private(set) var savedForShelf = false

    struct Toast: Equatable, Identifiable { let id = UUID(); let text: String; let tone: Tone; enum Tone { case info, good, bad } }

    let store: Store
    private let haptics = Haptics.shared
    private var toastTask: Task<Void, Never>?

    init(store: Store, today: DayKey = GameModel.startDay) {
        self.store = store
        game = GameModel.todaysGame(store: store, today: today)
        savedForShelf = ShelfStore.has(today)
    }

    private static func todaysGame(store: Store, today: DayKey) -> Game {
        if let done = store.finishedGame(for: today) { return done }
        let fresh = Game.daily(today)
        return store.gameInProgress(for: today, puzzle: fresh.puzzle) ?? fresh
    }

    /// Today, or a fixed day for the automatic tests (debug builds only).
    nonisolated static var startDay: DayKey {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-RungsDay"), i + 1 < args.count, let d = DayKey(string: args[i + 1]) { return d }
        #endif
        return .today
    }

    var isPractice: Bool { game.practice }
    var isTutorial: Bool { game.tutorial }

    /// A new day began while the app was open: move to it unless a game is under way.
    func refreshDay() {
        let today = GameModel.startDay
        guard game.counts, game.day != today, game.over || !game.hasStarted else { return }
        load(GameModel.todaysGame(store: store, today: today))
    }

    /// New puzzles arrived from the website (PuzzleUpdates). The board changes only when it's today's daily puzzle, no
    /// move has been made, and the new file gives today a different puzzle (for example a word fixed in place).
    func puzzlesChanged() {
        guard game.counts, !game.over, !game.hasStarted, game.day == GameModel.startDay else { return }
        let fresh = GameModel.todaysGame(store: store, today: game.day)
        guard fresh.puzzle != game.puzzle || fresh.puzzleIndex != game.puzzleIndex else { return }
        load(fresh)
    }

    func load(_ g: Game) {
        withAnimation(.spring(duration: 0.35)) {
            game = g; selected = nil; flash = [:]; cracks = [:]; light = nil; note = nil
        }
        showFinish = false; showLadderQuestion = false; standing = nil
        savedForShelf = g.counts && ShelfStore.has(g.day)
    }

    func startPractice(_ day: DayKey) { load(.daily(day, practice: true)) }
    func startTutorial() { load(.tutorial(GameModel.startDay)) }
    func backToToday() { load(GameModel.todaysGame(store: store, today: GameModel.startDay)) }

    // MARK: Opening from the Game Shelf app

    /// What a `gameshelf-rungs://` link asks for (servicehouse ios-apps.md section 11).
    enum Link: Equatable { case today }

    static let scheme = "gameshelf-rungs"

    nonisolated static func link(_ url: URL) -> Link? {
        guard url.scheme?.lowercased() == scheme else { return nil }
        // gameshelf-rungs://today; a bare gameshelf-rungs:// also means today.
        switch (url.host ?? "").lowercased() {
        case "today", "": return .today
        default: return nil
        }
    }

    /// Bumped when a link opens today's puzzle, so the screen can close whatever sheet is up.
    @Published private(set) var openedFromLink = 0

    /// Opens what a `gameshelf-rungs://` link asks for. Returns false for a link Rungs doesn't know.
    @discardableResult
    func open(_ url: URL) -> Bool {
        guard GameModel.link(url) == .today else { return false }
        if game.day != GameModel.startDay || !game.counts { backToToday() }
        openedFromLink += 1
        return true
    }

    // MARK: Pairing words

    func tapWord(_ id: Int) {
        guard !busy else { return }
        if game.over { showFinish = true; return }
        guard game.free.contains(id) else { return }
        if selected == nil || selected == id {
            withAnimation(.spring(duration: 0.25)) { selected = selected == id ? nil : id }
            haptics.select()
        } else if let other = selected {
            pair(other, id)
        }
    }

    /// A word dragged onto another.
    func drop(_ id: Int, onto other: Int) {
        guard !busy, !game.over, game.free.contains(id), game.free.contains(other), id != other else { return }
        pair(id, other)
    }

    func pickedUp(_ id: Int) {
        guard !game.over, game.free.contains(id) else { return }
        haptics.select()
    }

    private func pair(_ a: Int, _ b: Int) {
        guard game.filledCount < Rungs.rungCount else {
            say("All four rungs are full. Take one apart first.", .info); haptics.nudge(); return
        }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) {
            game.pair(a, b)
            selected = nil
            note = nil
        }
        haptics.land()
        persist()
        if game.free.count == 2 {
            // The website stacks the last two words by itself (but doesn't climb).
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                guard game.free.count == 2 else { return }
                withAnimation(.spring(response: 0.42, dampingFraction: 0.78)) { _ = game.stackLastPair() }
                haptics.land()
                persist()
            }
        }
    }

    // MARK: Rungs

    func flip(_ rung: Int) {
        guard !busy else { return }
        if game.over { showFinish = true; return }
        guard game.rungs[rung] != nil else { return }
        withAnimation(.spring(duration: 0.3)) { _ = game.flip(rung) }
        haptics.soft()
        persist()
    }

    func takeApart(_ rung: Int) {
        guard !busy, !game.over else { return }
        withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
            if game.unstack(rung) { note = nil }
        }
        haptics.soft()
        persist()
    }

    func move(_ from: Int, to: Int) {
        guard !busy, !game.over else { return }
        withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) {
            if game.move(from, to: to) { note = nil }
        }
        persist()
    }

    /// A lifted rung crossed another: a detent click.
    func passed() { haptics.detent() }

    func resetBoard() {
        guard !busy, !game.over else { return }
        withAnimation(.spring(response: 0.45, dampingFraction: 0.8)) {
            if game.reset() { note = nil; selected = nil }
        }
        haptics.soft()
        persist()
    }

    // MARK: Hint and the hidden ladder

    func hintCharge(_ step: Int) { haptics.charge(step) }

    func useHint() {
        guard !busy, !game.over else { return }
        guard game.useHint() else { say("You've already got today's hint.", .info); haptics.nudge(); return }
        haptics.reveal()
        persist()
    }

    func guessLadder(_ choice: Int) {
        guard game.canGuessLadder else { return }
        if game.guessLadder(choice) {
            haptics.named()
            say("The ladder is \(game.puzzle.stackName).", .good)
            Task { try? await Task.sleep(for: .milliseconds(900)); showLadderQuestion = false }
        } else {
            haptics.wrong()
        }
        persist()
    }

    // MARK: Climbing, paced for the eye and the hand

    func climb() {
        guard !busy, game.canClimb else { return }
        busy = true
        selected = nil
        note = nil
        guard let result = game.climb() else { busy = false; return }
        Task {
            for rung in 0..<Rungs.rungCount {
                withAnimation(.easeOut(duration: 0.15)) { light = rung }
                try? await Task.sleep(for: .milliseconds(190))
                let right = result.pairOnRung[rung] != nil
                withAnimation(.spring(duration: 0.3)) { flash[rung] = right ? .right : .wrong }
                if right { haptics.rungRight(rung) } else {
                    haptics.rungWrong()
                    withAnimation(.linear(duration: 0.4)) { cracks[rung, default: 0] += 1 }
                }
                try? await Task.sleep(for: .milliseconds(170))
            }
            withAnimation(.easeOut(duration: 0.2)) { light = nil }
            try? await Task.sleep(for: .milliseconds(350))
            withAnimation(.easeOut(duration: 0.4)) { flash = [:] }
            busy = false
            if result.won || game.over { finish(); return }
            let n = result.pairOnRung.filter { $0 != nil }.count
            if result.allPairs {
                haptics.notYet()
                note = "All four pairs hold. \(result.inPlace) of 4 \(result.inPlace == 1 ? "is" : "are") on the right rung."
                if game.canGuessLadder { showLadderQuestion = true }
            } else {
                note = n == 0 ? "No pair holds yet. Tap ✕ or swipe a rung sideways to take it apart."
                    : "\(n) of 4 pairs hold. Cracked rungs belong with each other: tap ✕ or swipe sideways to take one apart."
            }
            persist()
        }
    }

    // MARK: The end

    private func finish() {
        selected = nil
        showLadderQuestion = false
        switch game.mode {
        case .practice:
            store.practiceStats.record(game)
        case .tutorial:
            store.tutorialDone = true
        case .daily:
            store.stats.record(game)
            store.saveFinished(game)
            savedForShelf = ShelfStore.save(ShelfStore.payload(for: game, stats: store.stats, version: AppInfo.version))
            Task { await Reminders.shared.reschedule(playedToday: true, streak: store.stats.currentStreak) }
            // The first finished game of a launch is when Rungs signs in to Game Center; the score goes once it has.
            let finished = game, stats = store.stats
            // Game Center signs in once the results sheet is up (resultsShown), not now: Apple's sign-in screen
            // presented first would stop the sheet from appearing. The score goes once signed in. Same as Slate.
            pendingGameCenter = { [weak self] in
                GameCenter.shared.report(finished, stats: stats)
                Task { self?.standing = await GameCenter.shared.todayStanding() }
            }
        }
        if game.won {
            haptics.win()
            celebrate += 1
            Task { try? await Task.sleep(for: .milliseconds(1300)); showFinish = true }
        } else {
            haptics.lose()
            say("Out of tries.", .bad)
            Task { try? await Task.sleep(for: .milliseconds(1600)); showFinish = true }
        }
    }

    var streak: Int { store.stats.liveStreak() }
    var shareStreak: Int { game.counts ? store.stats.currentStreak : 0 }
    var shareText: String { game.shareText(streak: shareStreak) }

    private func persist() { if game.counts { store.saveInProgress(game) } }

    #if DEBUG
    /// Debug-only, for App Store screenshots: plays today's game as a player would, one letter per step.
    /// `b` builds two right rungs and stops; `p` climbs with two pairs crossed (2 of 4 hold); `o` climbs with every pair
    /// right but two rungs swapped (the ladder question opens); `n` names the ladder; `w` climbs the right ladder.
    func playDemo(_ plan: String) {
        let p = game.puzzle
        func right(_ r: Int) -> [Int] { p.pairs[p.order[r]] }
        func build(_ rungs: [[Int]]) {
            _ = game.reset()
            for r in rungs { game.pair(r[0], r[1]) }
        }
        for step in plan where !game.over {
            switch step {
            case "b":
                build([right(0), right(1)])
            case "p":
                let a = right(0), b = right(1)
                build([[a[0], b[1]], [b[0], a[1]], right(2), right(3)])
                _ = game.climb()
                note = "2 of 4 pairs hold. The words on cracked rungs belong with each other."
            case "o":
                build([right(1), right(0), right(2), right(3)])
                _ = game.climb()
                note = "All four pairs hold. 2 of 4 are on the right rung."
                showLadderQuestion = game.canGuessLadder && step == plan.last
            case "n":
                _ = game.guessLadder(0)
            case "w":
                build((0..<Rungs.rungCount).map(right))
                _ = game.climb()
            default:
                break
            }
        }
        persist()
        // A signed build saves for Game Shelf; the unsigned screenshot build can't reach the shared folder.
        if game.over { finish(); savedForShelf = true }
    }
    #endif

    func say(_ text: String, _ tone: Toast.Tone) {
        withAnimation(.spring(duration: 0.3)) { toast = Toast(text: text, tone: tone) }
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.3)) { toast = nil } }
        }
    }
}
