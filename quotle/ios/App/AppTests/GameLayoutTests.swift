import XCTest
@testable import Quotle

/// The tablet size rules (docs/tablet-pattern.md), the same as the Android app's GameLayoutTest.
final class GameLayoutTests: XCTestCase {
    func testAPhoneKeepsThePhoneLayout() {
        for (w, h) in [(393.0, 790.0), (320, 548), (440, 894)] {
            let l = GameLayout(width: w, height: h)
            XCTAssertFalse(l.wide)
            XCTAssertFalse(l.sideBySide)
            XCTAssertEqual(l.quoteSize(words: 12), 22, "the phone's sizes, as before")
            XCTAssertEqual(l.quoteSize(words: 31), 19)
            XCTAssertEqual(l.topGap, 0)
        }
    }

    func testSplitScreenAtHalfAnIPadIsThePhoneLayout() {
        XCTAssertFalse(GameLayout(width: 507, height: 1322).wide)
        XCTAssertFalse(GameLayout(width: 507, height: 400).sideBySide, "a short narrow window is still a phone's")
    }

    func testAnIPadUprightIsOneColumnWithTheQuoteAtItsTopSize() {
        let l = GameLayout(width: 1032, height: 1332)        // 13-inch iPad, upright
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.quoteWidth, 720)
        XCTAssertEqual(l.quoteSize(words: 12), 32, "the quote stops at 32 points")
        XCTAssertEqual(l.quoteSize(words: 31), 32 * 0.86, accuracy: 0.01)
        XCTAssertEqual(l.topGap, 140)
    }

    func testAnIPadSidewaysPutsTheListBesideTheQuote() {
        let l = GameLayout(width: 1376, height: 988)
        XCTAssertTrue(l.sideBySide)
        XCTAssertEqual(l.quoteWidth, 640)
        XCTAssertEqual(l.peopleWidth, 480)
        XCTAssertEqual(l.quoteSize(words: 12), 32)
        XCTAssertEqual(l.topGap, 0)
    }

    func testBothSidesFitEveryWideWindow() {
        for w in stride(from: 600.0, through: 1400, by: 20) {
            let l = GameLayout(width: w, height: w - 60)
            XCTAssertTrue(l.sideBySide)
            XCTAssertLessThanOrEqual(l.quoteWidth + l.peopleWidth + GameLayout.gap, w - 2 * GameLayout.margin + 0.01, "\(w) across")
            XCTAssertGreaterThanOrEqual(l.quoteWidth, 230, "\(w) across: the quote has room")
            XCTAssertGreaterThanOrEqual(l.peopleWidth, 280, "\(w) across: names have room")
            XCTAssertGreaterThanOrEqual(l.quoteSize(words: 12), 20)
        }
    }

    /// A resized iPad window's own buttons take up about 62 points across and 33 down of the space the game has.
    func testTheHeaderClearsAResizedWindowsButtons() {
        let buttons = CGSize(width: 62, height: 33)
        for (w, h) in [(400.0, 1250.0), (507, 900), (620, 800), (780, 700), (800, 600)] {
            let l = GameLayout(width: w, height: h)
            XCTAssertGreaterThanOrEqual(l.headerLeft + l.headerShift(buttons), 62, "\(w) x \(h)")
        }
        XCTAssertEqual(GameLayout(width: 780, height: 1250).headerShift(buttons), 0, "a tall wide window: the header is below them")
        XCTAssertEqual(GameLayout(width: 1366, height: 988).headerShift(buttons), 0, "wide enough: the header is beside them")
        for (w, h) in [(393.0, 790.0), (744, 1100), (1032, 1332), (1376, 988)] {
            XCTAssertEqual(GameLayout(width: w, height: h).headerShift(.zero), 0, "full screen: nothing moves")
        }
    }

    func testHalfASidewaysIPadIsAColumn() {
        let l = GameLayout(width: 678, height: 988)
        XCTAssertTrue(l.wide)
        XCTAssertFalse(l.sideBySide)
        XCTAssertEqual(l.quoteWidth, 630)
        XCTAssertEqual(l.quoteSize(words: 12), 31.5)
    }
}
