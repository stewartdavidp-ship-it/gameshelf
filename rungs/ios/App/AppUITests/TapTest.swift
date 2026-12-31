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
        let got = XCTWaiter.wait(for: [exp], timeout: 8)
        if got != .completed { snap("stuck"); print("SCREEN WHEN STUCK (\(what)):\n\(app.debugDescription)") }
        XCTAssertEqual(got, .completed, "\(what): \(how) changed nothing", file: file, line: line)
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

    /// Saves a screenshot when TAP_SNAP_DIR (servicehouse's ios.py tap-test sets it) or RUNGS_SNAP_DIR is set
    /// (xcodebuild: TEST_RUNNER_RUNGS_SNAP_DIR=/some/dir). On an iPad the names start with "ipad-".
    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["RUNGS_SNAP_DIR"] else { return }
        let file = (isTablet ? "ipad-" : "") + name
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
    }

    /// The screen as it looks: sideways, XCUIScreen's picture lies on its side, so turn its pixels the way the device is
    /// turned. The pixel size is read from the CGImage; the UIImage's own size can already say "landscape" (Slate's
    /// TapTest.swift has the measurements).
    func upright(_ shot: UIImage) -> UIImage {
        let o = XCUIDevice.shared.orientation
        guard let cg = shot.cgImage, cg.width < cg.height else { return shot }
        let window = app.windows.firstMatch.frame
        guard o.isLandscape || window.width > window.height else { return shot }
        let turned = UIImage(cgImage: cg, scale: 1, orientation: o == .landscapeRight ? .right : .left)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in turned.draw(in: CGRect(origin: .zero, size: turned.size)) }
    }

    /// An iPad run: `ios.py tap-test rungs --tablet` sets TAP_TABLET=1.
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }

    func relaunch(_ extra: String...) {
        app.terminate()
        app.launchArguments = ["-RungsReset", "-RungsNoGameCenter", "-RungsSkipTutorial"] + extra
        app.launch()
        XCTAssertTrue(any("climb").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
    }

    // MARK: iPad (skipped on iPhone, which stays upright)

    /// The Baseball hits ladder (2026-12-30), bottom to top.
    static let hits = [("SINGLE", "BED"), ("DOUBLE", "AGENT"), ("TRIPLE", "THREAT"), ("HOMER", "SIMPSON")]

    /// Turning the iPad mid-game keeps the rungs and the picked word; the game plays on sideways (drag, flip, climb, the
    /// ladder question) to its end, and the results and the menu show sideways too.
    func testTabletTurnsMidGame() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        XCUIDevice.shared.orientation = .portrait
        relaunch("-RungsDay", "2026-12-30")
        snap("1-portrait")
        let p = Self.hits
        // The first two pairs go up in the wrong order, so the first climb asks the ladder question.
        tap(word(p[1].0), p[1].0); tap(word(p[1].1), p[1].1)
        tap(word(p[0].0), p[0].0); tap(word(p[0].1), p[0].1)
        tap(word(p[2].0), p[2].0)
        XCTAssertTrue(word(p[2].0).isSelected)
        snap("2-portrait-midgame")
        let ladderUp = any("rung-0").frame, wordsUp = word(p[2].0).frame
        XCTAssertLessThan(ladderUp.maxY, wordsUp.minY, "upright, the ladder is above the words")

        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("3-landscape-midgame")
        XCTAssertTrue(any("rung-0").label.contains(p[1].0), "the bottom rung is kept through the turn: \(any("rung-0").label)")
        XCTAssertTrue(any("rung-1").label.contains(p[0].0), "the second rung is kept through the turn")
        XCTAssertTrue(word(p[2].0).isSelected, "the picked word is kept through the turn")
        XCTAssertLessThan(any("rung-0").frame.maxX, word(p[2].0).frame.minX, "sideways, the ladder is left of the words")

        // Drag a word onto its partner, sideways.
        tap(word(p[2].0), "the picked word again (unpick)")
        let b0 = screen()
        word(p[2].0).press(forDuration: 0.15, thenDragTo: word(p[2].1))
        changed(from: b0, "drag \(p[2].0) onto \(p[2].1), sideways", "dropping")
        waitUntil("the last two stack themselves") { self.any("rung-3").exists }
        snap("4-landscape-full")
        tap(any("climb"), "Climb, sideways")
        let choice = any("choice-0")
        XCTAssertTrue(choice.waitForExistence(timeout: 10), "all pairs right in the wrong order asks the ladder question")
        sleep(1)
        snap("5-landscape-question")
        tap(choice, "the ladder's name")
        waitUntil("the question closes") { !choice.exists }
        tap(any("menu"), "menu, sideways")
        snap("6-landscape-menu")
        tap(any("menu-done"), "done, sideways")

        // Drag the bottom rung up one, then climb to the end.
        let r0 = any("rung-0"), r1 = any("rung-1"), b1 = screen()
        r0.press(forDuration: 0.15, thenDragTo: r1)
        changed(from: b1, "drag the bottom rung up, sideways", "dragging")
        waitUntil("\(p[0].0) is on the bottom rung") { self.any("rung-0").label.contains(p[0].0) }
        tap(any("climb"), "Climb again, sideways")
        XCTAssertTrue(any("share").waitForExistence(timeout: 10), "the results appear sideways")
        XCTAssertTrue(any("answer-ladder").exists)
        sleep(2)
        snap("7-landscape-results")
        tap(any("close-finish"), "back to the ladder, sideways")
        sleep(1)
        snap("8-landscape-finished")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(any("see-results").waitForExistence(timeout: 8), "the finished game is kept through the turn back")
        snap("9-portrait-finished")
        tap(any("see-results"), "see results, upright")
        sleep(1)
        snap("10-portrait-results")
    }

    /// Pictures and past climbs both ways round, for the screenshots; holding a picture still shows it big sideways.
    func testTabletPicturesAndPages() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .landscapeLeft
        relaunch("-RungsDay", "2026-12-01")
        snap("11-landscape-pictures")
        let id = poolWords.firstMatch.identifier
        any(id).press(forDuration: 0.9)
        waitUntil("the big picture goes when the finger lifts") { !self.any("peek").exists }
        XCTAssertFalse(any(id).isSelected, "holding a picture mustn't pick it")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        snap("12-portrait-pictures")
        tap(any("menu"), "menu")
        tap(any("menu-past"), "Past climbs")
        XCTAssertTrue(any("past-month").waitForExistence(timeout: 8))
        sleep(1)
        snap("13-portrait-past")
        tap(any("past-done"), "done with past climbs")
    }

    /// Split screen at half a 13-inch iPad's width (507 points, from the debug switch -RungsNarrow: the simulator can't
    /// split its screen from a test) gets the phone layout, and plays.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        relaunch("-RungsDay", "2026-12-30", "-RungsNarrow", "507")
        snap("14-split-half")
        let p = Self.hits
        XCTAssertEqual(word(p[0].0).frame.height, 52, accuracy: 2, "the phone's tiles")
        tap(word(p[0].0), "\(p[0].0), in a narrow window")
        tap(word(p[0].1), "\(p[0].1), in a narrow window")
        XCTAssertTrue(any("rung-0").label.contains(p[0].0), "the pair is on the bottom rung")
    }

    /// A real resized window (an iPad set to windowed apps), dragged smaller by its corner mid-game: it gets the phone layout,
    /// the game is kept, and the window's own buttons, top left, don't cover the game's name. Then it is dragged back, since
    /// iPadOS remembers the size between runs. (From Parity's tap test.)
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        relaunch("-RungsDay", "2026-12-30")
        let p = Self.hits
        tap(word(p[0].0), p[0].0); tap(word(p[0].1), p[0].1)
        tap(word(p[1].0), p[1].0)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let whole = home.frame
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            home.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
        }
        func window() -> CGRect { app.windows.firstMatch.frame }
        func dragCorner(to x: CGFloat, _ y: CGFloat) {
            at(window().maxX - 6, window().maxY - 6).press(forDuration: 0.3, thenDragTo: at(x, y), withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(2)
        }
        dragCorner(to: whole.width * 0.52, whole.height * 0.95)
        print("RESIZED WINDOW: \(window()) on a screen of \(whole)")
        try XCTSkipUnless(window().width < 600, "this iPad doesn't resize windows (Settings, Multitasking: Full Screen Apps)")
        defer {
            dragCorner(to: whole.width - 2, whole.height - 2)
            print("WINDOW PUT BACK: \(window())")
        }
        snap("16-resized-window")
        XCTAssertEqual(word(p[1].0).frame.height, 52, accuracy: 2, "the phone's tiles")
        XCTAssertTrue(any("rung-0").label.contains(p[0].0), "the ladder is kept as the window shrinks")
        XCTAssertTrue(word(p[1].0).isSelected, "and the picked word")
        XCTAssertGreaterThan(app.staticTexts["Rungs"].firstMatch.frame.minX - window().minX, 56, "the name is clear of the window's buttons")
        XCTAssertLessThanOrEqual(any("menu").frame.maxX, window().maxX, "the menu button still fits")
        tap(any("menu"), "menu, in a resized window")
        tap(any("menu-done"), "done, in a resized window")
    }

    /// A hardware keyboard: a letter moves the outline to the next word that starts with it.
    ///
    /// Only a letter, and only on the iPad, because that is all XCUITest delivers (Slate's TapTest.swift has the
    /// measurements). Return, Space, Delete and the arrows are checked on the model in KeyboardTests; the Android tap test
    /// sends every key.
    func testHardwareKeyboardTypes() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        XCUIDevice.shared.orientation = .portrait
        relaunch("-RungsDay", "2026-12-30", "-RungsKeyProbe")
        func outlined(_ w: String) {
            let probe = any("key-catcher")
            let exp = expectation(for: NSPredicate { _, _ in self.word(w).value as? String == "outlined" }, evaluatedWith: nil)
            let got = XCTWaiter.wait(for: [exp], timeout: 8)
            XCTAssertEqual(got, .completed, "\(w) is outlined (key catcher: \(probe.exists ? (probe.value as? String ?? "?") : "missing"))")
        }
        app.typeKey("h", modifierFlags: [])
        outlined("HOMER")
        app.typeKey("b", modifierFlags: [])
        outlined("BED")
        snap("15-keyboard")
        // A touch puts the outline away.
        tap(word("AGENT"), "AGENT")
        XCTAssertNotEqual(word("BED").value as? String, "outlined", "a touch puts the outline away")
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func word(_ w: String) -> XCUIElement { any("word-\(w)") }
    var poolWords: XCUIElementQuery { app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'word-'")) }

    func waitUntil(_ what: String, timeout: TimeInterval = 6, _ ok: @escaping () -> Bool) {
        let exp = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: timeout), .completed, what)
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
