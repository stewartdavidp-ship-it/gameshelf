import XCTest
@testable import WordBoxing

final class GameTests: XCTestCase {
    func testWhoseCorner() {
        XCTAssertEqual(cornerTitle("You"), "YOUR CORNER")
        XCTAssertEqual(cornerTitle("Maya"), "MAYA'S CORNER")
    }

    func testAFullMatchToTwoWins() {
        var d = Duel(mode: .beginner, red: "R", blue: "B")
        XCTAssertFalse(d.pick(.red, "QQQQQ"), "not a word")
        XCTAssertTrue(d.pick(.red, "CRANE"))
        XCTAssertEqual(d.phase, .picking)
        XCTAssertTrue(d.pick(.blue, "FOGGY"))
        XCTAssertEqual(d.phase, .fight)
        XCTAssertEqual(d.turn, Rules.firstTurn(red: "CRANE", blue: "FOGGY"))
        let first = d.turn
        XCTAssertNil(d.guess(first.other, "E"), "not their turn")
        XCTAssertEqual(d.solve(first, d[first.other].word), true)
        XCTAssertEqual(d.phase, .roundOver(winner: first, how: .solved))
        d.nextRound()
        XCTAssertEqual(d.phase, .picking)
        XCTAssertEqual(d.round, 2)
        XCTAssertTrue(d.red.word.isEmpty && d.blue.word.isEmpty)
        d.pick(.red, "SLATE"); d.pick(.blue, "BOXER")
        let t = d.turn
        XCTAssertEqual(d.solve(t, "WRONG"), false)
        XCTAssertEqual(d[t.other].wins, 1)
        d.nextRound()
        d.pick(.red, "PLUMB"); d.pick(.blue, "WHISK")
        let u = d.turn
        d.solve(u, d[u.other].word)
        XCTAssertTrue(d.over)
        XCTAssertEqual(d[u].wins, 2)
    }

    func testRepeatGuessIsRefused() {
        var d = Duel(mode: .beginner, red: "R", blue: "B")
        d.pick(.red, "CRANE"); d.pick(.blue, "FOGGY")
        let a = d.turn
        XCTAssertEqual(d.guess(a, "Z"), [])
        d.guess(a.other, "Q")
        XCTAssertNil(d.guess(a, "Z"))
    }

    func testAdvancedUsesThePlan() {
        var d = Duel(mode: .advanced, red: "R", blue: "B")
        XCTAssertFalse(d.plan(.red, ["CRANE", "CLOTH", "DOUGH"]), "C in two words")
        XCTAssertTrue(d.plan(.red, ["CRANE", "SPLIT", "DOUGH"]))
        XCTAssertTrue(d.plan(.blue, ["FOGGY", "WHIST", "PLUCK"]))
        guard d.phase == .fight else { return XCTFail("fight should start") }
        d.solve(d.turn, d[d.turn.other].word)
        d.nextRound()
        XCTAssertEqual(d.phase, .fight, "round 2 starts by itself from the plans")
        XCTAssertEqual(d.red.word, "SPLIT")
    }

    func testForfeit() {
        var d = Duel(mode: .beginner, red: "R", blue: "B")
        d.pick(.red, "CRANE"); d.pick(.blue, "FOGGY")
        d.forfeit(.red)
        XCTAssertEqual(d.phase, .matchOver(winner: .blue, how: .forfeit))
        XCTAssertEqual(d.blue.wins, 2)
    }

    func testBotOnlyGuessesWhatItCanSee() {
        var rng = SeededRNG(seed: 7)
        for level in Bot.Level.allCases {
            let bot = Bot(level: level)
            for _ in 0..<30 {
                var d = Duel(mode: .beginner, red: "You", blue: "Bot")
                d.pick(.red, Words.everyday.randomElement(using: &rng)!)
                d.pick(.blue, bot.pickWord(using: &rng))
                var moves = 0
                while d.phase == .fight && moves < 60 {
                    moves += 1
                    if d.turn == .red {
                        // A dumb opponent: guesses letters in order.
                        let l = Rules.alphabet.first { !d.red.guessed.contains($0) }!
                        d.guess(.red, l)
                    } else {
                        let m = bot.move(view: d.view(of: .blue), guessed: d.blue.guessed, mine: d.blue.word, danger: d.damage(to: .blue), using: &rng)
                        switch m {
                        case .guess(let l):
                            XCTAssertNotNil(d.guess(.blue, l), "\(level) guessed \(l) twice or out of turn")
                        case .solve(let w):
                            XCTAssertTrue(Words.isWord(w) || !d.view(of: .blue).contains(nil), "\(level) solved with a non-word \(w)")
                            d.solve(.blue, w)
                        }
                    }
                }
                XCTAssertNotEqual(d.phase, .fight, "\(level) match ended")
            }
        }
    }

