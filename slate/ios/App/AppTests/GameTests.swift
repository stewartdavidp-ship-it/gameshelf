import XCTest
@testable import Slate

/// The rules, on a made-up board. Each test is a rule from the website's game (slate/index.html).
final class GameTests: XCTestCase {
    let lexicon = Lexicon.load(from: .main)
    let board = ["PLANT", "OCEAN", "STORM", "TRUCK", "PRINT", "BLOOM", "CRANE", "MINCE"]

    func type(_ g: inout Game, _ row: Int, _ word: String) -> Game.Verdict? {
        var full = false
        for (c, ch) in word.enumerated() where g.cells[row][c].kind == .empty || g.cells[row][c].kind == .guess {
            full = g.place(ch, at: Spot(row: row, col: c))
        }
        return full ? g.check(row, lexicon: lexicon) : nil
    }

    func testVowelsAreGivenAndConsonantsBlank() {
        let g = Game(day: .today, mode: .easy, words: board)
        XCTAssertEqual(g.cells[0].map(\.kind), [.empty, .empty, .vowel, .empty, .empty])
        XCTAssertEqual(g.cells[1][0].letter, "O")
    }

    func testSolvingAWordScoresTheCurrentCostAndFreesItsLetters() {
        var g = Game(day: .today, mode: .easy, words: board)
        XCTAssertEqual(type(&g, 0, "PLANT"), .right)
        let freed = g.complete(0)
        XCTAssertEqual(g.score, 0)
        XCTAssertEqual(g.rowScores[0], 0)
        // PLANT's N and T appear free in OCEAN, PRINT, MINCE…
        XCTAssertTrue(freed.contains(Spot(row: 1, col: 4)))      // ocea N
        XCTAssertEqual(g.cells[4][4], Cell(kind: .fixed, letter: "T"))
        XCTAssertFalse(g.canPlace("P"))
    }

    func testTappingYourLetterErasesIt() {
        var g = Game(day: .today, mode: .easy, words: board)
        let blank = (0..<5).map { Spot(row: 0, col: $0) }.first { g.cells[0][$0.col].kind == .empty }!
        g.place("Q", at: blank)
        XCTAssertEqual(g.cells[blank.row][blank.col].kind, .guess)
        XCTAssertTrue(g.erase(at: blank))
        XCTAssertEqual(g.cells[blank.row][blank.col].kind, .empty)
        XCTAssertEqual(g.cells[blank.row][blank.col].letter, "")
        XCTAssertFalse(g.erase(at: blank), "nothing left to erase")
        let vowel = (0..<5).map { Spot(row: 0, col: $0) }.first { g.cells[0][$0.col].kind == .vowel }!
        XCTAssertFalse(g.erase(at: vowel), "a given vowel can't be erased")
        XCTAssertEqual(g.consonantCount, 0, "erasing is free")
    }

    @MainActor
    func testNameCardShowsOnlyUntilAnswered() {
        let d = UserDefaults(suiteName: "test.slate.namecard")!
        d.removePersistentDomain(forName: "test.slate.namecard")
        XCTAssertTrue(GameCenter.shouldAskName(d), "a phone that never answered is asked")
        GameCenter.markNameAsked(d)
        XCTAssertFalse(GameCenter.shouldAskName(d), "once answered, never again")
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked", "the key every Game Shelf game shares")
        d.removePersistentDomain(forName: "test.slate.namecard")
    }

    func testGameShelfLinkOpensToday() {
        XCTAssertTrue(GameModel.opensToday(URL(string: "gameshelf-slate://today")!))
        XCTAssertTrue(GameModel.opensToday(URL(string: "GameShelf-Slate://Today")!), "case doesn't matter")
        XCTAssertFalse(GameModel.opensToday(URL(string: "gameshelf-slate://stats")!), "only today")
        XCTAssertFalse(GameModel.opensToday(URL(string: "gameshelf-parity://today")!), "another game's link")
        XCTAssertFalse(GameModel.opensToday(URL(string: "https://gameshelf.co/slate/")!))
    }

