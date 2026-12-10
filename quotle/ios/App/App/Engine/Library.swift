import Foundation

/// Quotle's fixed rules and addresses, the same as gameshelf.co/quotle (quotle/index.html).
enum Quotle {
    static let tries = 4
    static let launch = DayKey(year: 2026, month: 1, day: 26)
    static let gameURL = URL(string: "https://gameshelf.co/quotle/")!
    /// The Game Shelf app opens the game at gameshelf-quotle://today (servicehouse ios-apps.md section 11).
    static let scheme = "gameshelf-quotle"
    static func isTodayURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == scheme && (url.host?.lowercased() ?? "today") == "today"
    }
    static let feedURL = URL(string: "https://quotle.info/data/game/feed.json")!
    static func recordURL(slug: String) -> URL {
        URL(string: "https://quotle.info/data/quotes/\(slug.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? slug).json")!
    }
    static func pageURL(slug: String) -> URL { URL(string: "https://quotle.info/who-said/\(slug)/?from=game")! }
    static func authorURL(slug: String) -> URL { URL(string: "https://quotle.info/authors/\(slug)/?from=game")! }
}

/// A calendar day on the phone's own clock. The quote changes at local midnight, as on the website.
struct DayKey: Hashable, Codable, Comparable, CustomStringConvertible, Sendable {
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

    /// Calendar days from `self` to `other` (positive when `other` is later), by date parts: the website's
    /// calendarDaysBetween, which no time zone or daylight saving can shift.
    func days(to other: DayKey) -> Int {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let a = utc.date(from: DateComponents(year: year, month: month, day: day))!
        let b = utc.date(from: DateComponents(year: other.year, month: other.month, day: other.day))!
        return Int((b.timeIntervalSince(a) / 86_400).rounded())
    }

    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    static func < (a: DayKey, b: DayKey) -> Bool { (a.year, a.month, a.day) < (b.year, b.month, b.day) }
}

/// One quote, as the website's `quotes` holds it. `number` is the quote's own index ("Quote #625").
struct Quote: Codable, Equatable, Hashable, Sendable {
    let number: Int
    let text: String
    let author: String
    let gender: String
    let category: String
    let period: String
    let difficulty: Int
    let hint: String?
    let location: String?
    let year: String?
    var slug: String?
    var authorSlug: String?
    /// The person's name as the game lists it, when the data spells them another way too ("C. S. Lewis" and
    /// "C.S. Lewis" in quotle.info's feed). Not saved: Library sets it. The daily order still reads `author`, as the website does.
    var person: String?
    /// Who said it, as you guess and see it.
    var name: String { person ?? author }

    enum CodingKeys: String, CodingKey {
        case number = "index", text, author, gender, category, period, difficulty, hint, location, year, slug, authorSlug
    }

    /// The text as shown: the website drops a final period.
    var shownText: String { text.hasSuffix(".") ? String(text.dropLast()) : text }
}

/// quotle.info's published schedule (https://quotle.info/data/game/feed.json): from `from`, day k plays the quote
/// numbered `days[k]`. Past days and the next 60 are locked there, so a saved copy gives the same answer as a fresh one.
struct Feed: Codable, Equatable, Sendable {
    let version: Int
    let from: String
    let lockedThrough: String?
    let days: [Int]
    let quotes: [Quote]

    var isUsable: Bool { version == 1 && DayKey(string: from) != nil && !days.isEmpty && !quotes.isEmpty }
}

/// Every quote the game can play and every person you can guess, with the website's daily order.
/// Built from the site's own quote list plus quotle.info's feed, exactly as the site's applyGameFeed does it.
final class Library: @unchecked Sendable {
    /// Before this day the website used its first rule (file order), kept so old days don't change.
    static let spreadFrom = DayKey(year: 2026, month: 10, day: 12)
    static let spreadFromPosition = 258
    static let authorGap = 14
    static let feedFrom = DayKey(year: 2026, month: 10, day: 15)

    let quotes: [Quote]
    /// How many quotes are the site's own (the rest came from the feed). Days before the feed are counted over these only.
    let baseCount: Int
    let feed: Feed?
    /// Everyone you can guess, A to Z.
    let authors: [String]
    private let position: [Int: Int]
    private let firstQuote: [String: Int]
    private let categories: [String: Set<String>]
    let contexts: [String: String]

