import SwiftUI

/// Runs a board on screen: picking up and dropping tiles, the path, hints, playing the answer, the lessons, and what
/// happens when a board is finished (stats, Game Shelf, Game Center, the reminder, the nudge to the next level).
@MainActor
final class GameModel: ObservableObject {
    struct Message: Equatable { var text: String; var tone: Tone; enum Tone { case info, good, warn } }

    @Published private(set) var game: Game?
    /// A tile picked by tapping (tap-then-tap), by square.
    @Published private(set) var selected: Int?
    /// The tile being dragged, by square, and the square under the finger.
    @Published private(set) var dragging: Int?
    @Published private(set) var hover: Int?
    @Published private(set) var hintSquares: [Int] = []
    @Published private(set) var message = Message(text: "Setting up every board…", tone: .info)
    @Published private(set) var playing = false
    @Published var showFinish = false
    /// During the solve cascade, how many tiles (1 to 9) have clicked home.
    @Published private(set) var cascade = 0
    @Published private(set) var standing: GameCenter.Standing?
    @Published private(set) var savedForShelf = false
    @Published private(set) var suggestion: Suggestion?
    /// Which lesson step is showing, while the lessons run.
    @Published private(set) var lessonStep = 0
    /// Bumps when a move lands, so the hero number can animate.
    @Published private(set) var moveTick = 0
    @Published private(set) var lastDelta = 0

    let store: Store
    private let haptics = Haptics.shared
    private var playTask: Task<Void, Never>?

    init(store: Store) { self.store = store }

    /// Today, or a fixed day for the automatic tap test (debug builds only).
    nonisolated static var startDay: DayKey {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-ParityDay"), i + 1 < args.count, let d = DayKey(string: args[i + 1]) { return d }
        #endif
        return .today
    }

