import SwiftUI
import UIKit

struct ShareItems: Identifiable { let id = UUID(); let text: String; let image: UIImage }

/// iOS's own share sheet: every app the website had a button for (Messages, X, Threads, Mastodon …) is in it.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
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
