import Foundation

/// The game catalog: the copy built into the app (Resources/catalog.json, made from app/catalog.json by
/// tools/gen-data.mjs), replaced by the live https://gameshelf.co/app/catalog.json when the phone is online.
/// New games reach the app with the file, never with a new build.
enum CatalogSource {
    static let live = URL(string: "https://gameshelf.co/app/catalog.json")!

    static var cacheFile: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("catalog.json")
    }

    /// What the app has without the network: the last download, else the built-in copy.
    static func offline() -> [CatalogGame] {
        if let url = cacheFile, let data = try? Data(contentsOf: url), let games = decode(data), !games.isEmpty { return games }
        return bundled()
    }

    static func bundled() -> [CatalogGame] {
        guard let url = Bundle.main.url(forResource: "catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url) else { return [] }
        return decode(data) ?? []
    }

    /// The live file, saved for next time. Nil when offline or the file is broken (then the old copy stays).
    static func download() async -> [CatalogGame]? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GSOffline") { return nil }
        #endif
        var request = URLRequest(url: live, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let games = decode(data), !games.isEmpty else { return nil }
        if let url = cacheFile { try? data.write(to: url, options: .atomic) }
        return games
    }

    /// Entries without an id, name or link are skipped, as the website does.
    static func decode(_ data: Data) -> [CatalogGame]? {
        guard let file = try? JSONDecoder().decode(CatalogFile.self, from: data) else { return nil }
        var seen = Set<String>()
        return file.games.filter { !$0.id.isEmpty && !$0.name.isEmpty && !$0.url.isEmpty && seen.insert($0.id).inserted }
    }
}

/// "New since your last visit": the website's catalogStats/markVisited, which it never shows. The visit is marked when
/// the app goes to the background, so games stay "new" for the whole visit that first shows them.
enum Visits {
    private static let key = "lastVisit"

    static var lastVisit: Date? {
        let t = UserDefaults.standard.double(forKey: key)
        return t > 0 ? Date(timeIntervalSince1970: t) : nil
    }

    static func markVisited(_ now: Date = Date()) { UserDefaults.standard.set(now.timeIntervalSince1970, forKey: key) }

    /// Games added after the last visit. On the very first visit nothing is new.
    static func newGames(_ games: [CatalogGame], since last: Date?) -> [CatalogGame] {
        guard let last else { return [] }
        return games.filter { ($0.addedDate ?? .distantPast) > last }
    }
}
