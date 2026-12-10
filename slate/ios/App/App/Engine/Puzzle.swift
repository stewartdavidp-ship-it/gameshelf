import Foundation

/// Slate's fixed rules, the same as gameshelf.co/slate (slate/index.html).
enum Slate {
    static let vowels: Set<Character> = ["A", "E", "I", "O", "U"]
    static let consonants: [Character] = Array("BCDFGHJKLMNPQRSTVWXYZ")
    static let pointLimit = 50
    static let wordCount = 8
    static let wordLength = 5
    static let launch = DayKey(year: 2026, month: 1, day: 9)
    static let gameURL = URL(string: "https://gameshelf.co/slate/")!

    static func isVowel(_ c: Character) -> Bool { vowels.contains(c) }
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

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// The word lists, generated from the website's file by tools/gen-words.mjs.
struct Lexicon {
    let daily: [String]
    let valid: Set<String>
    /// How many daily words share each vowel pattern ("A__E_"), for the difficulty rating.
    let patternCounts: [String: Int]

    init(daily: [String], valid: Set<String>) {
        self.daily = daily
        self.valid = valid
        var counts: [String: Int] = [:]
        for w in daily { counts[Lexicon.pattern(w), default: 0] += 1 }
        patternCounts = counts
    }

    static func pattern(_ w: String) -> String { String(w.map { Slate.isVowel($0) ? $0 : "_" }) }

    static let shared: Lexicon = load(from: .main)

    static func load(from bundle: Bundle) -> Lexicon {
        struct File: Decodable { let daily: [String]; let valid: [String] }
        guard let url = bundle.url(forResource: "slate-words", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            fatalError("slate-words.json is missing from the app: run slate/ios/tools/gen-words.mjs")
        }
        return Lexicon(daily: file.daily, valid: Set(file.valid))
    }
}

enum Puzzle {
    /// Same formula as the website's getSeedForDate: YYYYMMDD × 377 + 12345.
    static func seed(_ day: DayKey) -> UInt64 {
        UInt64(day.year * 10000 + day.month * 100 + day.day) * 377 + 12345
    }

    /// The day's 8 words: the website's seeded shuffle (an LCG and Fisher–Yates), step for step.
    static func words(for day: DayKey, lexicon: Lexicon = .shared) -> [String] {
        let m: UInt64 = 4_294_967_296
        var state = seed(day) % m
        func random() -> Double {
            state = (state * 1_664_525 + 1_013_904_223) % m
            return Double(state) / Double(m)
        }
        var a = lexicon.daily
        var i = a.count - 1
        while i > 0 {
            let j = Int((random() * Double(i + 1)).rounded(.down))
            a.swapAt(i, j)
            i -= 1
        }
        return Array(a.prefix(Slate.wordCount))
    }

    /// Puzzle #1 was 2026-01-09.
    static func number(for day: DayKey) -> Int { Slate.launch.days(to: day) + 1 }
}
