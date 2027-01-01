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
        // A test run that was stopped partway leaves the window small, and iPadOS remembers it.
        if isTablet && window.width < XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width - 1 { fullWindow() }
    }

    override func tearDown() {
        if resized { fullWindow() }   // here, not in the test: a tap that finds nothing ends the test at once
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

    /// Saves a screenshot when TAP_SNAP_DIR (servicehouse's ios.py tap-test sets it) or SLATE_SNAP_DIR is set
    /// (xcodebuild: TEST_RUNNER_SLATE_SNAP_DIR=/some/dir). On an iPad the names start with "ipad-".
    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["SLATE_SNAP_DIR"] else { return }
        let file = (isTablet ? "ipad-" : "") + name
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
    }

    /// The screen as it looks. Sideways, XCUIScreen's screenshot keeps the screen's own upright pixels with the picture
    /// on its side (measured on the iPad simulator: a 2048 x 2732 picture with the game lying on its side; app.screenshot()
    /// also crops it), so turn the pixels the way the device is turned. The pixel size is read from the CGImage: the
    /// UIImage's own size can already say "landscape" while the pixels underneath are still upright.
    func upright(_ shot: UIImage) -> UIImage {
        let o = XCUIDevice.shared.orientation
        guard let cg = shot.cgImage, cg.width < cg.height else { return shot }
        let window = app.windows.firstMatch.frame
        // A resized window can be wider than tall on an upright iPad, and that picture is upright already.
        guard o.isLandscape || (o != .portrait && window.width > window.height) else { return shot }
        // .left draws the pixels a quarter turn counter-clockwise: right for the home edge on the right (landscapeLeft).
        let turned = UIImage(cgImage: cg, scale: 1, orientation: o == .landscapeRight ? .right : .left)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: turned.size, format: format).image { _ in turned.draw(in: CGRect(origin: .zero, size: turned.size)) }
    }

    /// An iPad run: `ios.py tap-test slate --tablet` sets TAP_TABLET=1.
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }

    /// Holds letters for clues until the game ends (it's hard to win blind, so this is the losing path to the end).
    func revealToTheEnd(_ how: String) {
        var n = 0
        for l in "TSRNLDCMPBGHKWYFVJXZQ" where !any("see-results").exists && n < 21 {
            n += 1
            let k = key(l)
            if k.exists, k.isHittable, (k.value as? String) != "used" { hold(k, "hold \(l) \(how)") }
            sleep(1)
        }
    }

    /// A hardware keyboard (an iPad's, mostly, but any phone can have one): a letter key reaches the game and goes in
    /// the first open square.
    ///
    /// Only the letter, and only on the iPad, because that is all XCUITest delivers (measured 2026-12-12 with the
    /// -SlateKeyProbe switch, which reports what the key catcher heard): on the iPhone simulator typeKey reaches nothing
    /// (first responder yes, key window yes, heard nothing); on the iPad simulator the letter arrives but typeKey's Delete
    /// and Return never do. Delete, Return and the arrows are checked on the model in KeyboardTests; the Android tap test
    /// sends all of them.
    func testHardwareKeyboardTypes() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        app.terminate()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter", "-SlateSkipTutorial", "-SlateKeyProbe"]
        app.launch()
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        let first = try XCTUnwrap(firstBlankTile(), "no blank square on a fresh board").identifier
        let probe = any("key-catcher")
        print("KEY PROBE before typing: \(probe.exists ? (probe.value as? String ?? "?") : "missing")")
        func until(_ what: String, _ ok: @escaping () -> Bool) {
            let exp = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
            let got = XCTWaiter.wait(for: [exp], timeout: 8)
            let seen = probe.exists ? (probe.value as? String ?? "?") : "missing"
            XCTAssertEqual(got, .completed, "\(what) (key catcher: \(seen); square: \(self.any(first).label))")
        }
        app.typeKey("b", modifierFlags: [])
        until("typing b puts B in the first open square") { self.any(first).label.hasSuffix("your B") }
        snap("10-keyboard-typed")
    }

    // MARK: iPad (skipped on iPhone, which stays upright)

    /// Turning the iPad mid-game keeps the guess and the picked square; the game plays on sideways to its end, and the
    /// results sheet and the menu show sideways too.
    func testTabletTurnsMidGame() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        snap("1-portrait")
        let tile = try XCTUnwrap(firstBlankTile(), "no blank square on a fresh board")
        let id = tile.identifier
        tap(tile, "a blank square")
        tap(key("B"), "letter B")
        let picked = try XCTUnwrap(pickedTile(), "placing a letter moves the pick on").identifier
        snap("2-portrait-midgame")
        XCUIDevice.shared.orientation = .landscapeLeft
        sleep(2)
        snap("3-landscape-midgame")
        XCTAssertTrue(any(id).label.contains("B"), "the guess is kept through the turn")
        XCTAssertEqual(pickedTile()?.identifier, picked, "the picked square is kept through the turn")
        // A wrong guess sideways: finishing the word with a made-up one shows the big card in the middle of the screen.
        // The card shows for 2.4 seconds, so look often (waitForExistence looks once a second).
        key("N").tap()
        taps += 1
        let byText = app.staticTexts.matching(NSPredicate(format: "label CONTAINS[c] %@", "real word")).firstMatch
        var card: XCUIElement?
        for _ in 0..<40 where card == nil {
            if any("toast").exists { card = any("toast") } else if byText.exists { card = byText }
            if card == nil { usleep(150_000) }
        }
        snap("3b-landscape-wrong-word")
        if card == nil { print("SCREEN WITHOUT THE BIG CARD:\n\(app.debugDescription)") }
        let found = try XCTUnwrap(card, "a wrong word shows the big card sideways")
        let window = app.windows.firstMatch.frame
        XCTAssertLessThan(abs(found.frame.midX - window.midX), 40, "the big card sits in the middle of the screen sideways")
        XCTAssertLessThan(abs(found.frame.midY - window.midY), 120, "the big card sits in the middle of the screen sideways")
        sleep(3)
        tap(any("menu"), "menu, sideways")
        snap("4-landscape-menu")
        tap(any("menu-done"), "done, sideways")
        tap(any(picked), "the picked square, sideways (unpick)")
        revealToTheEnd("sideways")
        XCTAssertTrue(any("share").waitForExistence(timeout: 10), "the results sheet appears sideways")
        sleep(1)
        snap("5-landscape-results")
        tap(any("close-finish"), "back to the board, sideways")
        snap("6-landscape-finished")
        XCUIDevice.shared.orientation = .portrait
        sleep(2)
        XCTAssertTrue(any("see-results").waitForExistence(timeout: 8), "the finished game is kept through the turn back")
        snap("7-portrait-finished")
        tap(any("see-results"), "see results, upright")
        sleep(1)
        snap("8-portrait-results")
    }

    /// Split screen at half a 13-inch iPad's width (507 points, from the debug switch -SlateNarrow: the simulator can't
    /// split its screen from a test) gets the phone layout, and plays.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter", "-SlateSkipTutorial", "-SlateNarrow", "507"]
        app.launch()
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        snap("9-split-half")
        let tile = try XCTUnwrap(firstBlankTile(), "no blank square on a fresh board")
        tap(tile, "a blank square, in a narrow window")
        tap(key("B"), "letter B, in a narrow window")
        XCTAssertTrue(any(tile.identifier).label.contains("B"), "B is in the square")
    }

    /// In a resized window nothing is under the window's own buttons: the name moves over, on every layout.
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCUIDevice.shared.orientation = .portrait
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        let name = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'SLATE'")).firstMatch
        let before = name.frame
        continueAfterFailure = true   // every size gets its picture and its checks
        // Two panes, one wide column and the phone layout: the header sits in a different place in each.
        let sizes: [(name: String, width: CGFloat, height: CGFloat)] = [("side-by-side", 800, 640), ("wide", 780, 1290), ("narrow", 400, 1290)]
        for size in sizes {
            try resizeWindow(width: size.width, height: size.height)
            snap("11-window-\(size.name)")
            clearOfButtons(name, "the name, \(size.name)")
            for id in ["stats", "leaderboards", "menu"] { clearOfButtons(any(id), "\(id), \(size.name)") }
        }
        // Narrow, everything that opens over the board fills the window's width.
        tap(any("stats"), "statistics, in a resized window")
        sleep(1); snap("11-window-stats")
        // A tap on the board above the sheet closes it: a swipe in a window this tall doesn't always.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        sleep(1)
        XCTAssertTrue(any("menu").isHittable, "the statistics closed")
        tap(any("menu"), "menu, in a resized window")
        sleep(1); snap("11-window-menu")
        tap(any("menu-about"), "about, in a resized window")
        sleep(1); snap("11-window-about")
        clearOfButtons(any("BackButton"), "back from about")
        tap(any("BackButton"), "back from about, in a resized window")
        tap(any("menu-done"), "done, in a resized window")
        // The first-launch cards, full screen in the same window.
        app.terminate()
        app.launchArguments = ["-SlateDay", "2026-03-01", "-SlateReset", "-SlateNoGameCenter"]
        app.launch()
        clearOfButtons(any("tutorial-next"), "Next on the first card")
        sleep(1); snap("11-window-tutorial")
        tap(any("tutorial-skip"), "Skip, in a resized window")
        XCTAssertTrue(any("menu").waitForExistence(timeout: 8), "the board shows")
        sleep(1)
        fullWindow()
        XCTAssertEqual(name.frame, before, "in a full-screen window the name is where it was")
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
        for _ in 0..<4 {
            let w = window
            if abs(w.width - width) < 30 && abs(w.height - height) < 30 { break }
            at(w.maxX - 6, w.maxY - 6).press(forDuration: 0.3, thenDragTo: at(min(screen.maxX - 2, w.midX + width / 2), min(screen.maxY - 2, w.minY + height)),
                                             withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(2)
        }
        print("RESIZED WINDOW: asked for \(width) x \(height), got \(window) on a screen of \(screen)")
        if width < screen.width { try XCTSkipUnless(window.width < screen.width - 40, "this iPad doesn't resize windows (Settings, Multitasking: Full Screen Apps)") }
    }

    var window: CGRect { app.windows.firstMatch.frame }
    private var resized = false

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
        revealToTheEnd("")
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
