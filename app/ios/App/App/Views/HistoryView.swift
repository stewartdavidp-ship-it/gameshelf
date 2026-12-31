import SwiftUI

struct HistoryView: View {
    @ObservedObject var model: HubModel

    var body: some View {
        let games = Self.games(model)
        HubScreen(model: model, tab: .history, items: games.map { .game($0.id) }, fallback: .day(Self.lastPlayed(model))) {
            HistoryList(model: model, games: games)
        }
    }

    /// The shelf, then any game with results that isn't on it.
    static func games(_ model: HubModel) -> [ShelfGame] {
        let extra = Set(model.history.results.map(\.gameId)).subtracting(model.shelf).sorted()
        return (model.shelf + extra).map(model.game)
    }

    /// The latest day with a result, for the right pane before anything is chosen.
    static func lastPlayed(_ model: HubModel) -> DayKey { model.history.results.map(\.day).max() ?? model.today }
}

/// The streaks, the calendar and the games: the list side of the History tab.
struct HistoryList: View {
    @ObservedObject var model: HubModel
    let games: [ShelfGame]
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    @Environment(\.chosenPage) private var chosen
    @State private var month = DayKey.today

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("History").font(.system(size: 34, weight: .heavy))
                        .accessibilityIdentifier("history-title")
                        .modifier(ClearOfWindowButtons())
                        .id("top")
                    HStack(spacing: 8) {
                        StatTile(value: "🔥 \(model.shelfStreak)", label: "shelf streak")
                        StatTile(value: "\(model.history.bestShelfStreak(today: model.today))", label: "best streak")
                        StatTile(value: "\(model.history.results.count)", label: "games played")
                    }
                    MonthCalendar(model: model, month: $month, marked: markedDay) { nav.choose(.day($0), in: .history) }
                        .id("calendar")
                    Text("Darker means more of your shelf played that day. Tap a day for its results.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                    Text("Your games").font(.headline).padding(.top, 6)
                    VStack(spacing: 0) {
                        ForEach(games) { g in
                            PageLink(page: .game(g.id), tab: .history) { GameRow(model: model, game: g) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("history-\(g.id)")
                                .id(HubPage.game(g.id).rowId)
                            Divider().overlay(Theme.line)
                        }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
                .reading(layout.listContentMax)
            }
            .refreshable { model.refresh() }
            .modifier(ListScroll(tab: .history, proxy: proxy))
        }
        .background(Theme.ink)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: daySheet) { day in DayView(model: model, day: day).presentationDetents([.medium, .large]).modifier(HoldsKeys()) }
        // The arrow keys can walk into another month.
        .onChange(of: markedDay, initial: true) { _, d in if let d, (d.year, d.month) != (month.year, month.month) { month = d } }
    }

    private var markedDay: DayKey? {
        if case .day(let d) = chosen { d } else { nil }
    }

    /// On a phone the chosen day is a sheet; on a wide screen it's in the right pane.
    private var daySheet: Binding<DayKey?> {
        Binding(get: { if !layout.twoPanes, case .day(let d) = nav.picks[.history] { d } else { nil } },
                set: { new in if !layout.twoPanes { nav.choose(new.map(HubPage.day), in: .history) } })
    }
}

extension DayKey: Identifiable { var id: String { description } }

struct GameRow: View {
    @ObservedObject var model: HubModel
    @Environment(\.chosenPage) private var chosen
    let game: ShelfGame

    var body: some View {
        let s = model.history.stats(for: game.id, today: model.today)
        HStack(spacing: 12) {
            GameIcon(game: game)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.name).font(.headline)
                Text(s.played == 0 ? "Not played yet" : "\(s.played) played · \(s.winPercent)% · streak \(s.current) (best \(s.best))")
                    .font(.footnote).foregroundStyle(Theme.muted)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .background { if chosen == .game(game.id) { RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.raised).padding(.horizontal, -8) } }
    }
}

