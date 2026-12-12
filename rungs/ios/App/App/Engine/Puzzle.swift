import Foundation

/// Rungs' fixed rules, the same as gameshelf.co/rungs (rungs/index.html).
enum Rungs {
    static let maxAttempts = 4
    static let rungCount = 4
    static let gameURL = URL(string: "https://gameshelf.co/rungs/")!
    static let defaultHint = "One word in each phrase is a step on the ladder. It can be either word."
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

    /// Whole calendar days from `self` to `other` (positive when `other` is later).
    func days(to other: DayKey, calendar: Calendar = .current) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: date(calendar: calendar)),
                                to: calendar.startOfDay(for: other.date(calendar: calendar))).day!
    }

    /// The website's getDailySeed: the date as the number YYYYMMDD.
    var seed: Int { year * 10000 + month * 100 + day }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

struct Item: Codable, Equatable, Hashable {
    let id: Int
    let display: String
    let type: String
}

/// How a puzzle hides its ladder (the website's `kind`). Nothing on the board says which; Hint says how.
enum Kind: String, Codable, CaseIterable {
    case word, phrase, anagram, letters, hidden, straddle

    var label: String {
        switch self {
        case .word: "A word in each phrase"
        case .phrase: "The whole phrase"
        case .anagram: "A scrambled word"
        case .letters: "Letters or initials"
        case .hidden: "A word hidden inside"
        case .straddle: "Across the gap"
        }
    }
}

/// One puzzle, exactly as the website stores it.
struct Puzzle: Codable, Equatable {
    let items: [Item]
    let pairs: [[Int]]
    /// order[rung] is the pair that belongs on that rung, bottom first.
    let order: [Int]
    /// The key word of each pair (null when the step isn't one word).
    let keys: [Int?]
    let stackName: String
    let ladder: String?
    let decoys: [String]
    let difficulty: String
    let kind: String?
    let hint: String?
    let marks: [String]?
    let codes: [String]?

    var kindValue: Kind { Kind(rawValue: kind ?? "word") ?? .word }
    var hintText: String { hint ?? Rungs.defaultHint }

    func word(_ id: Int) -> String { items.first { $0.id == id }?.display ?? "?" }

    /// A picture (an emoji) rather than a word: drawn bigger on its tile, and held to see it bigger still.
    func isPicture(_ id: Int) -> Bool { items.first { $0.id == id }?.type == "emoji" }
    var hasPictures: Bool { items.contains { $0.type == "emoji" } }

    /// Which of the puzzle's pairs these two words are, in either order; nil when they aren't a pair.
    func pairIndex(of pair: [Int]) -> Int? {
        guard pair.count == 2 else { return nil }
        return pairs.firstIndex { ($0[0] == pair[0] && $0[1] == pair[1]) || ($0[0] == pair[1] && $0[1] == pair[0]) }
    }

    /// A pair's phrase as runs of text, with the part that is the ladder's step lit (the website's phraseHTML).
    func phrase(_ pairIndex: Int, lit: Bool) -> [[Run]] {
        let ids = pairs[pairIndex]
        let key = keys[pairIndex]
        let code = codes?[pairIndex]
        let kind = kindValue
        if lit, kind == .straddle, let code {
            let w1 = word(ids[0]), w2 = word(ids[1])
            for j in 1..<code.count {
                let head = String(code.prefix(j)), tail = String(code.dropFirst(j))
                if w1.hasSuffix(head) && w2.hasPrefix(tail) {
                    return [[Run(String(w1.dropLast(j)), false), Run(String(w1.suffix(j)), true)],
                            [Run(tail, true), Run(String(w2.dropFirst(code.count - j)), false)]]
                }
            }
        }
        return ids.map { id in
            let w = word(id)
            guard lit else { return [Run(w, false)] }
            switch kind {
            case .phrase:
                return [Run(w, true)]
            case .letters:
                let n = key == nil ? 1 : (id == key ? (code?.count ?? 0) : 0)
                return n > 0 ? [Run(String(w.prefix(n)), true), Run(String(w.dropFirst(n)), false)] : [Run(w, false)]
            case .hidden where id == key:
                if let code, let r = w.range(of: code) {
                    return [Run(String(w[..<r.lowerBound]), false), Run(code, true), Run(String(w[r.upperBound...]), false)]
                }
                return [Run(w, true)]
            default:
                return [Run(w, id == key)]
            }
        }
        .map { $0.filter { !$0.text.isEmpty } }
    }

    struct Run: Equatable { let text: String; let lit: Bool; init(_ t: String, _ l: Bool) { text = t; lit = l } }
}

/// The puzzles and the schedule: gameshelf.co/rungs/puzzles.json, the same file the website reads. A copy is built
/// into the app (rungs/tools/gen-puzzles.mjs); PuzzleUpdates downloads the current one and keeps the last good copy.
struct PuzzleBook: Codable, Equatable {
    let launch: String
    let practiceStart: String
    let schedule: [Part]
    let tutorial: Puzzle
    let puzzles: [Puzzle]

