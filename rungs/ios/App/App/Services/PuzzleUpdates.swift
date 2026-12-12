import Foundation

/// Keeps the puzzles current. They live in one file on the website, gameshelf.co/rungs/puzzles.json, so adding puzzles
/// is a website publish, not an App Store update. The app downloads the file when it opens or comes back to the front,
/// keeps the last good copy for when it's offline, and uses the copy built into the app until it has one.
enum PuzzleUpdates {
    static var url: URL {
        #if DEBUG
        // -RungsPuzzlesURL <url>: download a test copy instead (debug builds only).
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-RungsPuzzlesURL"), i + 1 < args.count, let u = URL(string: args[i + 1]) { return u }
        #endif
        return URL(string: "https://gameshelf.co/rungs/puzzles.json")!
    }

    /// The last good download.
    static var savedFile: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("rungs-puzzles.json")
    }

    /// Automatic tests pin a day (-RungsDay) and must get the built-in puzzles too, so a download can't change the
    /// board under them. Unit tests never download.
    static var enabled: Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        return !args.contains("-RungsDay") && !args.contains("-RungsOffline") && NSClassFromString("XCTestCase") == nil
        #else
        return true
        #endif
    }

    /// The book to start with: the last download, unless the built-in copy is further along (an app update can bring
    /// a newer one), or there is no good download yet.
    static func startingBook(bundle: Bundle = .main) -> PuzzleBook {
        let built = PuzzleBook.load(from: bundle)
        guard enabled, let data = try? Data(contentsOf: savedFile), let saved = PuzzleBook.decode(data),
              supersedes(saved, built) else { return built }
        return saved
    }

    /// Whether `new` may replace `old`: it has at least as many puzzles and schedule parts. A shorter list is an old
    /// copy (a cache, or a download from before an app update), never what the website has now.
    static func supersedes(_ new: PuzzleBook, _ old: PuzzleBook) -> Bool {
        new.puzzles.count >= old.puzzles.count && new.schedule.count >= old.schedule.count
    }

    @MainActor private static var lastCheck: Date?

    /// Downloads the file (at most every 15 minutes) and, when it's good and differs from the book in use, saves it,
    /// uses it, and tells the game (GameModel.puzzlesChanged). Fails quietly: the book in use stays.
    @MainActor
    static func refresh(_ model: GameModel, now: Date = Date()) async {
        guard enabled else { return }
        if let last = lastCheck, now.timeIntervalSince(last) < 15 * 60 { return }
        lastCheck = now
        let request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData, timeoutInterval: 20)
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let book = PuzzleBook.decode(data) else { return }
        _ = adopt(book, data: data, model: model)
    }

    /// Takes a downloaded book when it may replace the one in use. Returns whether it did.
    @MainActor
    static func adopt(_ book: PuzzleBook, data: Data, model: GameModel?) -> Bool {
        let current = PuzzleBook.shared
        guard book != current, supersedes(book, current) else { return false }
        let file = savedFile
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: file, options: .atomic)
        PuzzleBook.shared = book
        model?.puzzlesChanged()
        return true
    }
}
