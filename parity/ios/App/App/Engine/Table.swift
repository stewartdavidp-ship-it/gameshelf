import Foundation

/// How far every board is from home under one rule set: the website's buildTable, BFS out from home over reverse
/// moves. The order boards are reached in is part of the daily puzzle (pickAt indexes into it), so it must match the
/// website exactly; the parity test checks it every day to 2029.
///
/// Easy has one one-way move (the 5's jump home can't be undone), so the search walks explicit reverse moves
/// (the website's predSwaps), never forward ones. See memory note parity-game-shelf: the forward version silently
/// gave distances for the reversed puzzle.
final class Table: @unchecked Sendable {
    let rules: Rules
    /// Distance to home by board rank; -1 = can't get home from there.
    let dist: [Int8]
    /// Every reachable board, nearest first (the website's BY_DIST).
    let byDist: [Int32]
    /// byDist[off[d] ..< off[d+1]] are the boards exactly d moves from home.
    let off: [Int]
    let maxDist: Int

    init(rules: Rules) {
        self.rules = rules
        let n = Parity.boardCount
        var dist = [Int8](repeating: -1, count: n)
        var queue = [Int32](repeating: 0, count: n)
        var tail = 0
        let s = UnsafeMutablePointer<Int8>.allocate(capacity: 9)
        let t = UnsafeMutablePointer<Int8>.allocate(capacity: 9)
        defer { s.deallocate(); t.deallocate() }
        let jumps = rules.fiveJumps
        let nb = Parity.neighbors
        dist.withUnsafeMutableBufferPointer { d in
            queue.withUnsafeMutableBufferPointer { q in
                let g = Parity.rank(Parity.goal)
                d[g] = 0; q[0] = Int32(g); tail = 1
                var head = 0
                while head < tail {
                    let cur = Int(q[head]); head += 1
                    let next = d[cur] + 1
                    Parity.unrank(cur, into: s)
                    @inline(__always) func visit(_ a: Int, _ b: Int) {
                        for p in 0..<9 { t[p] = s[p] }
                        let x = t[a]; t[a] = t[b]; t[b] = x
                        let r2 = Parity.rank(t)
                        if d[r2] < 0 { d[r2] = next; q[tail] = Int32(r2); tail += 1 }
                    }
                    // predSwaps: legalSwaps(s, false), in its order (repeats are harmless here), …
                    for i in 0..<9 {
                        for j in nb[i] {
                            let a = Int(s[i]), b = Int(s[j])
                            guard abs(a - b) == 1 else { continue }
                            if Parity.sameRow(i, j) ? (a % 2 == 1 || b % 2 == 1) : (a % 2 == 0 || b % 2 == 0) { visit(i, j) }
                        }
                    }
                    for i in 0..<9 { for j in (i + 1)..<9 where s[i] + s[j] == 10 { visit(i, j) } }
                    // … then the reverse of "5 jumps to the center": a 5 at home may have come from any square.
                    if jumps && s[4] == 5 { for f in 0..<9 where f != 4 { visit(f, 4) } }
                }
            }
        }
        let by = Array(queue[0..<tail])
        let maxd = Int(dist[Int(by[tail - 1])])
        var off = [Int](repeating: 0, count: maxd + 2)
        var dd = 0
        for i in 0..<tail { while Int(dist[Int(by[i])]) > dd { dd += 1; off[dd] = i } }
        off[maxd + 1] = tail
        self.dist = dist
        self.byDist = by
        self.off = off
        self.maxDist = maxd
    }

    func distance(_ s: [Int]) -> Int { Int(dist[Parity.rank(s)]) }

    func count(at d: Int) -> Int { off[d + 1] - off[d] }

    /// The website's pickAt: a board exactly `n` moves from home (or the nearest length that has one).
    func pick(at n: Int, random: () -> Double) -> Deal {
        var n = min(max(n, 1), maxDist)
        while off[n + 1] - off[n] == 0 && n > 1 { n -= 1 }
        let lo = off[n], hi = off[n + 1]
        let i = lo + Int((random() * Double(hi - lo)).rounded(.down))
        return Deal(board: Parity.unrank(Int(byDist[i])), par: n)
    }

