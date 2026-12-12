import XCTest
@testable import Rungs

/// The rules, played on real puzzles with made-up moves. Each test names the website function it copies.
final class GameTests: XCTestCase {
    let day = DayKey(year: 2026, month: 3, day: 1)

    /// A game on the tutorial ladder ("Sizes": SMALL TALK, MEDIUM RARE, LARGE PRINT, JUMBO JET, bottom to top).
    func sizes() -> Game { .tutorial(day) }

    /// Fills the rungs with the given pairs, bottom first.
    func stack(_ g: inout Game, _ pairs: [[Int]]) {
        for p in pairs { XCTAssertNotNil(g.pair(p[0], p[1]), "pair \(p)") }
    }

    func winning(_ g: Game) -> [[Int]] { g.puzzle.order.map { g.puzzle.pairs[$0] } }

    func testTutorialIsSizes() {
        let g = sizes()
        XCTAssertEqual(g.puzzle.stackName, "Sizes")
        XCTAssertEqual(g.puzzle.order.map { g.puzzle.pairs[$0].map(g.puzzle.word).joined(separator: " ") },
                       ["SMALL TALK", "MEDIUM RARE", "LARGE PRINT", "JUMBO JET"])
        XCTAssertEqual(g.dealt.count, 8)
        XCTAssertFalse(g.counts)
    }

    func testPairsLandOnTheLowestOpenRung() {
        var g = sizes()
        XCTAssertEqual(g.pair(1, 2), 0)
        XCTAssertEqual(g.pair(3, 4), 1)
        XCTAssertNil(g.pair(1, 5), "a word already on a rung can't pair again")
        XCTAssertNil(g.pair(5, 5), "a word can't pair with itself")
        XCTAssertEqual(g.free.count, 4)
        XCTAssertTrue(g.unstack(0))
        XCTAssertEqual(g.rungs[0], [3, 4], "the rungs above drop down")
        XCTAssertNil(g.rungs[3])
        XCTAssertEqual(g.pair(1, 2), 1, "the next pair lands on the lowest open rung")
    }

    func testStackLastPairOnlyWithTwoLeft() {
        var g = sizes()
        XCTAssertNil(g.stackLastPair())
        stack(&g, [[1, 2], [3, 4], [5, 6]])
        XCTAssertEqual(g.stackLastPair(), 3)
        XCTAssertTrue(g.full)
        XCTAssertNil(g.pair(1, 2), "no open rung")
    }

    func testMoveFlipAndReset() {
        var g = sizes()
        stack(&g, [[1, 2], [3, 4], [5, 6], [7, 8]])
        XCTAssertTrue(g.move(3, to: 0))
        XCTAssertEqual(g.rungs.map { $0! }, [[7, 8], [1, 2], [3, 4], [5, 6]])
        XCTAssertTrue(g.move(0, to: 3))
        XCTAssertEqual(g.rungs.map { $0! }, [[1, 2], [3, 4], [5, 6], [7, 8]])
        XCTAssertTrue(g.flip(2))
        XCTAssertEqual(g.rungs[2], [6, 5])
        XCTAssertTrue(g.reset())
        XCTAssertEqual(g.filledCount, 0)
        XCTAssertFalse(g.reset(), "nothing to reset")
        var h = sizes()
        h.pair(1, 2)
        XCTAssertFalse(h.move(0, to: 2), "can't move onto an empty rung")
    }

    /// validateStack: a perfect stack wins on the first try.
    func testWinFirstTry() {
        var g = sizes()
        stack(&g, winning(g))
        let c = try! XCTUnwrap(g.climb())
        XCTAssertTrue(c.won)
        XCTAssertEqual(c.inPlace, 4)
        XCTAssertTrue(g.won && g.over)
        XCTAssertEqual(g.tries, 1)
        XCTAssertTrue(g.perfect)
        XCTAssertEqual(g.grid, "🟩⬛⬛⬛")
        XCTAssertNil(g.climb(), "a finished game can't climb")
        XCTAssertFalse(g.flip(0))
    }

