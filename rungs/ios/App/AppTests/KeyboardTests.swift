import XCTest
@testable import Rungs

/// The hardware-keyboard functions on the model (KeyCatcher calls them). The UI test can only prove a letter key reaches
/// the app: XCUITest's other keys never arrive on the iPad simulator, and none arrive on the iPhone simulator. So Return,
/// Space, Delete and the arrows are checked here.
@MainActor
final class KeyboardTests: XCTestCase {
    private func model() -> GameModel {
        let defaults = UserDefaults(suiteName: "rungs-keyboard-tests-\(UUID().uuidString)")!
        let m = GameModel(store: Store(defaults: defaults), today: DayKey(string: "2026-12-30")!)
        XCTAssertEqual(m.game.puzzle.stackName, "Baseball hits")
        return m
    }

    private func id(_ m: GameModel, _ word: String) -> Int { m.game.dealt.first { m.game.puzzle.word($0) == word }! }
    private func words(_ m: GameModel, _ rung: Int) -> [String]? { m.game.rungs[rung]?.map { m.game.puzzle.word($0) } }

    func testALetterOutlinesTheNextWordThatStartsWithItAndPicksNothing() {
        let m = model()
        XCTAssertNil(m.cursor)
        m.keyLetter("h")
        XCTAssertEqual(m.cursor, .word(id(m, "HOMER")))
        XCTAssertNil(m.selected, "a letter only moves the outline")
        m.keyLetter("T")
        let first = m.cursor
        m.keyLetter("T")
        XCTAssertNotEqual(m.cursor, first, "the same letter again goes on to the other T word")
        m.keyLetter("T")
        XCTAssertEqual(m.cursor, first, "and round again")
        m.keyLetter("Z")
        XCTAssertEqual(m.cursor, first, "no word starts with Z")
    }

    func testReturnPicksThenPairs() {
        let m = model()
        m.keyLetter("H"); m.keyReturn()
        XCTAssertEqual(m.selected, id(m, "HOMER"))
        m.keyLetter("B"); m.keyReturn()
        XCTAssertEqual(words(m, 0), ["HOMER", "BED"])
        XCTAssertNil(m.selected)
        guard case .word(let here) = m.cursor else { return XCTFail("the outline moves on to a word still in the pool") }
        XCTAssertFalse(m.game.stacked.contains(here))
    }

    func testDeleteUndoesThePickThenTakesTheTopRungApart() {
        let m = model()
        m.keyLetter("H"); m.keyReturn(); m.keyLetter("B"); m.keyReturn()
        m.keyLetter("A"); m.keyReturn()
        XCTAssertNotNil(m.selected)
        m.keyErase()
        XCTAssertNil(m.selected)
        XCTAssertEqual(m.game.filledCount, 1)
        m.keyErase()
        XCTAssertEqual(m.game.filledCount, 0)
    }

    func testArrowsWalkTheWordsAndTheLadder() {
        let m = model()
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[0]), "the first arrow outlines the first word")
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[1]))
        m.keyMove(rows: 1, cols: 0)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[5]))
        m.keyMove(rows: 0, cols: -1); m.keyMove(rows: 0, cols: -1)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[4]), "an empty ladder takes no outline")
        // Put the first two words on the ladder: the arrows skip their empty places.
        m.tapWord(m.game.dealt[0]); m.tapWord(m.game.dealt[1])
        XCTAssertNil(m.cursor, "a touch puts the outline away")
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[2]))
        m.keyMove(rows: 0, cols: -1)
        XCTAssertEqual(m.cursor, .rung(0), "Left past the words goes to the ladder")
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[2]))
        m.keyMove(rows: -1, cols: 0)
        XCTAssertEqual(m.cursor, .rung(0), "Up from the top row goes to the ladder")
        m.keyMove(rows: 1, cols: 0)
        XCTAssertEqual(m.cursor, .word(m.game.dealt[2]))
    }

    func testSpaceFlipsAndShiftArrowMovesARung() {
        let m = model()
        m.drop(id(m, "HOMER"), onto: id(m, "SIMPSON"))
        m.drop(id(m, "SINGLE"), onto: id(m, "BED"))
        m.keyMove(rows: 1, cols: 0); m.keyMove(rows: -1, cols: 0); m.keyMove(rows: -1, cols: 0)
        while case .word = m.cursor { m.keyMove(rows: -1, cols: 0) }
        XCTAssertEqual(m.cursor, .rung(0))
        let before = words(m, 0)!
        m.keySpace()
        XCTAssertEqual(words(m, 0), before.reversed())
        m.keyMoveRung(up: true)
        XCTAssertEqual(words(m, 1), before.reversed())
        XCTAssertEqual(m.cursor, .rung(1), "the outline goes with the rung")
        m.keyMoveRung(up: true)
        XCTAssertEqual(m.cursor, .rung(1), "an empty rung above can't be swapped with")
        m.keyErase()
        XCTAssertEqual(m.game.filledCount, 1, "Delete takes the outlined rung apart")
    }

    func testReturnClimbsOnceFourRungsAreUp() async throws {
        let m = model()
        for (a, b) in [("SINGLE", "BED"), ("DOUBLE", "AGENT"), ("TRIPLE", "THREAT"), ("HOMER", "SIMPSON")] where m.game.filledCount < 4 {
            m.drop(id(m, a), onto: id(m, b))
        }
        XCTAssertTrue(m.game.canClimb)
        XCTAssertEqual(m.game.attemptsUsed, 0)
        m.keyReturn()
        XCTAssertTrue(m.game.won)
    }
}
