import XCTest
@testable import Rungs

/// The app must give the same puzzle as gameshelf.co/rungs on every day, in every time zone. parity-fixture.json was
/// made by running the website's own functions with the clock set to each day (rungs/tools/gen-puzzles.mjs). This compares
/// every day from 2026-01-10 to the end of 2029 in five zones: the puzzle number, which puzzle, the order the tiles are
/// dealt, the order of the ladder question's choices, and the tutorial's deal.
final class PuzzleParityTests: XCTestCase {
    struct Fixture: Decodable { let zones: [String: [[Value]]] }
    enum Value: Decodable {
        case s(String), i(Int)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let i = try? c.decode(Int.self) { self = .i(i) } else { self = .s(try c.decode(String.self)) }
        }
        var string: String { if case .s(let s) = self { return s }; return "" }
        var int: Int { if case .i(let i) = self { return i }; return -1 }
    }

    func testEveryDayMatchesTheWebsiteInEveryZone() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let book = PuzzleBook.load(from: .main)
        XCTAssertEqual(fixture.zones.count, 5)
        var checked = 0
        var mismatches: [String] = []
        for (zone, days) in fixture.zones.sorted(by: { $0.key < $1.key }) {
            XCTAssertGreaterThan(days.count, 1400, zone)
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            for row in days {
                let day = try XCTUnwrap(DayKey(string: row[0].string))
                let number = Schedule.number(for: day, book: book, calendar: cal)
                let index = Schedule.index(for: day, book: book, calendar: cal)
                let game = Game.daily(day, book: book, calendar: cal)
                let tiles = game.dealt.map(String.init).joined()
                let choices = game.choiceOrder.map(String.init).joined()
                let tutorial = Game.tutorial(day, book: book).dealt.map(String.init).joined()
                if number != row[1].int { mismatches.append("\(zone) \(day) number \(number) vs \(row[1].int)") }
                if index != row[2].int { mismatches.append("\(zone) \(day) puzzle \(index) vs \(row[2].int)") }
                if tiles != row[3].string { mismatches.append("\(zone) \(day) tiles \(tiles) vs \(row[3].string)") }
                if choices != row[4].string { mismatches.append("\(zone) \(day) choices \(choices) vs \(row[4].string)") }
                if tutorial != row[5].string { mismatches.append("\(zone) \(day) tutorial \(tutorial) vs \(row[5].string)") }
                checked += 5
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) of \(checked) checks differ from the website, first: \(mismatches.prefix(5))")
    }

    /// Proves the test can fail: a schedule one day off differs from the website on most days.
    func testAnOffByOneScheduleWouldFail() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let book = PuzzleBook.load(from: .main)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        let days = try XCTUnwrap(fixture.zones["America/New_York"])
        let wrong = days.filter { row in
            let day = DayKey(string: row[0].string)!
            return Schedule.index(for: day.adding(days: 1, calendar: cal), book: book, calendar: cal) != row[2].int
        }
        XCTAssertGreaterThan(wrong.count, 1000)
    }

    /// Adding puzzles never moves a day already played: a book grown by six puzzles and a new schedule part plays
    /// exactly the website's puzzle on every day before the part starts, then the new puzzles in order.
    func testAddingPuzzlesLeavesEarlierDaysAlone() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        let book = PuzzleBook.load(from: .main)
        let n = book.puzzles.count
        let last = try XCTUnwrap(book.schedule.last)
        let from = last.from + 30
        let grown = PuzzleBook(launch: book.launch, practiceStart: book.practiceStart,
                               schedule: book.schedule + [.init(from: from, start: last.count, count: n + 6)],
                               tutorial: book.tutorial, puzzles: book.puzzles + book.puzzles.prefix(6))
        XCTAssertTrue(grown.isUsable)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "America/New_York")!
        var before = 0
        for row in try XCTUnwrap(fixture.zones["America/New_York"]) where row[1].int < from {
            let day = try XCTUnwrap(DayKey(string: row[0].string))
            XCTAssertEqual(Schedule.index(for: day, book: grown, calendar: cal), row[2].int, "\(day)")
            XCTAssertEqual(Game.daily(day, book: grown, calendar: cal).dealt.map(String.init).joined(), row[3].string)
            before += 1
        }
        XCTAssertGreaterThan(before, 250)
        XCTAssertEqual((0..<8).map { Schedule.index(forNumber: from + $0, book: grown) },
                       [n, n + 1, n + 2, n + 3, n + 4, n + 5, 0, 1])
    }

    /// A download is used only when it's whole and at least as far along as the book in use.
    func testDownloadRules() throws {
        let book = PuzzleBook.load(from: .main)
        let data = try JSONEncoder().encode(book)
        XCTAssertEqual(PuzzleBook.decode(data), book)
        XCTAssertNil(PuzzleBook.decode(Data("<html>Not found</html>".utf8)))
        let tooLong = PuzzleBook(launch: book.launch, practiceStart: book.practiceStart,
                                 schedule: [.init(from: 271, start: 0, count: book.puzzles.count + 1)],
                                 tutorial: book.tutorial, puzzles: book.puzzles)
        XCTAssertNil(PuzzleBook.decode(try JSONEncoder().encode(tooLong)), "a part can't go round puzzles that aren't there")
        let shorter = PuzzleBook(launch: book.launch, practiceStart: book.practiceStart,
                                 schedule: [.init(from: 271, start: 0, count: 10)],
                                 tutorial: book.tutorial, puzzles: Array(book.puzzles.prefix(10)))
        XCTAssertFalse(PuzzleUpdates.supersedes(shorter, book))
        XCTAssertTrue(PuzzleUpdates.supersedes(book, shorter))
        XCTAssertTrue(PuzzleUpdates.supersedes(book, book))
        XCTAssertFalse(PuzzleUpdates.enabled, "unit tests never download")
    }

    func testKnownDays() {
        var ny = Calendar(identifier: .gregorian); ny.timeZone = TimeZone(identifier: "America/New_York")!
        var london = Calendar(identifier: .gregorian); london.timeZone = TimeZone(identifier: "Europe/London")!
        let dec9 = DayKey(year: 2026, month: 12, day: 9)
        XCTAssertEqual(Schedule.number(for: dec9, calendar: ny), 330)
        XCTAssertEqual(Schedule.number(for: dec9, calendar: london), 329)
        // The website repeats a number the day after the clocks spring forward and skips one after they fall back.
        XCTAssertEqual(Schedule.number(for: DayKey(year: 2026, month: 3, day: 9), calendar: ny),
                       Schedule.number(for: DayKey(year: 2026, month: 3, day: 8), calendar: ny))
        XCTAssertEqual(Schedule.number(for: DayKey(year: 2026, month: 11, day: 2), calendar: ny) -
                       Schedule.number(for: DayKey(year: 2026, month: 11, day: 1), calendar: ny), 2)
    }

    /// JavaScript's shuffle passes 2^53 in its products; a version using exact integer arithmetic would drift.
    func testShuffleMatchesJavaScriptDoubles() {
        XCTAssertEqual(Schedule.shuffle(Array(1...8), seed: 20261209 + 5), Schedule.shuffle(Array(1...8), seed: 20261214))
        var exact = 20261209 as Int64
        var a = Array(1...8)
        var i = 7
        while i > 0 {
            exact = (exact &* 1103515245 &+ 12345) & 0x7fffffff
            let j = Int(Double(exact) / Double(0x7fffffff) * Double(i + 1))
            a.swapAt(i, j); i -= 1
        }
        XCTAssertNotEqual(a, Schedule.shuffle(Array(1...8), seed: 20261209), "integer arithmetic should differ from the browser's")
    }
}
