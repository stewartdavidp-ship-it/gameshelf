import XCTest
@testable import GameShelf

/// What the arrow keys, Tab, Return and Escape do in a list (HubNav.swift). XCUITest can't send every key to the iPad
/// simulator, so the whole set is checked here and the tap test checks that a key arrives at all.
@MainActor
final class HubNavTests: XCTestCase {
    let games: [HubPage] = [.game("slate"), .game("parity"), .game("rungs")]
    let today = DayKey(year: 2026, month: 12, day: 9)

    private func press(_ nav: HubNav, _ keys: HubKey..., fallback: HubPage? = .game("slate"), twoPanes: Bool) -> String? {
        var open: String?
        for k in keys { open = nav.press(k, items: games, fallback: fallback, twoPanes: twoPanes, today: today) }
        return open
    }

    func testTwoPanesArrowsChangeTheGameAndReturnOpensIt() {
        let nav = HubNav()
        XCTAssertEqual(press(nav, .enter, twoPanes: true), "slate", "the first game is chosen to begin with")
        XCTAssertNil(press(nav, .down, twoPanes: true))
        XCTAssertEqual(nav.picks[.today], .game("parity"))
        _ = press(nav, .next, .next, .down, twoPanes: true)
        XCTAssertEqual(nav.picks[.today], .game("rungs"), "and it stops at the end")
        XCTAssertEqual(press(nav, .enter, twoPanes: true), "rungs")
        _ = press(nav, .previous, .up, .up, twoPanes: true)
        XCTAssertEqual(nav.picks[.today], .game("slate"))
        XCTAssertEqual(nav.keyMoves, 4, "only moves that went somewhere scroll the list")
    }

    func testOnePaneArrowsMarkReturnOpensThePageThenTheGameAndEscapeGoesBack() {
        let nav = HubNav()
        XCTAssertNil(press(nav, .down, .down, twoPanes: false))
        XCTAssertNil(nav.picks[.today], "moving opens nothing")
        XCTAssertEqual(nav.marked(.today, fallback: nil, twoPanes: false), .game("parity"))
        XCTAssertNil(press(nav, .enter, twoPanes: false))
        XCTAssertEqual(nav.picks[.today], .game("parity"), "Return shows its page")
        XCTAssertEqual(press(nav, .enter, twoPanes: false), "parity", "Return again opens the game")
        _ = press(nav, .down, .escape, twoPanes: false)
        XCTAssertNil(nav.picks[.today], "Escape goes back")
        XCTAssertEqual(nav.marked(.today, fallback: nil, twoPanes: false), .game("parity"), "to the same place in the list")
    }

    func testAChoiceOutlivesATurnAndANarrowWindow() {
        let nav = HubNav()
        nav.choose(.game("rungs"), in: .today)
        XCTAssertEqual(nav.marked(.today, fallback: .game("slate"), twoPanes: true), .game("rungs"))
        nav.tab = .history
        nav.tab = .today
        XCTAssertEqual(nav.picks[.today], .game("rungs"))
    }

    func testHistoryWalksTheCalendarThenTheGames() {
        func step(_ from: HubPage?, _ key: HubKey) -> HubPage? { HubNav.step(from: from, key, in: games, days: true, today: today) }
        let day = HubPage.day(today)
        XCTAssertEqual(step(day, .left), .day(DayKey(year: 2026, month: 12, day: 8)))
        XCTAssertEqual(step(day, .right), day, "not past today")
        XCTAssertEqual(step(day, .up), .day(DayKey(year: 2026, month: 12, day: 2)))
        XCTAssertEqual(step(.day(DayKey(year: 2026, month: 12, day: 1)), .left), .day(DayKey(year: 2026, month: 11, day: 30)))
        XCTAssertEqual(step(.day(DayKey(year: 2026, month: 12, day: 2)), .down), day)
        XCTAssertEqual(step(day, .down), .game("slate"), "below the calendar are the games")
        XCTAssertEqual(step(day, .next), .game("slate"))
        XCTAssertEqual(step(.game("slate"), .up), day, "and back up")
        XCTAssertEqual(step(.game("rungs"), .down), .game("rungs"))
    }

    func testAnEmptyListTakesKeysQuietly() {
        let nav = HubNav()
        for k in [HubKey.up, .down, .left, .right, .next, .previous, .enter, .escape] {
            XCTAssertNil(nav.press(k, items: [], fallback: nil, twoPanes: true, today: today))
            XCTAssertNil(nav.press(k, items: [], fallback: nil, twoPanes: false, today: today))
        }
        XCTAssertNil(nav.picks[.today])
    }
}
