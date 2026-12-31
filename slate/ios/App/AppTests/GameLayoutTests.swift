import XCTest
@testable import Slate

/// The tablet size rules (docs/tablet-pattern.md), the same as the Android app's GameLayoutTest.
final class GameLayoutTests: XCTestCase {
    func testAPhoneKeepsThePhoneLayout() {
        let l = GameLayout(width: 393, height: 790)          // iPhone 16 Pro, inside the safe area
        XCTAssertFalse(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.tile, min(58, (393 - 48) / 5.9 - 6, (790 - 360) / 8.9), accuracy: 0.01, "the old phone formula")
        XCTAssertEqual(l.key, min(52, (393 - 16 - 36) / 7), accuracy: 0.01)
    }

    func testSplitScreenAtHalfAnIPadIsThePhoneLayout() {
        XCTAssertFalse(GameLayout(width: 507, height: 1322).wide)
    }

    /// A narrow, tall iPad window: the board and its score column fit, so they don't push the header off the sides.
    func testANarrowIPadWindowFitsTheWholeBoard() {
        for w in [320.0, 375, 418, 440, 507, 599] {
            let l = GameLayout(width: w, height: 1250, iPad: true)
            XCTAssertLessThanOrEqual(l.tile * GameLayout.boardWide, w - 32 + 0.01, "\(w) wide")
        }
        XCTAssertEqual(GameLayout(width: 507, height: 1322, iPad: true).tile, GameLayout(width: 507, height: 1322).tile, "split screen is as it was")
        XCTAssertEqual(GameLayout(width: 1024, height: 1322, iPad: true).tile, GameLayout(width: 1024, height: 1322).tile, "so is full screen")
    }

    func testAnIPadUprightGrowsToTheTopSizeInOneColumn() {
        let l = GameLayout(width: 1024, height: 1322)        // 13-inch iPad, upright
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.tile, GameLayout.tabletTile, "tiles stop at 84 points")
        XCTAssertEqual(l.key, GameLayout.tabletKey, "keys stop at 72 points")
        XCTAssertEqual(l.columnWidth, GameLayout.columnMax)
    }

    func testAnIPadSidewaysPutsTheBoardBesideTheKeyboard() {
        let l = GameLayout(width: 1366, height: 980)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.tile, GameLayout.tabletTile)
        XCTAssertLessThanOrEqual(l.tile * GameLayout.boardTall, 980 - 96, "the board fits the height")
    }

    func testAWideButShortWindowShrinksTheBoardToFit() {
        let l = GameLayout(width: 1180, height: 700)
        XCTAssertTrue(l.sideBySide)
        XCTAssertLessThan(l.tile, GameLayout.tabletTile)
        XCTAssertLessThanOrEqual(l.tile * GameLayout.boardTall, 700 - 96 + 0.01)
    }

    func testHalfASidewaysIPadIsAWideColumn() {
        let l = GameLayout(width: 678, height: 980)
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertLessThanOrEqual(l.tile * GameLayout.boardWide, l.columnWidth + 0.01, "the board fits the column")
    }
}