    init(builtIn: [Quote], feed: Feed?, contexts: [String: String] = [:]) {
        var quotes = builtIn
        var position: [Int: Int] = [:]
        for (i, q) in quotes.enumerated() { position[q.number] = i }
        let usable = feed.flatMap { $0.isUsable ? $0 : nil }
        if let usable {
            for fq in usable.quotes {
                if let at = position[fq.number] {
                    quotes[at].slug = fq.slug
                    quotes[at].authorSlug = fq.authorSlug
                } else {
                    quotes.append(fq)
                    position[fq.number] = quotes.count - 1
                }
            }
        }
        // One name per person: spellings that differ only in spaces, dots or accents ("C. S. Lewis", "C.S. Lewis")
        // become the first one in the list, so the person is listed once and either spelling is the right answer.
        var spelling: [String: String] = [:]
        for i in quotes.indices {
            let key = Library.personKey(quotes[i].author)
            if let first = spelling[key] {
                if first != quotes[i].author { quotes[i].person = first }
            } else {
                spelling[key] = quotes[i].author
            }
        }
        self.quotes = quotes
        self.baseCount = builtIn.count
        self.feed = usable
        self.position = position
        self.contexts = contexts
        var first: [String: Int] = [:]
        var cats: [String: Set<String>] = [:]
        for (i, q) in quotes.enumerated() {
            if first[q.name] == nil { first[q.name] = i }
            cats[q.name, default: []].insert(q.category)
        }
        firstQuote = first
        categories = cats
        authors = first.keys.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// Letters and digits only, accents folded, lower case: "C. S. Lewis" and "C.S. Lewis" give the same key.
    static func personKey(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
        let key = String(folded.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
        return key.isEmpty ? name : key
    }

    struct DataFile: Decodable { let builtIn: [Quote]; let feed: Feed?; let contexts: [String: String]? }

    /// The copy carried in the app (quotle-data.json, made by tools/gen-quotes.mjs).
    static func bundled(_ bundle: Bundle = .main) -> DataFile {
        guard let url = bundle.url(forResource: "quotle-data", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(DataFile.self, from: data) else {
            fatalError("quotle-data.json is missing from the app: run quotle/ios/tools/gen-quotes.mjs")
        }
        return file
    }

    func quote(number: Int) -> Quote? { position[number].map { quotes[$0] } }

    /// What the game knows about a person: the website reads their FIRST quote in the list for gender and era.
    func profile(of author: String) -> Quote? { firstQuote[author].map { quotes[$0] } }

    /// Whether any of this person's quotes is in `category` (the website's rule for people like Einstein or MLK).
    func author(_ author: String, hasCategory category: String) -> Bool { categories[author]?.contains(category) ?? false }

    // MARK: The daily order (the website's quoteIndexForDate)

    /// The day's quote. `calendar` is the phone's: the first rule's day count depends on its time zone, as on the website.
    func quote(for day: DayKey, calendar: Calendar = .current) -> Quote { quotes[position(for: day, calendar: calendar)] }

    func position(for day: DayKey, calendar: Calendar = .current) -> Int {
        if day < Library.spreadFrom { return legacyPosition(day, calendar: calendar) }
        if let p = feedPosition(day) { return p }
        return spreadPosition(day)
    }

    /// The first rule, file order from launch. It counts milliseconds between local midnights and rounds down, so it
    /// runs a day behind during daylight saving. The website does that too, and old days must not move.
    private func legacyPosition(_ day: DayKey, calendar: Calendar) -> Int {
        func midnight(_ d: DayKey) -> Date { calendar.startOfDay(for: d.date(calendar: calendar)) }
        let ms = (midnight(day).timeIntervalSince(midnight(Quotle.launch)) * 1000).rounded()
        let days = Int((ms / 86_400_000).rounded(.down))
        return ((days % baseCount) + baseCount) % baseCount
    }

    private func feedPosition(_ day: DayKey) -> Int? {
        guard let feed, day >= Library.feedFrom, let from = DayKey(string: feed.from) else { return nil }
        let k = from.days(to: day)
        guard k >= 0, k < feed.days.count else { return nil }
        return position[feed.days[k]]
    }

    // MARK: The spread order (from 2026-10-12, when there's no feed day)

    private struct Plan { var first: [Int]; var cycles: [[Int]]; var lastPlayed: [Int] }
    private var plan: Plan?
    private let lock = NSLock()

    private func spreadPosition(_ day: DayKey) -> Int {
        lock.lock(); defer { lock.unlock() }
        if plan == nil {
            let all = Array(0..<baseCount)
            let recent = Array(all[(Library.spreadFromPosition - Library.authorGap)..<Library.spreadFromPosition])
            let first = spreadOrder(Array(all[Library.spreadFromPosition...]), recent: recent, stopWhenStuck: true)
            plan = Plan(first: first, cycles: [], lastPlayed: recent + first)
        }
        let k = Library.spreadFrom.days(to: day)
        if k < plan!.first.count { return plan!.first[k] }
        let n = baseCount
        let pass = (k - plan!.first.count) / n
        while plan!.cycles.count <= pass {
            let next = spreadOrder(Array(0..<n), recent: Array(plan!.lastPlayed.suffix(Library.authorGap)), stopWhenStuck: false)
            plan!.cycles.append(next)
            plan!.lastPlayed = next
        }
        return plan!.cycles[pass][(k - plan!.first.count) % n]
    }

    /// Categories get days in proportion to their size, evenly spaced; an author never repeats within `authorGap` days
    /// unless nothing else is left (with `stopWhenStuck`, stop there instead). Step for step the website's spreadOrder.
    private func spreadOrder(_ pool: [Int], recent: [Int], stopWhenStuck: Bool) -> [Int] {
        var left = pool
        var played = recent
        var total: [String: Double] = [:], placed: [String: Double] = [:]
        for i in left {
            for key in ["c:" + quotes[i].category, "a:" + quotes[i].author] {
                total[key, default: 0] += 1
                placed[key] = 0
            }
        }
        func pace(_ key: String) -> Double { (placed[key]! + 0.5) / total[key]! }
        func before(_ i: Int, _ j: Int) -> Bool {
            let c = pace("c:" + quotes[i].category) - pace("c:" + quotes[j].category)
            return c != 0 ? c < 0 : pace("a:" + quotes[i].author) < pace("a:" + quotes[j].author)
        }
        var out: [Int] = []
        while !left.isEmpty {
            let recentAuthors = Set(played.suffix(Library.authorGap).map { quotes[$0].author })
            var pick = -1
            for strict in [true, false] {
                for (pos, i) in left.enumerated() where (!strict || !recentAuthors.contains(quotes[i].author)) {
                    if pick < 0 || before(i, left[pick]) { pick = pos }
                }
                if pick >= 0 { break }
                if stopWhenStuck { return out }
            }
            let chosen = left.remove(at: pick)
            placed["c:" + quotes[chosen].category]! += 1
            placed["a:" + quotes[chosen].author]! += 1
            out.append(chosen)
            played.append(chosen)
        }
        return out
    }
}
