import Foundation

/// Where the quotes come from, so new ones arrive without an app update.
///
/// 1. The app carries the website's own quote list and a copy of quotle.info's schedule feed (quotle-data.json), so it
///    plays with no connection from the first launch.
/// 2. When online it fetches the feed fresh, as the website does, and keeps it for next time. quotle.info locks past
///    days and the next 60, so today's quote is the same from either copy.
/// 3. The story after the game, and the "Popular mix-up!" names, come from quotle.info's record for each quote. The next
///    week's are saved ahead of time, so they work offline too.
@MainActor
final class QuoteSource: ObservableObject {
    static let shared = QuoteSource()

    @Published private(set) var library: Library
    @Published private(set) var stories: [Int: Story] = [:]

    private let builtIn: [Quote]
    private let contexts: [String: String]
    private let session: URLSession
    private var loading: [Int: Task<Story?, Never>] = [:]

    /// Debug builds can stay offline for the tap test (`-QuotleOffline`).
    nonisolated static var offline: Bool {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-QuotleOffline")
        #else
        return false
        #endif
    }

    init(bundle: Bundle = .main) {
        let file = Library.bundled(bundle)
        builtIn = file.builtIn
        contexts = file.contexts ?? [:]
        let config = URLSessionConfiguration.default
        config.requestCachePolicy = .reloadRevalidatingCacheData
        config.timeoutIntervalForRequest = 10
        session = URLSession(configuration: config)
        // The newer of the copy in the app and the last one fetched (an app update can bring a newer one).
        let saved = Self.savedFeed()
        let feed = [file.feed, saved].compactMap { $0 }.filter(\.isUsable)
            .max { ($0.lockedThrough ?? "") < ($1.lockedThrough ?? "") }
        library = Library(builtIn: builtIn, feed: feed, contexts: contexts)
        #if DEBUG
        // The tap test hands in a made-up quotle.info record, so "Popular mix-up!" can be tried with no network.
        if let json = ProcessInfo.processInfo.environment["QUOTLE_STORY_FIXTURE"],
           let s = try? JSONDecoder().decode(Story.self, from: Data(json.utf8)), let n = s.dayNumber {
            stories[n] = s
        }
        #endif
    }

    // MARK: The feed

    private static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Quotle")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }
    private static var feedFile: URL { folder.appendingPathComponent("feed.json") }

    private static func savedFeed() -> Feed? {
        guard let data = try? Data(contentsOf: feedFile) else { return nil }
        return try? JSONDecoder().decode(Feed.self, from: data)
    }

    /// Fetches the schedule fresh. A refused or broken answer changes nothing.
    func refresh() async {
        guard !Self.offline else { return }
        var req = URLRequest(url: Quotle.feedURL)
        req.cachePolicy = .reloadIgnoringLocalCacheData
        guard let (data, resp) = try? await session.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let feed = try? JSONDecoder().decode(Feed.self, from: data), feed.isUsable else { return }
        try? data.write(to: Self.feedFile, options: .atomic)
        if feed != library.feed { library = Library(builtIn: builtIn, feed: feed, contexts: contexts) }
    }

    // MARK: Stories

    private static var storyFolder: URL {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("Quotle/stories")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    /// The record for a quote: from memory, then the phone, then quotle.info. Nil when it can't be had.
    func story(for quote: Quote) async -> Story? {
        if let s = stories[quote.number] { return s }
        if let task = loading[quote.number] { return await task.value }
        let file = Self.storyFolder.appendingPathComponent("\(quote.number).json")
        if let data = try? Data(contentsOf: file), let s = Self.decode(data, for: quote) {
            stories[quote.number] = s
            return s
        }
        guard !Self.offline, let slug = library.quote(number: quote.number)?.slug ?? quote.slug else { return nil }
        let session = self.session
        let task = Task<Story?, Never> {
            guard let (data, resp) = try? await session.data(from: Quotle.recordURL(slug: slug)),
                  (resp as? HTTPURLResponse)?.statusCode == 200,
                  let s = Self.decode(data, for: quote) else { return nil }
            try? data.write(to: file, options: .atomic)
            return s
        }
        loading[quote.number] = task
        let s = await task.value
        loading[quote.number] = nil
        if let s { stories[quote.number] = s }
        return s
    }

    /// Guards against a slug that no longer points at this quote, as the website does.
    nonisolated private static func decode(_ data: Data, for quote: Quote) -> Story? {
        guard let s = try? JSONDecoder().decode(Story.self, from: data) else { return nil }
        if let n = s.dayNumber, n != quote.number { return nil }
        return s
    }

    /// Saves the stories for today and the next six days, so they're there with no connection.
    func prefetch(from day: DayKey, days: Int = 7) async {
        for offset in 0..<days {
            _ = await story(for: library.quote(for: day.adding(days: offset)))
        }
    }

    /// The people this quote is famously, wrongly credited to (a guess at one is a "Popular mix-up!").
    func mixups(for quote: Quote) -> [String] {
        stories[quote.number]?.mixupNames(for: quote, authors: library.authors) ?? []
    }

    /// The website's own short history of the author, for when quotle.info's story can't be had.
    func fallbackContext(for quote: Quote) -> String? { library.contexts[quote.author] ?? library.contexts[quote.name] }
}