    /// Wrong pairs: the climb says which pairs hold, uses a try, and keeps the board.
    func testWrongPairsAreMarked() {
        var g = sizes()
        stack(&g, [[1, 2], [3, 5], [4, 6], [7, 8]])
        let c = try! XCTUnwrap(g.climb())
        XCTAssertFalse(c.allPairs)
        XCTAssertEqual(c.pairOnRung.map { $0 != nil }, [true, false, false, true])
        XCTAssertEqual(c.inPlace, 0, "rungs in place are only counted once every pair holds")
        XCTAssertEqual(g.attemptsUsed, 1)
        XCTAssertFalse(g.pairsFound)
        XCTAssertEqual([0, 1, 2, 3].map(g.mark), [true, false, false, true])
        XCTAssertTrue(g.full, "the board stays as it was")
        XCTAssertTrue(g.flip(0))
        XCTAssertEqual(g.mark(0), true, "a flipped pair keeps its mark")
        XCTAssertTrue(g.move(0, to: 3))
        XCTAssertEqual(g.mark(3), true, "a moved pair keeps its mark")
    }

    /// All pairs right, wrong order: the key words light, the ladder question opens, "n of 4 on the right rung".
    func testRightPairsWrongOrder() {
        var g = sizes()
        let w = winning(g)
        stack(&g, [w[1], w[0], w[2], w[3]])
        let c = try! XCTUnwrap(g.climb())
        XCTAssertTrue(c.allPairs)
        XCTAssertEqual(c.inPlace, 2)
        XCTAssertFalse(c.won)
        XCTAssertTrue(g.pairsFound)
        XCTAssertTrue(g.canGuessLadder)
        XCTAssertTrue(g.move(1, to: 0))
        XCTAssertTrue(g.climb()!.won)
        XCTAssertEqual(g.tries, 2)
        XCTAssertFalse(g.perfect)
        XCTAssertEqual(g.grid, "🟩🟩⬛⬛")
    }

    /// guessLadder: free, wrong choices are crossed out, the right one ends the question and marks the result.
    func testLadderGuessIsFree() {
        var g = sizes()
        XCTAssertFalse(g.guessLadder(0), "closed until the pairs hold")
        let w = winning(g)
        stack(&g, [w[1], w[0], w[2], w[3]])
        g.climb()
        XCTAssertFalse(g.guessLadder(2))
        XCTAssertEqual(g.wrongChoices, [2])
        XCTAssertFalse(g.guessLadder(2), "the same wrong choice twice does nothing")
        XCTAssertEqual(g.attemptsUsed, 1, "guessing never uses a try")
        XCTAssertTrue(g.guessLadder(0))
        XCTAssertTrue(g.ladderFound)
        XCTAssertFalse(g.canGuessLadder)
        XCTAssertEqual(Set(g.choiceOrder), [0, 1, 2, 3])
        XCTAssertEqual(g.choiceNames[0], "Sizes")
        g.move(1, to: 0)
        g.climb()
        XCTAssertTrue(g.won)
        XCTAssertTrue(g.usedHelp)
        XCTAssertFalse(g.perfect)
        XCTAssertEqual(g.scoreLine(streak: 1), "2/4 · 💡")
    }

    func testHintOnceAndMarksResult() {
        var g = sizes()
        XCTAssertTrue(g.useHint())
        XCTAssertFalse(g.useHint())
        XCTAssertTrue(g.hasStarted)
        stack(&g, winning(g))
        g.climb()
        XCTAssertEqual(g.tries, 1)
        XCTAssertFalse(g.perfect, "a hint isn't a perfect game")
        XCTAssertEqual(g.scoreLine(streak: 3), "1/4 · 💡 · 🔥3")
    }

    /// Four wrong climbs lose.
    func testLoseAfterFourTries() {
        var g = sizes()
        stack(&g, [[1, 3], [2, 4], [5, 7], [6, 8]])
        for n in 1...4 {
            XCTAssertNotNil(g.climb())
            XCTAssertEqual(g.attemptsUsed, n)
        }
        XCTAssertTrue(g.over)
        XCTAssertFalse(g.won)
        XCTAssertEqual(g.tries, 4)
        XCTAssertEqual(g.grid, "🟥🟥🟥🟥")
        XCTAssertEqual(g.scoreLine(streak: 0), "X/4")
        XCTAssertFalse(g.unstack(0))
        XCTAssertFalse(g.pair(1, 2) != nil)
    }

