import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs on a fixed made-up day with made-up results from the four
/// game apps (-GSFixtures writes them in each game's file format), fresh storage, no Game Center, and Play buttons that
/// say what they'd open instead of leaving the app. These are debug-only switches; release builds ignore them.
/// Helpers from Slate's TapTest.swift: memory addresses are stripped before comparing screens.
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0
    static let day = "2026-12-09"

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-GSDay", Self.day, "-GSReset", "-GSFixtures", "-GSNoGameCenter", "-GSNoOpen", "-GSOffline"]
        app.launch()
    }

    /// Taps an element and fails if the screen is the same afterwards. iOS can drop a tap that lands while an animation
    /// is still running, so the screen is let settle first, and a tap that changed nothing is tried once more: a control
    /// that's really dead fails both times.
    func tap(_ e: XCUIElement, _ what: String, at point: CGVector? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        if !e.waitForExistence(timeout: 3) { print("SCREEN WHEN MISSING \(what):\n\(app.debugDescription)") }
        XCTAssertTrue(e.exists, "\(what): not on screen", file: file, line: line)
        settle()
        let before = screen()
        var ok = false
        for attempt in 1...2 where !ok {
            if attempt == 2 { print("TAP RETRY \(what)") }
            if let point { e.coordinate(withNormalizedOffset: point).tap() } else { e.tap() }
            let changed = NSPredicate { _, _ in self.screen() != before }
            ok = XCTWaiter.wait(for: [expectation(for: changed, evaluatedWith: nil)], timeout: 4) == .completed
        }
        taps += 1
        if ok, ProcessInfo.processInfo.environment["GS_TAP_TRACE"] != nil {
            let a = before.split(separator: "\n"), b = screen().split(separator: "\n")
            let diff = zip(a, b).first { $0 != $1 }.map { "\($0.1)" } ?? "(length \(a.count) -> \(b.count))"
            print("TAP TRACE \(what): \(diff.trimmingCharacters(in: .whitespaces).prefix(160))")
        }
        if !ok {
            snap("fail")
            print("SCREEN AFTER DEAD TAP \(what):\n\(app.debugDescription)")
            XCTFail("\(what): tapping it changed nothing", file: file, line: line)
        }
    }

    /// Waits until two looks at the screen half a second apart match (animations done), for up to 3 seconds.
    func settle() {
        var last = screen()
        for _ in 0..<6 {
            usleep(500_000)
            let now = screen()
            if now == last { return }
            last = now
        }
    }

    /// The screen, without the memory addresses the description carries (they differ on every read).
    func screen() -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    /// Rows lower down only exist once scrolled to.
    func reach(_ e: XCUIElement) {
        var n = 0
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 6 {
            if twoPanes { scroll(atX: n % 2 == 0 ? 0.2 : 0.75) } else { app.swipeUp() }
            n += 1
        }
    }

    /// Scrolls one pane of a two-pane screen: a swipe in the middle of the app could land on either.
    func scroll(atX x: CGFloat) {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.75))
            .press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.3)))
    }

    /// An iPad run: `ios.py tap-test gameshelf --tablet` sets TAP_TABLET=1.
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }
    /// The list and the chosen page are side by side: on an iPad, and on the iPhone Duo's big screen. Set by looking
    /// (`checkPanes`), so the test follows what the app did with the space it had.
    var twoPanes = false

    /// Call with a game's page showing: with two panes the list is still there to tap, on a phone the page covers it.
    func checkPanes(list: XCUIElement) {
        twoPanes = list.exists && list.isHittable
        if isTablet { XCTAssertTrue(twoPanes, "a full-screen iPad shows the list beside the game") }
        print("TAP TEST LAYOUT: \(twoPanes ? "two panes" : "one pane"), window \(app.windows.firstMatch.frame.size)")
    }

    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["GS_SNAP_DIR"] else { return }
        let file = (isTablet ? "ipad-" : "") + name
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
    }

    /// The screen as it looks (Slate's TapTest.swift): sideways, XCUIScreen's screenshot keeps the screen's own upright
    /// pixels with the picture on its side, so turn the pixels the way the device is turned.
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

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// A tab. On the iPhone Duo simulator a TabView shows as a sidebar, so tabs are found as plain buttons there.
    func tab(_ name: String) -> XCUIElement {
        let bar = app.tabBars.buttons[name].firstMatch
        return bar.exists ? bar : app.buttons[name].firstMatch
    }
    /// Back to the list, where a page covers it; with two panes there's nothing to go back from.
    func back(_ what: String) {
        if twoPanes { return }
        tap(any("BackButton").exists ? any("BackButton") : app.navigationBars.buttons.element(boundBy: 0), "back from \(what)")
    }
    /// Closes the share sheet with its own Close button. On the iPhone Duo it can open as a popover, which a swipe
    /// doesn't close; there the top dismiss region (a sheet under it has its own) is the fallback.
    func closeSheet() {
        let close = app.buttons["Close"].firstMatch
        let regions = app.descendants(matching: .any).matching(identifier: "PopoverDismissRegion")
        _ = close.waitForExistence(timeout: 3)
        settle()  // a tap while the sheet is still sliding in is dropped
        for _ in 1...2 where close.exists {
            if close.isHittable { close.tap() }
            else if regions.count > 0 { regions.element(boundBy: regions.count - 1).tap() }
            else { app.swipeDown(velocity: .fast) }
            _ = close.waitForNonExistence(timeout: 4)
        }
        XCTAssertFalse(close.exists, "the share sheet closed")
    }

    /// The results the game apps wrote are on Today with no tap: that's the app's whole point, so it's checked first.
    func testGamesResultsArriveByThemselves() throws {
        XCTAssertTrue(any("card-slate").waitForExistence(timeout: 8))
        for g in ["slate", "parity", "quotle"] {
            XCTAssertTrue(any("spine-\(g)").label.contains("played today"), "\(g)'s result arrived")
        }
        XCTAssertTrue(any("spine-rungs").label.contains("not played"), "Rungs has no result today in the fixture")
        XCTAssertTrue(any("play-rungs").exists, "an unplayed game offers Play")
        XCTAssertTrue(any("goal-ring").label.hasPrefix("3 of "), "3 played: \(any("goal-ring").label)")
        snap("today")
    }

    /// The one-time Game Center name card (servicehouse ios-apps.md section 11), shown with a made-up name.
    func testNameCardKeepIt() throws {
        app.terminate()
        app.launchArguments += ["-GSNameCard", "MadeUpOtter42"]
        app.launch()
        XCTAssertTrue(any("name-card-text").waitForExistence(timeout: 8), "the card shows")
        XCTAssertTrue(any("name-card-text").label.contains("MadeUpOtter42"), "with the player's name")
        XCTAssertTrue(any("name-change").exists, "Change name is offered")
        snap("name-card")
        tap(any("name-keep"), "Keep it")
        XCTAssertTrue(any("name-keep").waitForNonExistence(timeout: 4), "and it closes")
    }

    /// App Store screenshots, only when GS_APPSTORE_SHOTS is set (an iPhone 17 Pro Max simulator, dark, not the Duo).
    /// Real today, so the dates on screen are current; three weeks of made-up results from the four game apps, and only
    /// Game Shelf's own games on the shelf (-GSShots): other companies' game names stay out of the store pictures.
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["GS_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        func shot(_ name: String) {
            settle()
            let env = ProcessInfo.processInfo.environment
            guard let dir = env["TAP_SNAP_DIR"] ?? env["GS_SNAP_DIR"] else { return }
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
        }
        app.terminate()
        app.launchArguments = ["-GSReset", "-GSFixtures", "-GSShots", "-GSNoGameCenter", "-GSNoOpen", "-GSOffline"]
        app.launch()
        XCTAssertTrue(any("card-slate").waitForExistence(timeout: 12), "Today shows the shelf")
        if any("reminder-no").exists { tap(any("reminder-no"), "Not now on the reminder question") }
        // 1. Today: the game apps' results arrived on their own; one game still to play.
        shot("appstore-1-today")
        // 4. One game's page: its results and streak. An iPad already shows Slate's beside Today, so there it's Quotle's.
        let game = isTablet ? "quotle" : "slate"
        tap(any("spine-\(game)"), "\(game)'s spine")
        XCTAssertTrue(any("detail-\(game)").waitForExistence(timeout: 3))
        checkPanes(list: any("spine-slate"))
        shot("appstore-4-game")
        back("Slate")
        // 3. History: the calendar and streaks.
        tap(tab("History"), "History tab")
        shot("appstore-3-history")
        // 5. Yesterday, every game on one day.
        let fmt = DateFormatter(); fmt.dateFormat = "yyyy-MM-dd"; fmt.locale = Locale(identifier: "en_US_POSIX")
        let yesterday = fmt.string(from: Calendar(identifier: .gregorian).date(byAdding: .day, value: -1, to: Date())!)
        tap(any("day-\(yesterday)"), "yesterday on the calendar")
        XCTAssertTrue(any("day-view").waitForExistence(timeout: 3))
        shot("appstore-5-day")
        if !twoPanes { tap(any("day-done"), "Done on the day") }
        // A spare: More, with the daily goal, the evening reminder and Game Center.
        tap(tab("More"), "More tab")
        shot("appstore-more")
        // 2. The widget on the Home Screen, if the springboard lets the test add it. Not on an iPad: its Home Screen comes
        // with a News widget, so other companies' headlines would be in the picture.
        if !isTablet, addWidget() { shot("appstore-2-widget") }
    }

    /// Adds Game Shelf's medium widget to the Home Screen through the springboard. Returns false, printing the
    /// springboard's screen, at the first step that isn't there: the shots before it still count.
    func addWidget() -> Bool {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func step(_ e: XCUIElement, _ what: String, timeout: TimeInterval = 4) -> Bool {
            if e.waitForExistence(timeout: timeout) { return true }
            print("WIDGET STEP MISSING \(what):\n\(sb.debugDescription)")
            return false
        }
        /// The first element labelled `text` that's on screen and isn't a Home Screen icon.
        func visible(_ text: String) -> XCUIElement? {
            let all = sb.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text))
            for i in 0..<min(all.count, 30) {
                let e = all.element(boundBy: i)
                if e.elementType != .icon, e.frame.width > 0, e.isHittable { return e }
            }
            print("WIDGET STEP MISSING \(text):\n\(sb.debugDescription)")
            return nil
        }
        XCUIDevice.shared.press(.home)
        sleep(2)
        // The first page (Home again on the Home Screen goes there; a swipe past it opens the Today View): newly installed
        // apps, the test runner among them, go on the last page, so it stays out of the picture.
        XCUIDevice.shared.press(.home)
        sleep(2)
        sb.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)).press(forDuration: 1.5)
        let edit = sb.buttons["Edit"].firstMatch
        guard step(edit, "Edit") else { return false }
        edit.tap()
        sleep(1)
        guard let addMenu = visible("Add Widget") else { return false }
        addMenu.tap()
        let search = sb.searchFields.firstMatch
        guard step(search, "the widget search field") else { return false }
        search.tap()
        search.typeText("Game Shelf")
        sleep(2)
        print("WIDGET GALLERY:\n\(sb.debugDescription)")
        guard let entry = visible("Game Shelf") else { return false }
        entry.tap()
        sleep(2)
        print("WIDGET SIZES:\n\(sb.debugDescription)")
        sb.swipeLeft()   // the medium size: it shows the whole shelf
        sleep(1)
        guard let add = visible("Add Widget") else { return false }
        add.tap()
        sleep(2)
        let done = sb.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 3) { done.tap() }
        sleep(3)
        return true
    }

    func testEveryControlResponds() throws {
        if !any("card-slate").waitForExistence(timeout: 12) {
            snap("start")
            XCTFail("Today shows the shelf. The screen:\n\(app.debugDescription)")
            return
        }

        // TODAY
        tap(any("reminder-no"), "Not now on the reminder question")
        XCTAssertFalse(any("reminder-no").exists, "the question goes away")
        tap(any("play-rungs"), "Play Rungs")
        XCTAssertTrue(any("toast").label.contains("Rungs"))
        // With two panes the first game on the shelf is already chosen, so choose another before it.
        if any("detail-slate").exists { tap(any("spine-parity"), "Parity's spine, beside Slate's page") }
        tap(any("spine-slate"), "Slate's spine")
        XCTAssertTrue(any("detail-slate").waitForExistence(timeout: 3))
        checkPanes(list: any("spine-slate"))
        snap("detail-slate")
        tap(any("detail-open"), "Open Slate")
        tap(any("detail-shelf"), "Slate off the shelf")
        tap(any("detail-shelf"), "Slate back on the shelf")
        back("Slate")
        tap(any("card-quotle"), "Quotle's card")
        back("Quotle")
        // Paste a Wordle result: iOS's Paste button reads it with no permission question.
        UIPasteboard.general.string = "Wordle 1,234 3/6\n\n⬛🟨⬛⬛⬛\n🟩🟩⬛🟩⬛\n🟩🟩🟩🟩🟩"
        let paste = any("paste").exists ? any("paste") : app.buttons["Paste"].firstMatch
        tap(paste, "Paste")
        XCTAssertTrue(any("toast").label.contains("Wordle"), "the paste logged Wordle: \(any("toast").label)")
        XCTAssertTrue(any("spine-wordle").label.contains("played today"))
        tap(any("share-day"), "Share my day")
        snap("share")
        closeSheet()
        // Tapping the tab you're on goes to the top.
        if twoPanes { scroll(atX: 0.2) } else { app.swipeUp() }
        // A big iPad can show the whole list, with nowhere to scroll back from.
        if !any("streak-line").isHittable { tap(tab("Today"), "Today tab again (to the top)") } else { XCTAssertTrue(twoPanes, "a phone's list scrolls") }

        // HISTORY
        tap(tab("History"), "History tab")
        snap("history")
        let title = any("month-title").label
        tap(any("month-prev"), "previous month")
        XCTAssertNotEqual(any("month-title").label, title)
        tap(any("month-next"), "next month")
        XCTAssertFalse(any("month-next").isEnabled, "no months after this one")
        tap(any("day-2026-12-08"), "Dec 8 on the calendar")
        XCTAssertTrue(any("day-view").waitForExistence(timeout: 3))
        snap("day")
        tap(any("day-share"), "share the day")
        closeSheet()
        if twoPanes { XCTAssertFalse(any("day-done").exists, "beside the calendar there's nothing to close") }
        else { tap(any("day-done"), "Done on the day") }
        tap(any("history-parity"), "Parity in Your games")
        back("Parity")

        // DISCOVER
        tap(tab("Discover"), "Discover tab")
        snap("discover")
        tap(any("chip-Word Games"), "Word Games")
        tap(any("chip-All"), "All")
        tap(any("toggle-worldle"), "add Worldle")
        tap(any("toggle-worldle"), "take Worldle off")
        tap(any("catalog-worldle"), "Worldle's page")
        tap(any("catalog-shelf"), "Add to shelf from its page")
        tap(any("catalog-play"), "Play from its page")
        snap("discover-game")
        if twoPanes { XCTAssertFalse(any("catalog-done").exists, "beside the list there's nothing to close") }
        else { tap(any("catalog-done"), "Done") }
        let search = app.searchFields.firstMatch
        tap(search, "the search field")
        search.typeText("nerd")
        XCTAssertEqual(search.value as? String, "nerd", "the search box keeps the keyboard while you type")
        XCTAssertTrue(any("catalog-nerdle").waitForExistence(timeout: 3), "search finds Nerdle")
        XCTAssertFalse(any("catalog-wordle").exists, "and only matches")
        tap(app.buttons["Clear text"].firstMatch, "clear the search")
        // The list may stay by Nerdle or go to the top: a neighbor of either will do.
        let neighbors = app.descendants(matching: .any).matching(NSPredicate(format: "identifier IN {'catalog-contexto', 'catalog-wordle'}"))
        XCTAssertTrue(neighbors.firstMatch.waitForExistence(timeout: 3), "every game is back")
        // iOS 26 and later label it Close; earlier, Cancel.
        let close = app.buttons["Close"].firstMatch.exists ? app.buttons["Close"].firstMatch : app.buttons["Cancel"].firstMatch
        if isTablet && !close.exists {
            // An iPad's search has no Cancel: the keyboard goes away by its own key, and the tabs never left.
            XCTAssertTrue(tab("More").isHittable, "the tabs stay while you search")
            let hide = app.keyboards.buttons["Hide keyboard"].firstMatch
            if hide.exists { hide.tap() }
        } else { tap(close, "close the search") }

        // MORE
        tap(tab("More"), "More tab")
        snap("more")
        // With two panes Your shelf is showing already, so show About first.
        if twoPanes { tap(any("more-about"), "About, beside the settings") }
        tap(any("more-shelf"), "Your shelf")
        XCTAssertTrue(any("edit-shelf").waitForExistence(timeout: 3))
        snap("shelf")
        back("Your shelf")
        tap(app.steppers.buttons.element(boundBy: 0), "daily goal down")
        tap(app.steppers.buttons.element(boundBy: 1), "daily goal up")
        addUIInterruptionMonitor(withDescription: "notifications") { alert in
            for b in ["Allow", "Don’t Allow", "Don't Allow"] where alert.buttons[b].exists { alert.buttons[b].tap(); return true }
            return false
        }
        // Turning it on asks iOS for permission first, so the screen changes only once that's answered: the time picker
        // appearing is the check.
        reach(any("reminder-toggle"))
        settle()
        any("reminder-toggle").coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        taps += 1
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if springboard.buttons["Allow"].waitForExistence(timeout: 5) { springboard.buttons["Allow"].tap() }
        XCTAssertTrue(any("reminder-time").waitForExistence(timeout: 5), "the time picker shows once the reminder is on")
        tap(any("reminder-toggle"), "evening reminder off", at: CGVector(dx: 0.94, dy: 0.5))
        if UIDevice.current.userInterfaceIdiom == .pad {
            XCTAssertFalse(any("haptics-toggle").exists, "an iPad can't make a tap felt, so it has no switch for it")
        } else {
            tap(any("haptics-toggle"), "haptics off", at: CGVector(dx: 0.94, dy: 0.5))
            tap(any("haptics-toggle"), "haptics on", at: CGVector(dx: 0.94, dy: 0.5))
        }
        tap(any("more-gamecenter"), "Game Center (switched off in the test: says so)")
        tap(any("more-about"), "About")
        XCTAssertNotEqual(any("about-version").label, "?")
        XCTAssertNotEqual(any("about-build").label, "?")
        snap("about")
        back("About")
        XCTAssertTrue(any("more-feedback").exists && any("more-privacy").exists, "feedback and privacy links are there (they leave the app, so not tapped)")
        tap(any("more-reset"), "Reset")
        tap(app.buttons["Reset"].firstMatch, "confirm Reset")
        XCTAssertTrue(any("toast").label.contains("cleared"))
        print("TAP TEST: \(taps) taps, all responded")
    }

    // MARK: iPad (skipped on iPhone, which stays upright)

    func turn(_ to: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = to
        sleep(2)
        let window = app.windows.firstMatch.frame
        XCTAssertEqual(window.width > window.height, to.isLandscape, "the app turned with the iPad: \(window.size)")
    }

    func relaunch(_ extra: [String]) {
        app.terminate()
        app.launchArguments = ["-GSDay", Self.day, "-GSReset", "-GSFixtures", "-GSNoGameCenter", "-GSNoOpen", "-GSOffline"] + extra
        app.launch()
        XCTAssertTrue(any("card-slate").waitForExistence(timeout: 12), "Today shows the shelf")
        sleep(1)
    }

    /// Turning the iPad keeps the chosen game, how far the list is scrolled and what's typed in the search box, on every tab.
    func testTabletTurnsWithAGameChosen() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        turn(.portrait)
        relaunch([])
        XCTAssertTrue(any("detail-slate").exists, "upright, the first game is beside the list before anything is tapped")
        tap(any("reminder-no"), "Not now on the reminder question")
        tap(any("card-quotle"), "Quotle's card, upright")
        XCTAssertTrue(any("detail-quotle").waitForExistence(timeout: 3))
        checkPanes(list: any("card-quotle"))
        snap("1-portrait-today")
        turn(.landscapeLeft)
        XCTAssertTrue(any("detail-quotle").exists, "Quotle is still chosen sideways")
        XCTAssertTrue(any("card-quotle").isSelected, "and marked in the list")
        checkPanes(list: any("card-quotle"))
        snap("2-landscape-today")
        tap(any("share-day"), "Share my day, sideways")
        snap("3-landscape-share")
        closeSheet()

        tap(tab("History"), "History tab, sideways")
        XCTAssertTrue(any("day-view").exists, "the last day played is beside the calendar")
        tap(any("day-2026-12-05"), "Dec 5 on the calendar")
        XCTAssertTrue(any("day-2026-12-05").isSelected)
        snap("4-landscape-history")
        turn(.portrait)
        XCTAssertTrue(any("day-2026-12-05").isSelected, "the day is still chosen upright")
        XCTAssertTrue(any("day-view").exists)
        snap("5-portrait-history")

        // Discover: scrolled down with a game chosen, then something typed.
        tap(tab("Discover"), "Discover tab, upright")
        for _ in 0..<2 { scroll(atX: 0.2); settle() }
        let rows = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'catalog-' AND identifier != 'catalog-pane' AND identifier != 'catalog-play' AND identifier != 'catalog-shelf'"))
        let middle = (0..<rows.count).map { rows.element(boundBy: $0) }.first { $0.isHittable && $0.frame.minY > 500 }
        let chosen = try XCTUnwrap(middle, "a row in the middle of the list").identifier
        tap(any(chosen), "\(chosen), scrolled down")
        snap("6-portrait-discover")
        turn(.landscapeLeft)
        XCTAssertTrue(any(chosen).exists && any(chosen).isHittable, "\(chosen) is still in view: the list kept its place")
        XCTAssertTrue(any(chosen).isSelected)
        snap("7-landscape-discover")
        // Back at the top, where the search box is (it can hide while the list is scrolled).
        tap(tab("Discover"), "Discover tab again (to the top)")
        let search = app.searchFields.firstMatch
        tap(search, "the search field")
        search.typeText("nerd")
        XCTAssertTrue(any("catalog-nerdle").waitForExistence(timeout: 3))
        turn(.portrait)
        XCTAssertEqual(app.searchFields.firstMatch.value as? String, "nerd", "what's typed is kept through the turn")
        XCTAssertTrue(any("catalog-nerdle").exists && !any("catalog-wordle").exists, "and so is what it found")
        snap("8-portrait-search")

        tap(tab("More"), "More tab, upright")
        XCTAssertTrue(any("edit-shelf").waitForExistence(timeout: 3), "the shelf is beside the settings")
        snap("9-portrait-more")
        tap(any("more-reset"), "Reset")
        snap("10-portrait-reset")
        turn(.landscapeLeft)
        snap("11-landscape-more")
        turn(.portrait)
    }

    /// Split screen at half a 13-inch iPad's width (507 points, from the debug switch -GSNarrow: the simulator can't split
    /// its screen from a test) gets the phone layout: pages push, a day is a sheet.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        turn(.portrait)
        relaunch(["-GSNarrow", "507"])
        XCTAssertFalse(any("detail-slate").exists, "half a window shows only the list")
        snap("12-half-today")
        tap(any("card-slate"), "Slate's card, in a narrow window")
        XCTAssertTrue(any("detail-slate").waitForExistence(timeout: 3))
        XCTAssertFalse(any("spine-slate").exists && any("spine-slate").isHittable, "its page covers the list, as on a phone")
        snap("13-half-game")
        back("Slate")
        tap(tab("History"), "History tab, in a narrow window")
        tap(any("day-2026-12-08"), "Dec 8 on the calendar")
        XCTAssertTrue(any("day-done").waitForExistence(timeout: 3), "a day is a sheet")
        snap("14-half-day")
        tap(any("day-done"), "Done on the day")
        XCTAssertTrue(any("month-title").isHittable)
    }

    /// A real resized window (an iPad set to windowed apps), dragged smaller by its corner: the layout follows its width, and
    /// the window's own buttons, top left, don't cover the titles of Today and History, which have no navigation bar.
    /// Then it is dragged back to the full screen, because the iPad remembers the size. From Parity's test.
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        turn(.portrait)
        relaunch(["-GSKeyProbe"])
        XCTAssertTrue(any("today-title").waitForExistence(timeout: 5))
        continueAfterFailure = true   // so the window is always put back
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
        func clear(_ title: String) {
            // The buttons end 62 points in from the window's edge.
            XCTAssertGreaterThan(any(title).frame.minX - window().minX, 62, "\(title) is clear of the window's buttons (\(any("key-catcher").value ?? "no probe"))")
        }
        defer {
            dragCorner(to: screen.width - 2, screen.height - 2)
            print("WINDOW PUT BACK: \(window())")
        }
        // iPadOS shrinks the window from both sides: this leaves about three quarters of the screen, then under half.
        dragCorner(to: screen.width * 0.88, screen.height * 0.95)
        print("RESIZED WINDOW, wide: \(window()) on a screen of \(screen)")
        try XCTSkipUnless(window().width < screen.width - 40, "this iPad doesn't resize windows (Settings, Multitasking: Full Screen Apps)")
        XCTAssertTrue(any("detail-slate").exists, "still wide enough for two panes")
        snap("16-window-wide")
        dragCorner(to: screen.width * 0.68, screen.height * 0.95)
        print("RESIZED WINDOW, narrow: \(window())")
        XCTAssertLessThan(window().width, 600)
        XCTAssertFalse(any("detail-slate").exists, "the phone layout: only the list")
        snap("17-window-today")
        clear("today-title")
        tap(tab("History"), "History tab, in a resized window")
        XCTAssertTrue(any("history-title").waitForExistence(timeout: 3))
        snap("18-window-history")
        clear("history-title")
    }

    /// A hardware keyboard: an arrow moves to the next game, Escape closes a sheet. Everything the keys mean is checked in
    /// HubNavTests, because XCUITest doesn't deliver every key to the simulator (Slate measured Return and Delete missing);
    /// what arrived is printed as KEYS HEARD.
    func testHardwareKeyboardMovesTheList() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        turn(.landscapeLeft)
        relaunch(["-GSKeyProbe"])
        let probe = any("key-catcher")
        func heard() -> String { probe.exists ? (probe.value as? String ?? "?") : "missing" }
        func until(_ what: String, _ ok: @escaping () -> Bool) {
            let got = XCTWaiter.wait(for: [expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)], timeout: 8)
            XCTAssertEqual(got, .completed, "\(what) (key catcher: \(heard()))")
        }
        XCTAssertTrue(any("detail-slate").exists, "Slate is chosen to begin with")
        app.typeKey(.downArrow, modifierFlags: [])
        until("Down shows the next game") { !self.any("detail-slate").exists }
        app.typeKey(.upArrow, modifierFlags: [])
        until("Up shows Slate again") { self.any("detail-slate").exists }
        app.typeKey(.tab, modifierFlags: [])
        sleep(1)
        app.typeKey(.return, modifierFlags: [])
        sleep(1)
        print("KEYS HEARD: \(heard())")
        snap("15-keyboard")
        XCUIDevice.shared.orientation = .portrait
    }
}
