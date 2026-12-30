import UIKit
import XCTest
@testable import Parity

/// The hardware-keyboard functions on the model, and which keys call them (KeyCatcher). The UI test can only prove a
/// letter key reaches the app (docs/tablet-pattern.md), so the arrows, Return, Space and redo are checked here.
@MainActor
final class KeyboardTests: XCTestCase {
    /// A fresh daily Easy board, kept in its own settings.
    private func model() -> GameModel {
        let store = Store(defaults: UserDefaults(suiteName: "parity-keyboard-tests-\(UUID().uuidString)")!)
        store.level = .easy
        let m = GameModel(store: store)
        m.newDaily()
        return m
    }

    private func go(_ m: GameModel, to square: Int) {
        if m.cursor == nil { m.keyMove(rows: 0, cols: 1) }
        while m.cursor! / 3 < square / 3 { m.keyMove(rows: 1, cols: 0) }
        while m.cursor! / 3 > square / 3 { m.keyMove(rows: -1, cols: 0) }
        while m.cursor! % 3 < square % 3 { m.keyMove(rows: 0, cols: 1) }
        while m.cursor! % 3 > square % 3 { m.keyMove(rows: 0, cols: -1) }
    }

    func testTheFirstArrowShowsThePlaceInTheCenterAndTheNextOnesMoveIt() {
        let m = model()
        XCTAssertNil(m.cursor, "nothing shows until a key is pressed")
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, 4)
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, 5)
        m.keyMove(rows: 0, cols: 1)
        XCTAssertEqual(m.cursor, 5, "it stops at the edge")
        m.keyMove(rows: -1, cols: 0)
        XCTAssertEqual(m.cursor, 2)
        XCTAssertEqual(m.game?.moves, 0, "moving around the board is not a move")
    }

    func testReturnPicksATileUpAndSwapsItAndZTakesItBack() throws {
        let m = model()
        let start = try XCTUnwrap(m.game?.board)
        let best = try XCTUnwrap(m.table.bestMove(start))
        go(m, to: best.a)
        m.keyAct()
        XCTAssertEqual(m.selected, best.a)
        go(m, to: best.b)
        m.keyAct()
        XCTAssertEqual(m.game?.moves, 1)
        XCTAssertEqual(m.game?.board[best.b], start[best.a])
        XCTAssertEqual(m.cursor, best.b, "the place on the board is kept after a move")
        m.keyUndo()
        XCTAssertEqual(m.game?.moves, 0)
        XCTAssertEqual(m.game?.board, start)
        m.keyRedo()
        XCTAssertEqual(m.game?.moves, 1)
    }

    func testATouchPutsTheKeyboardsPlaceAway() {
        let m = model()
        m.keyMove(rows: 0, cols: 1)
        m.tap(0)
        XCTAssertNil(m.cursor)
    }

    func testALessonHasNoUndo() {
        let m = model()
        m.startLessons()
        let told = m.message
        m.keyUndo()
        XCTAssertEqual(m.message, told)
    }

    func testTheKeys() {
        typealias Catcher = KeyCatcher.CatcherView
        XCTAssertEqual(Catcher.key(.keyboardLeftArrow, "", []), .move(rows: 0, cols: -1))
        XCTAssertEqual(Catcher.key(.keyboardRightArrow, "", []), .move(rows: 0, cols: 1))
        XCTAssertEqual(Catcher.key(.keyboardUpArrow, "", []), .move(rows: -1, cols: 0))
        XCTAssertEqual(Catcher.key(.keyboardDownArrow, "", .numericPad), .move(rows: 1, cols: 0), "iPadOS marks arrows as number-pad keys")
        XCTAssertEqual(Catcher.key(.keyboardReturnOrEnter, "\r", []), .act)
        XCTAssertEqual(Catcher.key(.keyboardSpacebar, " ", []), .act)
        XCTAssertEqual(Catcher.key(.keyboardZ, "z", []), .undo)
        XCTAssertEqual(Catcher.key(.keyboardZ, "z", .command), .undo)
        XCTAssertEqual(Catcher.key(.keyboardZ, "Z", .shift), .redo)
        XCTAssertEqual(Catcher.key(.keyboardZ, "z", [.shift, .command]), .redo)
        XCTAssertNil(Catcher.key(.keyboardComma, ",", .command), "Command and comma is the menu's")
        XCTAssertNil(Catcher.key(.keyboardLeftArrow, "", .command))
        XCTAssertNil(Catcher.key(.keyboardB, "b", []))
    }
}