    /// From Rungs #`from` on: puzzles[start], then the next, going round the first `count` puzzles.
    struct Part: Codable, Equatable {
        let from: Int
        let start: Int
        let count: Int
    }

    /// The book in use: the newer of the built-in copy and the last download (PuzzleUpdates). Read on the main thread.
    nonisolated(unsafe) static var shared: PuzzleBook = PuzzleUpdates.startingBook()

    /// The copy built into the app.
    static func load(from bundle: Bundle) -> PuzzleBook {
        guard let url = bundle.url(forResource: "rungs-puzzles", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let book = decode(data) else {
            fatalError("rungs-puzzles.json is missing from the app: run rungs/tools/gen-puzzles.mjs")
        }
        return book
    }

    /// A file's book, or nil when it can't be read or fails the same checks as gen-puzzles.mjs.
    static func decode(_ data: Data) -> PuzzleBook? {
        guard let book = try? JSONDecoder().decode(PuzzleBook.self, from: data), book.isUsable else { return nil }
        return book
    }

    /// Every puzzle and the schedule are whole, so no day can land on a missing or broken puzzle.
    var isUsable: Bool {
        func whole(_ p: Puzzle) -> Bool {
            let ids = Set(p.items.map(\.id))
            return p.items.count == 8 && ids.count == 8 && p.pairs.count == 4 && p.pairs.allSatisfy { $0.count == 2 }
                && Set(p.pairs.flatMap { $0 }) == ids && Set(p.order) == [0, 1, 2, 3] && p.order.count == 4
                && p.keys.count == 4 && p.decoys.count == 3
        }
        guard DayKey(string: launch) != nil, DayKey(string: practiceStart) != nil, !puzzles.isEmpty, !schedule.isEmpty,
              whole(tutorial), puzzles.allSatisfy(whole) else { return false }
        for (i, part) in schedule.enumerated() {
            guard part.count >= 1, part.count <= puzzles.count, part.start >= 0, part.start < part.count, part.from >= 1,
                  i == 0 || part.from > schedule[i - 1].from else { return false }
        }
        return true
    }

    /// The first day the Past climbs calendar offers (the website's PRACTICE_START).
    var firstPracticeDay: DayKey { DayKey(string: practiceStart)! }
}

/// Which puzzle plays on a day, the website's way, step for step.
enum Schedule {
    /// The website's `new Date('2026-01-15')`: midnight UTC on the launch day.
    static func launchInstant(_ book: PuzzleBook) -> Date {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let d = DayKey(string: book.launch)!
        return utc.date(from: DateComponents(year: d.year, month: d.month, day: d.day))!
    }

    /// Days from launch, as the website counts them: both dates moved to local midnight (setHours(0,0,0,0)), the
    /// difference in milliseconds divided by a day and rounded down. In a zone with daylight saving that repeats a
    /// count the day after the clocks spring forward and skips one the day after they fall back. Copied on purpose.
    static func daysSinceLaunch(_ day: DayKey, book: PuzzleBook = .shared, calendar: Calendar = .current) -> Int {
        let launch = calendar.startOfDay(for: launchInstant(book))
        let today = calendar.startOfDay(for: day.date(calendar: calendar))
        return Int((today.timeIntervalSince(launch) / 86_400).rounded(.down))
    }

    /// The website's getPuzzleNumber: Rungs #1 on launch day.
    static func number(for day: DayKey, book: PuzzleBook = .shared, calendar: Calendar = .current) -> Int {
        max(1, daysSinceLaunch(day, book: book, calendar: calendar) + 1)
    }

    /// The website's puzzleIndexForDay(getPuzzleNumber() - 1): the latest schedule part that has started (the first
    /// part, counted backwards, before any has), and how far into its round this day is.
    static func index(for day: DayKey, book: PuzzleBook = .shared, calendar: Calendar = .current) -> Int {
        index(forNumber: number(for: day, book: book, calendar: calendar), book: book)
    }

    static func index(forNumber number: Int, book: PuzzleBook) -> Int {
        let part = book.schedule.last { number >= $0.from } ?? book.schedule[0]
        let n = part.count
        return (((part.start + number - part.from) % n) + n) % n
    }

    /// The website's shuffleWithSeed: an LCG and a Fisher–Yates shuffle, in JavaScript's double arithmetic. The product
    /// can pass 2^53, so it's rounded as a double before `& 0x7fffffff`, exactly as the browser does.
    static func shuffle<T>(_ array: [T], seed: Int) -> [T] {
        var a = array
        var state = Double(seed)
        func random() -> Double {
            let product = state * 1_103_515_245.0
            let sum = product + 12_345.0
            state = Double(Int64(sum) & 0x7fff_ffff)
            return state / Double(0x7fff_ffff)
        }
        var i = a.count - 1
        while i > 0 {
            let j = Int((random() * Double(i + 1)).rounded(.down))
            a.swapAt(i, j)
            i -= 1
        }
        return a
    }
}
