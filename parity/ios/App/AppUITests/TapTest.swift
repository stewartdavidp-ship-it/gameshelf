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

    /// Saves a screenshot when PARITY_SNAP_DIR is set (xcodebuild: TEST_RUNNER_PARITY_SNAP_DIR=/some/dir).
    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["PARITY_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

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

    /// App Store screenshots, only when PARITY_APPSTORE_SHOTS is set (run on an iPhone 17 Pro Max simulator, not the Duo).
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["PARITY_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        func relaunch(_ extra: [String], reset: Bool = false) {
            app.terminate()
            app.launchArguments = (reset ? ["-ParityReset"] : []) + ["-ParityNoGameCenter", "-ParitySkipLessons"] + extra
            app.launch()
            XCTAssertTrue(any("chip").waitForExistence(timeout: 10))
        }
        // A week of today's boards before today, so the streak and stats are real. Detours make scores human
        // (each costs 2 over par): par, +2, +4, +2, par, +2, +6.
        let cal = Calendar(identifier: .gregorian)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
        let detours = ["0", "1", "2", "1", "0", "1", "3"]
        for back in (1...7).reversed() {
            let day = fmt.string(from: cal.date(byAdding: .day, value: -back, to: Date())!)
            relaunch(["-ParityDay", day, "-ParityDemo", "2", detours[7 - back], "-1"], reset: back == 7)
            if any("close-finish").waitForExistence(timeout: 6) { any("close-finish").tap() }
        }
        // 1. Today's board under way: a few good moves and one step the wrong way, there on the path.
        relaunch(["-ParityDemo", "3", "1", "2"])
        sleep(2); snap("appstore-1-board")
        // 2. A tile picked up: the lit squares are where it can go.
        for v in 1...9 {
            tile(v).tap(); usleep(400_000)
            if any("message").label.contains("lit squares") { break }
        }
        sleep(1); snap("appstore-2-move")
        // 3. Today's win and its results.
        relaunch(["-ParityDemo", "0", "0", "-1"])
        XCTAssertTrue(any("share").waitForExistence(timeout: 15), "the results show")
        sleep(2); snap("appstore-3-results")
        // 4. Statistics.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("menu"), "menu"); tap(any("menu-stats"), "statistics")
        sleep(1); snap("appstore-4-stats")
        // 5. How to play.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("menu"), "menu"); tap(any("menu-how"), "How to play")
        sleep(1); snap("appstore-5-howto")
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
