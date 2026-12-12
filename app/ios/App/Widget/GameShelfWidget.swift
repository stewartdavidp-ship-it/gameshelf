import SwiftUI
import WidgetKit

/// The home-screen and lock-screen widget: today's shelf, what's left, the streak. It reads the same shared folder as the
/// app. A game app can't ask Game Shelf's widget to refresh, so the widget looks again every 15 minutes, and at once
/// whenever Game Shelf itself is opened.
@main
struct GameShelfWidgets: WidgetBundle {
    var body: some Widget { TodayShelfWidget() }
}

struct ShelfEntry: TimelineEntry {
    let date: Date
    let games: [ShelfGame]
    let played: Set<String>
    let streak: Int

    var left: [ShelfGame] { games.filter { !played.contains($0.id) } }
    var done: Int { games.count - left.count }

    static func now(_ date: Date = Date()) -> ShelfEntry {
        let history = ShelfHistory.load()
        let today = DayKey(date)
        return ShelfEntry(date: date, games: ShelfSnapshot.read(), played: history.gamesPlayed(on: today),
                          streak: history.shelfStreak(today: today))
    }

    static let sample = ShelfEntry(date: Date(), games: Original.all.map {
        ShelfGame(id: $0.id, name: $0.name, icon: $0.icon, color: $0.color, url: $0.web)
    }, played: ["slate", "parity", "quotle"], streak: 12)
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> ShelfEntry { .sample }
    func getSnapshot(in context: Context, completion: @escaping (ShelfEntry) -> Void) {
        completion(context.isPreview ? .sample : .now())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<ShelfEntry>) -> Void) {
        let now = Date()
        let next = min(now.addingTimeInterval(15 * 60), Calendar.current.startOfDay(for: now.addingTimeInterval(86_400)))
        completion(Timeline(entries: [.now(now)], policy: .after(next)))
    }
}

struct TodayShelfWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayShelf", provider: Provider()) { entry in
            WidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(red: 0.07, green: 0.07, blue: 0.10) }
                .widgetURL(URL(string: "gameshelf://today"))
        }
        .configurationDisplayName("Today's shelf")
        .description("Which of today's games you've played, and what's left.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShelfEntry

    var body: some View {
        switch family {
        case .accessoryCircular:
            Gauge(value: Double(entry.done), in: 0...Double(max(1, entry.games.count))) {
                Image(systemName: "books.vertical")
            } currentValueLabel: { Text("\(entry.done)") }
                .gaugeStyle(.accessoryCircularCapacity)
        case .accessoryInline:
            Text(entry.left.isEmpty ? "📚 Shelf done · 🔥 \(entry.streak)" : "📚 \(entry.left.count) left · 🔥 \(entry.streak)")
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text("📚 \(entry.done) of \(entry.games.count) played").font(.headline)
                Text(leftText(limit: 2)).font(.caption).lineLimit(2)
                if entry.streak > 0 { Text("🔥 \(entry.streak) days").font(.caption2) }
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 6) {
                HStack { Text("📚").font(.title3); Spacer(); if entry.streak > 0 { Text("🔥 \(entry.streak)").font(.caption.bold()) } }
                Text("\(entry.done) of \(entry.games.count)").font(.system(size: 26, weight: .heavy, design: .rounded))
                Text(leftText(limit: 2)).font(.caption).foregroundStyle(.secondary).lineLimit(3)
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
        default:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("📚 Game Shelf").font(.subheadline.bold())
                    Spacer()
                    if entry.streak > 0 { Text("🔥 \(entry.streak)").font(.subheadline.bold()) }
                }
                HStack(spacing: 6) {
                    ForEach(entry.games.prefix(6)) { g in
                        Link(destination: URL(string: "gameshelf://play/\(g.id)")!) {
                            Text(g.icon).font(.system(size: 22))
                                .frame(width: 42, height: 42)
                                .background(g.color, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .opacity(entry.played.contains(g.id) ? 1 : 0.35)
                                .overlay(alignment: .topTrailing) {
                                    if entry.played.contains(g.id) {
                                        Image(systemName: "checkmark.circle.fill").font(.system(size: 13)).foregroundStyle(.black, .green).offset(x: 4, y: -4)
                                    }
                                }
                        }
                    }
                }
                Text(entry.games.isEmpty ? "Add games in Game Shelf." : "\(entry.done) of \(entry.games.count) · \(leftText(limit: 3))")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .foregroundStyle(.white)
        }
    }

    private func leftText(limit: Int) -> String {
        let left = entry.left.map(\.name)
        if left.isEmpty { return "Shelf done for today" }
        if left.count <= limit { return "Left: " + left.joined(separator: ", ") }
        return "Left: " + left.prefix(limit).joined(separator: ", ") + " +\(left.count - limit)"
    }
}
