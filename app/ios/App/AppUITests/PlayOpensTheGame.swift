import XCTest

/// Play on Today opens Slate's own app when it's installed, and its App Store page when it isn't. Skipped unless
/// TEST_RUNNER_PLAY_EXPECT is set, because it needs Slate's app installed (or removed) on the simulator first and it leaves
/// Game Shelf: "app" expects com.runmast.slate in front, "store" expects the App Store page (Safari on a simulator,
/// which has no App Store app).
final class PlayOpensTheGame: XCTestCase {
    func testPlayOpensSlate() throws {
        guard let expect = ProcessInfo.processInfo.environment["PLAY_EXPECT"] else {
            throw XCTSkip("Set TEST_RUNNER_PLAY_EXPECT=app or store, with Slate's app installed or not")
        }
        let hub = XCUIApplication()
        hub.launchArguments = ["-GSReset", "-GSNoGameCenter", "-GSOffline"]
        hub.launch()
        let play = hub.buttons["play-slate"]
        XCTAssertTrue(play.waitForExistence(timeout: 10), "Slate's Play button isn't on Today")
        play.tap()
        let target = expect == "app" ? XCUIApplication(bundleIdentifier: "com.runmast.slate")
                                     : XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        let opened = target.wait(for: .runningForeground, timeout: 15)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.lifetime = .keepAlways
        add(shot)
        if let dir = ProcessInfo.processInfo.environment["TAP_SNAP_DIR"] {
            try? XCUIScreen.main.screenshot().pngRepresentation
                .write(to: URL(fileURLWithPath: dir).appendingPathComponent("play-\(expect).png"))
        }
        XCTAssertTrue(opened, expect == "app" ? "Slate's app didn't open" : "Slate's App Store page didn't open")
        if expect == "store" {
            let url = target.textFields.firstMatch.value as? String ?? target.buttons["URL"].value as? String ?? ""
            print("PLAY OPENED: \(url)")
        }
        hub.terminate()
    }
}
