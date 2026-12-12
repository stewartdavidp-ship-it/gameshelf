import SwiftUI
import UIKit

struct ShareItems: Identifiable { let id = UUID(); let text: String; let image: UIImage }

/// iOS's own share sheet: every app the website had a button for (Messages, X, Threads, Mastodon …) is in it.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// The game's page. Facebook throws away any text an app hands it, so the "Try it:" line never reaches the post
    /// and nothing in it can be tapped. So Facebook, and only Facebook, gets this link alone: it makes a card from the
    /// page's preview picture that opens the game. Every other app gets the text and the picture as before, and the
    /// text already ends with the same link, so it is never given twice.
    var link: URL? = nil
    func makeUIViewController(context: Context) -> UIActivityViewController {
        guard let link else { return UIActivityViewController(activityItems: items, applicationActivities: nil) }
        let vc = UIActivityViewController(activityItems: items.map(NotForFacebook.init) + [OnlyForFacebook(link)], applicationActivities: nil)
        vc.excludedActivityTypes = [.addToReadingList]  // it would be offered for the link, and get nothing
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Facebook's own share extension and the system's older Facebook entry both have "facebook" in their name.
private func isFacebook(_ type: UIActivity.ActivityType?) -> Bool {
    type?.rawValue.localizedCaseInsensitiveContains("facebook") ?? false
}

/// The text or the picture, for every app but Facebook.
private final class NotForFacebook: NSObject, UIActivityItemSource {
    let item: Any
    init(_ item: Any) { self.item = item }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { item }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? nil : item
    }
}

/// The game's link, for Facebook only.
private final class OnlyForFacebook: NSObject, UIActivityItemSource {
    let url: URL
    init(_ url: URL) { self.url = url }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { url }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? url : nil
    }
}

/// The picture shared with a day: the shelf for that day, each game's result and grid, the streak.
struct DayCard: View {
    let title: String
    let rows: [(game: ShelfGame, result: ShelfResult)]
    let streak: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("📚 Game Shelf").font(.system(size: 26, weight: .black, design: .rounded))
                Spacer()
                Text(title).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(Theme.muted)
            }
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    Spine(game: row.game, played: true, arrived: false, index: i).scaleEffect(0.8, anchor: .bottom)
                        .frame(height: 92, alignment: .bottom)
                }
            }
            .padding(.horizontal, 6)
            .background(alignment: .bottom) { Plank().offset(y: 8) }
            .padding(.bottom, 10)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 12) {
                        GameIcon(game: row.game, size: 34)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("\(row.game.name)  ").font(.system(size: 18, weight: .bold))
                                + Text(row.result.won ? row.result.summary : "✗ \(row.result.summary)")
                                    .font(.system(size: 17, weight: .semibold)).foregroundStyle(row.result.won ? Theme.good : Theme.bad)
                            if let g = row.result.grid, g.count <= 60 { Text(g).font(.system(size: 13)) }
                        }
                    }
                }
            }
            HStack {
                if streak > 1 { Text("🔥 \(streak) days in a row").foregroundStyle(.orange) }
                Spacer()
                Text("gameshelf.co").foregroundStyle(Theme.muted)
            }
            .font(.system(size: 17, weight: .bold, design: .rounded))
        }
        .padding(30)
        .frame(width: 560)
        .background(LinearGradient(colors: [Color(red: 0.10, green: 0.11, blue: 0.27), Theme.ink], startPoint: .topLeading, endPoint: .bottomTrailing))
        .foregroundStyle(.white)
    }

    @MainActor static func render(model: HubModel, day: DayKey) -> UIImage {
        let results = model.history.results(on: day)
        let order = model.shelf + results.map(\.gameId).filter { !model.shelf.contains($0) }
        var rows: [(ShelfGame, ShelfResult)] = []
        for id in order { for r in results where r.gameId == id { rows.append((model.game(id), r)) } }
        let title = day.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        let card = DayCard(title: title, rows: rows.map { (game: $0.0, result: $0.1) }, streak: model.history.shelfStreak(today: day))
        let r = ImageRenderer(content: card.environment(\.colorScheme, .dark))
        r.scale = 2
        return r.uiImage ?? UIImage()
    }
}
