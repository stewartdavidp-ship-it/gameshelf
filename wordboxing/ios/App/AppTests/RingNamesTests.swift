import XCTest
@testable import WordBoxing

/// Ring names must be exactly the website's: the same lists, the same name for the same player id, and the same answer
/// to "is this one of ours?". ring-names-fixture.json was made by running wordboxing/index.html's own code
/// (wordboxing/tools/ring-names.mjs), so a player sees the same name on the app and on gameshelf.co.
final class RingNamesTests: XCTestCase {
    struct Given: Decodable { let id: String; let hash: UInt32; let name: String }
    struct Fixture: Decodable {
        let adjectives: [String]
        let animals: [String]
        let numbers: [Int]
        let given: [Given]
        let accepted: [String]
        let refused: [String]
    }

    static let fixture: Fixture = {
        let url = Bundle(for: RingNamesTests.self).url(forResource: "ring-names-fixture", withExtension: "json")!
        return try! JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    }()

    func testListsMatchTheWebsite() {
        let f = Self.fixture
        XCTAssertEqual(RingNames.adjectives, f.adjectives)
        XCTAssertEqual(RingNames.animals, f.animals)
        XCTAssertEqual(RingNames.numbers, f.numbers)
        XCTAssertEqual(RingNames.adjectives.count, 64)
        XCTAssertEqual(RingNames.animals.count, 64)
        XCTAssertEqual(RingNames.numbers.count, 95)
        for n in [14, 18, 69, 88] { XCTAssertFalse(RingNames.numbers.contains(n), "\(n) is left out") }
    }

    func testEachIdGetsTheWebsitesName() {
        for g in Self.fixture.given {
            XCTAssertEqual(RingNames.hash(g.id), g.hash, "hash of \"\(g.id)\"")
            XCTAssertEqual(RingNames.name(for: g.id), g.name, "name for \"\(g.id)\"")
        }
    }

    func testAcceptsOnlyGivenNames() {
        for n in Self.fixture.accepted { XCTAssertTrue(RingNames.isRingName(n), "accepts \"\(n)\"") }
        for n in Self.fixture.refused { XCTAssertFalse(RingNames.isRingName(n), "refuses \"\(n)\"") }
        XCTAssertFalse(RingNames.isRingName(nil))
    }

    func testEveryGivenNameIsOneOfOursAndFits() {
        for _ in 0..<2000 {
            let n = RingNames.random()
            XCTAssertTrue(RingNames.isRingName(n), n)
            XCTAssertLessThanOrEqual(n.count, 20, n)
        }
        let longest = RingNames.adjectives.map(\.count).max()! + RingNames.animals.map(\.count).max()! + 4
        XCTAssertLessThanOrEqual(longest, 20)
    }

    func testOldNamesShowAsTheGivenName() {
        XCTAssertEqual(RingNames.shown("Swift Fox 42", id: "anyone"), "Swift Fox 42")
        XCTAssertEqual(RingNames.shown("anything typed", id: "uid123"), RingNames.name(for: "uid123"))
        XCTAssertEqual(RingNames.shown(nil, id: "uid123"), RingNames.name(for: "uid123"))
        XCTAssertEqual(RingNames.shown("Player", id: nil), RingNames.name(for: ""))
    }

    func testGameRecordsShowOnlyGivenNames() {
        let seat = GameNode.Player(["deviceId": "web_1", "odid": "uidX", "displayName": "typed by someone"])
        XCTAssertEqual(seat.displayName, RingNames.name(for: "uidX"))
        let guest = GameNode.Player(["deviceId": "web_1", "displayName": "typed by someone"])
        XCTAssertEqual(guest.displayName, RingNames.name(for: "web_1"))
        let ours = GameNode.Player(["deviceId": "web_1", "odid": "uidX", "displayName": "Brave Otter 7"])
        XCTAssertEqual(ours.displayName, "Brave Otter 7")
        let empty = GameNode.Player(["deviceId": "", "displayName": "Waiting..."])
        XCTAssertEqual(empty.displayName, "Waiting...")
        let lobby = LobbyEntry(code: "ABCDE", ["hostId": "uidY", "hostName": "typed by someone", "hostRating": 1200])
        XCTAssertEqual(lobby?.hostName, RingNames.name(for: "uidY"))
    }
}
