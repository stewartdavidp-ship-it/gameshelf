import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs on a fixed made-up day (a Monday, when the Easy daily is
/// 10 moves), with fresh storage and no Game Center (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0
    static let day = "2026-09-28"

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-ParityDay", Self.day, "-ParityReset", "-ParityNoGameCenter", "-ParitySkipLessons"]
        app.launch()
    }

    /// Taps an element and fails if the screen's accessibility tree is the same afterwards.
    func tap(_ e: XCUIElement, _ what: String, at point: CGVector? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        if !e.waitForExistence(timeout: 3) { print("SCREEN WHEN MISSING \(what):\n\(app.debugDescription)") }
        XCTAssertTrue(e.exists, "\(what): not on screen", file: file, line: line)
        let before = screen()
        if let point { e.coordinate(withNormalizedOffset: point).tap() } else { e.tap() }
        taps += 1
        expectChange(from: before, what, "tapping it", file: file, line: line)
    }

    func expectChange(from before: String, _ what: String, _ how: String, file: StaticString = #filePath, line: UInt = #line) {
        let exp = expectation(for: NSPredicate { _, _ in self.screen() != before }, evaluatedWith: nil)
        let r = XCTWaiter.wait(for: [exp], timeout: 8)
        if r != .completed { print("SCREEN BEFORE \(what):\n\(before)\nSCREEN AFTER \(what):\n\(screen())"); snap("FAIL-\(what)") }
        XCTAssertEqual(r, .completed, "\(what): \(how) changed nothing", file: file, line: line)
    }

    /// What is on screen, without the memory addresses the description carries (they differ on every read, so
    /// comparing them would count every tap as a change).
    func screen() -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    /// Rows lower in a list only exist once scrolled to.
    func reach(_ e: XCUIElement) {
        var n = 0
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 4 { app.swipeUp(); n += 1 }
    }

    func hold(_ e: XCUIElement, _ what: String, seconds: TimeInterval = 0.9, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 5), "\(what): not on screen", file: file, line: line)
        let before = screen()
        e.press(forDuration: seconds)
        taps += 1
        expectChange(from: before, what, "holding it", file: file, line: line)
    }

    /// Drags one tile onto another.
    func drag(_ a: XCUIElement, onto b: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        let before = screen()
        a.press(forDuration: 0.15, thenDragTo: b)
        taps += 1
        expectChange(from: before, what, "dragging it", file: file, line: line)
    }

    /// Saves a screenshot when TAP_SNAP_DIR (servicehouse's ios.py tap-test sets it) or PARITY_SNAP_DIR is set
    /// (xcodebuild: TEST_RUNNER_PARITY_SNAP_DIR=/some/dir). On an iPad the names start with "ipad-".
    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["PARITY_SNAP_DIR"] else { return }
        let file = (isTablet ? "ipad-" : "") + name
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
    }

    /// The screen as it looks, as in Slate's tap test: sideways, the screenshot keeps the screen's own upright pixels with
    /// the picture on its side, so turn them the way the device is turned. The pixel size is read from the CGImage: the
    /// UIImage's own size can already say "landscape" while the pixels underneath are still upright.
    func upright(_ shot: UIImage) -> UIImage {
        let o = XCUIDevice.shared.orientation
        guard let cg = shot.cgImage, cg.width < cg.height else { return shot }
        let window = app.windows.firstMatch.frame
        guard window.width > window.height else { return shot }
        let turned = UIImage(cgImage: cg, scale: 1, orientation: o == .landscapeRight ? .right : .left)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in turned.draw(in: CGRect(origin: .zero, size: turned.size)) }
    }

    /// An iPad run: `ios.py tap-test parity --tablet` sets TAP_TABLET=1.
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }

    func tile(_ v: Int) -> XCUIElement { any("tile-\(v)") }
    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The two tiles the Hint button lit.
    func hinted() -> [XCUIElement] { (1...9).map(tile).filter { ($0.value as? String) == "hint" } }

    /// Plays the hinted move: by dragging, or by tapping one tile and then the other.
    func playHint(byDrag: Bool, _ n: Int) throws {
        tap(any("hint"), "hint \(n)")
        let pair = hinted()
        XCTAssertEqual(pair.count, 2, "hint \(n) lights two tiles")
        guard pair.count == 2 else { return }
        if byDrag { drag(pair[0], onto: pair[1], "drag for hint \(n)") }
        else { tap(pair[0], "pick for hint \(n)"); tap(pair[1], "drop for hint \(n)") }
    }

    /// Solves the board on screen by following hints, until the result sheet appears.
    func solveByHints(byDrag: Bool, limit: Int = 40) throws {
        var n = 0
        while !any("headline").exists && n < limit {
            n += 1
            try playHint(byDrag: byDrag && n % 2 == 0, n)
            if any("headline").waitForExistence(timeout: 0.5) { break }
        }
        XCTAssertTrue(any("headline").waitForExistence(timeout: 6), "the result sheet appears when the board is home")
    }

    /// The first-launch lessons: each is played with a finger, then a real Starter board appears.
    func testLessonsWalkThrough() throws {
        app.terminate()
        app.launchArguments = ["-ParityDay", Self.day, "-ParityReset", "-ParityNoGameCenter"]
        app.launch()
        XCTAssertTrue(any("lesson-title").waitForExistence(timeout: 8), "the lessons show on first launch")
        var moves = 0
        for _ in 0..<12 where any("lesson-title").exists {
            snap("lesson-\(moves)")
            tap(any("hint"), "show me where")
            let pair = hinted()
            guard pair.count == 2 else { break }
            drag(pair[0], onto: pair[1], "lesson move \(moves)")
            moves += 1
            sleep(2)
        }
        XCTAssertEqual(moves, 4, "four lesson moves (sideways; up and down, then a sum-10 trade; the 5's jump)")
        XCTAssertTrue(any("chip").waitForExistence(timeout: 5), "a real board follows the lessons")
        XCTAssertTrue(any("chip").label.hasPrefix("PRACTICE"), "new players start on a practice board")
        snap("after-lessons")
        tap(any("play-today"), "play today's puzzle")
        XCTAssertEqual(any("chip").label, "TODAY #7 · EASY", "the button goes to today's Easy board")
    }

    /// The one-time Game Center name card (shown here with a made-up name; real sign-in is off in tests).
    func testNameCardKeepIt() throws {
        app.terminate()
        app.launchArguments = ["-ParityDay", Self.day, "-ParityReset", "-ParityNoGameCenter", "-ParitySkipLessons",
                               "-ParityNameCard", "MadeUpOtter42"]
        app.launch()
        let text = any("name-card-text")
        XCTAssertTrue(text.waitForExistence(timeout: 5), "the name card shows")
        XCTAssertTrue(text.label.contains("MadeUpOtter42"), "it names the player")
        XCTAssertTrue(any("name-change").exists, "Change name is offered")
        snap("name-card")
        tap(any("name-keep"), "Keep it")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: any("name-card-text"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed, "Keep it closes the card")
    }

    /// The gameshelf-parity://today link (what the Game Shelf app opens) goes from a practice board to today's puzzle.
    func testTodayLinkOpensToday() throws {
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8))
        XCTAssertTrue(any("chip").label.hasPrefix("PRACTICE"), "a fresh player starts on a practice board")
        XCUIDevice.shared.system.open(URL(string: "gameshelf-parity://today")!)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.buttons["Open"].waitForExistence(timeout: 2) { springboard.buttons["Open"].tap() }
        let today = expectation(for: NSPredicate(format: "label == %@", "TODAY #7 · EASY"), evaluatedWith: any("chip"))
        XCTAssertEqual(XCTWaiter.wait(for: [today], timeout: 8), .completed, "the link opens today's Easy board")
        snap("today-link")
    }

    func testSkipLessons() throws {
        app.terminate()
        app.launchArguments = ["-ParityDay", Self.day, "-ParityReset", "-ParityNoGameCenter"]
        app.launch()
        XCTAssertTrue(any("lesson-skip").waitForExistence(timeout: 8))
        tap(any("lesson-skip"), "skip the lessons")
        XCTAssertTrue(any("chip").waitForExistence(timeout: 5))
    }

    // MARK: iPad (skipped on iPhone, which stays upright)

    /// Everything a turn must keep: which board, where every tile is, the picked tile, and the moves made and left.
    func boardState() -> String {
        let tiles = (1...9).map { v in tile(v).label + (tile(v).isSelected ? " picked" : "") }
        return ([any("chip").label, any("distance").label, any("path").value as? String ?? ""] + tiles).joined(separator: " | ")
    }

    /// Turning the iPad mid-game keeps the level, the board, the picked tile and the move count; the game plays on
    /// sideways to its end, and the menu and the result show sideways too.
    func testTabletTurnsMidGame() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        snap("1-portrait")
        tap(any("play-today"), "play today's puzzle")
        try playHint(byDrag: false, 1)
        try playHint(byDrag: true, 2)
        tap(any("hint"), "hint, for a tile that can move")
        let next = try XCTUnwrap(hinted().first)
        tap(next, "pick that tile up")
        XCTAssertTrue((1...9).contains { tile($0).isSelected }, "a tile is picked")
        let before = boardState()
        XCTAssertTrue(before.contains("Move 2 of 2"), "two moves made: \(before)")
        snap("2-portrait-midgame")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("3-landscape-midgame")
        XCTAssertEqual(boardState(), before, "the board, the picked tile and the move count are kept through the turn")
        let window = app.windows.firstMatch.frame
        XCTAssertGreaterThan(window.width, window.height, "the app turned with the iPad")
        XCTAssertGreaterThan(any("hint").frame.minX, any("board").frame.maxX, "sideways, the buttons sit beside the board")
        XCTAssertGreaterThan(any("distance").frame.minX, any("board").frame.maxX, "and so does the number")
        for id in ["board", "hint", "path", "show-me", "menu"] {
            XCTAssertTrue(window.contains(any(id).frame), "\(id) is all on screen sideways: \(any(id).frame) in \(window)")
        }

        tap(any("menu"), "menu, sideways")
        snap("4-landscape-menu")
        tap(any("menu-done"), "done, sideways")
        try solveByHints(byDrag: true)
        sleep(1)
        snap("5-landscape-result")
        tap(any("close-finish"), "back to the board, sideways")
        snap("6-landscape-finished")

        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(any("see-results").waitForExistence(timeout: 8), "the finished board is kept through the turn back")
        XCTAssertGreaterThan(any("see-results").frame.minY, any("board").frame.maxY, "upright, the buttons are under the board")
        snap("7-portrait-finished")
        tap(any("see-results"), "see the result, upright")
        sleep(1)
        snap("8-portrait-result")
    }

    /// Split screen at half a 13-inch iPad's width (507 points, from the debug switch -ParityNarrow: the simulator can't
    /// split its screen from a test) gets the phone layout, and plays.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launchArguments += ["-ParityNarrow", "507"]
        app.launch()
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8), "the board shows")
        tap(any("play-today"), "play today's puzzle, in a narrow window")
        snap("9-split-half")
        XCTAssertLessThanOrEqual(any("board").frame.width, 507, "the board fits the narrow window")
        XCTAssertGreaterThan(any("hint").frame.minY, any("board").frame.maxY, "the phone layout: the buttons under the board")
        try playHint(byDrag: true, 1)
        XCTAssertEqual(any("path").value as? String, "Move 1 of 1, 9 from home")
    }

    /// A real resized window (an iPad set to windowed apps): dragged smaller by its corner it gets the phone layout, and the
    /// window's own dots, top left, don't cover the game's name. Then it is dragged back to the full screen.
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let screen = board.frame
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
        }
        func window() -> CGRect { app.windows.firstMatch.frame }
        func dragCorner(to x: CGFloat, _ y: CGFloat) {
            at(window().maxX - 6, window().maxY - 6).press(forDuration: 0.3, thenDragTo: at(x, y), withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(2)
        }
        dragCorner(to: screen.width * 0.52, screen.height * 0.95)
        print("RESIZED WINDOW: \(window()) on a screen of \(screen)")
        try XCTSkipUnless(window().width < 600, "this iPad doesn't resize windows (Settings, Multitasking: Full Screen Apps)")
        defer {
            dragCorner(to: screen.width - 2, screen.height - 2)
            print("WINDOW PUT BACK: \(window())")
        }
        snap("12-resized-window")
        XCTAssertGreaterThan(any("hint").frame.minY, any("board").frame.maxY, "the phone layout: the buttons under the board")
        XCTAssertGreaterThan(app.staticTexts["Parity"].firstMatch.frame.minX - window().minX, 56, "the name is clear of the window's dots")
        XCTAssertLessThanOrEqual(any("menu").frame.maxX, window().maxX, "the menu button still fits")
    }

    /// A hardware keyboard: a key reaches the game. Z (undo) at the start of a board says there's nothing to undo.
    ///
    /// Only a letter is checked, and only on the iPad, because XCUITest is known to deliver no more (docs/tablet-pattern.md):
    /// the arrows, Return and Space are checked on the model in KeyboardTests, and the Android tap test sends every key.
    func testHardwareKeyboard() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        app.terminate()
        app.launchArguments += ["-ParityKeyProbe"]
        app.launch()
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        let probe = any("key-catcher")
        func heard() -> String { probe.exists ? (probe.value as? String ?? "?") : "missing" }
        print("KEY PROBE before typing: \(heard())")
        app.typeKey("z", modifierFlags: [])
        let said = expectation(for: NSPredicate { _, _ in self.any("message").label.contains("at the start") }, evaluatedWith: nil)
        let got = XCTWaiter.wait(for: [said], timeout: 8)
        XCTAssertEqual(got, .completed, "Z is undo (key catcher: \(heard()); message: \(any("message").label))")
        for (name, key) in [("up arrow", XCUIKeyboardKey.upArrow), ("space", .space), ("return", .return)] {
            app.typeKey(key, modifierFlags: [])
            usleep(400_000)
            print("KEY PROBE after \(name): \(heard())")
        }
        snap("10-keyboard")
    }

    func testEveryControlResponds() throws {
        XCTAssertTrue(any("chip").waitForExistence(timeout: 8), "the board shows")
        snap("1-starter")

        // A tile: pick it (or hear it has nowhere to go), then put it down.
        tap(tile(5), "tile 5")
        tap(tile(5), "tile 5 again")

        // One hinted move by tap-then-tap, then the path controls.
        try playHint(byDrag: false, 1)
        tap(any("undo"), "undo")
        tap(any("redo"), "redo")
        tap(any("undo"), "undo again")
        tap(any("undo"), "undo at the start (says so)")
        tap(any("redo"), "redo after going back")
        tap(any("path"), "the path, at its start", at: CGVector(dx: 0.02, dy: 0.5))
        tap(any("path-best"), "back to best")
        tap(any("show-me"), "show me, tapped (explains to hold)")
        snap("2-path")

        // Finish this Starter board by hints, dragging every other move.
        try solveByHints(byDrag: true)
        snap("3-starter-result")
        tap(any("finish-next"), "next Starter board")

        // Hold "Show me" until the answer has played out.
        for _ in 0..<3 where !any("headline").exists { hold(any("show-me"), "hold show me", seconds: 3) }
        XCTAssertTrue(any("headline").waitForExistence(timeout: 8), "the result sheet appears after the answer plays")
        XCTAssertEqual(any("headline").label, "Shown, not solved")
        snap("4-shown")
        tap(any("close-finish"), "back to the board")
        tap(any("see-results"), "see the result again")
        tap(any("close-finish"), "back to the board again")
        tap(any("next-board"), "new board")

        // The menu: switch to Easy, which deals today's Easy board.
        tap(any("menu"), "menu")
        tap(app.segmentedControls["level"].buttons["Easy"], "level Easy")
        snap("5-menu")
        for row in ["menu-how", "menu-stats", "menu-about"] {
            tap(any(row), row)
            tap(any("BackButton"), "back from \(row)")
        }
        tap(any("menu-about"), "about again")
        XCTAssertNotEqual(any("about-version").label, "?")
        XCTAssertNotEqual(any("about-build").label, "?")
        tap(any("BackButton"), "back from about")
        tap(any("haptics-toggle"), "haptics switch", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("haptics-toggle"), "haptics switch back", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("menu-done"), "done")
        XCTAssertEqual(any("chip").label, "TODAY #7 · EASY", "today's Easy board")
        XCTAssertEqual(any("distance").label.prefix(2), "10", "Monday's Easy board is 10 moves")
        snap("6-easy-daily")

        // Solve today's board by hints: perfect, saved, shareable.
        try solveByHints(byDrag: true)
        XCTAssertEqual(any("headline").label, "Perfect")
        XCTAssertTrue(app.staticTexts["PARITY #7 · EASY"].exists, "the right puzzle number")
        snap("7-daily-result")
        tap(any("share"), "share")
        sleep(1)
        snap("8-share")
        // Close the share sheet with its own Close button.
        let close = app.buttons["Close"].firstMatch
        for _ in 0..<4 where close.waitForExistence(timeout: 3) {
            sleep(1)   // let the sheet finish sliding in, or the tap lands on nothing
            if close.isHittable { close.tap() }
            if close.waitForNonExistence(timeout: 3) { break }
        }
        XCTAssertFalse(close.exists, "the share sheet closes")
        XCTAssertTrue(any("close-finish").waitForExistence(timeout: 4))
        tap(any("close-finish"), "back to the board")

        // A free board from the menu.
        tap(any("menu"), "menu again")
        tap(any("play-free"), "new free board")
        XCTAssertTrue(any("chip").label.hasSuffix("FREE"))
        XCTAssertTrue(any("play-today").label.contains("done"), "the button says today's puzzle is done")
        tap(any("play-today"), "today's puzzle, done")
        XCTAssertTrue(any("see-results").waitForExistence(timeout: 4), "it opens the finished board")
        print("TAP TEST: \(taps) taps, all responded")
    }
}
