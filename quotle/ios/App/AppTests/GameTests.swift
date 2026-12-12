import XCTest
@testable import Quotle

/// The rules, on a small made-up list of people, against the website's submitGuess, filterAuthorDropdown,
/// filterByPeriod, tokens and give-up.
final class GameTests: XCTestCase {
    static func q(_ n: Int, _ author: String, _ gender: String, _ category: String, _ period: String,
                  hint: String? = nil, location: String? = nil) -> Quote {
        Quote(number: n, text: "Quote number \(n).", author: author, gender: gender, category: category, period: period,
              difficulty: 5, hint: hint, location: location, year: nil, slug: nil, authorSlug: nil)
    }

    let library = Library(builtIn: [
        q(1, "Ada", "Female", "Literature", "1800s", hint: "She wrote a lot.", location: "London, England"),
        q(2, "Ben", "Male", "Science", "1800s"),
        q(3, "Cleo", "Female", "Literature", "1900s"),
        q(4, "Dan", "Male", "Literature", "1900s"),
        q(5, "Eve", "Female", "Science", "Ancient"),
        q(6, "Ben", "Male", "Literature", "1900s"),
        q(7, "Fay", "Female", "Literature", "1800s"),
    ], feed: nil)
    let day = DayKey(year: 2026, month: 3, day: 1)
    var ada: Quote { library.quote(number: 1)! }

    func testProfileIsTheFirstQuoteAndCategoryIsAny() {
        XCTAssertEqual(library.authors, ["Ada", "Ben", "Cleo", "Dan", "Eve", "Fay"])
        XCTAssertEqual(library.profile(of: "Ben")?.period, "1800s")
        XCTAssertTrue(library.author("Ben", hasCategory: "Literature"))
        XCTAssertFalse(library.author("Eve", hasCategory: "Literature"))
    }

    func testEasyModeTrimsTheListAndGivesClues() {
        var g = Game(day: day, quote: ada, mode: .easy)
        // Cleo: a woman in Literature, wrong era. Keeps women in Literature.
        guard case .wrong(let c) = g.guess("Cleo", library: library) else { return XCTFail() }
        XCTAssertEqual([c.genderMatch, c.categoryMatch, c.periodMatch], [true, true, false])
        XCTAssertEqual(g.candidates(library), ["Ada", "Cleo", "Fay"])
        XCTAssertFalse(g.showsFact)
        // Ben: matches on Literature by his second quote and on era by his first; a mismatch takes nobody out.
        guard case .wrong(let b) = g.guess("Ben", library: library) else { return XCTFail() }
        XCTAssertEqual(b.category, "Literature")
        XCTAssertEqual([b.genderMatch, b.categoryMatch, b.periodMatch], [false, true, true])
        XCTAssertEqual(g.candidates(library), ["Ada", "Fay"])
        XCTAssertTrue(g.showsFact)
        XCTAssertFalse(g.showsPlace)
        // Third miss: the era filter, then the trim. The place shows.
        _ = g.guess("Fay", library: library)
        XCTAssertTrue(g.showsPlace)
        XCTAssertEqual(g.placeLine, "This person lived in London, England in the 1800s")
        XCTAssertEqual(g.triesLeft, 1)
        guard case .right = g.guess("Ada", library: library) else { return XCTFail() }
        XCTAssertTrue(g.won && g.over)
        XCTAssertEqual(g.attempts, 4)
        XCTAssertEqual(g.grid, "🟥🟥🟥🟩")
        XCTAssertEqual(g.scoreLine, "4/4")
        XCTAssertEqual(g.guess("Dan", library: library), .over)
    }

    func testHardModeLeavesTheListAlone() {
        var g = Game(day: day, quote: ada, mode: .hard)
        _ = g.guess("Cleo", library: library)
        _ = g.guess("Ben", library: library)
        XCTAssertEqual(g.candidates(library), library.authors)
        XCTAssertFalse(g.showsFact)
    }

    func testAMixupUsesNoTry() {
        var g = Game(day: day, quote: ada, mode: .easy)
        XCTAssertEqual(g.guess("Eve", library: library, mixups: ["Eve"]), .mixup("Eve"))
        XCTAssertEqual(g.triesLeft, 4)
        XCTAssertTrue(g.guesses.isEmpty)
        XCTAssertEqual(g.mixupsSpotted, ["Eve"])
        XCTAssertTrue(g.hasStarted)
        // The answer itself is never a mix-up.
        guard case .right = g.guess("Ada", library: library, mixups: ["Ada"]) else { return XCTFail() }
    }

