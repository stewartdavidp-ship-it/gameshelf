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

    /// quotle.info's own record for the test day's quote (shortened), so the tablet screenshots read like the real app.
    static let realStory = #"""
    {
     "dayNumber": 53,
     "confidence": "verified",
     "answer": {
      "authorName": "Emily Dickinson",
      "sourceLine": "This is the genuine opening of Dickinson&rsquo;s poem &mdash; catalogued J254 (Johnson) / Fr314 (Franklin) &mdash; copied into her hand-sewn Fascicle&nbsp;13 around 1861 and first printed in <a href=\"https://en.wikipedia.org/wiki/%22Hope%22_is_the_thing_with_feathers\" target=\"_blank\" rel=\"noopener\">Poems by Emily Dickinson, Second Series</a> in 1891. Her own text reads &ldquo;Hope&rdquo; in quotation marks and joins the two lines with a dash, not a hyphen."
     },
     "misattribution": {
      "heading": "It&rsquo;s really hers &mdash; but the wording gets tidied up",
      "intro": "Unusually for a famous quotation, the attribution here is correct: these are Dickinson&rsquo;s own words. What travels online is a lightly altered rendering."
     },
     "context": {
      "heading": "Why it endures",
      "lead": [
       "Written around 1861, the poem casts hope as a small bird that &ldquo;perches in the soul&rdquo; and sings on regardless of the storm, never asking anything in return. Its plain ballad meter and gentle metaphor have made it one of the most quoted consolations in English."
      ]
     },
     "author": {
      "name": "Emily Dickinson",
      "bio": "<strong>Emily Dickinson</strong> (1830&ndash;1886) was an American poet who lived much of her life in near-seclusion in Amherst, Massachusetts, and published almost nothing while alive. After her death her sister found some 1,800 poems, many stitched into hand-sewn booklets called fascicles. Her compressed lines, slant rhyme and idiosyncratic dashes &mdash; on display in this poem &mdash; made her, posthumously, one of the central figures of American poetry."
     }
    }
    """#

    override func setUp() {
        continueAfterFailure = false
        if isTablet { XCUIDevice.shared.orientation = .portrait }
        app = XCUIApplication()
        app.launchArguments = ["-QuotleDay", "2026-03-01", "-QuotleReset", "-QuotleNoGameCenter", "-QuotleSkipTutorial", "-QuotleOffline", "-QuotleSilent"]
        app.launchEnvironment["QUOTLE_STORY_FIXTURE"] = Self.story
        app.launch()
        // A test run that was stopped partway leaves the window small, and iPadOS remembers it.
        if isTablet && window.width < XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width - 1 { fullWindow() }
    }

    override func tearDown() {
        if resized { fullWindow() }   // here, not in the test: a tap that finds nothing ends the test at once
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

    /// Saves a screenshot when TAP_SNAP_DIR (the ServiceHouse tap-test tool) or QUOTLE_SNAP_DIR is set
    /// (xcodebuild: TEST_RUNNER_QUOTLE_SNAP_DIR=/some/dir). iPad ones start with "ipad-".
    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["QUOTLE_SNAP_DIR"] else { return }
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(isTablet ? "ipad-" : "")\(name).png"))
    }

    /// With the iPad on its side the screen's picture still comes out tall, the game lying down in it: turn it upright.
    /// Goes by the picture's own pixels (UIImage.size is already turned), as Slate's does.
    func upright(_ shot: UIImage) -> UIImage {
        let o = XCUIDevice.shared.orientation
        guard let cg = shot.cgImage, cg.width < cg.height else { return shot }
        let window = app.windows.firstMatch.frame
        // A resized window can be wider than tall on an upright iPad, and that picture is upright already.
        guard o.isLandscape || (o != .portrait && window.width > window.height) else { return shot }
        let turned = UIImage(cgImage: cg, scale: 1, orientation: o == .landscapeRight ? .right : .left)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in turned.draw(in: CGRect(origin: .zero, size: turned.size)) }
    }

    /// On an iPad (the tap-test tool's --tablet sets TAP_TABLET).
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }

    /// Types in the list's search box. With a hardware keyboard on an iPad the box is ready without a tap, so a tap there
    /// changes nothing: only tap it when it isn't.
    func search(_ text: String, _ what: String) {
        let box = any("search")
        reach(box)
        XCTAssertTrue(box.waitForExistence(timeout: 5), "\(what): not on screen")
        if (box.value(forKey: "hasKeyboardFocus") as? Bool) != true {
            if isTablet { box.tap(); usleep(500_000) } else { tap(box, what) }
        }
        box.typeText(text)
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
        search("Twain", "search box")
        tap(any("clear-search"), "clear search")
        // While typing, the sheet slides up for the keyboard and Close goes off the top; Done on the keyboard comes first.
        // (An iPad's list is a card with Close always in view, and its keyboard may be a hardware one.)
        if !isTablet { tap(app.keyboards.buttons["Done"].firstMatch, "keyboard Done") }
        tap(any("picker-close"), "close the list")

        // A famous mix-up: a clue, and no try used.
        tap(any("who-said-it"), "Who said it? again")
        search("Twain", "search box again")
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
        search("Wilde", "search box third time")
        tap(any("person-Oscar Wilde"), "pick Oscar Wilde")
        tap(any("guess-button"), "guess Oscar Wilde")
        XCTAssertTrue(any("know-card").waitForExistence(timeout: 3), "What you know shows after a guess")
        sleep(2)
        snap("6-know")

        // The five-people clue, then give up.
        hold(any("quill-five"), "hold Down to five")
        tap(any("give-up"), "give up")
        snap("6b-give-up")
        tap(giveUpAnswer, "confirm give up")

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

    /// An iPad asks in an alert, whose buttons don't always carry the identifier.
    var giveUpAnswer: XCUIElement {
        let byID = any("confirm-give-up")
        return byID.waitForExistence(timeout: 2) ? byID : app.buttons["Give up and see who said it"].firstMatch
    }

    // MARK: Tablets (docs/tablet-pattern.md)

    func launchTablet(_ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["-QuotleDay", "2026-03-01", "-QuotleReset", "-QuotleNoGameCenter", "-QuotleSkipTutorial",
                               "-QuotleOffline", "-QuotleSilent"] + extra
        app.launchEnvironment["QUOTLE_STORY_FIXTURE"] = Self.realStory
        app.launch()
        XCTAssertTrue(any("quote").waitForExistence(timeout: 10), "today's quote shows")
        sleep(3)   // let the quote finish inking in
    }

    func turn(_ o: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = o
        sleep(2)
    }

    /// Half a guess survives a turn both ways, a guess is made sideways, and the game ends and stays ended through a turn.
    func testTabletTurnsMidGame() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        launchTablet()
        snap("t1-upright")
        tap(any("who-said-it"), "Who said it?, upright")
        search("Wild", "search box, upright")
        XCTAssertTrue(any("picker-close").exists, "typing keeps the upright layout: the keyboard doesn't make it look sideways")
        tap(any("person-Oscar Wilde"), "pick Oscar Wilde")
        snap("t2-upright-list")

        turn(.landscapeLeft)
        snap("t3-sideways-midguess")
        XCTAssertFalse(any("picker-close").exists, "sideways, the list is beside the quote, not in a sheet")
        XCTAssertFalse(any("who-said-it").exists, "sideways there's no button to open the list")
        XCTAssertEqual(any("search").value as? String, "Wild", "what was typed is kept through the turn")
        XCTAssertTrue(any("guess-button").label.contains("Oscar Wilde"), "the pick is kept through the turn")

        turn(.portrait)
        XCTAssertTrue(any("picker-close").waitForExistence(timeout: 5), "turned back upright, the list opens with the guess still in it")
        XCTAssertTrue(any("guess-button").label.contains("Oscar Wilde"), "the pick is kept through the turn back")

        turn(.landscapeLeft)
        tap(any("guess-button"), "guess Oscar Wilde, sideways")
        XCTAssertTrue(any("know-card").waitForExistence(timeout: 5), "What you know shows beside the list")
        sleep(3)
        XCTAssertTrue(any("tries").label.contains("3 tries left"), "one try used")
        XCTAssertNotEqual(any("search").value as? String, "Wild", "the search box is empty again after a guess")
        snap("t4-sideways-guessed")

        // The on-screen keyboard is up sideways: Return picks, and Guess is above the keyboard.
        search("Whit", "search box, sideways")
        snap("t5-sideways-typing")
        any("search").typeText("\n")
        let guess = any("guess-button")
        XCTAssertTrue(guess.waitForExistence(timeout: 5), "Return picks the first match")
        XCTAssertTrue(guess.isHittable, "Guess is in reach, not under the keyboard")
        sleep(1)
        snap("t6-sideways-return")
        tap(any("clear-search"), "clear the search, sideways")
        hold(any("quill-letter"), "hold First letter, sideways")
        tap(any("menu"), "menu, sideways")
        snap("t7-sideways-menu")
        tap(any("menu-done"), "done, sideways")

        search("Dickin", "search box, for the answer")
        tap(any("person-Emily Dickinson"), "pick Emily Dickinson")
        tap(any("guess-button"), "guess Emily Dickinson")
        XCTAssertTrue(any("share").waitForExistence(timeout: 12), "the results appear sideways")
        sleep(1)
        snap("t8-sideways-results")
        tap(any("finish-x"), "close the results, sideways")
        XCTAssertTrue(any("story").waitForExistence(timeout: 5), "the story shows beside the quote")
        snap("t9-sideways-finished")
        turn(.portrait)
        XCTAssertTrue(any("see-story").waitForExistence(timeout: 5), "the finished game is kept through the turn back")
        snap("t10-upright-finished")
        tap(any("see-story"), "the story behind it, upright")
        sleep(1)
        snap("t11-upright-results")
    }

    /// Half of a 13-inch iPad (split screen) gets the phone layout, even with the iPad on its side.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        turn(.landscapeLeft)
        launchTablet(["-QuotleNarrow", "507"])
        snap("t12-half-width")
        XCTAssertFalse(any("search").exists, "the list isn't open beside the quote")
        tap(any("who-said-it"), "Who said it?, in a narrow window")
        XCTAssertTrue(any("search").waitForExistence(timeout: 5), "the list opens as a sheet")
        tap(any("picker-close"), "close the list, in a narrow window")
    }

    /// In a resized window nothing is under the window's own buttons: the menu button moves over, on every layout.
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        turn(.portrait)
        launchTablet()
        let before = any("menu").frame
        continueAfterFailure = true   // every size gets its picture and its checks
        // Two panes, one wide column and the phone layout: the header sits in a different place in each.
        let sizes: [(name: String, width: CGFloat, height: CGFloat)] = [("side-by-side", 800, 640), ("wide", 780, 1290), ("narrow", 400, 1290)]
        for size in sizes {
            try resizeWindow(width: size.width, height: size.height)
            snap("t14-window-\(size.name)")
            for id in ["menu", "stats"] { clearOfButtons(any(id), "\(id), \(size.name)") }
            tap(any("menu"), "menu, \(size.name)")
            tap(any("menu-done"), "done, \(size.name)")
        }
        // Narrow, everything that opens over the quote fills the window's width.
        tap(any("who-said-it"), "Who said it?, in a resized window")
        sleep(1); snap("t14-window-list")
        clearOfButtons(any("picker-close"), "close the list")
        clearOfButtons(any("search"), "the search box")
        tap(any("picker-close"), "close the list, in a resized window")
        tap(any("menu"), "menu, in a resized window")
        sleep(1); snap("t14-window-menu")
        tap(any("menu-about"), "about, in a resized window")
        sleep(1); snap("t14-window-about")
        clearOfButtons(any("BackButton"), "back from about")
        tap(any("BackButton"), "back from about, in a resized window")
        tap(any("menu-done"), "done, in a resized window")
        // The first-launch cards, full screen in the same window.
        app.terminate()
        app.launchArguments.removeAll { $0 == "-QuotleSkipTutorial" }
        app.launch()
        clearOfButtons(any("tutorial-next"), "Next on the first card")
        sleep(1); snap("t14-window-tutorial")
        for page in 1...4 { tap(any("tutorial-next"), "card \(page), in a resized window") }
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the quote shows")
        sleep(3)
        fullWindow()
        XCTAssertEqual(any("menu").frame, before, "in a full-screen window the menu button is where it was")
    }

    // MARK: A really resized iPad window (iPadOS 26 and later)

    /// Drags the window's bottom right corner until the window is about this size. The debug narrow switch only draws the app
    /// in a thin column; this is iPadOS's own window, with its close, minimize and full-screen buttons over the top left
    /// corner. iPadOS keeps the window in the middle, so it shrinks from both sides. Skips on an iPad set to full-screen apps.
    func resizeWindow(width: CGFloat, height: CGFloat) throws {
        resized = true
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let screen = board.frame
        func at(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
            board.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y))
        }
        hideKeyboard()
        for _ in 0..<4 {
            let w = window
            if abs(w.width - width) < 30 && abs(w.height - height) < 30 { break }
            at(w.maxX - 6, w.maxY - 6).press(forDuration: 0.3, thenDragTo: at(min(screen.maxX - 2, w.midX + width / 2), min(screen.maxY - 2, w.minY + height)),
                                             withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(2)
        }
        hideKeyboard()
        print("RESIZED WINDOW: asked for \(width) x \(height), got \(window) on a screen of \(screen)")
        if width < screen.width { try XCTSkipUnless(window.width < screen.width - 40, "this iPad doesn't resize windows (Settings, Multitasking: Full Screen Apps)") }
    }

    var window: CGRect { app.windows.firstMatch.frame }
    private var resized = false

    /// Beside the quote the search box can bring up the on-screen keyboard, which covers the corner the window is resized by.
    func hideKeyboard() {
        let hide = app.keyboards.buttons["Hide keyboard"]
        if hide.waitForExistence(timeout: 1) { hide.tap(); sleep(1) }
    }

    /// The size is remembered between runs, so tearDown puts it back after every test that changes it.
    func fullWindow() {
        let screen = XCUIApplication(bundleIdentifier: "com.apple.springboard").frame
        try? resizeWindow(width: screen.width, height: screen.height)
        XCTAssertEqual(window.width, screen.width, accuracy: 1, "the window is back to full screen for the next test")
    }

    /// The window's buttons end 62 points in from its left edge and 65 down (measured on the iPad simulator).
    func clearOfButtons(_ e: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 8), "\(what): not on screen", file: file, line: line)
        let f = e.frame.offsetBy(dx: -window.minX, dy: -window.minY)
        print("CORNER \(what): \(f)")
        XCTAssertFalse(f.intersects(CGRect(x: 0, y: 0, width: 62, height: 65)), "\(what) at \(f) is under the window's buttons", file: file, line: line)
        XCTAssertGreaterThanOrEqual(f.minX, 0, "\(what) is inside the window", file: file, line: line)
        XCTAssertLessThanOrEqual(f.maxX, window.width, "\(what) is inside the window", file: file, line: line)
    }

    /// A hardware keyboard types a name in the search box. Return, the arrows and Delete are checked on the model too
    /// (PickTests): XCUITest's Return and Delete don't always reach an iPad simulator (docs/tablet-pattern.md).
    func testHardwareKeyboardTypes() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        turn(.landscapeLeft)
        launchTablet()
        let box = any("search")
        XCTAssertTrue(box.waitForExistence(timeout: 5), "the search box is on screen without opening anything")
        if (box.value(forKey: "hasKeyboardFocus") as? Bool) != true { box.tap(); usleep(500_000) }
        for k in ["t", "w", "a"] { app.typeKey(k, modifierFlags: []) }
        let typed = expectation(for: NSPredicate { _, _ in (self.any("search").value as? String)?.lowercased() == "twa" }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [typed], timeout: 8), .completed, "the keys arrive in the search box: \(box.value ?? "")")
        XCTAssertTrue(any("person-Mark Twain").exists, "the list shows the match")
        snap("t13-keyboard")
    }
}
