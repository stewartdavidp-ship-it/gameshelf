import XCTest
@testable import Quotle

/// The app must give the same quote as gameshelf.co/quotle on every day. parity-fixture.json was made by running the
/// website's own functions (tools/gen-quotes.mjs) in two time zones, with quotle.info's feed and without it. This
/// compares every day from launch to mid-2032, in both zones, both ways.
final class PuzzleParityTests: XCTestCase {
    struct Fixture: Decodable { let feedFrom: String; let feedDays: Int; let zones: [String: [[Value]]] }
    enum Value: Decodable {
        case s(String), i(Int)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let i = try? c.decode(Int.self) { self = .i(i) } else { self = .s(try c.decode(String.self)) }
        }
        var string: String { if case .s(let s) = self { return s }; return "" }
        var int: Int { if case .i(let i) = self { return i }; return -1 }
    }

    func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    func testEveryDayMatchesTheWebsite() throws {
        let fixture = try fixture()
        let data = Library.bundled(.main)
        let withFeed = Library(builtIn: data.builtIn, feed: data.feed, contexts: data.contexts ?? [:])
        let noFeed = Library(builtIn: data.builtIn, feed: nil)
        XCTAssertEqual(data.feed?.from, fixture.feedFrom, "the bundled feed is the one the fixture was made with")
        XCTAssertEqual(data.feed?.days.count, fixture.feedDays)
        XCTAssertEqual(fixture.zones.count, 2)
        var checked = 0
        var mismatches: [String] = []
        for (zone, days) in fixture.zones {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = try XCTUnwrap(TimeZone(identifier: zone))
            XCTAssertGreaterThan(days.count, 2000)
            for row in days {
                let day = try XCTUnwrap(DayKey(string: row[0].string))
                let a = withFeed.quote(for: day, calendar: cal).number
                let b = noFeed.quote(for: day, calendar: cal).number
                if a != row[1].int { mismatches.append("\(zone) \(day) with feed: #\(a) vs website #\(row[1].int)") }
                if b != row[2].int { mismatches.append("\(zone) \(day) no feed: #\(b) vs website #\(row[2].int)") }
                checked += 2
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) of \(checked) days differ from the website, first: \(mismatches.prefix(5))")
    }

    func testKnownDays() throws {
        let data = Library.bundled(.main)
        let lib = Library(builtIn: data.builtIn, feed: data.feed)
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        XCTAssertEqual(lib.quote(for: DayKey(year: 2026, month: 3, day: 1), calendar: ny).author, "Emily Dickinson")
        XCTAssertEqual(lib.quote(for: DayKey(year: 2026, month: 10, day: 11), calendar: ny).number, 382)
        XCTAssertEqual(lib.quote(for: DayKey(year: 2026, month: 10, day: 12), calendar: ny).number, 467)
        XCTAssertEqual(lib.quote(for: DayKey(year: 2026, month: 12, day: 9), calendar: ny).number, 625)
        XCTAssertEqual(data.builtIn.count, 310)
        XCTAssertGreaterThan(lib.authors.count, 300)
    }
}
