import XCTest
@testable import Slate

/// The hardware-keyboard functions on the model (KeyCatcher calls them). The UI test can only prove a letter key reaches
/// the app: XCUITest's Delete and Return presses never arrive on the iPad simulator, and no key arrives on the iPhone
/// simulator. So Delete, Return and the arrows are checked here, on the same March 1 board the UI tests use.
@MainActor
final class KeyboardTests: XCTestCase {
    private func model() -> GameModel {
        let defaults = UserDefaults(suiteName: "slate-keyboard-tests-\(UUID().uuidString)")!
        return GameModel(store: Store(defaults: defaults), today: DayKey(string: "2026-03-01")!)
    }

    func testALetterFillsTheFirstOpenSquareWhenNoneIsPicked() {
        let m = model()
        XCTAssertNil(m.selected)
        m.keyLetter("B", clue: false)
        XCTAssertEqual(m.game.cells[0][1].kind, .guess)
        XCTAssertEqual(m.game.cells[0][1].letter, "B")
        XCTAssertEqual(m.selected, Spot(row: 0, col: 4), "the gold square moves on to the word's next open square")
    }

    func testAVowelIsRefusedAndPlacesNothing() {
        let m = model()
        m.keyLetter("E", clue: false)
        XCTAssertFalse(m.game.cells.joined().contains { $0.kind == .guess })
    }

    func testDeleteTakesTheLastLetterBackOutAndPicksItsSquare() {
        let m = model()
        m.keyLetter("B", clue: false)
        m.keyErase()
        XCTAssertEqual(m.game.cells[0][1].kind, .empty)
        XCTAssertEqual(m.selected, Spot(row: 0, col: 1))
    }

    func testReturnGoesToTheNextWordsFirstOpenSquare() {
        let m = model()
        m.keyLetter("B", clue: false)
        m.keyReturn()
        XCTAssertEqual(m.selected?.row, 1)
        XCTAssertEqual(m.game.cells[1][m.selected!.col].kind, .empty)
    }

    func testArrowsMoveTheGoldSquareToSquaresThatTakeALetter() {
        let m = model()
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.selected, Spot(row: 0, col: 1), "the first arrow picks the first open square")
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.selected, Spot(row: 0, col: 4), "skips the given vowels")
        m.keyMove(rows: 1, cols: 0)
        XCTAssertEqual(m.selected?.row, 1)
    }
}
