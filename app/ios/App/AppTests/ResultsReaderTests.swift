import SwiftUI
import XCTest
@testable import GameShelf

/// Game Shelf must read every game app's results file. The fixtures in Fixtures/ are each game's file as its own
/// ShelfStore.swift writes it (JSONEncoder, sorted keys, nil fields left out): slate, parity, rungs and quotle.
/// `testFixturesMatchTheGamesWriters` reads the games' ShelfStore.swift files from the repository and fails when a game
/// adds a field the fixture doesn't have, so a change to a writer shows up here.
final class ResultsReaderTests: XCTestCase {
    static let games = ["slate", "parity", "rungs", "quotle"]

    func fixture(_ game: String) throws -> Data {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: game, withExtension: "json"), "no fixture for \(game)")
        return try Data(contentsOf: url)
    }

    func read(_ game: String) throws -> [ShelfResult] {
        ResultsReader.results(fileData: try fixture(game), fallbackGameId: game)
    }

    /// All four files, in one folder, as the App Group holds them.
    func folderWithAllGames() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for g in Self.games { try fixture(g).write(to: dir.appendingPathComponent("\(g).json")) }
        return dir
    }

    func testReadsEveryGamesFile() throws {
        let all = ResultsReader.results(in: try folderWithAllGames())
        XCTAssertEqual(Set(all.map(\.gameId)), Set(Self.games), "a result from every game")
        let today = DayKey(year: 2026, month: 12, day: 9)
        let history = ShelfHistory(results: all)
        XCTAssertEqual(history.gamesPlayed(on: today), Set(Self.games), "all four played on 2026-12-09")
        XCTAssertTrue(all.allSatisfy { $0.source == "ios-app" })
    }

    func testSlate() throws {
        let r = try read("slate")
        XCTAssertEqual(r.count, 2, "latest and history are the same game, counted once")
        let today = try XCTUnwrap(r.first { $0.day == DayKey(year: 2026, month: 12, day: 9) })
        XCTAssertEqual(today.puzzleNumber, 142)
        XCTAssertTrue(today.won)
        XCTAssertEqual(today.score, 3)
        XCTAssertEqual(today.mode, "easy")
        XCTAssertEqual(today.reportedStreak, 2, "streak written as {current, max}")
        XCTAssertEqual(today.gameIcon, "🪨")
        XCTAssertEqual(today.grid, "🟢🟢🟡🟢🟢🟢🟢🟢")
        XCTAssertFalse(r[1].won, "a loss reads as a loss")
    }

    func testParityKeepsBothLevelsAndPlainNumberStreak() throws {
        let r = try read("parity")
        let day = DayKey(year: 2026, month: 12, day: 9)
        let onDay = r.filter { $0.day == day }
        XCTAssertEqual(Set(onDay.compactMap(\.mode)), ["easy daily", "hard daily"], "Parity's Easy and Hard on one day are two results")
        XCTAssertEqual(onDay.first { $0.mode == "hard daily" }?.reportedStreak, 3, "Parity writes the streak as a plain number")
        XCTAssertEqual(onDay.first { $0.mode == "hard daily" }?.difficulty, "9", "difficulty as a number reads as text")
        XCTAssertNil(onDay.first?.grid, "Parity has no grid")
        let older = try XCTUnwrap(r.first { $0.day == DayKey(year: 2026, month: 12, day: 7) })
        XCTAssertNil(older.puzzleNumber, "a missing puzzle number is fine")
        XCTAssertNil(older.reportedStreak, "a missing streak is fine")
        // One day played, though two results.
        let s = GameStats(results: r, today: day)
        XCTAssertEqual(s.played, 2, "Dec 9 (two levels) and Dec 7 are two days")
        XCTAssertEqual(s.current, 1, "Dec 8 is missing, so the streak is 1")
    }

    func testRungsUsesTheLocalDateNotTheUTCPuzzleId() throws {
        let r = try read("rungs")
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(r[0].day, DayKey(year: 2026, month: 12, day: 9), "Rungs' puzzleId is the UTC date (Dec 10 in the evening); the day is its local date")
        XCTAssertEqual(r[0].attempts, 4)
        XCTAssertEqual(r[0].maxAttempts, 6)
        XCTAssertNil(r[0].mode)
        XCTAssertEqual(r[0].difficulty, "medium")
        XCTAssertEqual(r[0].summary, "🪜 4/6")
    }

    func testQuotle() throws {
        let r = try read("quotle")
        XCTAssertEqual(r.count, 2)
        XCTAssertEqual(r[0].attempts, 2)
        XCTAssertTrue(r[1].gaveUp)
        XCTAssertFalse(r[1].won)
        let s = GameStats(results: r, today: DayKey(year: 2026, month: 12, day: 9))
        XCTAssertEqual(s.tries[2], 1)
        XCTAssertEqual(s.misses, 1)
        XCTAssertEqual(s.maxTries, 6)
        XCTAssertEqual(s.winPercent, 50)
        XCTAssertEqual(s.current, 2, "a loss still counts toward the streak, as on the website")
    }

    func testBrokenAndOddFilesDontStopTheOthers() throws {
        let dir = try folderWithAllGames()
        try Data("not json".utf8).write(to: dir.appendingPathComponent("broken.json"))
        try Data(#"{"latest":null,"history":[]}"#.utf8).write(to: dir.appendingPathComponent("wordboxing.json"))
        try Data(#"{"history":[{"date":"nope"},{"gameId":"newgame","date":"2026-12-09","result":{"won":"true","score":"4"}}]}"#.utf8)
            .write(to: dir.appendingPathComponent("newgame.json"))
        try Data("ignored".utf8).write(to: dir.appendingPathComponent("notes.txt"))
        let all = ResultsReader.results(in: dir)
        XCTAssertEqual(Set(all.map(\.gameId)), Set(Self.games + ["newgame"]))
        let n = try XCTUnwrap(all.first { $0.gameId == "newgame" })
        XCTAssertEqual(n.score, 4, "numbers written as text still read")
        XCTAssertTrue(n.won)
    }

    func testFileWinsOverPasteOfTheSameGame() throws {
        let file = try read("quotle")[0]
        var pasted = file
        pasted.source = "paste"
        pasted.scoreLine = "pasted"
        let h = ShelfHistory(results: [pasted, file])
        XCTAssertEqual(h.results(on: file.day).filter { $0.gameId == "quotle" }.count, 1)
        XCTAssertEqual(h.results(on: file.day).first { $0.gameId == "quotle" }?.source, "ios-app")
    }

    func testStreaks() {
        let d = DayKey(year: 2026, month: 3, day: 1)
        let days: Set<DayKey> = [d, d.adding(days: -1), d.adding(days: -2), d.adding(days: -4), d.adding(days: -5), d.adding(days: -6), d.adding(days: -7)]
        XCTAssertEqual(Streaks.current(days: days, today: d), 3)
        XCTAssertEqual(Streaks.current(days: days, today: d.adding(days: 1)), 3, "today not played yet: yesterday's streak still stands")
        XCTAssertEqual(Streaks.current(days: days, today: d.adding(days: 2)), 0)
        XCTAssertEqual(Streaks.best(days: days), 4)
        XCTAssertEqual(Streaks.best(days: []), 0)
        // Across a month end and a leap day.
        let leap: Set<DayKey> = [DayKey(year: 2028, month: 2, day: 28), DayKey(year: 2028, month: 2, day: 29), DayKey(year: 2028, month: 3, day: 1)]
        XCTAssertEqual(Streaks.best(days: leap), 3)
    }

    func testDayKey() {
        XCTAssertEqual(DayKey("2026-12-09")?.description, "2026-12-09")
        XCTAssertEqual(DayKey("2026-12-09T23:10:04Z")?.description, "2026-12-09")
        XCTAssertNil(DayKey("12/09/2026"))
        XCTAssertEqual(DayKey(year: 2026, month: 12, day: 31).adding(days: 1).description, "2027-01-01")
    }

    /// Each game's ShelfStore.swift, read from the repository: every field its Payload always writes must be in the
    /// fixture, so the fixtures can't fall behind the games. Rungs' app is on its own branch until it merges.
    func testFixturesMatchTheGamesWriters() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()  // AppTests
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        var checked: [String] = []
        for g in Self.games {
            let src = repo.appendingPathComponent("\(g)/ios/App/App/Services/ShelfStore.swift")
            guard let text = try? String(contentsOf: src, encoding: .utf8) else { continue }
            guard let start = text.range(of: "struct Payload"), let end = text.range(of: "struct File") else {
                XCTFail("\(g)'s ShelfStore.swift has no Payload struct any more"); continue
            }
            let body = String(text[start.upperBound..<end.lowerBound])
            let json = String(decoding: try fixture(g), as: UTF8.self)
            let regex = try NSRegularExpression(pattern: #"^\s*var (\w+)(?:\s*:\s*([^=\n]+))?"#, options: .anchorsMatchLines)
            for m in regex.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
                let name = String(body[Range(m.range(at: 1), in: body)!])
                let type = Range(m.range(at: 2), in: body).map { String(body[$0]) } ?? ""
                if type.contains("?") { continue }   // optional: may be left out of the file
                XCTAssertTrue(json.contains("\"\(name)\""), "\(g): its ShelfStore writes \"\(name)\", which the fixture lacks")
            }
            checked.append(g)
        }
        for g in ["slate", "parity", "quotle"] {
            XCTAssertTrue(checked.contains(g), "\(g)'s ShelfStore.swift wasn't found in the repository at \(repo.path)")
        }
        print("Checked fixtures against the writers of: \(checked.joined(separator: ", "))")
    }
}

