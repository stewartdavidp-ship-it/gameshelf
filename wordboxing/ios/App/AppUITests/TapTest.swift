import UIKit
import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs with fresh storage, no Game Center, no sound, a fixed
/// computer opponent and a fast one (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0

    override func setUp() {
        continueAfterFailure = false
        if isTablet { XCUIDevice.shared.orientation = .portrait }
        app = XCUIApplication()
        app.launchArguments = ["-WordBoxingReset", "-WordBoxingNoGameCenter", "-WordBoxingSilent", "-WordBoxingFast", "-WordBoxingSeed", "42"]
        app.launch()
        // A test run that was stopped partway leaves the window small, and iPadOS remembers it.
        if isTablet && window.width < XCUIApplication(bundleIdentifier: "com.apple.springboard").frame.width - 1 { fullWindow() }
    }

    override func tearDown() {
        print("TAPTEST taps: \(taps)")
        if resized { fullWindow() }   // here, not in the test: a tap that finds nothing ends the test at once
    }

    // MARK: Helpers

    func tap(_ e: XCUIElement, _ what: String, at point: CGVector? = nil, file: StaticString = #filePath, line: UInt = #line) {
        reach(e)
        if !e.waitForExistence(timeout: 3) { print("SCREEN WHEN MISSING \(what):\n\(app.debugDescription)") }
        XCTAssertTrue(e.exists, "\(what): not on screen", file: file, line: line)
        let before = screen()
        if let point { e.coordinate(withNormalizedOffset: point).tap() } else { e.tap() }
        taps += 1
        expectChange(from: before, what, "tapping it", file: file, line: line)
    }

    func hold(_ e: XCUIElement, _ what: String, seconds: TimeInterval = 1.1, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(e.waitForExistence(timeout: 5), "\(what): not on screen", file: file, line: line)
        settle(e)
        let before = screen()
        e.press(forDuration: seconds)
        taps += 1
        expectChange(from: before, what, "holding it", file: file, line: line)
    }

    func expectChange(from before: String, _ what: String, _ how: String, file: StaticString = #filePath, line: UInt = #line) {
        let exp = expectation(for: NSPredicate { _, _ in self.screen() != before }, evaluatedWith: nil)
        let r = XCTWaiter.wait(for: [exp], timeout: 8)
        if r != .completed { print("SCREEN BEFORE \(what):\n\(before)\nSCREEN AFTER \(what):\n\(screen())"); snap("FAIL-\(what)") }
        XCTAssertEqual(r, .completed, "\(what): \(how) changed nothing", file: file, line: line)
    }

    /// What is on screen, without the memory addresses the description carries.
    func screen() -> String {
        app.debugDescription.replacingOccurrences(of: "0x[0-9a-fA-F]+", with: "", options: .regularExpression)
    }

    /// Waits until the element can be pressed and has stopped moving (screens slide in; a press during the slide
    /// lands where the button was a moment ago).
    func settle(_ e: XCUIElement) {
        var last = CGRect.null
        for _ in 0..<20 {
            let f = e.frame
            if e.isHittable && f == last { return }
            last = f
            Thread.sleep(forTimeInterval: 0.15)
        }
    }

    func reach(_ e: XCUIElement) {
        var n = 0
        while !(e.waitForExistence(timeout: 1.5) && e.isHittable) && n < 4 { app.swipeUp(); n += 1 }
    }

    /// Saves a screenshot when TAP_SNAP_DIR (servicehouse's ios.py tap-test sets it) or WB_SNAP_DIR is set
    /// (xcodebuild: TEST_RUNNER_WB_SNAP_DIR=/some/dir). On an iPad the names start with "ipad-".
    func snap(_ name: String) {
        let env = ProcessInfo.processInfo.environment
        guard let dir = env["TAP_SNAP_DIR"] ?? env["WB_SNAP_DIR"] else { return }
        let file = (isTablet ? "ipad-" : "") + name
        guard let shot = UIImage(data: XCUIScreen.main.screenshot().pngRepresentation) else { return }
        try? upright(shot).pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(file).png"))
    }

    /// The screen as it looks. Sideways, XCUIScreen's screenshot keeps the screen's own upright pixels with the picture
    /// on its side, so turn the pixels the way the device is turned (as Slate's test does; it measured this). The pixel
    /// size is read from the CGImage: the UIImage's own size can already say "landscape" over upright pixels.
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

    /// An iPad run: `ios.py tap-test wordboxing --tablet` sets TAP_TABLET=1.
    var isTablet: Bool { ProcessInfo.processInfo.environment["TAP_TABLET"] == "1" || UIDevice.current.userInterfaceIdiom == .pad }

    /// Turns the iPad and waits for the screen to settle.
    func turn(_ o: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = o
        sleep(2)
    }

    func any(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    func key(_ c: Character) -> XCUIElement { app.buttons["key-\(c)"] }

    func type(_ word: String) {
        for c in word { tap(key(c), "key \(c)") }
    }

    /// Picks a word on the pick screen: the die once, then clears it and types the word.
    func pick(_ word: String, die: Bool = false) {
        XCTAssertTrue(any("pick-submit").waitForExistence(timeout: 8), "pick screen")
        if die {
            tap(any("pick-random"), "random word")
            for _ in 0..<5 { tap(app.buttons["key-delete"], "delete") }
        }
        type(word)
        tap(any("pick-submit"), "lock in \(word)")
    }

    var myTurn: Bool {
        let b = any("fight-banner")
        return b.exists && b.label.contains("swing") && !b.label.contains("thinking") && !b.label.contains("Pass the ")
    }

    /// Jabs untried letters until their word is all showing, then throws the knockout. Returns when the round ends.
    func fightRound(_ name: String, passPlay: Bool = false) {
        let order = Array("EASRIOTLNUDCYPMHGBKFWVZJXQ")
        var n = 0
        while any("fight-banner").waitForExistence(timeout: 6) && n < 80 {
            n += 1
            if passPlay, any("pass-phone").exists { tap(any("pass-phone"), "\(name) pass the phone"); reveal(name); continue }
            guard myTurn else { _ = any("next-round").waitForExistence(timeout: 0.4); if any("next-round").exists || any("finish-title").exists { return }; continue }
            let all = (0..<5).allSatisfy { any("their-\($0)").label.count == 1 }
            if all {
                hold(any("knockout"), "\(name) knockout")
                tap(any("solve-throw"), "\(name) throw it")
                return
            }
            guard let l = order.first(where: { key($0).exists && key($0).isEnabled && (key($0).value as? String ?? "") == "" }) else { XCTFail("no letter left"); return }
            tap(key(l), "\(name) jab \(l)")
        }
    }

    func reveal(_ name: String) {
        XCTAssertTrue(any("handoff-reveal").waitForExistence(timeout: 5), "\(name) hand-off")
        hold(any("handoff-reveal"), "\(name) hold to reveal", seconds: 0.9)
    }

    /// Plays a round the way a person would: rules out words from what's showing, jabs the letter that splits what's
    /// left, and throws the knockout once one word fits. (The computer picks from BotWords.)
    func smartRound(mine: String) {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        var n = 0
        while any("fight-banner").waitForExistence(timeout: 6) && n < 60 {
            n += 1
            if any("next-round").exists || any("finish-title").exists { return }
            guard myTurn else { usleep(300_000); continue }
            let shown: [Character?] = (0..<5).map { let l = any("their-\($0)").label; return l.count == 1 ? Character(l.uppercased()) : nil }
            let tried = Set(alphabet.filter { (key($0).value as? String ?? "") != "" })
            let showing = Set(shown.compactMap { $0 })
            let absent = tried.union(mine).subtracting(showing)
            let fits = BotWords.all.filter { w in
                zip(Array(w), shown).allSatisfy { c, s in s.map { $0 == c } ?? (!absent.contains(c) && !showing.contains(c)) }
            }
            if fits.count == 1, let w = fits.first {
                hold(any("knockout"), "knockout \(w)")
                for (c, s) in zip(Array(w), shown) where s == nil { key(c).tap(); usleep(200_000) }
                tap(any("solve-throw"), "throw \(w)")
                return
            }
            let open = alphabet.filter { !tried.contains($0) && !Set(mine).contains($0) && key($0).exists && key($0).isEnabled }
            let split: (Character) -> Int = { l in let k = fits.filter { $0.contains(l) }.count; return min(k, fits.count - k) }
            guard let l = fits.isEmpty ? open.first : open.max(by: { split($0) < split($1) }) else { XCTFail("no letter left"); return }
            tap(key(l), "jab \(l)")
        }
    }

    // MARK: Tests

    func testComputerMatch() {
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        snap("01-home")
        tap(any("home-computer"), "spar the computer")
        tap(any("level-champ"), "level champ")
        tap(any("level-contender"), "level contender")
        tap(any("level-rookie"), "level rookie")
        tap(any("mode-advanced"), "mode advanced")
        tap(any("mode-beginner"), "mode beginner")
        tap(any("setup-start"), "ding ding")
        snap("02-pick")
        pick("CRANE", die: true)
        XCTAssertTrue(any("fight-banner").waitForExistence(timeout: 8), "the fight starts")
        snap("03-fight")
        // The knockout opens, then cancels.
        let deadline = Date().addingTimeInterval(10)
        while !myTurn && Date() < deadline { _ = any("fight-banner").waitForExistence(timeout: 0.3) }
        hold(any("knockout"), "knockout opens")
        snap("04-knockout")
        tap(any("solve-cancel"), "knockout cancel")
        var round = 0
        while !any("finish-title").exists && round < 3 {
            round += 1
            fightRound("round \(round)")
            if any("next-round").waitForExistence(timeout: 6) {
                snap("05-round-\(round)")
                tap(any("next-round"), "next round")
                pick(["SLATE", "PLUMB", "WHISK"][round - 1])
            }
        }
        XCTAssertTrue(any("finish-title").waitForExistence(timeout: 10), "the match finishes")
        snap("06-finish")
        XCTAssertTrue(any("finish-saved").exists)
        tap(any("finish-rematch"), "rematch")
        XCTAssertTrue(any("pick-submit").waitForExistence(timeout: 5), "rematch starts at the pick")
        tap(app.buttons["BackButton"], "leave before a punch")
        XCTAssertTrue(any("home-record").waitForExistence(timeout: 5))
        XCTAssertNotEqual(any("home-record").label, "0–0", "the match counted")
    }

    func testPassAndPlay() {
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("home-passplay"), "pass and play")
        tap(any("mode-advanced"), "advanced")
        tap(any("setup-start"), "ding ding")
        // Red plans three words; a repeated letter is refused.
        XCTAssertTrue(any("plan-submit").waitForExistence(timeout: 5))
        type("CRANE"); type("CLOTH")
        XCTAssertTrue(any("plan-message").label.contains("Letters used in multiple words"), any("plan-message").label)
        snap("07-plan-repeat")
        for _ in 0..<5 { tap(app.buttons["key-delete"], "delete") }
        type("SPLIT"); type("DOUGH")
        tap(any("plan-submit"), "lock in the plan")
        reveal("blue")
        XCTAssertTrue(any("plan-submit").waitForExistence(timeout: 5))
        tap(any("plan-row-2"), "row 3")
        tap(any("plan-row-0"), "row 1")
        type("FOGGY"); type("WHIST"); type("PLUCK")
        tap(any("plan-submit"), "blue locks in")
        reveal("first swing")
        snap("08-passplay-fight")
        fightRound("pass and play", passPlay: true)
        if any("next-round").waitForExistence(timeout: 5) {
            tap(any("next-round"), "round 2 from the plans")
            reveal("round 2")
            XCTAssertTrue(any("fight-banner").waitForExistence(timeout: 5), "round 2 starts with no picking")
        }
        // Forfeit from the Leave button.
        tap(app.buttons["BackButton"], "leave")
        tap(app.buttons["Forfeit the match"], "forfeit")
        XCTAssertTrue(any("finish-title").waitForExistence(timeout: 5))
        XCTAssertEqual(any("finish-line").label, "Forfeit")
        tap(any("finish-home"), "home")
    }

    func testMenuAndOnlineEntry() {
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("menu"), "menu")
        tap(any("menu-howto"), "how to play")
        snap("09-howto")
        tap(app.buttons["BackButton"], "back from how to play")
        tap(any("menu-about"), "about")
        XCTAssertTrue(any("about-version").waitForExistence(timeout: 3))
        tap(app.buttons["BackButton"], "back from about")
        tap(any("menu-leaders"), "online leaderboard")
        tap(app.buttons["BackButton"], "back from leaderboard")
        tap(app.switches["toggle-haptics"], "haptics off", at: CGVector(dx: 0.94, dy: 0.5))
        tap(app.switches["toggle-haptics"], "haptics on", at: CGVector(dx: 0.94, dy: 0.5))
        tap(app.switches["toggle-sound"], "sound off", at: CGVector(dx: 0.94, dy: 0.5))
        tap(app.switches["toggle-sound"], "sound on", at: CGVector(dx: 0.94, dy: 0.5))
        XCTAssertTrue(any("menu-no-profile").exists, "no online profile on a fresh phone")
        // Game Center's own screen can't open with Game Center off in the test, so it isn't tapped.
        tap(app.buttons["BackButton"], "back from menu")
        tap(any("home-online"), "box online")
        // The game gives the ring name: there is no name field, only the button (not tapped: it would make a real guest).
        XCTAssertTrue(any("online-intro").waitForExistence(timeout: 5))
        XCTAssertFalse(any("nickname").exists, "no ring name field")
        XCTAssertEqual(app.textFields.count, 0, "nothing to type before stepping in")
        XCTAssertTrue(any("nickname-go").isEnabled, "step in without typing")
        snap("10-online")
        tap(app.buttons["BackButton"], "back from online")
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 5))
    }

    // MARK: iPad (skipped on iPhone, which stays upright)

    /// Waits until it's this side's swing (or the round or match is over).
    func waitMySwing() {
        let deadline = Date().addingTimeInterval(20)
        while !myTurn && !any("next-round").exists && !any("finish-title").exists && Date() < deadline { usleep(200_000) }
    }

    /// Turning the iPad keeps a half-typed word, a jabbed letter and a half-filled knockout; the match plays on sideways
    /// to its end, and the finish shows both ways round. Against the computer only.
    func testTabletTurnsMidMatch() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone stays upright")
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        sleep(1)
        snap("t01-home")
        tap(any("home-computer"), "spar the computer")
        snap("t02-setup")
        tap(any("setup-start"), "ding ding")
        XCTAssertTrue(any("pick-submit").waitForExistence(timeout: 8), "pick screen")
        type("CRA")
        snap("t03-pick")
        turn(.landscapeLeft)
        snap("t04-pick-side")
        XCTAssertEqual((0..<3).map { any("pick-\($0)").label }.joined(), "CRA", "the typed letters are kept through the turn")
        type("NE")
        tap(any("pick-submit"), "lock in CRANE, sideways")
        XCTAssertTrue(any("fight-banner").waitForExistence(timeout: 8), "the fight starts")
        waitMySwing()
        tap(key("S"), "jab S, sideways")
        waitMySwing()
        snap("t05-fight-side")
        // The knockout opens sideways; one letter goes in a blank, and the turn upright keeps both.
        hold(any("knockout"), "knockout opens, sideways")
        let blank = try XCTUnwrap((0..<5).first { any("their-\($0)").label == "blank" }, "a blank to fill")
        tap(key("P"), "P in the first blank")
        snap("t06-knockout-side")
        turn(.portrait)
        XCTAssertTrue(any("solve-throw").exists, "the knockout stays open through the turn")
        XCTAssertEqual(any("their-\(blank)").label, "P", "the letter in the blank is kept through the turn")
        snap("t07-knockout")
        tap(any("solve-cancel"), "knockout cancel, upright")
        XCTAssertNotEqual(key("S").value as? String ?? "missed", "", "the jab is kept through the turn") // while the knockout is open every key is usable again
        snap("t08-fight")
        // Leave asks first; keep boxing. On an iPad the question is a small card: tapping outside it keeps boxing.
        tap(app.buttons["BackButton"], "leave")
        XCTAssertTrue(app.buttons["Forfeit the match"].waitForExistence(timeout: 4), "it asks before leaving")
        snap("t09-leave")
        if app.buttons["Keep boxing"].exists { app.buttons["Keep boxing"].tap() }
        else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.93)).tap() }
        sleep(1)
        XCTAssertFalse(app.buttons["Forfeit the match"].exists, "keep boxing closes the question")
        turn(.landscapeRight)
        var round = 0
        while !any("finish-title").exists && round < 3 {
            round += 1
            fightRound("sideways round \(round)")
            if any("next-round").waitForExistence(timeout: 6) {
                snap("t10-round-side")
                tap(any("next-round"), "next round, sideways")
                pick(["SLATE", "PLUMB", "WHISK"][round - 1])
            }
        }
        XCTAssertTrue(any("finish-title").waitForExistence(timeout: 10), "the match finishes sideways")
        sleep(3)
        snap("t11-finish-side")
        let title = any("finish-title").label
        tap(any("finish-share"), "share, sideways")
        sleep(1)
        snap("t12-share-side")
        app.terminate()
        app.launchArguments.removeAll { $0 == "-WordBoxingReset" }
        app.launch()
        XCTAssertTrue(any("home-record").waitForExistence(timeout: 10))
        XCTAssertNotEqual(any("home-record").label, "0–0", "the \(title) counted")
        snap("t13-home-side")
    }

    /// The other screens, both ways round: the three-word plan (kept through a turn), the pass-the-iPad screen, the menu,
    /// how to play and the online lobby's door. "Step into the ring" is never tapped, so nothing goes online.
    func testTabletOtherScreens() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("home-passplay"), "pass and play")
        tap(any("mode-advanced"), "advanced")
        snap("t20-setup-passplay")
        tap(any("setup-start"), "ding ding")
        XCTAssertTrue(any("plan-submit").waitForExistence(timeout: 5))
        type("CRANE"); type("SPLI")
        snap("t21-plan")
        turn(.landscapeLeft)
        XCTAssertEqual((0..<4).map { any("plan1-\($0)").label }.joined(), "SPLI", "the plan is kept through the turn")
        snap("t22-plan-side")
        type("T"); type("DOUGH")
        tap(any("plan-submit"), "lock in the plan, sideways")
        XCTAssertTrue(any("handoff-reveal").waitForExistence(timeout: 5))
        snap("t23-handoff-side")
        turn(.portrait)
        snap("t24-handoff")
        tap(app.buttons["BackButton"], "leave")
        if app.buttons["Forfeit the match"].waitForExistence(timeout: 2) { app.buttons["Forfeit the match"].tap() }
        if any("finish-home").waitForExistence(timeout: 3) { any("finish-home").tap() }
        XCTAssertTrue(any("menu").waitForExistence(timeout: 5))
        for (o, side) in [(UIDeviceOrientation.portrait, ""), (.landscapeLeft, "-side")] {
            turn(o)
            tap(any("menu"), "menu\(side)")
            snap("t25-menu\(side)")
            tap(any("menu-howto"), "how to play\(side)")
            snap("t26-howto\(side)")
            tap(app.buttons["BackButton"], "back from how to play\(side)")
            tap(any("menu-about"), "about\(side)")
            snap("t27-about\(side)")
            tap(app.buttons["BackButton"], "back from about\(side)")
            tap(app.buttons["BackButton"], "back from menu\(side)")
            tap(any("home-online"), "box online\(side)")
            XCTAssertTrue(any("nickname-go").waitForExistence(timeout: 5))
            snap("t28-online\(side)")
            tap(app.buttons["BackButton"], "back from online\(side)")
        }
    }

    /// Split screen at half a 13-inch iPad's width (507 points, from the debug switch -WordBoxingNarrow: the simulator
    /// can't split its screen from a test) gets the phone layout, and plays.
    func testTabletNarrowWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        app.terminate()
        app.launchArguments += ["-WordBoxingNarrow", "507"]
        app.launch()
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        snap("t30-narrow-home")
        tap(any("home-computer"), "spar the computer, in a narrow window")
        tap(any("setup-start"), "ding ding")
        XCTAssertTrue(any("pick-submit").waitForExistence(timeout: 8))
        XCTAssertEqual(key("Q").frame.width, 36, accuracy: 1, "the phone's keys")
        pick("CRANE")
        XCTAssertTrue(any("fight-banner").waitForExistence(timeout: 8), "the fight starts")
        waitMySwing()
        XCTAssertEqual(any("their-0").frame.width, 60, accuracy: 1, "the phone's tiles")
        snap("t31-narrow-fight")
        tap(key("S"), "jab S, in a narrow window")
    }

    /// In a resized window nothing is under the window's own buttons: Back and Leave move over, on every screen that has them
    /// and every layout. "Step into the ring" is never tapped, so nothing goes online.
    func testTabletResizedWindow() throws {
        try XCTSkipUnless(isTablet, "iPad only")
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("menu"), "menu")
        let back = app.buttons["BackButton"].firstMatch
        let before = back.frame
        continueAfterFailure = true   // every size gets its picture and its checks
        func leaves(_ screen: String) {
            clearOfButtons(back, "Back on \(screen)")
            tap(back, "back from \(screen)")
        }
        // Two panes, one wide column and the phone layout: the header sits in a different place in each.
        let sizes: [(name: String, width: CGFloat, height: CGFloat)] = [("side-by-side", 800, 640), ("wide", 780, 1290), ("narrow", 400, 1290)]
        for size in sizes {
            try resizeWindow(width: size.width, height: size.height)
            snap("t50-window-\(size.name)-menu")
            tap(any("menu-howto"), "how to play, \(size.name)")
            leaves("how to play, \(size.name)")
            leaves("the menu, \(size.name)")
            snap("t51-window-\(size.name)-home")
            clearOfButtons(any("menu"), "the menu button, \(size.name)")
            tap(any("home-online"), "box online, \(size.name)")
            leaves("box online, \(size.name)")
            tap(any("home-computer"), "spar the computer, \(size.name)")
            leaves("the rules, \(size.name)")
            tap(any("home-computer"), "spar the computer again, \(size.name)")
            tap(any("setup-start"), "ding ding, \(size.name)")
            pick("CRANE")
            waitMySwing()
            snap("t52-window-\(size.name)-fight")
            clearOfButtons(any("red-wins-0"), "the red corner's name, \(size.name)")
            clearOfButtons(back, "Leave, \(size.name)")
            tap(back, "leave, \(size.name)")
            if app.buttons["Forfeit the match"].waitForExistence(timeout: 2) {
                snap("t53-window-\(size.name)-leave")
                tap(app.buttons["Forfeit the match"], "forfeit, \(size.name)")
                XCTAssertTrue(any("finish-title").waitForExistence(timeout: 5))
                clearOfButtons(any("finish-title"), "the finish, \(size.name)")
                tap(any("finish-home"), "home, \(size.name)")
            }
            tap(any("menu"), "menu again, \(size.name)")
        }
        tap(back, "back from the menu")
        fullWindow()
        tap(any("menu"), "menu, full screen again")
        XCTAssertEqual(back.frame, before, "in a full-screen window Back is where it was")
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

    /// A hardware keyboard: letter keys reach the pick screen and then the fight.
    ///
    /// Only letters, and only on the iPad, because that is all XCUITest delivers (Slate's test measured it: Delete and
    /// Return never arrive on the iPad simulator, and nothing does on the iPhone's). Those two are checked in KeyboardTests;
    /// the Android tap test sends all of them.
    func testHardwareKeyboardTypes() throws {
        try XCTSkipUnless(isTablet, "iPad only: the iPhone simulator doesn't deliver typeKey to the app")
        app.terminate()
        app.launchArguments += ["-WordBoxingKeyProbe"]
        app.launch()
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("home-computer"), "spar the computer")
        tap(any("setup-start"), "ding ding")
        XCTAssertTrue(any("pick-submit").waitForExistence(timeout: 8))
        sleep(1)
        let probe = any("key-catcher")
        func until(_ what: String, _ ok: @escaping () -> Bool) {
            let exp = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
            let got = XCTWaiter.wait(for: [exp], timeout: 8)
            XCTAssertEqual(got, .completed, "\(what) (key catcher: \(probe.exists ? (probe.value as? String ?? "?") : "missing"))")
        }
        for (i, c) in "crane".enumerated() {
            app.typeKey(String(c), modifierFlags: [])
            until("typing \(c) puts it in tile \(i + 1)") { self.any("pick-\(i)").label == String(c).uppercased() }
        }
        snap("t40-keyboard-pick")
        tap(any("pick-submit"), "lock in CRANE")
        XCTAssertTrue(any("fight-banner").waitForExistence(timeout: 8), "the fight starts")
        waitMySwing()
        XCTAssertEqual(key("S").value as? String ?? "", "", "S not tried yet")
        app.typeKey("s", modifierFlags: [])
        until("typing s jabs S") { (self.key("S").value as? String ?? "") != "" }
        snap("t41-keyboard-fight")
    }

    /// App Store screenshots (1320x2868, dark), only when WB_APPSTORE_SHOTS is set. Run on an iPhone 17 Pro Max
    /// simulator with WB_SNAP_DIR set. Real play against the computer and on one phone; nothing online.
    func testAppStoreShots() throws {
        guard ProcessInfo.processInfo.environment["WB_APPSTORE_SHOTS"] != nil else { throw XCTSkip("App Store shots not asked for") }
        app.terminate()
        app.launchArguments = ["-WordBoxingReset", "-WordBoxingNoGameCenter", "-WordBoxingSilent", "-WordBoxingSeed", "42", "-WordBoxingStoreShots"]
        app.launch()
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("home-computer"), "spar the computer")
        any("level-rookie").tap()
        tap(any("setup-start"), "ding ding")
        pick("CRANE")
        func waitMyTurnOrEnd() {
            let deadline = Date().addingTimeInterval(20)
            while !myTurn && !any("next-round").exists && !any("finish-title").exists && Date() < deadline { usleep(200_000) }
        }
        func jab(_ letters: String) {
            for l in letters {
                waitMyTurnOrEnd()
                guard myTurn, key(l).exists, key(l).isEnabled, (key(l).value as? String ?? "") == "" else { continue }
                tap(key(l), "jab \(l)")
            }
            waitMyTurnOrEnd()
        }
        // 1. A fight under way: a few jabs each, hits and misses on both sides.
        jab("EARO")
        sleep(1); snap("appstore-1-fight")
        // 2. The knockout: hold, then fill the blanks with a word that fits what's showing (a guess; it isn't thrown).
        if myTurn {
            let shown = (0..<5).map { any("their-\($0)").label }
            let tried = Set("ABCDEFGHIJKLMNOPQRSTUVWXYZ".filter { (key($0).value as? String ?? "") != "" })
            hold(any("knockout"), "knockout")
            let guesses = ["GREAT", "BREAD", "DREAD", "TREAT", "CHEAP", "STEAM", "PLEAD", "BLEAK", "CLEAN", "SPEAK", "STEAL", "FLOAT", "TOAST", "BOAST", "COAST", "ROAST",
                           "BEACH", "TEACH", "PEACH", "REACH", "LEARN", "HEART", "YEARS", "OCEAN", "SUGAR", "LASER", "WATER", "LATER", "PAPER", "TIGER", "SPORT", "STORM"]
            let fit = guesses.first { g in zip(Array(g), shown).allSatisfy { c, l in l.count == 1 ? String(c) == l.uppercased() : !tried.contains(c) } }
            if let fit { for (c, l) in zip(Array(fit), shown) where l.count != 1 { key(c).tap(); usleep(250_000) } }
            sleep(1); snap("appstore-2-knockout")
            tap(any("solve-cancel"), "cancel")
        }
        // Box it out, playing sensibly; a rematch until there's a win, so the finish and the record are real.
        let words = ["SLATE", "PLUMB", "WHISK", "FROST", "CHAIR", "BLIMP"]
        var mine = "CRANE", picks = 0
        func next() -> String { defer { picks += 1 }; return words[picks % words.count] }
        for _ in 0..<5 {
            var round = 0
            while !any("finish-title").exists && round < 3 {
                round += 1
                smartRound(mine: mine)
                if any("next-round").waitForExistence(timeout: 8) {
                    tap(any("next-round"), "next round")
                    mine = next(); pick(mine)
                }
            }
            XCTAssertTrue(any("finish-title").waitForExistence(timeout: 15), "the match finishes")
            if any("finish-title").label.contains("K.O") { break }
            tap(any("finish-rematch"), "rematch")
            mine = next(); pick(mine)
        }
        XCTAssertTrue(any("finish-title").label.contains("K.O"), "a win to show")
        // 3. The finish.
        sleep(2); snap("appstore-3-finish")
        tap(any("finish-home"), "home")
        // 4. Pass & Play, Advanced: red plans three words for the three rounds.
        tap(any("home-passplay"), "pass and play")
        tap(any("mode-advanced"), "advanced")
        tap(any("setup-start"), "ding ding")
        XCTAssertTrue(any("plan-submit").waitForExistence(timeout: 5))
        type("CRANE"); type("SPLIT"); type("DOUGH")
        sleep(1); snap("appstore-4-plan")
        tap(app.buttons["BackButton"], "leave")
        if app.buttons["Forfeit the match"].waitForExistence(timeout: 2) { app.buttons["Forfeit the match"].tap() }
        if any("finish-home").waitForExistence(timeout: 3) { any("finish-home").tap() }
        // 5. How to play.
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 5))
        tap(any("menu"), "menu")
        tap(any("menu-howto"), "how to play")
        sleep(1); snap("appstore-5-howto")
    }

    /// The one-time Game Center name card (shown with a made-up name; real sign-in is off in tests).
    func testNameCardKeepIt() {
        app.terminate()
        app.launchArguments += ["-WordBoxingNameCard", "MadeUpOtter42"]
        app.launch()
        let text = any("name-card-text")
        XCTAssertTrue(text.waitForExistence(timeout: 5), "the name card shows")
        XCTAssertTrue(text.label.contains("MadeUpOtter42"), "it names the player")
        XCTAssertTrue(any("name-change").exists, "Change name is offered")
        snap("11-name-card")
        tap(any("name-keep"), "Keep it")
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: text)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 8), .completed, "Keep it closes the card")
    }

    /// gameshelf-wordboxing://today, as the Game Shelf hub sends it, brings the app to its home screen.
    func testGameShelfLinkOpensTheApp() {
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 10))
        tap(any("menu"), "menu")
        XCTAssertTrue(any("menu-howto").waitForExistence(timeout: 5))
        app.open(URL(string: "gameshelf-wordboxing://today")!)
        XCTAssertTrue(any("home-title").waitForExistence(timeout: 8), "the link opens the home screen")
    }
}