    /// The website's Hint (and each step of Solve): the first legal swap, in its order, that gets one move closer.
    func bestMove(_ s: [Int]) -> Swap? {
        let here = distance(s)
        guard here > 0 else { return nil }
        return Parity.legalSwaps(s, rules).first { distance($0.applied(to: s)) == here - 1 }
    }
}

/// A board and its par (shortest solution).
struct Deal: Equatable, Codable { let board: [Int]; let par: Int }

/// Both tables, built once off the main thread (about a quarter second on a phone).
enum Tables {
    nonisolated(unsafe) private static var cache: [Rules: Table] = [:]
    private static let lock = NSLock()

    static func get(_ rules: Rules) -> Table {
        lock.lock(); defer { lock.unlock() }
        if let t = cache[rules] { return t }
        let t = Table(rules: rules)
        cache[rules] = t
        return t
    }

    static var ready: Bool { lock.lock(); defer { lock.unlock() }; return cache.count == Rules.allCases.count }

    static func buildAll() async {
        await withTaskGroup(of: Void.self) { g in
            for r in Rules.allCases { g.addTask { _ = get(r) } }
        }
    }
}

// MARK: The daily board: the same for everyone, longer through the week

enum Daily {
    /// Par by weekday, Sunday first (the website's DAY_PAR).
    static let dayPar: [Rules: [Int]] = [.hard: [52, 24, 28, 32, 36, 42, 47], .easy: [26, 10, 13, 16, 19, 22, 24]]
    static let dayNames = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

    /// The website's dailyBoard: an FNV hash of "Y-M-D|e" (no zero padding) seeds mulberry32, which picks among the
    /// boards at that weekday's par.
    static func deal(for day: DayKey, rules: Rules, table: Table) -> Deal {
        let key = "\(day.year)-\(day.month)-\(day.day)" + (rules == .easy ? "|e" : "|h")
        var h: UInt32 = 2_166_136_261
        for u in key.utf16 { h ^= UInt32(u); h = h &* 16_777_619 }
        var rng = Mulberry32(seed: h)
        return table.pick(at: par(day, rules), random: { rng.next() })
    }

    static func par(_ day: DayKey, _ rules: Rules) -> Int { dayPar[rules]![day.weekday] }

    /// Puzzle number, counted from launch (2026-09-22 is #1).
    static func number(for day: DayKey) -> Int { Parity.launch.days(to: day) + 1 }
}

/// The website's mulberry32, bit for bit.
struct Mulberry32 {
    private var a: UInt32
    init(seed: UInt32) { a = seed }
    mutating func next() -> Double {
        a = a &+ 0x6D2B_79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Double(t ^ (t >> 14)) / 4_294_967_296
    }
}

/// A calendar day on the phone's own clock. The puzzle changes at local midnight, as on the website.
struct DayKey: Hashable, Codable, Comparable, CustomStringConvertible {
    let year: Int, month: Int, day: Int

    init(year: Int, month: Int, day: Int) { self.year = year; self.month = month; self.day = day }

    init(_ date: Date, calendar: Calendar = .current) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year!, month: c.month!, day: c.day!)
    }

    init?(string: String) {
        let p = string.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        self.init(year: p[0], month: p[1], day: p[2])
    }

    static var today: DayKey { DayKey(Date()) }

    /// Noon on this day, which is safe from daylight-saving jumps.
    func date(calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    func adding(days: Int, calendar: Calendar = .current) -> DayKey {
        DayKey(calendar.date(byAdding: .day, value: days, to: date(calendar: calendar))!, calendar: calendar)
    }

    /// Whole days from `self` to `other` (positive when `other` is later).
    func days(to other: DayKey, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date(calendar: calendar)),
                                to: calendar.startOfDay(for: other.date(calendar: calendar))).day!
    }

    /// 0 = Sunday, as JavaScript's getDay().
    var weekday: Int { Calendar(identifier: .gregorian).component(.weekday, from: date(calendar: Calendar(identifier: .gregorian))) - 1 }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}
