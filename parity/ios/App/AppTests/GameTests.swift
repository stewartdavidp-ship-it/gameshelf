import XCTest
@testable import Parity

final class GameTests: XCTestCase {
    /// The tables are built when the app opens, so they must be quick. (The app target is optimized in Debug too:
    /// unoptimized, this took 6 seconds on mini2's simulator; optimized, 0.15.)
    func testTableBuildTime() {
        let t0 = Date()
        let t = Table(rules: .hard)
        let secs = Date().timeIntervalSince(t0)
        print("TABLE BUILD: \(String(format: "%.2f", secs)) s for \(t.byDist.count) boards")
        XCTAssertLessThan(secs, 1.5)
    }

    /// The Game Center name card shows once per phone: only until it's answered, in any Game Shelf game.
    @MainActor func testNameCardShowsOnlyUntilAnswered() {
        let d = UserDefaults(suiteName: "test.parity.namecard")!
        d.removePersistentDomain(forName: "test.parity.namecard")
        XCTAssertTrue(GameCenter.shouldAskName(d), "a phone that never answered is asked")
        GameCenter.markNameAsked(d)
        XCTAssertFalse(GameCenter.shouldAskName(d), "once answered, never again")
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked", "the key every Game Shelf game shares")
        d.removePersistentDomain(forName: "test.parity.namecard")
    }

    func testRankRoundTrips() {
        for r in stride(from: 0, to: Parity.boardCount, by: 997) { XCTAssertEqual(Parity.rank(Parity.unrank(r)), r) }
        XCTAssertEqual(Parity.rank(Parity.goal), 0)
    }

    func testRules() {
        // 3 and 2 side by side swap; 3 and 7 add to 10 and trade from anywhere.
        let s = [7, 2, 3, 4, 6, 1, 9, 8, 5]
        let pairs = Set(Parity.partners(of: 2, in: s, .hard).map { $0.other(than: 2) })
        XCTAssertEqual(pairs, [1, 0])
        // Easy: the 5 jumps to the center from anywhere.
        XCTAssertTrue(Parity.legalSwaps(s, .easy).contains { $0.reason == .jump && $0.involves(8) && $0.involves(4) })
        XCTAssertFalse(Parity.legalSwaps(s, .hard).contains { $0.reason == .jump })
        // Vertical neighbors that differ by 1.
        let v = [1, 2, 4, 6, 5, 3, 7, 8, 9]
        XCTAssertTrue(Parity.legalSwaps(v, .hard).contains { ($0.a, $0.b) == (2, 5) && $0.reason == .vertical(4) })
    }

    /// The invariant from the website's BFS bug: every solvable board that isn't home has a legal move one closer.
    func testEveryBoardHasAMoveHome() {
        for rules in Rules.allCases {
            let t = Tables.get(rules)
            var stuck = 0
            for i in stride(from: 1, to: t.byDist.count, by: 37) {
                let s = Parity.unrank(Int(t.byDist[i]))
                if t.bestMove(s) == nil { stuck += 1 }
            }
            XCTAssertEqual(stuck, 0, "\(rules): boards with no move closer")
        }
    }

    func testPlayUndoRedo() throws {
        let t = Tables.get(.easy)
        var g = Game(kind: .free, rules: .easy, deal: t.pick(at: 6, random: { 0.5 }))
        XCTAssertEqual(g.distance, 6)
        let m = try XCTUnwrap(t.bestMove(g.board))
        XCTAssertEqual(g.play(m, table: t), -1)
        XCTAssertEqual(g.moves, 1)
        XCTAssertTrue(g.undo())
        XCTAssertEqual(g.moves, 0)
        XCTAssertEqual(g.redoable, 1)
        XCTAssertTrue(g.redo())
        XCTAssertEqual(g.distance, 5)
        // A new move after going back drops what came after.
        XCTAssertTrue(g.undo())
        let other = try XCTUnwrap(g.legalSwaps().first { ($0.a, $0.b) != (m.a, m.b) })
        g.play(other, table: t)
        XCTAssertEqual(g.redoable, 0)
        XCTAssertEqual(g.lineLength, 1)
        // An illegal swap is refused.
        let legal = Set(g.legalSwaps().map { $0.a * 9 + $0.b })
        let bad = try XCTUnwrap((0..<9).flatMap { i in ((i + 1)..<9).map { (i, $0) } }.first { !legal.contains($0.0 * 9 + $0.1) })
        XCTAssertNil(g.play(Swap(a: bad.0, b: bad.1, reason: .jump), table: t))
    }