/// A month, each day shaded by how much of the goal was played.
struct MonthCalendar: View {
    @ObservedObject var model: HubModel
    @Binding var month: DayKey
    /// The chosen day, or the one the keyboard is on.
    let marked: DayKey?
    let pick: (DayKey) -> Void

    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(month.date.formatted(.dateTime.month(.wide).year())).font(.headline)
                    .accessibilityIdentifier("month-title")
                Spacer()
                Button { step(-1) } label: { Image(systemName: "chevron.left").frame(width: 36, height: 32) }
                    .accessibilityLabel("Previous month").accessibilityIdentifier("month-prev")
                Button { step(1) } label: { Image(systemName: "chevron.right").frame(width: 36, height: 32) }
                    .accessibilityLabel("Next month").accessibilityIdentifier("month-next")
                    .disabled(isCurrentMonth)
            }
            .tint(Theme.lavender)
            let cols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(Array(weekdays.enumerated()), id: \.offset) { _, w in
                    Text(w).font(.caption2.weight(.semibold)).foregroundStyle(Theme.muted)
                }
                ForEach(0..<leadingBlanks, id: \.self) { _ in Color.clear.frame(height: 38) }
                ForEach(days, id: \.self) { d in cell(d) }
            }
        }
    }

    private func cell(_ d: DayKey) -> some View {
        let played = model.history.gamesPlayed(on: d).count
        let f = min(1, Double(played) / Double(max(1, model.goalCount)))
        let future = d > model.today
        return Button { pick(d) } label: {
            Text("\(d.day)")
                .font(.system(size: 12, weight: d == model.today ? .heavy : .medium))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 5).padding(.top, 3)
                .frame(height: 38)
                .foregroundStyle(f > 0.5 ? .white : Theme.muted)
                .background(shade(f), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(d == marked ? Theme.lavender : d == model.today ? Theme.gold : .clear, lineWidth: 2))
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel("\(d.date.formatted(date: .long, time: .omitted)): \(played) played")
        .accessibilityIdentifier("day-\(d)")
        .accessibilityAddTraits(d == marked ? .isSelected : [])
    }

    private func shade(_ f: Double) -> Color {
        if f <= 0 { return Theme.card }
        return Theme.violet.opacity(0.25 + 0.75 * f)
    }

    private var weekdays: [String] {
        let s = cal.veryShortWeekdaySymbols
        let first = cal.firstWeekday - 1
        return Array(s[first...] + s[..<first])
    }

    private var firstOfMonth: DayKey { DayKey(year: month.year, month: month.month, day: 1) }

    private var leadingBlanks: Int {
        let wd = cal.component(.weekday, from: firstOfMonth.date)
        return (wd - cal.firstWeekday + 7) % 7
    }

    private var days: [DayKey] {
        let n = cal.range(of: .day, in: .month, for: firstOfMonth.date)?.count ?? 30
        return (1...n).map { DayKey(year: month.year, month: month.month, day: $0) }
    }

    private var isCurrentMonth: Bool { month.year == model.today.year && month.month == model.today.month }

    private func step(_ by: Int) {
        Haptics.shared.select()
        let d = cal.date(byAdding: .month, value: by, to: firstOfMonth.date) ?? firstOfMonth.date
        month = DayKey(d)
    }
}

/// One day's results beside the calendar: a card for each game, in as many columns as fit.
struct DayPane: View {
    @ObservedObject var model: HubModel
    let day: DayKey
    @State private var sharing: ShareItems?

    var body: some View {
        let results = model.history.results(on: day)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    Text(day.date.formatted(date: .complete, time: .omitted)).font(.system(size: 28, weight: .heavy))
                    Spacer()
                    Button {
                        sharing = ShareItems(text: model.shareText(for: day), image: DayCard.render(model: model, day: day))
                    } label: { Label("Share", systemImage: "square.and.arrow.up") }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Share this day")
                        .accessibilityIdentifier("day-share")
                        .disabled(results.isEmpty)
                }
                if results.isEmpty { Text("Nothing played on this day.").foregroundStyle(Theme.muted) }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 260), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    ForEach(results) { r in
                        DayResult(game: model.game(r.gameId), result: r)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card()
                    }
                }
            }
            .padding(20)
            .reading(HubLayout.detailMax)
        }
        .background(Theme.ink)
        .sheet(item: $sharing) { s in ShareSheet(items: [s.text, s.image], link: URL(string: "https://gameshelf.co/")!).modifier(HoldsKeys()) }
        .accessibilityIdentifier("day-view")
    }
}

/// One result on a day: the game, how it went, its grid.
struct DayResult: View {
    let game: ShelfGame
    let result: ShelfResult

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            GameIcon(game: game, size: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack { Text(game.name).font(.headline); SourceTag(source: result.source) }
                Text((result.won ? "" : "✗ ") + result.summary + (result.mode.map { " · \($0)" } ?? ""))
                    .font(.subheadline).foregroundStyle(result.won ? Theme.good : Theme.bad)
                if let grid = result.grid, grid.count <= 80 { Text(grid).font(.system(size: 12)) }
            }
        }
    }
}

/// One day's results as a sheet, from a tap on the calendar on a phone.
struct DayView: View {
    @ObservedObject var model: HubModel
    let day: DayKey
    @State private var sharing: ShareItems?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let results = model.history.results(on: day)
                if results.isEmpty {
                    Text("Nothing played on this day.").foregroundStyle(Theme.muted)
                }
                ForEach(results) { r in
                    DayResult(game: model.game(r.gameId), result: r).listRowBackground(Theme.card)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .navigationTitle(day.date.formatted(date: .complete, time: .omitted))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("day-done") }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        sharing = ShareItems(text: model.shareText(for: day), image: DayCard.render(model: model, day: day))
                    } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel("Share this day")
                        .accessibilityIdentifier("day-share")
                        .disabled(model.history.results(on: day).isEmpty)
                }
            }
            .sheet(item: $sharing) { s in ShareSheet(items: [s.text, s.image], link: URL(string: "https://gameshelf.co/")!) }
        }
        .accessibilityIdentifier("day-view")
    }
}