/// Play opens one of our games in its own app when it's installed, else its App Store page; other games open their link.
final class PlayTargetsTests: XCTestCase {
    func testOurGamesTryTheirAppThenTheAppStore() {
        for o in Original.all {
            let targets = HubModel.playTargets(o.id, web: nil)
            XCTAssertEqual(targets.first, URL(string: "gameshelf-\(o.id)://today"), "\(o.name) tries its own app first")
            XCTAssertEqual(targets.count, 2)
            XCTAssertEqual(targets.last?.host, "apps.apple.com", "\(o.name) isn't installed: its App Store page")
        }
    }

    func testAGameWithNoListingFallsBackToItsWebsite() {
        let o = Original(id: "newgame", name: "New", icon: "", color: .gray, web: URL(string: "https://gameshelf.co/newgame/")!,
                         hasApp: false, appStore: nil)
        XCTAssertEqual(HubModel.playTargets("newgame", web: nil, originals: [o]),
                       [URL(string: "gameshelf-newgame://today")!, URL(string: "https://gameshelf.co/newgame/")!])
    }

    func testOtherGamesOpenTheirLink() {
        let wordle = URL(string: "https://www.nytimes.com/games/wordle")!
        XCTAssertEqual(HubModel.playTargets("wordle", web: wordle), [wordle])
        XCTAssertEqual(HubModel.playTargets("nolink", web: nil), [])
    }