    /// generateShareText, exactly.
    func testShareText() {
        var g = Game.daily(day)
        stack(&g, winning(g))
        g.climb()
        XCTAssertEqual(g.shareText(streak: 5), """
        🪜 Rungs #\(g.puzzleNumber) ✅
        🟩⬛⬛⬛ 1/4 · 🔥5
        Pair the words, find the hidden ladder.
        Try it: https://gameshelf.co/rungs/
        """)
        var l = Game.daily(day)
        stack(&l, [[l.puzzle.pairs[0][0], l.puzzle.pairs[1][0]], [l.puzzle.pairs[0][1], l.puzzle.pairs[1][1]],
                   [l.puzzle.pairs[2][0], l.puzzle.pairs[3][0]], [l.puzzle.pairs[2][1], l.puzzle.pairs[3][1]]])
        for _ in 0..<4 { l.climb() }
        XCTAssertTrue(l.shareText(streak: 0).hasPrefix("🪜 Rungs #\(l.puzzleNumber) ❌\n🟥🟥🟥🟥 X/4\n"))
    }

    // MARK: Stats (the website's updateStats)

    func won(_ d: DayKey, tries: Int = 1) -> Game {
        var g = Game.daily(d)
        let w = winning(g)
        if tries == 1 { stack(&g, w) } else {
            stack(&g, [w[1], w[0], w[2], w[3]])
            for _ in 1..<tries { g.climb() }
            g.move(1, to: 0)
        }
        g.climb()
        XCTAssertTrue(g.won)
        return g
    }

    func lost(_ d: DayKey) -> Game {
        var g = Game.daily(d)
        let p = g.puzzle.pairs
        stack(&g, [[p[0][0], p[1][0]], [p[0][1], p[1][1]], [p[2][0], p[3][0]], [p[2][1], p[3][1]]])
        for _ in 0..<4 { g.climb() }
        XCTAssertTrue(g.over && !g.won)
        return g
    }

    func testStatsStreaksAndDistribution() {
        var s = Stats()
        s.record(won(day))
        s.record(won(day.adding(days: 1), tries: 3))
        XCTAssertEqual(s.currentStreak, 2)
        s.record(won(day.adding(days: 1)))
        XCTAssertEqual(s.gamesPlayed, 2, "a day counts once")
        s.record(won(day.adding(days: 3)))
        XCTAssertEqual(s.currentStreak, 1, "a missed day restarts the streak")
        XCTAssertEqual(s.maxStreak, 2)
        s.record(lost(day.adding(days: 4)))
        XCTAssertEqual(s.currentStreak, 0)
        XCTAssertEqual(s.dist, ["1": 2, "2": 0, "3": 1, "4": 0, "X": 1])
        XCTAssertEqual(s.gamesWon, 3)
        XCTAssertEqual(s.totalAttempts, 5)
        XCTAssertEqual(s.winPercent, 75)
        XCTAssertEqual(s.history[day.adding(days: 4).description]?.won, false)
        XCTAssertEqual(s.liveStreak(today: day.adding(days: 4)), 0)
        var t = Stats()
        t.record(won(day))
        XCTAssertEqual(t.liveStreak(today: day.adding(days: 1)), 1)
        XCTAssertEqual(t.liveStreak(today: day.adding(days: 2)), 0, "a lapsed streak shows as 0")
    }

    func testPracticeNeverCounts() {
        var s = Stats()
        var g = Game.daily(day, practice: true)
        stack(&g, winning(g))
        g.climb()
        s.record(g)
        XCTAssertEqual(s.gamesPlayed, 0)
        var p = PracticeStats()
        p.record(g)
        XCTAssertEqual(p.played, 1)
        XCTAssertEqual(p.won, 1)
    }

    // MARK: Game Shelf (the website's reportToGameShelf) and Game Center

    func testShelfPayload() throws {
        var s = Stats()
        let g = won(day, tries: 2)
        s.record(g)
        let now = ISO8601DateFormatter().date(from: "2026-03-02T03:30:00Z")!
        let p = ShelfStore.payload(for: g, stats: s, version: "1.0.0", now: now)
        XCTAssertEqual(p.gameId, "rungs")
        XCTAssertEqual(p.gameIcon, "🪜")
        XCTAssertEqual(p.gameUrl, "rungs.game")
        XCTAssertEqual(p.source, "ios-app")
        XCTAssertEqual(p.date, "2026-03-01")
        XCTAssertEqual(p.puzzleId, "2026-03-02", "the website keys puzzleId by the UTC date")
        XCTAssertEqual(p.result.attempts, 2)
        XCTAssertEqual(p.result.maxAttempts, 4)
        XCTAssertEqual(p.result.hintsUsed, 0)
        XCTAssertFalse(p.result.perfect)
        XCTAssertEqual(p.meta.stackName, g.puzzle.stackName)
        XCTAssertEqual(p.shareText, g.shareText(streak: 1))
        let json = String(data: try JSONEncoder().encode(p), encoding: .utf8)!
        XCTAssertTrue(json.contains("\"timestamp\":\"2026-03-02T03:30:00.000Z\""))
    }

