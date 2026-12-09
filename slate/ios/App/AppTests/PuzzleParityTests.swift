import XCTest
@testable import Slate

/// The app must give the same puzzle as gameshelf.co/slate on every day. parity-fixture.json was made by running the
/// website's own functions (tools/gen-words.mjs); this compares every day from launch to the end of 2029.
final class PuzzleParityTests: XCTestCase {
    struct Fixture: Decodable { let days: [[Value]] }
    enum Value: Decodable {
        case s(String), i(Int)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let i = try? c.decode(Int.self) { self = .i(i) } else { self = .s(try c.decode(String.self)) }
        }
        var string: String { if case .s(let s) = self { return s }; return "" }
        var int: Int { if case .i(let i) = self { return i }; return -1 }
    }

    func testEveryDayMatchesTheWebsite() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        let fixture = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(fixture.days.count, 1400)
        let lexicon = Lexicon.load(from: .main)
        var mismatches: [String] = []
        for day in fixture.days {
            let key = try XCTUnwrap(DayKey(string: day[0].string))
            let words = Puzzle.words(for: key, lexicon: lexicon)
            if words.joined() != day[1].string { mismatches.append("\(key) words \(words) vs \(day[1].string)") }
            let easy = Difficulty.analyze(words, mode: .easy, lexicon: lexicon)
            let hard = Difficulty.analyze(words, mode: .hard, lexicon: lexicon)
            if easy.stars != day[2].int || easy.score != day[3].int { mismatches.append("\(key) easy \(easy) vs \(day[2].int) \(day[3].int)") }
            if hard.stars != day[4].int || hard.score != day[5].int { mismatches.append("\(key) hard \(hard) vs \(day[4].int) \(day[5].int)") }
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) days differ from the website, first: \(mismatches.prefix(5))")
    }

    func testPuzzleNumbers() {
        XCTAssertEqual(Puzzle.number(for: DayKey(year: 2026, month: 1, day: 9)), 1)
        XCTAssertEqual(Puzzle.number(for: DayKey(year: 2026, month: 12, day: 9)), 335)
        // Across a daylight-saving change (March 8, 2026 in the US).
        XCTAssertEqual(Puzzle.number(for: DayKey(year: 2026, month: 3, day: 9)) - Puzzle.number(for: DayKey(year: 2026, month: 3, day: 7)), 2)
    }
}