    func testAlreadyGuessedAndGiveUp() {
        var g = Game(day: day, quote: ada, mode: .easy)
        _ = g.guess("Dan", library: library)
        XCTAssertEqual(g.guess("Dan", library: library), .alreadyGuessed("Dan"))
        XCTAssertEqual(g.guesses.count, 1)
        g.giveUp()
        XCTAssertTrue(g.over && !g.won && g.gaveUp)
        XCTAssertEqual(g.attempts, 4)
        XCTAssertEqual(g.grid, "🟥🟥🟥🟥")
        XCTAssertEqual(g.scoreLine, "🏳️ 1/4")
        XCTAssertEqual(g.triesLeft, 0)
    }

    func testQuillClues() {
        var g = Game(day: day, quote: ada, mode: .hard)
        XCTAssertTrue(g.useFirstLetter())
        XCTAssertFalse(g.useFirstLetter())
        XCTAssertEqual(g.firstLetter, "A")
        var rng = SplitMix(seed: 7)
        XCTAssertTrue(g.useNarrow(library: library, using: &rng))
        XCTAssertEqual(g.narrowList?.count, 5)
        XCTAssertTrue(g.narrowList!.contains("Ada"))
        XCTAssertEqual(Set(g.candidates(library)), Set(g.narrowList!))
        XCTAssertEqual(g.hintsUsed, 2)
    }

    func testQuillsReward() {
        func won(in tries: Int, practice: Bool = false) -> Game {
            var g = Game(day: day, quote: ada, mode: .hard, practice: practice)
            for name in ["Ben", "Cleo", "Dan"].prefix(tries - 1) { _ = g.guess(name, library: library) }
            _ = g.guess("Ada", library: library)
            return g
        }
        XCTAssertEqual(Quills.reward(for: won(in: 1), streak: 1), 3)
        XCTAssertEqual(Quills.reward(for: won(in: 2), streak: 1), 2)
        XCTAssertEqual(Quills.reward(for: won(in: 4), streak: 1), 1)
        XCTAssertEqual(Quills.reward(for: won(in: 1), streak: 7), 4)
        XCTAssertEqual(Quills.reward(for: won(in: 1, practice: true), streak: 9), 0)
        var lost = Game(day: day, quote: ada, mode: .hard); lost.giveUp()
        XCTAssertEqual(Quills.reward(for: lost, streak: 9), 0)
    }

    func testShareTextMatchesTheWebsite() {
        var g = Game(day: day, quote: ada, mode: .easy)
        _ = g.guess("Ben", library: library)
        _ = g.guess("Ada", library: library)
        XCTAssertEqual(g.shareText(streak: 3), "💬 Quotle #1 ✅\n2/4 🟥🟩⬜⬜\nDifficulty: 5/10\n📖 Easy Mode · 🔥3\n\nTry it: https://gameshelf.co/quotle/")
        XCTAssertFalse(g.shareText(streak: 3).contains("Ada"), "the share never gives the answer away")
    }

    func testStatsAndStreak() {
        var s = Stats()
        func play(_ d: Int, win: Bool, mode: Mode = .easy) {
            var g = Game(day: DayKey(year: 2026, month: 3, day: d), quote: ada, mode: mode)
            if win { _ = g.guess("Ada", library: library) } else { g.giveUp() }
            s.record(g)
        }
        play(1, win: true); play(2, win: true, mode: .hard)
        XCTAssertEqual(s.currentStreak, 2)
        play(2, win: false)   // a second finish the same day doesn't count
        XCTAssertEqual(s.gamesPlayed, 2)
        play(4, win: true)    // skipped a day
        XCTAssertEqual(s.currentStreak, 1)
        play(5, win: false)
        XCTAssertEqual(s.currentStreak, 0)
        XCTAssertEqual(s.maxStreak, 2)
        XCTAssertEqual(s.gamesWon, 3)
        XCTAssertEqual(s.hardModeWins, 1)
        XCTAssertEqual(s.guessDistribution["1"], 3)
        XCTAssertEqual(s.periodWins["1800s"], 3)
        XCTAssertEqual(s.winPercent, 75)
        XCTAssertEqual(s.liveStreak(today: DayKey(year: 2026, month: 3, day: 9)), 0)
    }

