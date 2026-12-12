import Foundation
import SwiftUI

/// One game in catalog.json, the same file gameshelf.co/app reads. Data, not code: new games arrive with the file.
struct CatalogGame: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String?
    let url: String
    let publisher: String?
    let hasApp: Bool?
    let category: String?
    let description: String?
    let cadence: String?
    let minutes: Int?
    let platform: String?
    let addedAt: String?

    var link: URL? { URL(string: url) }
    var addedDate: Date? { addedAt.flatMap { ISO8601DateFormatter().date(from: $0) } }
    var isOriginal: Bool { Original.find(id) != nil }

    var shelfGame: ShelfGame {
        let o = Original.find(id)
        return ShelfGame(id: id, name: o?.name ?? name, icon: o?.icon ?? icon ?? "🎲",
                         color: o?.color ?? ShelfGame.color(for: id), url: link)
    }
}

struct CatalogFile: Codable {
    let schemaVersion: Int?
    let generatedAt: String?
    let games: [CatalogGame]
}

/// The shelf as the widget needs it (names and icons), written by the app whenever the shelf changes, since the widget
/// can't read the app's copy of the catalog.
enum ShelfSnapshot {
    struct Entry: Codable { let id: String; let name: String; let icon: String }

    static var file: URL? { SharedFolder.hub?.appendingPathComponent("shelf.json") }

    static func write(_ games: [ShelfGame]) {
        guard let url = file else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(games.map { Entry(id: $0.id, name: $0.name, icon: $0.icon) }).write(to: url, options: .atomic)
    }

    static func read() -> [ShelfGame] {
        let shelf = ShelfSettings.shelf
        let saved = (file.flatMap { try? Data(contentsOf: $0) }).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        return shelf.map { id in
            if let o = Original.find(id) { return ShelfGame(id: id, name: o.name, icon: o.icon, color: o.color, url: o.web) }
            let e = saved.first { $0.id == id }
            return ShelfGame(id: id, name: e?.name ?? id.capitalized, icon: e?.icon ?? "🎲", color: ShelfGame.color(for: id), url: nil)
        }
    }
}
