import XCTest
@testable import WordBoxing

/// The tablet size rules (docs/tablet-pattern.md), the same as the Android app's GameLayoutTest.
final class GameLayoutTests: XCTestCase {
    func testAPhoneKeepsThePhoneLayout() {
        let l = GameLayout(width: 393, height: 760)          // iPhone 16 Pro, inside the safe area
        XCTAssertFalse(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual([l.theirTile, l.myTile, l.pickTile, l.planTile], [60, 44, 58, 44], "the phone's tiles")
        XCTAssertEqual(l.key, (393 - 12 - 45 - 8) / 10, accuracy: 0.01, "the old phone formula")
        XCTAssertEqual(l.keyboardHeight, 3 * 48 + 2 * 8)
        XCTAssertEqual(l.textScale, 1)
        XCTAssertEqual(GameLayout(width: 440, height: 860).key, 36, "keys stop at 36 points on a big phone")
    }

    func testSplitScreenAtHalfAnIPadIsThePhoneLayout() {
        let l = GameLayout(width: 507, height: 1322)
        XCTAssertFalse(l.wide)
        XCTAssertEqual(l.theirTile, 60)
    }

    func testAnIPadUprightGrowsToTheTopSizeInOneColumn() {
        let l = GameLayout(width: 1024, height: 1322)        // 13-inch iPad, upright
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.theirTile, GameLayout.tabletTile, "tiles stop at 112 points")
        XCTAssertEqual(l.key, GameLayout.tabletKey, "keys stop at 62 points")
        XCTAssertEqual(l.pane, GameLayout.columnMax)
    }

    func testAnIPadSidewaysPutsTheWordsBesideTheKeyboard() {
        for (w, h) in [(1366.0, 980.0), (1133.0, 700.0)] {   // 13-inch, and an iPad mini
            let l = GameLayout(width: w, height: h)
            XCTAssertTrue(l.sideBySide)
            assertFits(l)
        }
    }

    func testAShortWindowShrinksTheTilesToFit() {
        let l = GameLayout(width: 1180, height: 460)
        XCTAssertTrue(l.sideBySide)
        XCTAssertLessThan(l.theirTile, GameLayout.tabletTile)
        XCTAssertLessThan(l.keyHeight, 64)
        assertFits(l)
    }

    func testHalfASidewaysIPadIsAWideColumn() {
        let l = GameLayout(width: 678, height: 980)
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        assertFits(l)
    }

    /// The words, the plan rows and the ten keys all fit across their half (or column).
    private func assertFits(_ l: GameLayout, line: UInt = #line) {
        XCTAssertLessThanOrEqual(l.theirTile * GameLayout.wordWide, l.pane + 0.01, "their word", line: line)
        XCTAssertLessThanOrEqual(l.pickTile * GameLayout.wordWide, l.pane + 0.01, "the word you pick", line: line)
        XCTAssertLessThanOrEqual(l.planTile * GameLayout.wordWide + 56, l.pane + 0.01, "a plan row", line: line)
        XCTAssertLessThanOrEqual(l.key * 10 + l.keyGap * 9, l.pane + 0.01, "ten keys", line: line)
    }
}
