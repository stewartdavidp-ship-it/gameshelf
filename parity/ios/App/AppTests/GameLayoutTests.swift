import XCTest
@testable import Parity

/// The tablet size rules (docs/tablet-pattern.md), the same as the Android app's GameLayoutTest.
final class GameLayoutTests: XCTestCase {
    func testAPhoneKeepsThePhoneLayout() {
        let l = GameLayout(width: 393, height: 759)          // iPhone 16, inside the safe area
        XCTAssertFalse(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.board, 393 - 32, "as wide as the screen, less its padding")
        XCTAssertEqual(l.textScale, 1)
        XCTAssertEqual(l.tileGap, 10)
        XCTAssertEqual(l.boardCorner, 26)
    }

    func testTheWideLayoutStartsAt600() {
        XCTAssertFalse(GameLayout(width: 599.5, height: 1000).wide)
        XCTAssertTrue(GameLayout(width: 600, height: 1000).wide)
    }

    func testSplitScreenAtHalfAnIPadIsThePhoneLayout() {
        XCTAssertFalse(GameLayout(width: 507, height: 1322).wide)
    }

    func testAnIPadUprightGrowsToTheTopSizeInOneColumn() {
        let l = GameLayout(width: 1032, height: 1332)        // 13-inch iPad, upright
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.board, GameLayout.boardMax, "the board stops at 680 points")
        XCTAssertEqual(l.columnWidth, GameLayout.boardMax)
    }

    func testAnIPadSidewaysPutsTheBoardBesideThePanel() {
        let l = GameLayout(width: 1376, height: 988)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.board, GameLayout.boardMax)
        XCTAssertEqual(l.panel, GameLayout.panelMax)
        XCTAssertLessThanOrEqual(l.columnWidth, 1376 - 2 * GameLayout.side)
    }

    func testAnIPadMiniSidewaysFitsBoth() {
        let l = GameLayout(width: 1133, height: 700)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.board, 700 - GameLayout.sidewaysChrome, accuracy: 0.01, "the height decides")
        XCTAssertLessThanOrEqual(l.columnWidth, 1133 - 2 * GameLayout.side + 0.01)
    }

    func testASmallWideWindowShrinksTheBoardNotThePanel() {
        let l = GameLayout(width: 700, height: 620)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.panel, GameLayout.panelMin)
        XCTAssertEqual(l.columnWidth, 700 - 2 * GameLayout.side, accuracy: 0.01)
    }

    func testHalfASidewaysIPadIsAWideColumn() {
        let l = GameLayout(width: 683, height: 988)
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertLessThanOrEqual(l.board, l.columnWidth)
        XCTAssertEqual(l.board, 988 - GameLayout.uprightChrome, accuracy: 0.01)
    }
}