    /// Each game's app must declare the scheme Play opens, and the hub must list it for canOpenURL.
    func testEveryGameAppDeclaresItsScheme() throws {
        let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent()  // AppTests
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        func plist(_ path: String) throws -> [String: Any] {
            let data = try Data(contentsOf: repo.appendingPathComponent(path))
            return try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any], path)
        }
        let queried = try plist("app/ios/App/App/Info.plist")["LSApplicationQueriesSchemes"] as? [String] ?? []
        for o in Original.all {
            let scheme = try XCTUnwrap(o.scheme.scheme)
            let types = try plist("\(o.id)/ios/App/App/Info.plist")["CFBundleURLTypes"] as? [[String: Any]] ?? []
            let declared = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
            XCTAssertTrue(declared.contains(scheme), "\(o.name)'s app doesn't declare \(scheme)")
            XCTAssertTrue(queried.contains(scheme), "Game Shelf's LSApplicationQueriesSchemes lacks \(scheme)")
        }
    }
}

@MainActor
final class ParserTests: XCTestCase {
    func testWebsiteParsersReadPastedResults() {
        let p = Parser.shared
        XCTAssertTrue(p.ready, "parsers.js loaded")
        let day = DayKey(year: 2026, month: 12, day: 9)
        let wordle = p.parse("Wordle 1,234 3/6\n\n⬛🟨⬛⬛⬛\n🟩🟩⬛🟩⬛\n🟩🟩🟩🟩🟩", day: day)
        XCTAssertEqual(wordle.first?.gameId, "wordle")
        XCTAssertEqual(wordle.first?.scoreLine, "3/6")
        XCTAssertEqual(wordle.first?.attempts, 3)
        XCTAssertEqual(wordle.first?.maxAttempts, 6)
        XCTAssertEqual(wordle.first?.day, day)
        XCTAssertEqual(wordle.first?.source, "paste")
        let lost = p.parse("Wordle 1,235 X/6\n⬛⬛⬛⬛⬛", day: day)
        XCTAssertEqual(lost.first?.won, false)
        XCTAssertNil(lost.first?.attempts)
        let conn = p.parse("Connections\nPuzzle #512\n🟨🟨🟨🟨\n🟩🟩🟩🟩\n🟦🟦🟦🟦\n🟪🟪🟪🟪", day: day)
        XCTAssertEqual(conn.first?.gameId, "connections")
        XCTAssertTrue(conn.first?.perfect ?? false)
        let two = p.parse("Wordle 1,234 4/6\n🟩🟩🟩🟩🟩\n\nStrands #300\n🔵🟡🔵", day: day)
        XCTAssertEqual(Set(two.map(\.gameId)), ["wordle", "strands"], "two results pasted together")
        XCTAssertTrue(p.parse("hello there", day: day).isEmpty)
    }

