import XCTest
@testable import WordBoxing

/// Two guests box a whole match through the real `word-boxing` database, the way two phones would: one hosts, one joins
/// by code, both pick words, they fight to two round wins, then a rematch in Advanced (three planned words, rounds 2 and 3
/// filled in from the plan). It cleans up after itself: the game, both guests' rating records and the guest sign-ins.
///
/// It touches the live database, so it runs only when asked: TEST_RUNNER_WB_ONLINE=1 xcodebuild test …
@MainActor
final class OnlineMatchTests: XCTestCase {
    private var accounts: [OnlineAccount] = []
    private var matches: [OnlineMatch] = []

    override func setUp() async throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WB_ONLINE"] == "1", "online test runs only with TEST_RUNNER_WB_ONLINE=1")
    }

    override func tearDown() async throws {
        for m in matches { await m.leave() }
        // Check the cleanup from the last guest still signed in: the games are gone, and so are the other guests' rows.
        let checker = accounts.last { $0.signedIn }
        for m in matches {
            let left = try? await checker?.fb.get("games/\(m.code)")
            XCTAssertEqual(left, .null, "game \(m.code) removed")
        }
        for a in accounts where a.signedIn && a !== checker {
            let uid = a.uid!
            let gone = await a.deleteEverything()
            XCTAssertTrue(gone, "guest deleted")
            let row = try? await checker?.fb.get("leaderboard/\(uid)")
            XCTAssertEqual(row, .null, "leaderboard row removed")
        }
        if let checker { let gone = await checker.deleteEverything(); XCTAssertTrue(gone, "last guest deleted") }
    }

    /// Plays the website: WB_WEB=join means the website hosts and this joins the code in WB_CODE; WB_WEB=host means this
    /// hosts and prints WBCODE=<code> for the website to join. Either way this side jabs once, then knocks out every round
    /// it gets the chance, so it wins 2-0 unless the website player is quicker.
    func testBoxTheWebsite() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let way = env["WB_WEB"] else { throw XCTSkip("set TEST_RUNNER_WB_WEB=join|host") }
        let a = try await account("web")
        let m: OnlineMatch
        if way == "join" {
            m = try await OnlineMatch.join(code: try XCTUnwrap(env["WB_CODE"]), fromLobby: false, account: a)
        } else {
            m = try await OnlineMatch.host(public: false, account: a)
            say("WBCODE=\(m.code)")
            try await wait("the website joins", timeout: 300) { m.screen == .chooseMode }
            await m.chooseMode(.beginner)
        }
        matches.append(m)
        say("WBSTEP joined as \(m.me.rawValue) against \(m.theirs?.displayName ?? "?")")
        var jabbed = 0
        let words = ["CRANE", "PLUMB", "SLATE"]
        while true {
            try await wait("something to do", timeout: 300) {
                m.screen == .pickWord || (m.screen == .fight && m.isMyTurn) || m.screen == .matchOver || m.screen == .opponentLeft
            }
            switch m.screen {
            case .pickWord:
                let r = m.node?.round ?? 1
                let ok = await m.submit(word: words[(r - 1) % 3])
                XCTAssertTrue(ok)
                say("WBSTEP round \(r): picked \(words[(r - 1) % 3])")
                jabbed = 0
            case .fight:
                if jabbed == 0 {
                    let l = Rules.alphabet.first { !Set(m.mine!.word).contains($0) && !m.myGuessed.contains($0) }!
                    let hit = await m.guess(l)
                    jabbed += 1
                    say("WBSTEP jabbed \(l): \(hit ?? [])")
                } else {
                    let w = m.theirs!.word
                    let right = await m.solve(w)
                    say("WBSTEP knocked out with \(w): \(right ?? false)")
                    try await wait("round ends", timeout: 30) { m.screen != .fight }
                }
            case .matchOver:
                say("WBSTEP match over: won \(m.outcome?.iWon ?? false) \(m.outcome?.how ?? "")")
                try await wait("rating", timeout: 20) { m.outcome?.rating != nil }
                say("WBSTEP rating \(m.outcome!.rating!.before) -> \(m.outcome!.rating!.after)")
                // Leave the game in place a little so the website shows its result screen.
                try await Task.sleep(nanoseconds: UInt64((Double(env["WB_LINGER"] ?? "20") ?? 20) * 1_000_000_000))
                return
            default:
                XCTFail("opponent left"); return
            }
        }
    }

    private func wait(_ what: String, timeout: Double = 30, _ ok: () -> Bool) async throws {
        let end = Date().addingTimeInterval(timeout)
        while !ok() {
            if Date() > end { XCTFail("timed out waiting for: \(what)"); throw TimedOut(what: what) }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
    }

    struct TimedOut: Error { let what: String }

    /// Progress lines for whoever drives the website side; written unbuffered so they show at once.
    private func say(_ line: String) { FileHandle.standardError.write(Data((line + "\n").utf8)) }

    private func account(_ slot: String) async throws -> OnlineAccount {
        let fb = Firebase(slot: "test-\(slot)")
        fb.forget()
        let a = OnlineAccount(fb: fb, deviceId: "ios_test_\(slot)_\(Int.random(in: 1000...9999))")
        accounts.append(a)
        let ok = await a.signIn()
        XCTAssertTrue(ok, "\(slot) signed in: \(a.problem ?? "")")
        XCTAssertTrue(RingNames.isRingName(a.ringName), "the game gave \(slot) a ring name")
        XCTAssertEqual(a.profile.displayName, a.ringName)
        XCTAssertEqual(a.profile.rating, Elo.starting)
        return a
    }

    /// Plays one round: both pick (Beginner), then the side whose turn it is jabs once, the other knocks out.
    private func fightRound(_ red: OnlineMatch, _ blue: OnlineMatch, winner: Corner) async throws {
        try await wait("both in the fight") { red.screen == .fight && blue.screen == .fight }
        let first = red.isMyTurn ? red : blue
        let second = first === red ? blue : red
        // The first swing jabs a letter; then it's the other's swing.
        let letter = Rules.alphabet.first { !Set(first.mine!.word).contains($0) && !first.myGuessed.contains($0) }!
        let jab = await first.guess(letter)
        XCTAssertNotNil(jab)
        try await wait("turn passes") { second.isMyTurn }
        XCTAssertTrue(first.myRevealed.count == 5)
        let thrower = second
        let theirWord = thrower.theirs!.word
        let right = await thrower.solve(thrower.me == winner ? theirWord : (theirWord == "CRANE" ? "SLATE" : "CRANE"))
        XCTAssertEqual(right, thrower.me == winner)
    }

    func testTwoGuestsFinishAMatchAndARematch() async throws {
        let a = try await account("a")
        let b = try await account("b")

        // Red hosts; Blue joins by code.
        let red = try await OnlineMatch.host(public: false, account: a)
        matches.append(red)
        try await wait("red sees its game") { red.screen == .waitingForOpponent }
        let blue = try await OnlineMatch.join(code: red.code, fromLobby: false, account: b)
        matches.append(blue)
        try await wait("red sees the challenger") { red.screen == .chooseMode }
        XCTAssertEqual(red.theirs?.displayName, b.ringName)
        try await wait("blue waits for the rules") { blue.screen == .waitingForMode }

        // Match 1, Beginner: Red wins 2-1.
        await red.chooseMode(.beginner)
        var round = 0
        for winner: Corner in [.red, .blue, .red] {
            round += 1
            try await wait("round \(round): both pick") { red.screen == .pickWord && blue.screen == .pickWord }
            let sentRed = await red.submit(word: ["CRANE", "PLUMB", "SLATE"][round - 1])
            XCTAssertTrue(sentRed)
            let sentBlue = await blue.submit(word: ["FOGGY", "WHISK", "BOXER"][round - 1])
            XCTAssertTrue(sentBlue)
            try await fightRound(red, blue, winner: winner)
            if round < 3 {
                try await wait("round \(round) over") { red.screen == .roundOver && blue.screen == .roundOver }
                XCTAssertEqual(red.lastRound?.iWon, winner == .red)
                XCTAssertEqual(blue.lastRound?.iWon, winner == .blue)
            }
        }
        try await wait("match over") { red.screen == .matchOver && blue.screen == .matchOver }
        XCTAssertEqual(red.outcome?.iWon, true)
        XCTAssertEqual(blue.outcome?.iWon, false)
        XCTAssertEqual(red.node?.red.wins, 2)
        XCTAssertEqual(red.node?.blue.wins, 1)

        // Both ratings moved, and were saved where the website keeps them.
        try await wait("ratings in") { red.outcome?.rating != nil && blue.outcome?.rating != nil }
        XCTAssertEqual(red.outcome?.rating?.after, Elo.newRating(1200, 1200, won: true, gamesPlayed: 0))
        XCTAssertEqual(blue.outcome?.rating?.after, Elo.newRating(1200, 1200, won: false, gamesPlayed: 0))
        let saved = try await a.fb.get("users/\(a.uid!)")
        XCTAssertEqual(saved["rating"].int, 1224)
        XCTAssertEqual(saved["matchHistory"].list.first?["opponentName"].string, b.ringName)
        XCTAssertEqual(saved["displayName"].string, a.ringName)
        let board = try await b.fb.get("leaderboard/\(b.uid!)")
        XCTAssertEqual(board["rating"].int, 1176)
        XCTAssertEqual(board["displayName"].string, b.ringName)

        // Rematch: both ask; Red resets the game and picks Advanced.
        await blue.askRematch()
        try await wait("red sees the rematch ask") { red.theyWantRematch }
        await red.askRematch()
        try await wait("rematch starts") { red.screen == .chooseMode && blue.screen == .waitingForMode }
        XCTAssertNil(red.outcome)
        await red.chooseMode(.advanced)
        try await wait("both plan") { red.screen == .planWords && blue.screen == .planWords }
        let sentRed = await red.submit(plan: ["CRANE", "SPLIT", "DOUGH"])
            XCTAssertTrue(sentRed)
        let sentBlue = await blue.submit(plan: ["FOGGY", "WHIST", "PLUCK"])
            XCTAssertTrue(sentBlue)
        // Blue takes it 2-0; round 2's words come from the plans with no picking.
        try await fightRound(red, blue, winner: .blue)
        try await wait("advanced round 2 starts by itself", timeout: 40) { red.screen == .fight && blue.screen == .fight && red.node?.round == 2 }
        XCTAssertEqual(red.mine?.word, "SPLIT")
        XCTAssertEqual(blue.mine?.word, "WHIST")
        try await fightRound(red, blue, winner: .blue)
        try await wait("rematch over") { red.screen == .matchOver && blue.screen == .matchOver }
        XCTAssertEqual(blue.outcome?.iWon, true)
        XCTAssertEqual(red.outcome?.iWon, false)
        XCTAssertEqual(red.node?.blue.wins, 2)
    }
}