    func testMixupNamesFromAQuotleInfoRecord() throws {
        let json = """
        {"dayNumber": 1, "confidence": "misattributed",
         "misattribution": {"heading": "Who it gets pinned on", "items": [
           {"who": "Eve and Dan", "tag": "common misattribution", "why": "Often shared."},
           {"who": "Cleo", "tag": "related idea", "why": "Said something like it."},
           {"who": "Ada / Ben", "scope": "an older <em>precursor</em>"},
           {"who": "Nobody In The Game", "tag": "meme"}]},
         "context": {"lead": "One paragraph."},
         "answer": {"label": "Not quite these words", "authorName": "Ada"}}
        """
        let story = try JSONDecoder().decode(Story.self, from: Data(json.utf8))
        XCTAssertEqual(story.mixupNames(for: ada, authors: library.authors), ["Eve", "Dan"])
        XCTAssertEqual(story.context?.lead, ["One paragraph."])
        XCTAssertFalse(story.isVerified)
        XCTAssertTrue(story.rightPerson(ada))
        XCTAssertEqual(Story.nameKey("J. R. R. Tolkien"), "jrrtolkien")
    }

    func testRichText() {
        XCTAssertEqual(Rich.text("Tom &amp; Jerry&rsquo;s <em>best</em> line&#8212;really"), "Tom & Jerry\u{2019}s best line\u{2014}really")
        let a = Rich.attributed("See <a href=\"/quotes/x\">this <strong>page</strong></a>.<br>Next")
        XCTAssertEqual(String(a.characters), "See this page.\nNext")
        let link = a.runs.compactMap { $0.link }.first
        XCTAssertEqual(link?.absoluteString, "https://quotle.info/quotes/x")
        XCTAssertNil(Rich.attributed("<a href=\"javascript:alert(1)\">x</a>").runs.compactMap { $0.link }.first)
    }

    /// quotle.info's feed spells some people two ways ("C. S. Lewis", "C.S. Lewis"). The list shows them once, and
    /// the quote spelled the other way is still theirs: picking the listed name is right.
    func testOnePersonSpelledTwoWaysIsListedOnceAndEitherQuoteIsTheirs() {
        let lib = Library(builtIn: [
            Self.q(1, "C.S. Lewis", "Male", "Literature", "1900s"),
            Self.q(2, "Ada", "Female", "Science", "1800s"),
            Self.q(3, "C. S. Lewis", "Male", "Religion", "1900s"),
            Self.q(4, "Molière", "Male", "Literature", "1600s"),
            Self.q(5, "Moliere", "Male", "Literature", "1600s"),
        ], feed: nil)
        XCTAssertEqual(lib.authors, ["Ada", "C.S. Lewis", "Molière"])
        let other = lib.quote(number: 3)!
        XCTAssertEqual(other.author, "C. S. Lewis", "the daily order still reads the spelling in the data")
        XCTAssertEqual(other.name, "C.S. Lewis")
        XCTAssertTrue(lib.author("C.S. Lewis", hasCategory: "Religion"))
        var g = Game(day: day, quote: other, mode: .easy)
        guard case .right = g.guess("C.S. Lewis", library: lib) else { return XCTFail("the listed spelling should win") }
    }

    /// The real list: nobody appears twice under spellings that differ only in spaces, dots, case or accents.
    func testRealListHasNoTwoSpellingsOfOnePerson() {
        let data = Library.bundled(.main)
        let lib = Library(builtIn: data.builtIn, feed: data.feed)
        let keys = lib.authors.map(Library.personKey)
        XCTAssertEqual(Set(keys).count, keys.count, Dictionary(grouping: lib.authors, by: Library.personKey).values.filter { $0.count > 1 }.description)
        XCTAssertFalse(lib.authors.contains("C. S. Lewis") && lib.authors.contains("C.S. Lewis"))
    }

    /// The Game Center name card shows only while no Game Shelf game has asked on this phone (shared App Group key).
    func testNameCardShowsOnlyUntilAnswered() {
        let suite = "quotle-test-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked")
        XCTAssertTrue(GameCenter.shouldAskName(defaults))
        GameCenter.markNameAsked(defaults)
        XCTAssertFalse(GameCenter.shouldAskName(defaults))
    }

    /// The Game Shelf app's link to today's quote.
    func testGameShelfTodayURL() {
        XCTAssertTrue(Quotle.isTodayURL(URL(string: "gameshelf-quotle://today")!))
        XCTAssertTrue(Quotle.isTodayURL(URL(string: "GAMESHELF-QUOTLE://today")!))
        XCTAssertTrue(Quotle.isTodayURL(URL(string: "gameshelf-quotle:")!))
        XCTAssertFalse(Quotle.isTodayURL(URL(string: "gameshelf-slate://today")!))
        XCTAssertFalse(Quotle.isTodayURL(URL(string: "gameshelf-quotle://stats")!))
        let plist = Bundle(for: GameModel.self).infoDictionary?["CFBundleURLTypes"] as? [[String: Any]]
        let schemes = plist?.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] } ?? []
        XCTAssertTrue(schemes.contains(Quotle.scheme), "Info.plist declares gameshelf-quotle")
    }
}
