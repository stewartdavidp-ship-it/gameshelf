import XCTest
@testable import GameShelf

/// The layout chosen from a width (HubLayout.swift): the same numbers as the Android app's HubLayoutTest.kt.
final class HubLayoutTests: XCTestCase {
    func testPhonesAndHalfWindowsKeepThePhoneLayout() {
        for w in [320, 375, 402, 440, 507, 599] as [CGFloat] {
            let l = HubLayout(width: w)
            XCTAssertFalse(l.wide, "\(w)"); XCTAssertFalse(l.twoPanes, "\(w)")
            XCTAssertNil(l.listContentMax, "\(w)"); XCTAssertNil(l.detailContentMax, "\(w)"); XCTAssertNil(l.listMargin, "\(w)")
        }
    }

    func testBetweenAPhoneAndTwoPanesIsOneCenteredColumn() {
        for w in [600, 678, 719] as [CGFloat] {
            let l = HubLayout(width: w)
            XCTAssertTrue(l.wide, "\(w)"); XCTAssertFalse(l.twoPanes, "\(w)")
            XCTAssertEqual(l.listContentMax, 640); XCTAssertEqual(l.detailContentMax, 640)
        }
        XCTAssertEqual(HubLayout(width: 600).listMargin, 0)
        XCTAssertEqual(HubLayout(width: 700).listMargin, 30)
    }

    /// Every full-screen iPad, both ways round: the list keeps a phone's width, the page has at least one too.
    func testEveryFullScreenIPadGetsTwoComfortablePanes() {
        for w in [744, 768, 810, 820, 834, 1024, 1032, 1080, 1133, 1180, 1210, 1366, 1376] as [CGFloat] {
            let l = HubLayout(width: w)
            XCTAssertTrue(l.twoPanes, "\(w)")
            XCTAssertGreaterThanOrEqual(l.listWidth, 340, "\(w)"); XCTAssertLessThanOrEqual(l.listWidth, 420, "\(w)")
            XCTAssertGreaterThanOrEqual(w - l.listWidth, 380, "\(w)")
            XCTAssertNil(l.listContentMax, "the list fills its pane at \(w)")
            XCTAssertEqual(l.detailContentMax, 720)
        }
    }
}