    func testBotCandidatesAlwaysIncludeTheAnswer() {
        var rng = SeededRNG(seed: 99)
        for _ in 0..<200 {
            let mine = Words.everyday.randomElement(using: &rng)!
            let theirs = Words.list.randomElement(using: &rng)!
            var seen = Rules.freeReveals(mine: mine, theirs: theirs)
            var guessed: [Character] = []
            for l in Rules.alphabet.shuffled(using: &rng).prefix(8) where !Set(mine).contains(l) {
                guessed.append(l)
                _ = Rules.reveal(l, in: theirs, revealed: &seen)
            }
            let view = (0..<5).map { seen[$0] ? Array(theirs)[$0] : nil } as [Character?]
            XCTAssertTrue(Bot.candidates(view: view, guessed: guessed, mine: mine).contains(theirs), "\(theirs) vs \(mine)")
        }
    }

    func testPlanBotMakesValidPlans() {
        var rng = SeededRNG(seed: 3)
        for _ in 0..<40 { XCTAssertTrue(Rules.checkPlan(Bot(level: .champ).pickPlan(using: &rng)).ok) }
    }

    func testJSONTreeAppliesStreamEvents() throws {
        var t = JSONValue.null
        t.put("/", ["status": "waiting", "red": ["word": "", "wins": 0], "blue": ["deviceId": ""]])
        t.patch("/", ["status": "setup", "blue/deviceId": "x"])
        XCTAssertEqual(t["status"].string, "setup")
        XCTAssertEqual(t["blue"]["deviceId"].string, "x")
        t.put("/red/wins", 1)
        XCTAssertEqual(t["red"]["wins"].int, 1)
        t.patch("/", ["red/word": nil])
        XCTAssertTrue(t["red"]["word"].isNull)
        t.put("/red/revealed", [true, false, false, true, false])
        XCTAssertEqual(GameNode(t)?.red.revealed, [true, false, false, true, false])
        t.put("/", nil)
        XCTAssertNil(GameNode(t))
        let parsed = try JSONValue.parse(Data(#"{"a":{"0":true,"2":true}}"#.utf8))
        XCTAssertEqual(parsed["a"].list.map { $0.bool ?? false }, [true, false, true])
    }

    func testShelfPayloadHasTheWebsiteShape() throws {
        let r = MatchResult(kind: .computer(.champ), mode: .advanced, won: true, myWins: 2, theirWins: 1, opponent: "Champ")
        var s = Stats(); s.record(r)
        let p = ShelfStore.payload(for: r, stats: s, version: "1.0.0")
        XCTAssertEqual(p.gameId, "wordboxing")
        XCTAssertEqual(p.source, "ios-app")
        XCTAssertEqual(p.grid, "🟩🟩🟥")
        XCTAssertEqual(p.scoreLine, "Victory 2-1")
        XCTAssertEqual(p.streak, .init(current: 1, max: 1))
        XCTAssertEqual(p.meta.matchType, "local")
        XCTAssertEqual(p.meta.mode, "advanced")
        XCTAssertFalse(p.result.perfect)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
        for k in ["gameId", "gameName", "gameIcon", "gameUrl", "gameVersion", "timestamp", "date", "puzzleId", "result", "streak", "meta", "grid", "scoreLine", "shareText"] {
            XCTAssertNotNil(json[k], k)
        }
    }

    func testStreakCountsComputerAndOnlineNotPassPlay() {
        var s = Stats()
        s.record(MatchResult(kind: .computer(.rookie), mode: .beginner, won: true, myWins: 2, theirWins: 0, opponent: "x"))
        s.record(MatchResult(kind: .passPlay, mode: .beginner, won: false, myWins: 0, theirWins: 2, opponent: "x"))
        s.record(MatchResult(kind: .online(rated: true), mode: .beginner, won: true, myWins: 2, theirWins: 1, opponent: "x"))
        XCTAssertEqual(s.streak, 2)
        XCTAssertEqual(s.flawless, 1)
        XCTAssertEqual(s.passPlay, 1)
        XCTAssertEqual(s.wins, 2)
        s.record(MatchResult(kind: .computer(.champ), mode: .beginner, won: false, myWins: 1, theirWins: 2, opponent: "x"))
        XCTAssertEqual(s.streak, 0)
        XCTAssertEqual(s.bestStreak, 2)
    }

    /// The Game Center name card shows once per phone across Game Shelf games: only while the shared key is unset.
    @MainActor
    func testGameCenterNameCardShowsOnlyWhenNotYetAsked() {
        let suite = "wordboxing.test.\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        XCTAssertTrue(GameCenter.shouldAskName(d))
        d.set(true, forKey: GameCenter.nameAskedKey)
        XCTAssertFalse(GameCenter.shouldAskName(d))
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked")
    }

    /// The Game Shelf hub's link opens the app (servicehouse ios-apps.md 11).
    func testGameShelfLinkOpensHome() throws {
        XCTAssertTrue(DeepLink.opensHome(URL(string: "gameshelf-wordboxing://today")!))
        XCTAssertTrue(DeepLink.opensHome(URL(string: "gameshelf-wordboxing://")!))
        XCTAssertFalse(DeepLink.opensHome(URL(string: "gameshelf-slate://today")!))
        XCTAssertFalse(DeepLink.opensHome(URL(string: "gameshelf-wordboxing://somewhere-else")!))
        // The scheme is declared in Info.plist, so iOS hands the link to this app.
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        XCTAssertTrue(schemes.contains(DeepLink.scheme), "Info.plist declares \(DeepLink.scheme)")
    }
}