    func testSolveByHints() throws {
        let t = Tables.get(.hard)
        var g = Game(kind: .free, rules: .hard, deal: t.pick(at: 30, random: { 0.25 }))
        while !g.over { g.play(try XCTUnwrap(t.bestMove(g.board)), table: t) }
        XCTAssertEqual(g.moves, 30)
        XCTAssertTrue(g.perfect)
        XCTAssertEqual(g.headline, "Perfect")
        XCTAssertFalse(g.undo(), "a finished board stays finished")
    }

    func testLessonsAreScriptedRight() {
        let t = Tables.get(.easy)
        for (n, lesson) in Lessons.all.enumerated() {
            var g = Game(kind: .lesson(n), rules: .easy, deal: Deal(board: lesson.board, par: t.distance(lesson.board)))
            for step in lesson.steps {
                let ok = g.legalSwaps().first { Set([$0.a, $0.b]) == Set([step.move.0, step.move.1]) }
                XCTAssertNotNil(ok, "lesson \(n): \(step.tell) isn't a legal move")
                g.play(ok!, table: t)
            }
            XCTAssertTrue(g.over, "lesson \(n) ends at home")
        }
    }

    func testStreakCountsDaysInARow() {
        let t = Tables.get(.easy)
        var stats = Stats()
        func solveDaily(_ d: DayKey) {
            var g = Game(kind: .daily(d), rules: .easy, deal: Daily.deal(for: d, rules: .easy, table: t))
            while !g.over { g.play(t.bestMove(g.board)!, table: t) }
            stats.record(g, level: .easy)
        }
        let d = DayKey(year: 2026, month: 12, day: 1)
        solveDaily(d); solveDaily(d.adding(days: 1)); solveDaily(d.adding(days: 2))
        XCTAssertEqual(stats.streak, 3)
        solveDaily(d.adding(days: 4))   // a missed day
        XCTAssertEqual(stats.streak, 1)
        XCTAssertEqual(stats.maxStreak, 3)
        XCTAssertEqual(stats.perfect, 4)
        XCTAssertEqual(stats.liveStreak(today: d.adding(days: 6)), 0)
    }

    func testStarterLadderAndSuggestions() {
        let t = Tables.get(.easy)
        var stats = Stats()
        for step in 0..<Level.starterLadder.count {
            var g = Game(kind: .starter(step: step), rules: .easy, deal: t.pick(at: Level.starterLadder[step], random: { 0.1 }))
            while !g.over { g.play(t.bestMove(g.board)!, table: t) }
            stats.record(g, level: .starter)
            let s = stats.suggestion(after: g, level: .starter)
            XCTAssertEqual(s?.to, step == Level.starterLadder.count - 1 ? .easy : nil)
        }
        XCTAssertTrue(stats.starterDone)
    }

    func testShownBoardsDontCount() throws {
        let t = Tables.get(.easy)
        var stats = Stats()
        var g = Game(kind: .daily(DayKey(year: 2026, month: 12, day: 9)), rules: .easy, deal: t.pick(at: 5, random: { 0.3 }))
        while !g.over { g.play(try XCTUnwrap(t.bestMove(g.board)), table: t, shown: true) }
        XCTAssertFalse(g.won)
        stats.record(g, level: .easy)
        XCTAssertEqual(stats.solved, 0)
        XCTAssertEqual(stats.dist["shown"], 1)
        XCTAssertEqual(g.headline, "Shown, not solved")
    }

    func testShareTextMatchesTheWebsite() {
        let t = Tables.get(.easy)
        let d = DayKey(year: 2026, month: 12, day: 9)
        var g = Game(kind: .daily(d), rules: .easy, deal: Daily.deal(for: d, rules: .easy, table: t))
        while !g.over { g.play(t.bestMove(g.board)!, table: t) }
        XCTAssertEqual(g.shareText, "🔢 Parity #79 · Easy\n16 moves · par 16 🌟 perfect\nNine tiles, three rules, a new board every day.\nTry it: https://gameshelf.co/parity/")
    }
}