    func testAchievements() {
        var s = Stats()
        let g = won(day)
        s.record(g)
        let ids = Dictionary(uniqueKeysWithValues: GameCenter.earned(g, stats: s).map { ($0.0.rawValue, $0.1) })
        XCTAssertEqual(ids["rungs.first_climb"], 100)
        XCTAssertEqual(ids["rungs.first_try"], 100)
        XCTAssertNil(ids["rungs.last_try"])
        XCTAssertNil(ids["rungs.named_ladder"])
        XCTAssertEqual(ids["rungs.all_kinds"]!, 100.0 / 6, accuracy: 0.01)
        XCTAssertEqual(ids["rungs.streak_7"]!, 100.0 / 7, accuracy: 0.01)
        let lost = GameCenter.earned(lost(day.adding(days: 1)), stats: Stats())
        XCTAssertTrue(lost.isEmpty)
        let last = won(day.adding(days: 2), tries: 4)
        XCTAssertTrue(GameCenter.earned(last, stats: s).contains { $0.0 == .lastTry })
    }

    /// The Game Center name card shows only until the player answers it, in any Game Shelf game (shared App Group key).
    func testNameCardShowsOnlyUntilAnswered() throws {
        let suite = "rungs-test-\(UUID().uuidString)"
        let d = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { d.removePersistentDomain(forName: suite) }
        XCTAssertTrue(GameCenter.shouldAskName(d), "asks when the key is unset")
        GameCenter.markNameAsked(d)
        XCTAssertEqual(d.bool(forKey: "gamecenter.nameAsked"), true)
        XCTAssertFalse(GameCenter.shouldAskName(d), "never again once answered")
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked")
    }

    /// The Game Shelf app opens Rungs at gameshelf-rungs://today; nothing else is a Rungs link.
    func testTodayLink() throws {
        XCTAssertEqual(GameModel.link(try XCTUnwrap(URL(string: "gameshelf-rungs://today"))), .today)
        XCTAssertEqual(GameModel.link(try XCTUnwrap(URL(string: "GAMESHELF-RUNGS://Today"))), .today)
        XCTAssertEqual(GameModel.link(try XCTUnwrap(URL(string: "gameshelf-rungs://"))), .today)
        XCTAssertNil(GameModel.link(try XCTUnwrap(URL(string: "gameshelf-rungs://stats"))))
        XCTAssertNil(GameModel.link(try XCTUnwrap(URL(string: "gameshelf-slate://today"))))
        XCTAssertNil(GameModel.link(try XCTUnwrap(URL(string: "https://gameshelf.co/rungs"))))
    }

    func testEveryPuzzleIsWellFormed() {
        let book = PuzzleBook.shared
        XCTAssertGreaterThanOrEqual(book.puzzles.count, 54)
        for (i, p) in (book.puzzles + [book.tutorial]).enumerated() {
            XCTAssertEqual(p.items.count, 8, "puzzle \(i)")
            XCTAssertEqual(Set(p.pairs.flatMap { $0 }), Set(p.items.map(\.id)), "puzzle \(i) pairs use every word once")
            XCTAssertEqual(Set(p.order), [0, 1, 2, 3], "puzzle \(i)")
            XCTAssertEqual(p.decoys.count, 3, "puzzle \(i)")
            XCTAssertNotNil(Kind(rawValue: p.kind ?? "word"), "puzzle \(i) kind \(p.kind ?? "")")
            for pi in 0..<4 {
                let runs = p.phrase(pi, lit: true)
                XCTAssertEqual(runs.count, 2, "puzzle \(i) pair \(pi)")
                XCTAssertTrue(runs.flatMap { $0 }.contains { $0.lit } || p.keys[pi] == nil,
                              "puzzle \(i) pair \(pi) lights its step")
            }
        }
    }
}
