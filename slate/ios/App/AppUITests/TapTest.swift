import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs on a fixed made-up day, with fresh storage and no
/// Game Center (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter", "-SlateSkipTutorial"]
        app.launch()
    }

    /// Taps an element and fails if the screen's accessibility tree is the same afterwards. Waits up to 8 s: 3 s fails
    /// on a busy mini2 (servicehouse phone-apps.md section 3).
    func tap(_ e: XCUIElement, _ what: String, at point: CGVector? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        if !e.waitForExistence(timeout: 8) { print("SCREEN WHEN MISSING \(what):\n\(app.debugDescription)") }
        XCTAssertTrue(e.exists, "\(what): not on screen", file: file, line: line)
        let before = screen()
        if let point { e.coordinate(withNormalizedOffset: point).tap() } else { e.tap() }
        taps += 1
        let changed = NSPredicate { _, _ in self.screen() != before }
        let exp = expectation(for: changed, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 8), .completed, "\(what): tapping it changed nothing", file: file, line: line)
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

    func hold(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 5), "\(what): not on screen", file: file, line: line)
        let before = screen()
        e.press(forDuration: 0.9)
        taps += 1
        let exp = expectation(for: NSPredicate { _, _ in self.screen() != before }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 8), .completed, "\(what): holding it changed nothing", file: file, line: line)
    }

    /// Saves a screenshot when SLATE_SNAP_DIR is set (xcodebuild: TEST_RUNNER_SLATE_SNAP_DIR=/some/dir).
    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SLATE_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func pickedTile() -> XCUIElement? {
        for r in 0..<8 { for c in 0..<5 {
            let t = any("tile-\(r)-\(c)")
            if t.exists, t.isSelected { return t }
        } }
        return nil
    }

    func firstBlankTile() -> XCUIElement? {
        for r in 0..<8 { for c in 0..<5 {
            let t = any("tile-\(r)-\(c)")
            if t.exists, t.label.hasSuffix("blank") { return t }
        } }
        return nil
    }

    /// App Store screenshots, only when SLATE_APPSTORE_SHOTS is set (run on an iPhone simulator, not the Duo).
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["SLATE_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        func relaunch(_ extra: [String], reset: Bool = false) {
            app.terminate()
            app.launchArguments = (reset ? ["-SlateReset"] : []) + ["-SlateNoGameCenter", "-SlateSkipTutorial"] + extra
            app.launch()
            XCTAssertTrue(any("menu").waitForExistence(timeout: 10))
        }
        // 1. A game under way: one clue shown, three words solved, a square picked.
        relaunch(["-SlateDemo", "0", "1", "3"], reset: true)
        sleep(2)
        if let blank = firstBlankTile() { blank.tap() }
        sleep(1); snap("appstore-1-board")
        // 2. Holding a letter for a clue.
        let k = Array("RSTLNDCPMHBGKWYFV").map { key($0) }.first { $0.exists && $0.isEnabled } ?? key("R")
        k.press(forDuration: 0.9)
        usleep(400_000); snap("appstore-2-clue")
        // A week of wins before today, so the streak and stats are real.
        let cal = Calendar(identifier: .gregorian)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
        let lateClue = ["4", "6", "5", "3", "7", "5", "6"]   // words solved before the one clue: scores 4, 2, 3, 5, 1, 3, 2
        for back in (1...7).reversed() {
            let day = fmt.string(from: cal.date(byAdding: .day, value: -back, to: Date())!)
            let before = lateClue[7 - back]
            relaunch(["-SlateDay", day, "-SlateDemo", before, "1", String(8 - Int(before)!)], reset: back == 7)
            sleep(1)
        }
        // 3. Today's win and its results.
        relaunch(["-SlateDemo", "6", "1", "2"])
        XCTAssertTrue(any("share").waitForExistence(timeout: 10), "the results show")
        sleep(2); snap("appstore-3-results")
        // 4. Stats.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("stats"), "statistics")
        sleep(1); snap("appstore-4-stats")
        // 5. How to play.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("menu"), "menu"); tap(any("menu-how"), "How to play")
        sleep(1); snap("appstore-5-howto")
    }

    /// The Game Shelf app opens Slate with gameshelf-slate://today: from a practice game, it goes back to today's puzzle.
    func testGameShelfLinkOpensToday() throws {
        tap(any("menu"), "menu")
        tap(any("start-practice"), "play a past puzzle as practice")
        XCTAssertTrue(any("practice-bar").waitForExistence(timeout: 8), "a practice game is showing")
        app.open(URL(string: "gameshelf-slate://today")!)
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: any("practice-bar"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed, "the link leaves practice")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '#52'")).firstMatch.waitForExistence(timeout: 8),
                      "today's puzzle (#52 on the test day, 2026-03-01) is showing")
    }

    /// The one-time Game Center name card (shown here with a made-up name; real sign-in is off in tests).
    func testNameCardKeepIt() throws {
        app.terminate()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter", "-SlateSkipTutorial",
                               "-SlateNameCard", "MadeUpOtter42"]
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

    /// The first-launch tutorial: four cards, each Next changes the card, and Let's play opens the board.
    func testTutorialWalksThrough() throws {
        app.terminate()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter"]
        app.launch()
        let next = any("tutorial-next")
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the tutorial shows on first launch")
        for page in 1...3 { snap("tutorial-\(page)"); tap(next, "Next on card \(page)") }
        snap("tutorial-4")
        XCTAssertEqual(next.label, "Let's play", "the last card says Let's play")
        tap(next, "Let's play")
        XCTAssertTrue(any("menu").waitForExistence(timeout: 5), "the board shows after the tutorial")
        snap("board-hint")
        tap(any("menu"), "menu")
        // How to play replays the same cards, ending in Got it, with the full rules one tap away.
        tap(any("menu-how"), "How to play")
        XCTAssertFalse(any("tutorial-skip").exists, "no Skip when replaying from the menu")
        snap("replay-1")
        tap(any("tutorial-rules"), "All the rules")
        snap("all-rules")
        tap(any("BackButton"), "back from all the rules")
        for page in 1...3 { tap(any("tutorial-next"), "Next on replayed card \(page)") }
        XCTAssertEqual(any("tutorial-next").label, "Got it")
        tap(any("tutorial-next"), "Got it")
        XCTAssertTrue(any("menu-how").waitForExistence(timeout: 8), "Got it goes back to the menu")
    }

    func testEveryControlResponds() throws {
        // The board: pick a square, fill it, pick again.
        let tile = try XCTUnwrap(firstBlankTile(), "no blank square on a fresh board")
        let id = tile.identifier
        tap(tile, "a blank square")
        XCTAssertTrue(any(id).isSelected, "the square shows as picked")
        snap("1-picked")
        tap(key("B"), "letter B with a square picked")
        // Tapping the square that holds B takes the B back out and picks that square.
        XCTAssertTrue(any(id).label.contains("B"), "B is in the square")
        tap(any(id), "the square holding B (erase)")
        XCTAssertFalse(any(id).label.contains("B"), "B is gone after tapping its square")
        XCTAssertTrue(any(id).isSelected, "the erased square is picked")
        tap(key("B"), "letter B again")
        // A letter with no square picked explains itself.
        // Placing B moved the pick to the next blank square; tapping that square again unpicks it.
        let picked = try XCTUnwrap(pickedTile(), "placing a letter moves the pick to the next blank square")
        tap(picked, "the picked square again (unpick)")
        XCTAssertNil(pickedTile(), "nothing is picked")
        tap(key("Q"), "letter Q with nothing picked")

        snap("2-toast")
        // Header buttons.
        tap(any("stats"), "statistics")
        app.swipeDown(velocity: .fast)
        tap(any("menu"), "menu")
        for (row, back) in [("menu-how", true), ("menu-stats", true), ("menu-about", true)] {
            tap(any(row), row)
            if back { tap(any("BackButton"), "back from \(row)") }
        }
        // About shows a real version and build.
        tap(any("menu-about"), "about again")
        XCTAssertNotEqual(any("about-version").label, "?")
        XCTAssertNotEqual(any("about-build").label, "?")
        tap(any("BackButton"), "back from about")
        tap(any("haptics-toggle"), "haptics switch", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("haptics-toggle"), "haptics switch back", at: CGVector(dx: 0.94, dy: 0.5))
        snap("3-menu")
        tap(any("menu-done"), "done")

        // Hold to reveal, until the game ends (hard to win blind, so this plays the losing path to the end).
        var guard_ = 0
        for l in "TSRNLDCMPBGHKWYFVJXZQ" where !any("see-results").exists && guard_ < 21 {
            guard_ += 1
            let k = key(l)
            if k.exists, k.isHittable, (k.value as? String) != "used" { hold(k, "hold \(l)") }
            sleep(1)
            if guard_ == 3 { snap("4-reveals") }
        }
        // The results sheet appears by itself at the end.
        let share = any("share")
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the results sheet appears when the game ends")
        snap("5-results")
        tap(share, "share")
        sleep(1)
        app.swipeDown(velocity: .fast)   // close the share sheet
        tap(any("close-finish"), "back to the board")
        tap(any("see-results"), "see results")
        print("TAP TEST: \(taps) taps, all responded")
    }

    func key(_ l: Character) -> XCUIElement { any("key-\(l)") }
    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
}
