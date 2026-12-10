import XCTest
@testable import Parity

/// The app must give the same board as gameshelf.co/parity on every day. parity-fixture.json was made by running the
/// website's own code (tools/gen-fixture.mjs): its distance tables, its daily board for Easy and Hard, and the move its
/// Hint button shows, for every day from launch to the end of 2029.
final class PuzzleParityTests: XCTestCase {
    struct Fixture: Decodable {
        struct T: Decodable { let maxd: Int; let reached: Int; let counts: [Int] }
        let tables: [String: T]
        let sample: [[Int]]
        let days: [[Value]]
    }
    enum Value: Decodable {
        case s(String), i(Int)
        init(from d: Decoder) throws {
            let c = try d.singleValueContainer()
            if let i = try? c.decode(Int.self) { self = .i(i) } else { self = .s(try c.decode(String.self)) }
        }
        var string: String { if case .s(let s) = self { return s }; return "" }
        var int: Int { if case .i(let i) = self { return i }; return -1 }
    }

    static func fixture() throws -> Fixture {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "parity-fixture", withExtension: "json"))
        return try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }

    func testTablesMatchTheWebsite() throws {
        let f = try Self.fixture()
        for rules in Rules.allCases {
            let t = Tables.get(rules), want = try XCTUnwrap(f.tables[rules.rawValue])
            XCTAssertEqual(t.maxDist, want.maxd, "\(rules) longest board")
            XCTAssertEqual(t.byDist.count, want.reached, "\(rules) boards that can get home")
            XCTAssertEqual((0...t.maxDist).map(t.count(at:)), want.counts, "\(rules) boards at each distance")
        }
        var wrong: [String] = []
        for row in f.sample {
            if Int(Tables.get(.easy).dist[row[0]]) != row[1] { wrong.append("easy rank \(row[0])") }
            if Int(Tables.get(.hard).dist[row[0]]) != row[2] { wrong.append("hard rank \(row[0])") }
        }
        XCTAssertTrue(wrong.isEmpty, "\(wrong.count) sample boards differ: \(wrong.prefix(5))")
    }

    func testEveryDayMatchesTheWebsite() throws {
        let f = try Self.fixture()
        XCTAssertGreaterThan(f.days.count, 1100)
        var wrong: [String] = []
        for row in f.days {
            let day = try XCTUnwrap(DayKey(string: row[0].string))
            if Daily.number(for: day) != row[1].int { wrong.append("\(day) number \(Daily.number(for: day)) vs \(row[1].int)") }
            for (rules, col) in [(Rules.easy, 2), (.hard, 5)] {
                let t = Tables.get(rules)
                let deal = Daily.deal(for: day, rules: rules, table: t)
                let board = deal.board.map(String.init).joined()
                if board != row[col].string || deal.par != row[col + 1].int {
                    wrong.append("\(day) \(rules) \(board)/\(deal.par) vs \(row[col].string)/\(row[col + 1].int)")
                }
                let hint = t.bestMove(deal.board).map { "\($0.a)-\($0.b)" } ?? ""
                if hint != row[col + 2].string { wrong.append("\(day) \(rules) hint \(hint) vs \(row[col + 2].string)") }
            }
        }
        XCTAssertTrue(wrong.isEmpty, "\(wrong.count) differences from the website, first: \(wrong.prefix(5))")
    }

    /// Proves the test above can fail: a daily board seeded with the wrong key is a different board.
    func testParityCheckHasTeeth() throws {
        let f = try Self.fixture()
        let row = f.days[100]
        let day = try XCTUnwrap(DayKey(string: row[0].string))
        let other = Daily.deal(for: day.adding(days: 7), rules: .easy, table: Tables.get(.easy))
        XCTAssertNotEqual(other.board.map(String.init).joined(), row[2].string)
    }
}
