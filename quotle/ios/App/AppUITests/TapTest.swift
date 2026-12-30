import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs on a fixed day (2026-03-01, an Emily Dickinson quote),
/// with fresh storage, no network, no Game Center, and a made-up quotle.info record so "Popular mix-up!" can be tried
/// (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0

    static let story = """
    {"dayNumber": 53, "confidence": "verified",
     "answer": {"sourceLine": "Made-up source line for the tap test."},
     "misattribution": {"heading": "Who it gets pinned on", "items": [{"who": "Mark Twain", "tag": "misattribution", "why": "Made up for the tap test."}]},
     "context": {"heading": "The story behind it", "lead": ["Made-up story for the tap test."]}}
    """

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-QuotleDay", "2026-03-01", "-QuotleReset", "-QuotleNoGameCenter", "-QuotleSkipTutorial", "-QuotleOffline", "-QuotleSilent"]
        app.launchEnvironment["QUOTLE_STORY_FIXTURE"] = Self.story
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
        let changed = NSPredicate { _, _ in self.screen() != before }
        let exp = expectation(for: changed, evaluatedWith: nil)
        let result = XCTWaiter.wait(for: [exp], timeout: 8)  // each look reads the whole screen: slow on a busy build Mac
        if result != .completed { print("SCREEN AFTER \(what):\n\(app.debugDescription)") }
        XCTAssertEqual(result, .completed, "\(what): tapping it changed nothing", file: file, line: line)
    }

    /// What is on screen, without the memory addresses the description carries (they differ on every read, so
    /// comparing them would count every tap as a change).
    func screen() -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    /// Controls lower on the screen only exist once scrolled to.
    func reach(_ e: XCUIElement) {
        var n = 0
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 4 { app.swipeUp(); n += 1 }
    }

    func hold(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        XCTAssertTrue(e.waitForExistence(timeout: 5), "\(what): not on screen", file: file, line: line)
        let before = screen()
        e.press(forDuration: 1.0)
        taps += 1
        let exp = expectation(for: NSPredicate { _, _ in self.screen() != before }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [exp], timeout: 8), .completed, "\(what): holding it changed nothing", file: file, line: line)
    }

    /// Saves a screenshot when QUOTLE_SNAP_DIR is set (xcodebuild: TEST_RUNNER_QUOTLE_SNAP_DIR=/some/dir).
    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["QUOTLE_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// The first-launch tutorial: four cards, each Next changes the card, and Let's play opens the game.
    func testTutorialWalksThrough() throws {
        app.terminate()
        app.launchArguments = ["-QuotleDay", "2026-03-01", "-QuotleReset", "-QuotleNoGameCenter", "-QuotleOffline", "-QuotleSilent"]
        app.launch()
        let next = any("tutorial-next")
        XCTAssertTrue(next.waitForExistence(timeout: 5), "the tutorial shows on first launch")
        for page in 1...3 { snap("tutorial-\(page)"); tap(next, "Next on card \(page)") }
        snap("tutorial-4")
        XCTAssertTrue(app.buttons["Let's play"].exists || next.label == "Let's play", "the last card says Let's play")
        tap(next, "Let's play")
        XCTAssertTrue(any("menu").waitForExistence(timeout: 5), "the game shows after the tutorial")
        tap(any("menu"), "menu")
        tap(any("menu-how"), "How to play")
        snap("how-to-play")
    }

    func testEveryControlResponds() throws {
        XCTAssertTrue(any("quote").waitForExistence(timeout: 5), "today's quote shows")
        sleep(3)   // let the quote finish inking in
        snap("1-quote")

        // Hold the quote to hear it read aloud; hold again to stop.
        hold(any("quote"), "hold the quote (read aloud)")
        hold(any("quote"), "hold the quote again (stop reading)")

        // A quick tap on a quill clue explains it; holding spends.
        tap(any("quill-letter"), "tap First letter")
        hold(any("quill-letter"), "hold First letter")
        XCTAssertTrue(any("clues").waitForExistence(timeout: 3), "the first letter shows as a clue")

        // Header buttons and the menu.
        tap(any("stats"), "statistics")
        snap("2-stats")
        tap(any("stats-done"), "done with statistics")
        tap(any("menu"), "menu")
        snap("3-menu")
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

        // The list of people: the era rail, search, pick, close.
        tap(any("who-said-it"), "Who said it?")
        snap("4-picker")
        tap(any("rail-1900s"), "era rail 1900s")
        tap(any("search"), "search box")
        any("search").typeText("Twain")
        tap(any("clear-search"), "clear search")
        // While typing, the sheet slides up for the keyboard and Close goes off the top; Done on the keyboard comes first.
        tap(app.keyboards.buttons["Done"].firstMatch, "keyboard Done")
        tap(any("picker-close"), "close the list")

        // A famous mix-up: a clue, and no try used.
        tap(any("who-said-it"), "Who said it? again")
        tap(any("search"), "search box again")
        any("search").typeText("Twain")
        tap(any("person-Mark Twain"), "pick Mark Twain")
        tap(any("person-Mark Twain"), "unpick Mark Twain")
        tap(any("person-Mark Twain"), "pick Mark Twain again")
        tap(any("guess-button"), "guess Mark Twain")
        XCTAssertTrue(any("mixup").waitForExistence(timeout: 3), "Popular mix-up! shows")
        snap("5-mixup")
        tap(any("mixup-close"), "keep guessing")
        XCTAssertEqual(any("tries").label.contains("4 tries left"), true, "a mix-up uses no try")

        // A wrong guess turns the clue tiles over.
        tap(any("who-said-it"), "Who said it? third time")
        tap(any("search"), "search box third time")
        any("search").typeText("Wilde")
        tap(any("person-Oscar Wilde"), "pick Oscar Wilde")
        tap(any("guess-button"), "guess Oscar Wilde")
        XCTAssertTrue(any("know-card").waitForExistence(timeout: 3), "What you know shows after a guess")
        sleep(2)
        snap("6-know")

        // The five-people clue, then give up.
        hold(any("quill-five"), "hold Down to five")
        tap(any("give-up"), "give up")
        tap(any("confirm-give-up"), "confirm give up")

        // The after-game sheet appears by itself.
        let share = any("share")
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the after-game sheet appears when the game ends")
        XCTAssertTrue(any("answer").label.contains("Emily Dickinson"))
        snap("7-finish")
        tap(share, "share")
        // Close the share sheet with its own button (a swipe doesn't close a sheet shown as a card on big screens).
        let closeShare = app.buttons["Close"].firstMatch
        if closeShare.waitForExistence(timeout: 3) { closeShare.tap() } else { app.swipeDown(velocity: .fast) }
        sleep(1)
        tap(any("close-finish"), "back to the quote")
        tap(any("see-story"), "the story behind it")
        tap(any("finish-x"), "close the story with the X at the top")
        print("TAP TEST: \(taps) taps, all responded")
    }

    /// The one-time Game Center name card (shown with a made-up name; real sign-in is off in tests). Same as Slate's.
    func testNameCardKeepIt() throws {
        app.terminate()
        app.launchArguments = ["-QuotleDay", "2026-03-01", "-QuotleReset", "-QuotleNoGameCenter", "-QuotleSkipTutorial",
                               "-QuotleOffline", "-QuotleSilent", "-QuotleNameCard", "MadeUpOtter42"]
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

    /// App Store screenshots, only when QUOTLE_APPSTORE_SHOTS is set (run on an iPhone 17 Pro Max simulator, not the Duo).
    /// Online, so the mix-up and the story are quotle.info's real records; every name shown as the author is the real one.
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["QUOTLE_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        func relaunch(_ day: String, _ extra: [String] = [], reset: Bool = false) {
            app.terminate()
            app.launchEnvironment = [:]
            app.launchArguments = (reset ? ["-QuotleReset"] : []) + ["-QuotleDay", day, "-QuotleNoGameCenter", "-QuotleSkipTutorial",
                                                                    "-QuotleSilent", "-QuotleShelfSaved"] + extra
            app.launch()
            XCTAssertTrue(any("quote").waitForExistence(timeout: 10), "the quote shows on \(day)")
        }
        func guess(_ name: String) {
            tap(any("who-said-it"), "Who said it?")
            tap(any("search"), "search box")
            any("search").typeText(name)
            tap(any("person-\(name)"), "pick \(name)")
            tap(any("guess-button"), "guess \(name)")
        }
        // 2. A popular mix-up: 18 Nov 2026 is Marcus Aurelius (Meditations); quotle.info's fact-check lists Socrates as a false credit.
        relaunch("2026-11-18", reset: true)
        sleep(4)   // the quote inks in and quotle.info's record arrives
        guess("Socrates")
        XCTAssertTrue(any("mixup").waitForExistence(timeout: 5), "Popular mix-up! shows for Socrates")
        sleep(2); snap("appstore-2-mixup")
        // A week of wins before today, so the streak and stats are real: 2, 3, 1, 2, 4, 2 and 3 guesses.
        let wrong = ["1", "2", "0", "1", "3", "1", "2"]
        for (i, day) in (3...9).map({ String(format: "2026-12-%02d", $0) }).enumerated() {
            relaunch(day, ["-QuotleDemo", wrong[i]], reset: i == 0)
            sleep(1)
        }
        // 1. Today (10 Dec 2026, Lewis Carroll): a first guess, and what it tells you.
        relaunch("2026-12-10")
        if any("close-finish").waitForExistence(timeout: 2) { any("close-finish").tap(); sleep(1) }
        sleep(3)
        guess("Charles Darwin")
        XCTAssertTrue(any("know-card").waitForExistence(timeout: 5), "What you know shows after a guess")
        sleep(3); snap("appstore-1-guess")
        // 4. The list of people, by era (Easy mode has already taken out who the first guess ruled out).
        tap(any("who-said-it"), "Who said it?")
        sleep(2); snap("appstore-4-picker")
        tap(any("picker-close"), "close the list")
        // 3. The win, with the story behind the quote from quotle.info.
        guess("Lewis Carroll")
        XCTAssertTrue(any("share").waitForExistence(timeout: 12), "the results show")
        XCTAssertTrue(any("answer").label.contains("Lewis Carroll"))
        sleep(4); snap("appstore-3-results")
        // 5. Statistics.
        relaunch("2026-12-10")
        if any("close-finish").waitForExistence(timeout: 3) { any("close-finish").tap(); sleep(1) }
        tap(any("stats"), "statistics")
        sleep(2); snap("appstore-5-stats")
    }

    /// The Game Shelf app opens Quotle at gameshelf-quotle://today: from the background, it comes up on today's quote.
    func testGameShelfLinkOpensToday() throws {
        XCTAssertTrue(any("quote").waitForExistence(timeout: 10), "today's quote shows at launch")
        // Another app in front (the Home button doesn't send an app away on the iPhone Duo simulator), then the link,
        // opened by the system as the Game Shelf app opens it.
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        settings.activate()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10), "Settings came to the front")
        XCUIDevice.shared.system.open(URL(string: "gameshelf-quotle://today")!)
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }  // iOS asks "Open in Quotle?" the first time
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "the link brought Quotle back")
        XCTAssertTrue(any("quote").waitForExistence(timeout: 5), "on today's quote")
        XCTAssertTrue(app.staticTexts["MAR 1 · #53 · EASY"].exists, "today's (the test's) quote, not a practice day")
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
}