    nonisolated static var skipLessons: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-ParitySkipLessons")
        #else
        return false
        #endif
    }

    var table: Table { Tables.get(game?.rules ?? store.level.rules) }
    var level: Level { store.level }
    var inLesson: Bool { game?.kind.isLesson ?? false }
    var lesson: Lessons.Lesson? { if case .lesson(let n) = game?.kind { return Lessons.all[n] }; return nil }

    // MARK: Starting

    /// Builds the move tables (a fraction of a second), then resumes or deals.
    func boot() async {
        await Tables.buildAll()
        booted = true
        if openTodayWhenReady { openTodayWhenReady = false; newDaily(); return }
        #if DEBUG
        if let d = Self.demo { if store.level == .starter { store.level = .easy }; newDaily(); playDemo(d); return }
        #endif
        let today = Self.startDay
        if !store.lessonsDone && !Self.skipLessons { startLessons(); return }
        if let g = store.gameInProgress(today: today), g.rules == store.level.rules || g.kind.isDaily {
            load(g)
            say(g.kind.isStarter && g.moves == 0 ? starterIntro(g) : "Picked up where you left off.")
            return
        }
        playDefault()
    }

    /// What a fresh open shows: Starter's next board, or today's board for the level.
    func playDefault() { store.level == .starter ? newStarter() : newDaily() }

    /// A new day began while the app was open: move to it unless a board is under way.
    func refreshDay() {
        guard let g = game, let d = g.kind.day, d != Self.startDay, g.over || g.moves == 0 else { return }
        newDaily()
    }

    private func load(_ g: Game) {
        stopPlayback(quiet: true)
        game = g; selected = nil; dragging = nil; hover = nil; hintSquares = []; showFinish = false
        standing = nil; suggestion = nil; cascade = g.over ? 9 : 0
        savedForShelf = g.kind.day.map { ShelfStore.has($0, g.rules) } ?? false
    }

    private func begin(_ g: Game, intro: String) {
        load(g)
        if !g.kind.isLesson { store.stats.played += 1 }
        persist()
        say(intro)
        haptics.prepare()
    }

    func newDaily() {
        let day = Self.startDay, rules = store.level.rules
        if let done = store.finishedDaily(day, rules) {
            load(done)
            say("You’ve played today’s \(rules.label) board. A new one comes at midnight.", .good)
            return
        }
        if let g = store.gameInProgress(today: day), g.kind.day == day, g.rules == rules { load(g); say("Picked up where you left off."); return }
        let deal = Daily.deal(for: day, rules: rules, table: Tables.get(rules))
        begin(Game(kind: .daily(day), rules: rules, deal: deal), intro: "Today’s board: \(deal.par) moves at best.")
    }

    func newFree() {
        let rules = store.level.rules, t = Tables.get(rules)
        let deal = t.pick(at: min(store.freeTarget, t.maxDist), random: { Double.random(in: 0..<1) })
        begin(Game(kind: .free, rules: rules, deal: deal), intro: "Dealt at \(deal.par) moves. Drag a tile, or tap one.")
    }

    func newStarter() {
        let step = min(store.stats.starterStep, Level.starterLadder.count - 1)
        let deal = Tables.get(.easy).pick(at: Level.starterLadder[step], random: { Double.random(in: 0..<1) })
        let g = Game(kind: .starter(step: store.stats.starterStep), rules: .easy, deal: deal)
        begin(g, intro: starterIntro(g))
    }

    private func starterIntro(_ g: Game) -> String {
        let s = store.stats.starterStep
        if s == 0 { return "Practice board 1: only \(g.par) moves from home. Drag a tile to see where it can go." }
        if s >= Level.starterLadder.count { return "Practice board: \(g.par) moves from home." }
        return "Practice board \(s + 1) of \(Level.starterLadder.count): \(g.par) moves from home."
    }

    /// Changes level, as the website does: a daily or Starter board moves to the new level's daily.
    func switchLevel(_ l: Level) {
        guard l != store.level else { return }
        let wasFree = game?.kind == .free
        store.level = l
        if l == .starter { newStarter() } else if wasFree { newFree() } else { newDaily() }
    }

    // MARK: Lessons

    func startLessons() { lessonStep = 0; startLesson(0) }

    private func startLesson(_ n: Int) {
        let l = Lessons.all[n]
        lessonStep = 0
        begin(Game(kind: .lesson(n), rules: .easy, deal: Deal(board: l.board, par: Tables.get(.easy).distance(l.board))),
              intro: l.steps[0].tell)
    }

    func skipLessons() {
        store.lessonsDone = true
        playDefault()
    }

    private var lessonMove: (Int, Int)? {
        guard let l = lesson, lessonStep < l.steps.count else { return nil }
        return l.steps[lessonStep].move
    }

    // MARK: Moving tiles

    /// Squares the tile on square `i` may trade with (in a lesson, only the move being taught).
    func targets(of i: Int) -> [Int] {
        guard let g = game, !g.over, !playing else { return [] }
        let all = g.partners(of: i).map { $0.other(than: i) }
        if let m = lessonMove { return all.filter { Set([i, $0]) == Set([m.0, m.1]) } }
        return all
    }

    func tap(_ i: Int) {
        guard let g = game else { return }
        if g.over { showFinishIfDone(); return }
        if playing { return }
        if let s = selected {
            if s == i { selected = nil; say(""); haptics.nudge(); return }
            if targets(of: s).contains(i) { move(s, i); return }
        }
        guard !targets(of: i).isEmpty else {
            if inLesson { say(lesson.map { $0.steps[min(lessonStep, $0.steps.count - 1)].tell } ?? "", .warn) }
            else { say("\(g.board[i]) has nowhere to go right now.", .warn) }
            selected = nil
            haptics.nudge(); return
        }
        selected = i
        haptics.lift()
        say("Tile \(g.board[i]): the lit squares are where it can go.")
    }

    func dragChanged(_ i: Int, over square: Int?) {
        guard let g = game, !g.over, !playing else { return }
        if dragging != i {
            dragging = i; selected = nil
            haptics.lift()
            let t = targets(of: i)
            if t.isEmpty { say("\(g.board[i]) has nowhere to go right now.", .warn) }
            else { say("Dragging the \(g.board[i]): it can go to " + t.map { "\(g.board[$0])" }.joined(separator: " or ") + ".") }
        }
        let h = (square != i && square.map { targets(of: i).contains($0) } == true) ? square : nil
        if h != hover { hover = h; if h != nil { haptics.detent() } }
    }

    func dragEnded(_ i: Int, at square: Int?) {
        defer { dragging = nil; hover = nil }
        guard game != nil, dragging == i else { return }
        if let s = square, s != i, targets(of: i).contains(s) { move(i, s); return }
        if square != i { haptics.bump() }
    }

    private func move(_ a: Int, _ b: Int) {
        guard var g = game, let swap = g.partners(of: a).first(where: { $0.involves(b) }) else { return }
        guard let delta = g.play(swap, table: table) else { return }
        selected = nil; hintSquares = []
        game = g
        lastDelta = delta; moveTick += 1
        if g.over { finish(); return }
        if delta < 0 { haptics.closer() } else { haptics.further() }
        if inLesson { advanceLesson(); return }
        say(swap.reason.text.prefix(1).uppercased() + swap.reason.text.dropFirst() + ".")
        persist()
    }

    private func advanceLesson() {
        lessonStep += 1
        if let l = lesson, lessonStep < l.steps.count { say(l.steps[lessonStep].tell, .good) }
    }

    // MARK: The path (undo and redo)

    func step(to i: Int) {
        guard var g = game, !playing, !g.over, g.step(to: i) else { return }
        game = g; selected = nil; hintSquares = []
        haptics.scrub()
        say(g.moves == 0 ? "Back at the start." : "Move \(g.moves) of \(g.lineLength).")
        persist()
    }

    func undo() {
        guard let g = game else { return }
        if g.moves == 0 { say("You’re at the start.", .warn); haptics.nudge(); return }
        step(to: g.moves - 1)
    }

    func redo() {
        guard let g = game else { return }
        if g.redoable == 0 { say("Nothing to redo. Drag back along your path first.", .warn); haptics.nudge(); return }
        step(to: g.moves + 1)
    }

    /// Jumps to the point on your path nearest home.
    func backToBest() {
        guard let g = game else { return }
        if g.bestIndex == g.moves { say("You’re at your best: \(g.best) from home.", .good); haptics.nudge(); return }
        step(to: g.bestIndex)
        say("Back to your best: \(g.best) from home.", .good)
    }

    // MARK: Help

    func hint() {
        guard var g = game, !g.over, !playing else { return }
        if inLesson, let m = lessonMove { show(hint: [m.0, m.1], "Drag one of the glowing tiles onto the other."); return }
        guard let best = table.bestMove(g.board) else { return }
        g.noteHint(); game = g
        show(hint: [best.a, best.b], "Try this: \(best.reason.text).")
        persist()
    }

    private func show(hint squares: [Int], _ text: String) {
        selected = nil
        hintSquares = squares
        haptics.hint()
        say(text)
    }

    /// Hold "Show me": plays the shortest line, faster the longer you hold. Letting go stops it.
    func startPlayback() {
        guard let g = game, !g.over, !playing, !inLesson else { return }
        playing = true; selected = nil; hintSquares = []
        if !g.shown { var m = g; m.markShown(); game = m }
        say("Playing the shortest line: \(g.distance) moves. Let go to stop.")
        playTask = Task {
            var n = 0
            while !Task.isCancelled, var g = game, !g.over, let m = table.bestMove(g.board) {
                g.play(m, table: table, shown: true)
                game = g; moveTick += 1; lastDelta = -1
                haptics.closer()
                if g.over { playing = false; finish(); return }
                say(m.reason.text.prefix(1).uppercased() + m.reason.text.dropFirst() + ".")
                n += 1
                try? await Task.sleep(for: .milliseconds(max(110, Int(650 * pow(0.8, Double(n))))))
            }
        }
    }

    func stopPlayback(quiet: Bool = false) {
        guard playing else { return }
        playTask?.cancel(); playTask = nil
        playing = false
        if !quiet { say("Stopped. This board won’t count as solved now; carry on if you like.", .warn) }
        persist()
    }

    func tapShowMe() {
        guard let g = game, !g.over else { return }
        say("Hold to play the answer. It ends the board as shown, not solved.", .warn)
        haptics.nudge()
    }

    // MARK: The end

    private func finish() {
        guard let g = game else { return }
        selected = nil; dragging = nil; hover = nil; hintSquares = []
        playing = false
        if g.kind.isLesson { finishLesson(); return }
        store.stats.record(g, level: store.level)
        store.saveInProgress(nil)
        if g.kind.isDaily {
            store.saveFinishedDaily(g)
            if let p = ShelfStore.payload(for: g, streak: store.stats.streak, version: AppInfo.version) {
                savedForShelf = ShelfStore.save(p) && ShelfStore.has(g.kind.day!, g.rules)
            }
            Task { await Reminders.shared.reschedule(playedToday: true, streak: store.stats.streak) }
        }
        // Game Center signs in once the result sheet is up (resultsShown), never at launch and not now: Apple's
        // sign-in screen presented first would stop the sheet from appearing. The score goes once signed in.
        let stats = store.stats, ladder = g.kind.isStarter && stats.starterDone
        pendingGameCenter = { [weak self] in
            if g.kind.isDaily {
                GameCenter.shared.report(g, stats: stats)
                Task { let s = await GameCenter.shared.todayStanding(rules: g.rules); if self?.game?.kind == g.kind { self?.standing = s } }
            } else if ladder {
                GameCenter.shared.reportLadder()
            }
        }
        suggestion = g.won ? store.stats.suggestion(after: g, level: store.level) : nil
        if g.won {
            say(g.overPar == 0 ? "Perfect: solved in par, \(g.par) moves." : "Solved in \(g.moves), par was \(g.par). \(g.overPar) over.", .good)
            Task { await playCascade(); haptics.win(); try? await Task.sleep(for: .milliseconds(700)); showFinish = true }
        } else {
            cascade = 9
            haptics.shown()
            say("The answer, played for you.", .warn)
            Task { try? await Task.sleep(for: .milliseconds(600)); showFinish = true }
        }
    }

    #if DEBUG
    /// Debug-only, for App Store screenshots: `-ParityDemo <best moves> <detours> <best moves after>` plays today's
    /// board as a person would: some best moves, a few moves that go one step further from home, then best moves again
    /// (-1 = to the end). Each detour costs two moves over par, so scores look human.
    nonisolated static var demo: (Int, Int, Int)? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-ParityDemo"), i + 3 < a.count,
              let x = Int(a[i + 1]), let y = Int(a[i + 2]), let z = Int(a[i + 3]) else { return nil }
        return (x, y, z)
    }

    private func playDemo(_ d: (Int, Int, Int)) {
        func best(_ n: Int) {
            var left = n < 0 ? 999 : n
            while left > 0, let g = game, !g.over, let m = table.bestMove(g.board) { move(m.a, m.b); left -= 1 }
        }
        best(d.0)
        for _ in 0..<d.1 {
            guard let g = game, !g.over else { break }
            let away = (0..<9).flatMap { g.partners(of: $0) }.first { sw in var c = g; return (c.play(sw, table: table) ?? 0) > 0 }
            guard let away else { break }
            move(away.a, away.b)
        }
        best(d.2)
        // A signed build saves for Game Shelf; the unsigned screenshot build can't reach the shared folder.
        if game?.over == true { savedForShelf = true }
    }
    #endif

    private var pendingGameCenter: (() -> Void)?

    /// Called when the result sheet appears: signs in to Game Center (Apple's screen and the name card then show
    /// over the result) and sends the finished board. Same as Slate's (gameshelf PR #73).
    func resultsShown() {
        guard let send = pendingGameCenter else { return }
        pendingGameCenter = nil
        Task {
            try? await Task.sleep(for: .milliseconds(600))   // let the sheet finish sliding up
            GameCenter.shared.signIn(then: send)
        }
    }

    /// The tiles click home 1 to 9, each with a rising tap.
    private func playCascade() async {
        cascade = 0
        for i in 1...9 {
            try? await Task.sleep(for: .milliseconds(70))
            cascade = i
            haptics.homeTick(i)
        }
    }

    private func finishLesson() {
        guard case .lesson(let n) = game?.kind else { return }
        Task {
            await playCascade()
            if n + 1 < Lessons.all.count {
                say("That’s it.", .good)
                try? await Task.sleep(for: .milliseconds(700))
                startLesson(n + 1)
            } else {
                haptics.win()
                store.lessonsDone = true
                say("You know all the rules. Warm up on a short practice board, or play today’s puzzle.", .good)
                try? await Task.sleep(for: .milliseconds(900))
                playDefault()
            }
        }
    }

    // MARK: Today's puzzle

    /// Today's puzzle, for the button on practice and free boards.
    struct Today { let number: Int; let rules: Rules; let par: Int; let done: Bool }

    var today: Today {
        let day = Self.startDay, rules = store.level.rules
        return Today(number: Daily.number(for: day), rules: rules, par: Daily.par(day, rules), done: store.finishedDaily(day, rules) != nil)
    }

    func playToday() { showFinish = false; newDaily() }

    // MARK: Links

    /// The link the Game Shelf app opens Parity with (servicehouse ios-apps.md section 11).
    static let todayLink = URL(string: "gameshelf-parity://today")!
    private var booted = false
    private var openTodayWhenReady = false

    /// Handles a gameshelf-parity:// link. `today` opens today's puzzle, the same as the "Play today's puzzle" button;
    /// a link that arrives while the app is still starting is kept until the board can be dealt.
    @discardableResult func open(_ url: URL) -> Bool {
        guard url.scheme == Self.todayLink.scheme, url.host == "today" else { return false }
        if booted { playToday() } else { openTodayWhenReady = true }
        return true
    }

    func showFinishIfDone() { if game?.over == true, !inLesson { showFinish = true } }

    /// After a finished board: the next one for where you are.
    func nextBoard() {
        showFinish = false
        guard let g = game else { return }
        switch g.kind {
        case .starter: newStarter()
        case .free: newFree()
        case .daily: store.level == .starter ? newStarter() : newFree()
        case .lesson: playDefault()
        }
    }

    var nextBoardLabel: String {
        guard let g = game else { return "New board" }
        if g.kind.isStarter { return store.stats.starterDone ? "Another practice board" : "Next board: \(Level.starterLadder[min(store.stats.starterStep, Level.starterLadder.count - 1)]) moves" }
        return store.level == .starter ? "Next Starter board" : "New free board"
    }

    func acceptSuggestion() {
        guard let s = suggestion else { return }
        suggestion = nil; showFinish = false
        store.level = s.to
        newDaily()
    }

    func declineSuggestion() {
        guard let s = suggestion else { return }
        store.stats.snooze(s)
        suggestion = nil
        if s.to == .easy { showFinish = false; newStarter() }
    }

    var shareText: String { game?.shareText ?? "" }

    private func persist() { if let g = game, !g.kind.isLesson { store.saveInProgress(g) } }

    func say(_ text: String, _ tone: Message.Tone = .info) { message = Message(text: text, tone: tone) }
}
