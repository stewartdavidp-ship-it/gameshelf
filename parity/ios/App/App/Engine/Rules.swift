import Foundation

/// Parity's rules, ported line for line from parity/index.html (legalSwaps, predSwaps, rank, unrank). No UI here, so
/// tests can run it on made-up boards. A board is the nine tiles read row by row; home is 1 2 3 / 4 5 6 / 7 8 9.
enum Parity {
    static let goal = [1, 2, 3, 4, 5, 6, 7, 8, 9]
    static let launch = DayKey(year: 2026, month: 9, day: 22)
    static let gameURL = URL(string: "https://gameshelf.co/parity/")!
    /// Neighbors of each square (the website's NB).
    static let neighbors: [[Int]] = [[1, 3], [0, 2, 4], [1, 5], [0, 4, 6], [1, 3, 5, 7], [2, 4, 8], [3, 7], [4, 6, 8], [5, 7]]
    static let boardCount = 362_880

    static func sameRow(_ i: Int, _ j: Int) -> Bool { i / 3 == j / 3 }
    static func isHome(_ s: [Int]) -> Bool { s == goal }
}

/// Easy lets the 5 jump to the center from anywhere; Hard doesn't. Starter plays by the Easy rules.
enum Rules: String, Codable, CaseIterable, Identifiable {
    case easy, hard
    var id: String { rawValue }
    var label: String { self == .easy ? "Easy" : "Hard" }
    var fiveJumps: Bool { self == .easy }
}

/// Why a swap is allowed, in the website's words.
enum Reason: Equatable, Codable {
    case sideways(Int), vertical(Int), trade(Int, Int), jump
    var text: String {
        switch self {
        case .sideways(let n): return "\(n) steps sideways"
        case .vertical(let n): return "\(n) steps up or down"
        case .trade(let a, let b): return "\(a) and \(b) trade places"
        case .jump: return "5 jumps to the center"
        }
    }
}

/// Two squares that may trade tiles.
struct Swap: Equatable, Codable {
    let a: Int, b: Int, reason: Reason
    func involves(_ i: Int) -> Bool { a == i || b == i }
    func other(than i: Int) -> Int { a == i ? b : a }
    func applied(to s: [Int]) -> [Int] { var t = s; t.swapAt(a, b); return t }
}

extension Parity {
    /// Every legal swap on board `s`, in the website's order (its Hint and Solve take the first that helps).
    static func legalSwaps(_ s: [Int], _ rules: Rules) -> [Swap] {
        var out: [Swap] = []
        var seen = Set<Int>()
        func add(_ i: Int, _ j: Int, _ why: Reason) {
            let k = i < j ? i * 9 + j : j * 9 + i
            if seen.insert(k).inserted { out.append(Swap(a: i, b: j, reason: why)) }
        }
        for i in 0..<9 {
            for j in neighbors[i] {
                let a = s[i], b = s[j]
                guard abs(a - b) == 1 else { continue }
                if sameRow(i, j) {
                    if a % 2 == 1 || b % 2 == 1 { add(i, j, .sideways(a % 2 == 1 ? a : b)) }
                } else {
                    if a % 2 == 0 || b % 2 == 0 { add(i, j, .vertical(a % 2 == 1 ? b : a)) }
                }
            }
        }
        for i in 0..<9 { for j in (i + 1)..<9 where s[i] + s[j] == 10 { add(i, j, .trade(s[i], s[j])) } }
        if rules.fiveJumps, let f = s.firstIndex(of: 5), f != 4 { add(f, 4, .jump) }
        return out
    }

    /// Where tile at square `i` may go.
    static func partners(of i: Int, in s: [Int], _ rules: Rules) -> [Swap] { legalSwaps(s, rules).filter { $0.involves(i) } }

    // MARK: Board numbers (a board's place among all 362,880)

    private static let fact = [1, 1, 2, 6, 24, 120, 720, 5040, 40320]
    private static let pop: [Int] = (0..<512).map { $0.nonzeroBitCount }

    static func rank(_ s: [Int]) -> Int {
        var r = 0, mask = 0
        for i in 0..<9 {
            let v = s[i] - 1
            r = r * (9 - i) + (v - pop[mask & ((1 << v) - 1)])
            mask |= 1 << v
        }
        return r
    }

    static func unrank(_ rank: Int) -> [Int] {
        var r = rank, avail = [1, 2, 3, 4, 5, 6, 7, 8, 9], out = [Int]()
        out.reserveCapacity(9)
        for i in 0..<9 {
            let f = fact[8 - i], k = r / f
            r -= k * f
            out.append(avail.remove(at: k))
        }
        return out
    }

    /// The same rank, on raw buffers, for the table build (it runs 362,880 times per rule set).
    @inline(__always)
    static func rank(_ s: UnsafeMutablePointer<Int8>) -> Int {
        var r = 0, mask = 0
        for i in 0..<9 {
            let v = Int(s[i]) - 1
            r = r * (9 - i) + (v - ((mask & ((1 << v) - 1)).nonzeroBitCount))
            mask |= 1 << v
        }
        return r
    }

    @inline(__always)
    static func unrank(_ rank: Int, into out: UnsafeMutablePointer<Int8>) {
        var r = rank, avail: Int = 0x1FF   // bit k = tile k+1 still free
        for i in 0..<9 {
            let f = fact[8 - i]
            var k = r / f
            r -= k * f
            var v = 0
            while true { if avail & (1 << v) != 0 { if k == 0 { break }; k -= 1 }; v += 1 }
            avail &= ~(1 << v)
            out[i] = Int8(v + 1)
        }
    }
}