    func testInfoPlistDeclaresTheLink() throws {
        let types = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]])
        let schemes = types.flatMap { ($0["CFBundleURLSchemes"] as? [String]) ?? [] }
        XCTAssertTrue(schemes.contains(GameModel.linkScheme), "the app declares gameshelf-slate")
    }

    func testHardModeFreesNothing() {
        var g = Game(day: .today, mode: .hard, words: board)
        _ = type(&g, 0, "PLANT")
        XCTAssertEqual(g.complete(0), [])
        XCTAssertEqual(g.cells[1][4].kind, .empty)
        XCTAssertTrue(g.canPlace("P"))
    }

    func testWrongRealWordCostsOneAndComesBackOut() {
        var g = Game(day: .today, mode: .easy, words: board)
        XCTAssertEqual(type(&g, 5, "GLOOM"), .wrong)
        g.penalize(5)
        g.clearGuesses(5)
        XCTAssertEqual(g.consonantCount, 1)
        XCTAssertEqual(g.penaltyCount, 1)
        XCTAssertEqual(g.cells[5].map(\.kind), [.empty, .empty, .vowel, .vowel, .empty])
    }

    func testMadeUpWordIsFree() {
        var g = Game(day: .today, mode: .easy, words: board)
        XCTAssertEqual(type(&g, 6, "BRANE"), .notAWord)
        g.clearGuesses(6)
        XCTAssertEqual(g.consonantCount, 0)
    }

    func testRevealShowsALetterEverywhereForOne() {
        var g = Game(day: .today, mode: .easy, words: board)
        let filled = g.reveal("T")
        XCTAssertEqual(g.consonantCount, 1)
        XCTAssertEqual(filled?.count, 4)   // planT, sTorm, Truck, prinT
        XCTAssertNil(g.reveal("T"), "a letter can only be shown once")
        XCTAssertNil(g.reveal("A"), "vowels are never revealed")
    }

    func testInterchangeableRowsSwap() {
        // GRANT typed into PLANT's row is accepted when GRANT is another unsolved row with the same vowels.
        let words = ["PLANT", "GRANT", "STORM", "TRUCK", "PRINT", "BLOOM", "TRICK", "OCEAN"]
        var g = Game(day: .today, mode: .hard, words: words)
        XCTAssertEqual(type(&g, 0, "GRANT"), .right)
        XCTAssertEqual(g.words[0], "GRANT")
        XCTAssertEqual(g.words[1], "PLANT")
    }

    func testTheFiftyPointLimit() {
        var g = Game(day: .today, mode: .hard, words: board)
        // Seven reveals: Word Cost 7, 8 words left × 7 = 56 > 50, so it's already lost.
        for l in "BCDFGHJ" { _ = g.reveal(l) }
        XCTAssertTrue(g.over)
        XCTAssertFalse(g.won)
        XCTAssertTrue(g.cells.joined().allSatisfy { $0.kind == .failed || $0.kind == .vowel || $0.kind == .fixed })
    }

    func testWinningAllEight() {
        var g = Game(day: .today, mode: .hard, words: board)
        for (r, w) in board.enumerated() {
            XCTAssertEqual(type(&g, r, w), .right)
            g.complete(r)
        }
        XCTAssertTrue(g.over)
        XCTAssertTrue(g.won)
        XCTAssertEqual(g.score, 0)
        XCTAssertEqual(g.rating?.key, "Perfect")
        XCTAssertTrue(g.shareText(streak: 3).hasPrefix("🪨 Slate #"))
        XCTAssertTrue(g.shareText(streak: 3).contains("🔴 Hard · 🔥3"))
        XCTAssertTrue(g.shareText(streak: 3).hasSuffix("\nTry it: https://gameshelf.co/slate/"))
    }

    /// The website can leave a square stuck: a wrong guess sits where a freed letter belongs, the word is wrong, the
    /// guess comes out, and the letter it needs is grayed out. Here the freed letter fills the square.
    func testFreedLetterFillsASquareAWrongGuessHeld() {
        var g = Game(day: .today, mode: .easy, words: board)
        // A wrong guess in PRINT's last square before PLANT (which frees T) is solved.
        g.place("D", at: Spot(row: 4, col: 4))
        _ = type(&g, 0, "PLANT"); g.complete(0)
        XCTAssertEqual(g.cells[4][4], Cell(kind: .guess, letter: "D"), "a freed letter doesn't overwrite a guess")
        g.clearGuesses(4)
        XCTAssertEqual(g.cells[4][4], Cell(kind: .fixed, letter: "T"))
    }

    func testStreaks() {
        var stats = Stats()
        var g1 = Game(day: DayKey(year: 2026, month: 12, day: 7), mode: .hard, words: board)
        for (r, w) in board.enumerated() { _ = type(&g1, r, w); g1.complete(r) }
        stats.record(g1)
        var g2 = Game(day: DayKey(year: 2026, month: 12, day: 8), mode: .hard, words: board)
        for (r, w) in board.enumerated() { _ = type(&g2, r, w); g2.complete(r) }
        stats.record(g2)
        stats.record(g2)   // the same day again doesn't count
        XCTAssertEqual(stats.gamesPlayed, 2)
        XCTAssertEqual(stats.currentStreak, 2)
        XCTAssertEqual(stats.liveStreak(today: DayKey(year: 2026, month: 12, day: 9)), 2)
        XCTAssertEqual(stats.liveStreak(today: DayKey(year: 2026, month: 12, day: 11)), 0)
    }

    func testRatings() {
        XCTAssertEqual(Rating.of(score: 0, mode: .easy).key, "Perfect")
        XCTAssertEqual(Rating.of(score: 5, mode: .easy).key, "Expert")
        XCTAssertEqual(Rating.of(score: 6, mode: .easy).key, "Skilled")
        XCTAssertEqual(Rating.of(score: 8, mode: .hard).key, "Master")
        XCTAssertEqual(Rating.of(score: 49, mode: .hard).key, "Completed")
    }

    func testGameShelfPayloadMatchesTheWebsiteShape() throws {
        var g = Game(day: DayKey(year: 2026, month: 12, day: 9), mode: .easy, words: board)
        for (r, w) in board.enumerated() where !g.isSolved(r) { if type(&g, r, w) == .right { g.complete(r) } }
        let p = ShelfStore.payload(for: g, stats: Stats(), version: "1.0.0")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
        for key in ["gameId", "gameName", "puzzleId", "puzzleNumber", "result", "streak", "meta", "grid", "scoreLine", "shareText", "source"] {
            XCTAssertNotNil(json[key], key)
        }
        XCTAssertEqual(json["gameId"] as? String, "slate")
        XCTAssertEqual(json["puzzleId"] as? String, "2026-12-09")
        XCTAssertEqual(json["puzzleNumber"] as? Int, 335)
        XCTAssertEqual(json["source"] as? String, "ios-app")
    }
}