    func testBundledCatalogReads() {
        let games = CatalogSource.bundled()
        XCTAssertGreaterThanOrEqual(games.count, 40)
        for id in ["wordle", "slate", "parity", "rungs", "quotle", "wordboxing"] {
            XCTAssertTrue(games.contains { $0.id == id }, "\(id) is in the catalog")
        }
    }

    func testNewSinceLastVisit() {
        let games = CatalogSource.bundled()
        let before = ISO8601DateFormatter().date(from: "2026-09-01T00:00:00Z")!
        XCTAssertFalse(Visits.newGames(games, since: before).isEmpty, "games added on 2026-09-23 are new to a visit on 09-01")
        XCTAssertTrue(Visits.newGames(games, since: nil).isEmpty, "nothing is new on the first visit")
        XCTAssertTrue(Visits.newGames(games, since: Date()).isEmpty)
    }

    func testGameCenterNameCardKeyIsShared() {
        XCTAssertEqual(GameCenter.nameAskedKey, "gamecenter.nameAsked", "the key every Game Shelf app shares")
        let d = UserDefaults(suiteName: "test-\(UUID().uuidString)")!
        XCTAssertTrue(GameCenter.shouldAskName(d))
        GameCenter.markNameAsked(d)
        XCTAssertFalse(GameCenter.shouldAskName(d), "asked once, never again")
    }

    func testReminderText() {
        XCTAssertEqual(Reminders.message(left: ["Rungs", "Word Boxing"], streak: 12).body,
                       "Rungs and Word Boxing are still on today's shelf. Your streak is 12 days.")
        XCTAssertEqual(Reminders.message(left: [], streak: 0).body, "Today's games are ready.")
        XCTAssertEqual(Reminders.message(left: ["A", "B", "C"], streak: 1).body, "3 games are still on today's shelf.")
    }
}
