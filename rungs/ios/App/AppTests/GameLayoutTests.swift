import XCTest
@testable import Rungs

/// The tablet size rules (docs/tablet-pattern.md), the same as the Android app's GameLayoutTest.
final class GameLayoutTests: XCTestCase {
    func testAPhoneKeepsThePhoneLayout() {
        let l = GameLayout(width: 393, height: 790)          // iPhone 16 Pro, inside the safe area
        XCTAssertFalse(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.tile, 52)
        XCTAssertEqual(l.wordsWidth, 393 - 32)
        XCTAssertEqual(l.wordFont, 15)
        XCTAssertEqual(l.pictureFont, 30)
        XCTAssertEqual(l.button, 52)
        XCTAssertEqual(l.textScale, 1)
        // The old phone formula for the ladder.
        for h: CGFloat in [260, 380, 460] {
            let gap = max(10, min(22, h * 0.05))
            XCTAssertEqual(l.rungs(in: h).gap, gap, accuracy: 0.01)
            XCTAssertEqual(l.rungs(in: h).height, max(46, min(74, (h - gap * 3 - 24) / 4)), accuracy: 0.01)
        }
    }

    func testSplitScreenAtHalfAnIPadIsThePhoneLayout() {
        let l = GameLayout(width: 507, height: 1322)
        XCTAssertFalse(l.wide)
        XCTAssertEqual(l.rungs(in: 1000).height, GameLayout.phoneRung, "a tall narrow window doesn't stretch the rungs")
    }

    func testAnIPadUprightGrowsToTheTopSizeInOneColumn() {
        let l = GameLayout(width: 1024, height: 1322)        // 13-inch iPad, upright
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.tile, GameLayout.tabletTile, "tiles stop at 92 points")
        XCTAssertEqual(l.rungs(in: 900).height, GameLayout.tabletRung, "rungs stop at 124 points")
        XCTAssertEqual(l.columnWidth, GameLayout.columnMax)
        XCTAssertEqual(l.ladderX, 0.5)
    }

    func testAnIPadSidewaysPutsTheLadderBesideTheWords() {
        let l = GameLayout(width: 1366, height: 980)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.tile, GameLayout.tabletTile)
        XCTAssertEqual(l.wordsWidth, GameLayout.paneMax)
        XCTAssertEqual(l.ladderX, 0.25, "the sparks rise from the ladder")
    }

    func testAWideButShortWindowShrinksThePiecesToFit() {
        let l = GameLayout(width: 1000, height: 560)
        XCTAssertTrue(l.sideBySide)
        XCTAssertLessThan(l.tile, GameLayout.tabletTile)
        XCTAssertGreaterThanOrEqual(l.tile, GameLayout.phoneTile)
        let r = l.rungs(in: 560 - 70)
        XCTAssertLessThanOrEqual(r.height * 4 + r.gap * 3 + 24, 560 - 70 + 0.01, "the ladder fits the height")
    }

    func testHalfASidewaysIPadIsAWideColumn() {
        let l = GameLayout(width: 678, height: 980)
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.wordsWidth, l.columnWidth)
        XCTAssertLessThanOrEqual(l.columnWidth, 678 - 64)
    }
}
