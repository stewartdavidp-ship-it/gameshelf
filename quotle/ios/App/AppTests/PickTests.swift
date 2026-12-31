import XCTest
@testable import Quotle

/// Picking and guessing from a hardware keyboard, and what a turn must keep, on the day the tap tests use
/// (2026-03-01, Emily Dickinson). The tap test can't prove Return and the arrows: XCUITest doesn't deliver them.
@MainActor
final class PickTests: XCTestCase {
    private func model() -> GameModel {
        let defaults = UserDefaults(suiteName: "quotle-pick-tests-\(UUID().uuidString)")!
        return GameModel(store: Store(defaults: defaults), source: QuoteSource(), today: DayKey(string: "2026-03-01")!)
    }

    func testReturnPicksTheFirstMatchThenGuessesIt() {
        let m = model()
        m.query = "twain"
        m.keyReturn()
        XCTAssertEqual(m.chosen, "Mark Twain")
        XCTAssertTrue(m.game.guesses.isEmpty, "the first Return only picks")
        m.keyReturn()
        XCTAssertEqual(m.game.guesses.map(\.author), ["Mark Twain"])
        XCTAssertEqual(m.query, "", "the box is empty for the next guess")
        XCTAssertNil(m.chosen)
    }

    func testReturnWithNothingTypedOrNoMatchDoesNothing() {
        let m = model()
        m.keyReturn()
        XCTAssertNil(m.chosen)
        m.query = "zzzz"
        m.keyReturn()
        XCTAssertNil(m.chosen)
        XCTAssertTrue(m.game.guesses.isEmpty)
    }

    func testTypingAfterAPickMakesReturnPickAgain() {
        let m = model()
        m.pick("Oscar Wilde")
        m.query = "twain"
        m.keyReturn()
        XCTAssertEqual(m.chosen, "Mark Twain", "never guesses someone who isn't what was typed")
        XCTAssertTrue(m.game.guesses.isEmpty)
    }

    func testTheArrowsMoveThePickAndStopAtTheEnds() {
        let m = model()
        let names = m.listed.flatMap(\.names)
        m.keyMove(1)
        XCTAssertEqual(m.chosen, names[0])
        m.keyMove(-1)
        XCTAssertEqual(m.chosen, names[0], "stops at the top")
        m.keyMove(1); m.keyMove(1)
        XCTAssertEqual(m.chosen, names[2])
        m.keyReturn()
        XCTAssertEqual(m.game.guesses.map(\.author), [names[2]])
    }

    func testTheListIsInEraOrderAndHasEveryoneOnce() {
        let m = model()
        XCTAssertEqual(m.listed.map(\.id), Theme.eras.filter { e in m.listed.contains { $0.id == e } })
        XCTAssertEqual(m.listed.flatMap(\.names).sorted(), m.game.candidates(m.library).sorted())
    }

    func testTappingAPersonAgainUnpicks() {
        let m = model()
        m.pick("Oscar Wilde")
        m.pick("Oscar Wilde")
        XCTAssertNil(m.chosen)
    }

    func testOpeningTheListStartsFreshButATurnKeepsIt() {
        let m = model()
        m.query = "wil"; m.pick("Oscar Wilde")
        m.showPicker = true                      // what turning upright does
        XCTAssertEqual(m.chosen, "Oscar Wilde")
        XCTAssertEqual(m.query, "wil")
        m.showPicker = false; m.openPicker()     // what the button does
        XCTAssertNil(m.chosen)
        XCTAssertEqual(m.query, "")
    }
}
