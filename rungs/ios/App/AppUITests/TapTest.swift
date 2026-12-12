import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs on a fixed day (2026-11-20, whose dealt order never
/// pairs by accident), with fresh storage and no Game Center (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-RungsDay", "2026-11-20", "-RungsReset", "-RungsNoGameCenter", "-RungsSkipTutorial"]
        app.launch()
    }

    /// Taps an element and fails if the screen's accessibility tree is the same afterwards.
    func tap(_ e: XCUIElement, _ what: String, at point: CGVector? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        if !e.waitForExistence(timeout: 8) { print("SCREEN WHEN MISSING \(what):\n\(app.debugDescription)") }
        XCTAssertTrue(e.exists, "\(what): not on screen", file: file, line: line)
        let before = screen()
        if let point { e.coordinate(withNormalizedOffset: point).tap() } else { e.tap() }
        taps += 1
        changed(from: before, what, "tapping it", file: file, line: line)
    }

    func changed(from before: String, _ what: String, _ how: String, file: StaticString = #filePath, line: UInt = #line) {
        let exp = expectation(for: NSPredicate { _, _ in self.screen() != before }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 8), .completed, "\(what): \(how) changed nothing", file: file, line: line)
    }

    /// What is on screen, without the memory addresses the description carries (they differ on every read).
    func screen() -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    /// Rows lower in a list only exist once scrolled to.
    func reach(_ e: XCUIElement) {
        var n = 0
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 4 { app.swipeUp(); n += 1 }
    }

    /// Saves a screenshot when RUNGS_SNAP_DIR is set (xcodebuild: TEST_RUNNER_RUNGS_SNAP_DIR=/some/dir).
    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["RUNGS_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func word(_ w: String) -> XCUIElement { any("word-\(w)") }
    var poolWords: XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'word-'")) }

    func waitUntil(_ what: String, timeout: TimeInterval = 6, _ ok: @escaping () -> Bool) {
        let exp = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: timeout), .completed, what)
    }

    /// App Store screenshots, only when RUNGS_APPSTORE_SHOTS is set (run on an iPhone 17 Pro Max simulator, not the Duo).
    /// The debug-only -RungsDemo plays as a player would (see GameModel.playDemo), so tries, streak and stats are real.
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["RUNGS_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        func relaunch(_ extra: [String], reset: Bool = false) {
            app.terminate()
            app.launchArguments = (reset ? ["-RungsReset"] : []) + ["-RungsNoGameCenter", "-RungsSkipTutorial"] + extra
            app.launch()
            XCTAssertTrue(any("menu").waitForExistence(timeout: 10))
        }
        // A week of climbs before today, so the streak and stats are real: won in 2, 3, 1, 2, 4, 2, and 2 with the ladder named.
        let cal = Calendar(identifier: .gregorian)
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
        let plans = ["pw", "pow", "w", "ow", "ppow", "pw", "onw"]
        for back in (1...7).reversed() {
            let day = fmt.string(from: cal.date(byAdding: .day, value: -back, to: Date())!)
            relaunch(["-RungsDay", day, "-RungsDemo", plans[7 - back]], reset: back == 7)
            sleep(2)
        }
        // 1. Today, under way: two rungs built, a word picked in the pool.
        relaunch(["-RungsDemo", "b"])
        sleep(1)
        let pool = poolWords.allElementsBoundByIndex.filter { $0.isHittable }
        if let w = pool.dropFirst(1).first { w.tap() }
        sleep(1); snap("appstore-1-board")
        // 2. A climb with every pair right but two rungs swapped: the hidden-ladder question.
        relaunch(["-RungsDemo", "o"])
        XCTAssertTrue(any("ladder-question").waitForExistence(timeout: 10), "the ladder question shows")
        sleep(2); snap("appstore-2-ladder")
        // 3. Today's climb, won on the second try.
        relaunch(["-RungsDemo", "w"])
        XCTAssertTrue(any("share").waitForExistence(timeout: 10), "the results show")
        sleep(2); snap("appstore-3-results")
        // 4. Statistics.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("menu"), "menu"); tap(any("menu-stats"), "Statistics")
        sleep(1); snap("appstore-4-stats")
        // 5. How to play.
        relaunch([])
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("menu"), "menu"); tap(any("menu-how"), "How to play")
        sleep(1); snap("appstore-5-howto")
    }

    /// A picture puzzle (2026-12-01, number of legs): holding a picture shows it big until the finger lifts, the hold
    /// doesn't pick the tile, and a tap still does. RUNGS_PEEK_HOLD (seconds) holds longer, for a screenshot mid-hold.
    func testHoldingAPictureShowsItBig() throws {
        app.terminate()
        app.launchArguments = ["-RungsDay", "2026-12-01", "-RungsReset", "-RungsNoGameCenter", "-RungsSkipTutorial"]
        app.launch()
        let tile = poolWords.firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 8), "the picture tiles")
        let id = tile.identifier
        XCTAssertTrue(any("note").label.contains("Hold a picture"), "the line under the ladder says pictures can be held")
        snap("peek-board")
        let hold = Double(ProcessInfo.processInfo.environment["RUNGS_PEEK_HOLD"] ?? "") ?? 0.9
        tile.press(forDuration: hold)
        waitUntil("the big picture goes when the finger lifts") { !self.any("peek").exists }
        XCTAssertFalse(any(id).isSelected, "holding a picture mustn't pick it")
        any(id).tap()
        waitUntil("a tap picks the picture") { self.any(id).isSelected }
    }

    /// The Game Shelf app opens Rungs at gameshelf-rungs://today: from a practice day with Past climbs open, the link
    /// closes the sheet and shows today's puzzle.
    func testTodayLinkOpensTodaysPuzzle() throws {
        tap(any("menu"), "menu")
        tap(any("menu-past"), "Past climbs")
        tap(any("past-prev"), "previous month")
        tap(any("day-2026-10-20"), "an October day")
        tap(any("start-practice"), "play as practice")
        XCTAssertTrue(any("back-to-today").waitForExistence(timeout: 8), "a practice day is open")
        tap(any("menu"), "menu over the practice day")
        XCTAssertTrue(any("menu-past").waitForExistence(timeout: 8), "the menu is up")

        app.open(try XCTUnwrap(URL(string: "gameshelf-rungs://today")))
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: any("back-to-today"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed, "the link leaves the practice day")
        waitUntil("the menu closes", timeout: 8) { !self.any("menu-past").exists }
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'NOV 20'")).firstMatch.waitForExistence(timeout: 8),
                      "today's puzzle (the test's today, Nov 20) is showing")
        snap("today-link")
    }

    /// The one-time Game Center name card (shown here with a made-up name; real sign-in is off in tests).
    func testNameCardKeepIt() throws {
        app.terminate()
        app.launchArguments = ["-RungsDay", "2026-11-20", "-RungsReset", "-RungsNoGameCenter", "-RungsSkipTutorial",
                               "-RungsNameCard", "MadeUpOtter42"]
        app.launch()
        let text = any("name-card-text")
        XCTAssertTrue(text.waitForExistence(timeout: 8), "the name card shows")
        XCTAssertTrue(text.label.contains("MadeUpOtter42"), "it names the player")
        XCTAssertTrue(any("name-change").exists, "Change name is offered")
        snap("name-card")
        tap(any("name-keep"), "Keep it")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: any("name-card-text"))
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed, "Keep it closes the card")
    }

    /// First launch: three cards, then the hands-on practice ladder, climbed with every kind of move:
    /// drag a word onto its partner, tap two, swipe a rung apart, drag a rung down to the bottom, flip a rung.
    func testTutorialLadderClimbs() throws {
        app.terminate()
        app.launchArguments = ["-RungsDay", "2026-11-20", "-RungsReset", "-RungsNoGameCenter"]
        app.launch()
        let next = any("tutorial-next")
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the tutorial shows on first launch")
        for page in 1...2 { snap("tutorial-\(page)"); tap(next, "Next on card \(page)") }
        snap("tutorial-3")
        tap(next, "Try a practice ladder")
        XCTAssertTrue(word("SMALL").waitForExistence(timeout: 5), "the practice ladder's words show")
        snap("t1-board")

        // Drag SMALL onto TALK.
        let before = screen()
        word("SMALL").press(forDuration: 0.15, thenDragTo: word("TALK"))
        changed(from: before, "drag SMALL onto TALK", "dropping")
        XCTAssertTrue(any("rung-0").waitForExistence(timeout: 8))
        XCTAssertTrue(any("rung-0").label.contains("SMALL"), "SMALL TALK is on the bottom rung: \(any("rung-0").label)")
        // Tap two.
        tap(word("MEDIUM"), "MEDIUM")
        XCTAssertTrue(word("MEDIUM").isSelected, "MEDIUM shows as picked")
        tap(word("RARE"), "RARE")
        tap(word("LARGE"), "LARGE")
        tap(word("PRINT"), "PRINT")
        // The last two stack themselves.
        waitUntil("JUMBO JET stacks itself") { self.any("rung-3").exists && self.any("rung-3").label.contains("JUMBO") }
        snap("t2-full")

        // Swipe the bottom rung apart: SMALL TALK goes back, the rest drop down.
        let r0 = any("rung-0")
        let b2 = screen()
        r0.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5))
            .press(forDuration: 0.05, thenDragTo: r0.coordinate(withNormalizedOffset: CGVector(dx: 1.3, dy: 0.5)))
        changed(from: b2, "swipe the bottom rung", "swiping")
        waitUntil("SMALL is back in the pool") { self.word("SMALL").exists }
        XCTAssertTrue(any("rung-0").label.contains("MEDIUM"), "the rungs dropped: \(any("rung-0").label)")
        tap(word("TALK"), "TALK")
        tap(word("SMALL"), "SMALL")
        waitUntil("SMALL TALK lands on the top rung") { self.any("rung-3").label.contains("SMALL") }
        tap(any("rung-3"), "flip the top rung")
        XCTAssertTrue(any("rung-3").label.contains("SMALL TALK"), "flipped back to SMALL TALK: \(any("rung-3").label)")

        // Drag the top rung to the bottom.
        let top = any("rung-3"), bottom = any("rung-0")
        let b3 = screen()
        top.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.15, thenDragTo: bottom.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)))
        changed(from: b3, "drag the top rung down", "dragging")
        waitUntil("SMALL TALK is on the bottom rung") { self.any("rung-0").label.contains("SMALL") }
        snap("t3-ordered")

        tap(any("climb"), "Climb")
        let finish = any("play-today-finish")
        XCTAssertTrue(finish.waitForExistence(timeout: 8), "the practice ladder climbs and the results show")
        XCTAssertTrue(any("answer-ladder").exists)
        snap("t4-finish")
        tap(finish, "Play today's puzzle")
        XCTAssertTrue(any("climb").waitForExistence(timeout: 5), "today's board shows")
        XCTAssertFalse(any("back-to-today").exists, "today's puzzle, not practice")
        print("TAP TEST (tutorial): \(taps) taps, all responded")
    }

    func testEveryControlResponds() throws {
        XCTAssertTrue(any("climb").waitForExistence(timeout: 5))
        snap("1-board")
        // A tap on the bulb explains; holding it shows the hint.
        tap(any("hint"), "tap the hint bulb")
        let b0 = screen()
        any("hint").press(forDuration: 1.1)
        taps += 1
        changed(from: b0, "hold the hint bulb", "holding it")
        sleep(1)
        snap("1b-hint")
        if !any("hint-line").waitForExistence(timeout: 8) { print("SCREEN AFTER HOLD:\n\(app.debugDescription)") }
        XCTAssertTrue(any("hint-line").exists, "the hint shows under the header")

        // Header and menu. Without Game Center the trophy says how to turn it on.
        tap(any("leaderboards"), "leaderboards without Game Center")
        tap(any("menu"), "menu")
        for row in ["menu-how", "menu-stats", "menu-about"] {
            tap(any(row), row)
            snap("menu-\(row)")
            tap(any("BackButton"), "back from \(row)")
        }
        tap(any("menu-about"), "about again")
        XCTAssertNotEqual(any("about-version").label, "?")
        XCTAssertNotEqual(any("about-build").label, "?")
        tap(any("BackButton"), "back from about")
        tap(any("haptics-toggle"), "haptics switch", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("haptics-toggle"), "haptics switch back", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("menu-done"), "done")

        // Past climbs: open, step back a month, pick a day, play it as practice, go back to today.
        tap(any("menu"), "menu again")
        tap(any("menu-past"), "Past climbs")
        XCTAssertTrue(any("past-month").waitForExistence(timeout: 8))
        snap("2-past")
        tap(any("past-prev"), "previous month")
        tap(any("day-2026-10-20"), "an October day")
        tap(any("start-practice"), "play as practice")
        XCTAssertTrue(any("back-to-today").waitForExistence(timeout: 4), "practice shows its bar")
        snap("3-practice")
        tap(any("back-to-today"), "back to today")

        // Pair words in dealt order (on this day that never makes all four pairs), then climb until out of tries.
        for _ in 0..<3 {
            let w = poolWords.allElementsBoundByIndex.filter { $0.isHittable }
            XCTAssertGreaterThanOrEqual(w.count, 2)
            let first = w[0], second = w[1]
            tap(first, "word \(first.identifier)")
            tap(second, "word \(second.identifier)")
        }
        waitUntil("the last two stack themselves") { self.any("rung-3").exists }
        XCTAssertTrue(any("climb").isEnabled)
        snap("4-full")
        tap(any("reset"), "take every rung apart")
        XCTAssertFalse(any("climb").isEnabled, "Climb waits for four rungs")
        for _ in 0..<3 {
            let w = poolWords.allElementsBoundByIndex.filter { $0.isHittable }
            tap(w[0], "word \(w[0].identifier)")
            tap(w[1], "word \(w[1].identifier)")
        }
        waitUntil("the last two stack themselves again") { self.any("rung-3").exists }
        for n in 1...4 {
            waitUntil("Climb is ready (try \(n))") { self.any("climb").isEnabled || self.any("share").exists }
            if any("share").exists { break }
            tap(any("climb"), "Climb \(n)")
            if n == 1 {
                waitUntil("the climb marks each rung") { (self.any("rung-0").value as? String ?? "") != "" }
                snap("5-marked")
                // A cracked rung shows a ✕, and the note says how to take it apart. The ✕ sends its words back.
                let x = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'take-apart-'")).firstMatch
                XCTAssertTrue(x.waitForExistence(timeout: 8), "a cracked rung shows its ✕")
                XCTAssertTrue(any("note").label.contains("✕"), "the note says how to take a rung apart: \(any("note").label)")
                tap(x, "✕ on a cracked rung")
                waitUntil("its two words are back in the pool") { self.poolWords.allElementsBoundByIndex.filter { $0.isHittable }.count == 2 }
                XCTAssertFalse(any("climb").isEnabled, "Climb waits for four rungs again")
                let back = poolWords.allElementsBoundByIndex.filter { $0.isHittable }
                tap(back[0], "word \(back[0].identifier)")
                tap(back[1], "word \(back[1].identifier)")
                waitUntil("the pair is back on the ladder") { self.any("rung-3").exists }
            }
        }
        // The results sheet appears by itself at the end.
        let share = any("share")
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the results sheet appears when the game ends")
        XCTAssertTrue(any("answer-ladder").exists, "the answer shows")
        snap("6-results")
        tap(share, "share")
        sleep(1)
        snap("7-share")
        app.swipeDown(velocity: .fast)   // close the share sheet
        tap(any("close-finish"), "back to the ladder")
        tap(any("see-results"), "see results")
        print("TAP TEST: \(taps) taps, all responded")
    }
}
