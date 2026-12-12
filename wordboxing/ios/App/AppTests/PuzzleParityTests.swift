import XCTest
@testable import WordBoxing

/// The app must play by exactly the website's rules. parity-fixture.json was made by running wordboxing/index.html's own
/// functions (tools/gen-fixture.mjs): every word's score, who swings first, Beginner's word check and Advanced mode's plan
/// check (the message and whether Submit is on, blocked words included), the free reveals and each guess's reveals, the Elo change and the rank names.
final class PuzzleParityTests: XCTestCase {
    struct Fixture: Decodable {
        let scores: [String: Int]
        let picks: [[V]]
        let plans: [[V]]
        let firstTurn: [[String]]
        let elo: [[V]]
        let ranks: [[V]]
        let battles: [[V]]
    }
    enum V: Decodable {
        case s(String), i(Int), b(Bool), a([V])
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let b = try? c.decode(Bool.self) { self = .b(b) }
            else if let i = try? c.decode(Int.self) { self = .i(i) }
            else if let s = try? c.decode(String.self) { self = .s(s) }
            else { self = .a(try c.decode([V].self)) }
        }
        var s: String { if case .s(let x) = self { return x }; return "" }
        var i: Int { if case .i(let x) = self { return x }; return -1 }
        var b: Bool { if case .b(let x) = self { return x }; return false }
        var a: [V] { if case .a(let x) = self { return x }; return [] }
    }

    static let fixture: Fixture = {
        let url = Bundle(for: PuzzleParityTests.self).url(forResource: "parity-fixture", withExtension: "json")!
        return try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }()

    private func bits(_ b: [Bool]) -> String { String(b.map { $0 ? "1" : "0" }) }

    func testWordListAndScoresMatchTheWebsite() {
        let f = Self.fixture
        XCTAssertEqual(Words.valid.count, f.scores.count, "same word list")
        XCTAssertEqual(Words.valid, Set(f.scores.keys))
        var wrong: [String] = []
        for (w, s) in f.scores where Rules.score(w) != s { wrong.append("\(w): \(Rules.score(w)) not \(s)") }
        XCTAssertEqual(wrong, [])
        XCTAssertTrue(Words.everyday.count > 400)
        XCTAssertTrue(Words.everyday.allSatisfy(Words.isWord), "every word the computer picks is a valid word")
    }

    func testFirstTurnMatchesTheWebsite() {
        var wrong: [String] = []
        for row in Self.fixture.firstTurn where Rules.firstTurn(red: row[0], blue: row[1]).rawValue != row[2] {
            wrong.append("\(row[0]) v \(row[1])")
        }
        XCTAssertEqual(wrong, [])
        XCTAssertEqual(Self.fixture.firstTurn.count, 800)
    }

    func testPickCheckMatchesTheWebsite() {
        var wrong: [String] = []
        for row in Self.fixture.picks {
            let check = Rules.checkPick(row[0].s)
            // The fixture's third value is the website's "Submit disabled", so it's the opposite of ok.
            if check.message != row[1].s || check.ok == row[2].b {
                wrong.append("\(row[0].s): \(check.message) / \(check.ok) vs \(row[1].s) / \(!row[2].b)")
            }
        }
        XCTAssertEqual(wrong, [])
        XCTAssertEqual(Set(Self.fixture.picks.filter { !$0[1].s.isEmpty }.map { $0[0].s }), Words.blocked,
                       "the website refuses exactly the app's blocked words")
        XCTAssertGreaterThan(Self.fixture.picks.filter { !$0[2].b }.count, 60, "the fixture has words that pass")
    }

    /// A blocked word (slurs and crude words) can never be anyone's secret word: not picked, not planned, not the computer's.
    func testBlockedWordsAreNeverASecretWord() {
        XCTAssertGreaterThan(Words.blocked.count, 30)
        XCTAssertTrue(Words.blocked.isSubset(of: Words.valid), "blocked words are still words, so a guess may be one")
        XCTAssertTrue(Words.blocked.isDisjoint(with: Words.everydaySet), "the computer never picks one")
        for w in Words.blocked.sorted() {
            var d = Duel(mode: .beginner, red: "R", blue: "B")
            XCTAssertFalse(d.pick(.red, w), "picked \(w)")
            XCTAssertFalse(d.pick(.red, w.lowercased()), "picked \(w) in lower case")
            XCTAssertEqual(d.red.word, "")
            XCTAssertEqual(Rules.checkPick(w), Rules.PickCheck(message: "\"\(w)\" isn't allowed. Pick another word.", ok: false))
            var a = Duel(mode: .advanced, red: "R", blue: "B")
            XCTAssertFalse(a.plan(.red, [w, "QUICK", "FJORD"]), "planned \(w)")
            XCTAssertFalse(Rules.checkPlan(["QUICK", w, "FJORD"]).ok)
        }
        var rng = SystemRandomNumberGenerator()
        for level in Bot.Level.allCases {
            for _ in 0..<200 { XCTAssertFalse(Words.blocked.contains(Bot(level: level).pickWord(using: &rng))) }
        }
    }

    func testPlanCheckMatchesTheWebsite() {
        var wrong: [String] = []
        var passing = 0
        for row in Self.fixture.plans {
            let words = row[0].a.map(\.s)
            let check = Rules.checkPlan(words)
            if check.message != row[1].s || check.ok == row[2].b {
                wrong.append("\(words): \(check.message) / \(check.ok) vs \(row[1].s) / \(!row[2].b)")
            }
            if check.ok { passing += 1 }
        }
        XCTAssertEqual(wrong, [])
        XCTAssertGreaterThan(passing, 100, "the fixture has plans that pass")
    }

    func testBattleRevealsMatchTheWebsite() {
        var wrong: [String] = []
        for row in Self.fixture.battles {
            let mine = row[0].s, theirs = row[1].s, guesses = Array(row[2].s), steps = row[3].a
            let start = steps[0].a
            var mySight = Rules.freeReveals(mine: mine, theirs: theirs)
            let theirSight = Rules.freeReveals(mine: theirs, theirs: mine)
            if bits(mySight) != start[0].s || bits(theirSight) != start[1].s { wrong.append("\(mine)/\(theirs) start"); continue }
            for (n, g) in guesses.enumerated() {
                _ = Rules.reveal(g, in: theirs, revealed: &mySight)
                if bits(mySight) != steps[n + 1].s { wrong.append("\(mine)/\(theirs) guess \(n) \(g)"); break }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    /// The same battles through the Duel engine (both corners), so the engine and the rules agree.
    func testDuelAgreesWithTheWebsite() {
        var wrong: [String] = []
        for row in Self.fixture.battles.prefix(150) {
            let mine = row[0].s, theirs = row[1].s, guesses = Array(row[2].s), steps = row[3].a
            var d = Duel(mode: .beginner, red: "A", blue: "B")
            d.pick(.red, mine); d.pick(.blue, theirs)
            guard d.phase == .fight else { wrong.append("\(mine)/\(theirs) didn't start"); continue }
            if bits(d.red.revealed) != steps[0].a[0].s || bits(d.blue.revealed) != steps[0].a[1].s { wrong.append("start \(mine)"); continue }
            for (n, g) in guesses.enumerated() {
                d.turn = .red
                d.guess(.red, g)
                if bits(d.red.revealed) != steps[n + 1].s { wrong.append("\(mine)/\(theirs) \(g)"); break }
            }
        }
        XCTAssertEqual(wrong, [])
    }

    func testEloMatchesTheWebsite() {
        var wrong: [String] = []
        for row in Self.fixture.elo {
            let got = Elo.newRating(row[0].i, row[1].i, won: row[2].b, gamesPlayed: row[3].i)
            if got != row[4].i { wrong.append("\(row): \(got)") }
        }
        XCTAssertEqual(wrong, [])
        for row in Self.fixture.ranks { XCTAssertEqual(Elo.rank(row[0].i).name, row[1].s, "rank at \(row[0].i)") }
    }
}
