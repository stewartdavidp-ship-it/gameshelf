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
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 5 { app.swipeUp(); n += 1 }
    }

    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["GS_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// A tab. On the iPhone Duo simulator a TabView shows as a sidebar, so tabs are found as plain buttons there.
    func tab(_ name: String) -> XCUIElement {
        let bar = app.tabBars.buttons[name].firstMatch
        return bar.exists ? bar : app.buttons[name].firstMatch
    }
    func back(_ what: String) { tap(any("BackButton").exists ? any("BackButton") : app.navigationBars.buttons.element(boundBy: 0), "back from \(what)") }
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
        tap(any("spine-slate"), "Slate's spine")
        XCTAssertTrue(any("detail-slate").waitForExistence(timeout: 3))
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
        app.swipeUp()
        tap(tab("Today"), "Today tab again (to the top)")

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
        tap(any("day-done"), "Done on the day")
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
        tap(any("catalog-done"), "Done")
        let search = app.searchFields.firstMatch
        tap(search, "the search field")
        search.typeText("nerd")
        XCTAssertTrue(any("catalog-nerdle").waitForExistence(timeout: 3), "search finds Nerdle")
        XCTAssertFalse(any("catalog-wordle").exists, "and only matches")
        tap(app.buttons["Clear text"].firstMatch, "clear the search")
        XCTAssertTrue(any("catalog-wordle").waitForExistence(timeout: 3), "every game is back")
        // iOS 26 and later label it Close; earlier, Cancel.
        let close = app.buttons["Close"].firstMatch.exists ? app.buttons["Close"].firstMatch : app.buttons["Cancel"].firstMatch
        tap(close, "close the search")

        // MORE
        tap(tab("More"), "More tab")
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
        tap(any("haptics-toggle"), "haptics off", at: CGVector(dx: 0.94, dy: 0.5))
        tap(any("haptics-toggle"), "haptics on", at: CGVector(dx: 0.94, dy: 0.5))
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
}
