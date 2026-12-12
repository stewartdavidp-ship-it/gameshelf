import XCTest

/// The native tap test (servicehouse phone-apps.md section 3): every control on every screen, tapped, must change
/// something on screen. A tap that changes nothing fails. Runs with fresh storage, no Game Center, no sound, a fixed
/// computer opponent and a fast one (debug-only launch switches the release build ignores).
final class TapTest: XCTestCase {
    var app: XCUIApplication!
    var taps = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-WordBoxingReset", "-WordBoxingNoGameCenter", "-WordBoxingSilent", "-WordBoxingFast", "-WordBoxingSeed", "42"]
        app.launch()
    }

    override func tearDown() { print("TAPTEST taps: \(taps)") }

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

    /// Saves a screenshot when WB_SNAP_DIR is set (xcodebuild: TEST_RUNNER_WB_SNAP_DIR=/some/dir).
    func snap(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["WB_SNAP_DIR"] else { return }
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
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
        return b.exists && b.label.contains("swing") && !b.label.contains("thinking") && !b.label.contains("Pass the phone")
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
