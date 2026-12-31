import XCTest
@testable import WordBoxing

/// What a hardware keyboard's keys mean (KeyCatcher hands them on). The UI test can only prove a letter key reaches the
/// app: XCUITest's Delete and Return presses never arrive on the iPad simulator. So those are checked here. The Android
/// app's HardwareKeysTest checks the same rules.
final class KeyboardTests: XCTestCase {
    private func fight(_ key: KeyCatcher.Key, myTurn: Bool = true, solving: Bool = false, full: Bool = false) -> HardwareKeys.Fight {
        HardwareKeys.fight(key, myTurn: myTurn, solving: solving, full: full, keyOff: { $0 == "E" })
    }

    func testPickingAWord() {
        XCTAssertEqual(HardwareKeys.entry(.letter("C"), ready: false), .type("C"))
        XCTAssertEqual(HardwareKeys.entry(.erase, ready: false), .erase)
        XCTAssertEqual(HardwareKeys.entry(.enter, ready: false), .nothing, "Return waits for five letters")
        XCTAssertEqual(HardwareKeys.entry(.enter, ready: true), .submit)
        XCTAssertEqual(HardwareKeys.entry(.down, ready: false), .rowDown)
    }

    func testALetterJabsUnlessItsKeyIsOff() {
        XCTAssertEqual(fight(.letter("S")), .jab("S"))
        XCTAssertEqual(fight(.letter("E")), .nothing, "a letter already tried")
        XCTAssertEqual(fight(.erase), .nothing)
    }

    func testReturnOpensTheKnockoutAndThrowsItOnlyWhenFull() {
        XCTAssertEqual(fight(.enter), .open)
        XCTAssertEqual(fight(.letter("E"), solving: true), .fill("E"), "a tried letter can go in a blank, as on the screen")
        XCTAssertEqual(fight(.erase, solving: true), .erase)
        XCTAssertEqual(fight(.enter, solving: true), .nothing, "blanks left")
        XCTAssertEqual(fight(.enter, solving: true, full: true), .throwIt)
        XCTAssertEqual(fight(.escape, solving: true), .close)
    }

    func testNothingHappensOutOfTurn() {
        for key in [KeyCatcher.Key.letter("S"), .erase, .enter, .escape] {
            XCTAssertEqual(fight(key, myTurn: false), .nothing)
            XCTAssertEqual(fight(key, myTurn: false, solving: true, full: true), .nothing)
        }
    }
}
