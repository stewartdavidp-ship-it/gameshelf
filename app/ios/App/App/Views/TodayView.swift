import SwiftUI

struct TodayView: View {
    @ObservedObject var model: HubModel

    var body: some View {
        let rows = model.shelf.map(HubPage.game)
        HubScreen(model: model, tab: .today, items: rows, fallback: rows.first) { TodayList(model: model) }
    }
}

/// Today's shelf and cards: the list side of the Today tab.
struct TodayList: View {
    @ObservedObject var model: HubModel
    @ObservedObject private var reminders = Reminders.shared
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    @State private var sharing: ShareItems?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    header.id("top")
                    ShelfView(model: model)
                        .padding(.top, 6).padding(.bottom, 12)
                    if showReminderAsk { reminderAsk }
                    if model.history.results.isEmpty { welcome }
                    ForEach(model.shelfGames) { g in GameCard(model: model, game: g).id(HubPage.game(g.id).rowId) }
                    if model.shelf.isEmpty { emptyShelf }
                    actions.padding(.top, 4)
                    Text("Results from Slate, Parity, Rungs and Quotle on this \(Device.name) appear here by themselves. For other games, copy the share text in the game, then tap Paste.")
                        .font(.footnote).foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
                .reading(layout.listContentMax)
            }
            .refreshable { model.refresh() }
            .modifier(ListScroll(tab: .today, proxy: proxy))
        }
        .background(Theme.ink)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sharing) { s in
            ShareSheet(items: [s.text, s.image], link: URL(string: "https://gameshelf.co/")!).presentationDetents([.medium, .large]).modifier(HoldsKeys())
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.today.date.formatted(.dateTime.weekday(.wide).month(.wide).day()).uppercased())
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.muted)
                Text("Today").font(.system(size: 34, weight: .heavy)).accessibilityIdentifier("today-title")
                streakLine
            }
            Spacer()
            GoalRing(done: model.shelfPlayedToday.count, goal: model.goalCount)
        }
        .padding(.top, 8)
        .modifier(ClearOfWindowButtons())
    }

    private var streakLine: some View {
        let left = model.leftToday.count
        let streak = model.shelfStreak
        var parts: [String] = []
        if streak > 0 { parts.append("🔥 \(streak)-day shelf streak") }
        parts.append(model.shelf.isEmpty ? "No games on your shelf" : left == 0 ? "Shelf done for today" : "\(left) left to play")
        return Text(parts.joined(separator: " · ")).font(.subheadline).foregroundStyle(Theme.muted)
            .accessibilityIdentifier("streak-line")
    }

    private var actions: some View {
        HStack(spacing: 8) {
            Button {
                sharing = ShareItems(text: model.shareText(for: model.today), image: DayCard.render(model: model, day: model.today))
            } label: {
                Label("Share my day", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(Theme.violet).controlSize(.large)
            .disabled(model.history.results(on: model.today).isEmpty)
            .accessibilityIdentifier("share-day")

            PasteButton(payloadType: String.self) { strings in
                let text = strings.joined(separator: "\n")
                Task { @MainActor in model.paste(text) }
            }
            .buttonBorderShape(.capsule)
            .tint(Theme.raised)
            .labelStyle(.titleAndIcon)
            .accessibilityIdentifier("paste")
        }
    }

    private var showReminderAsk: Bool {
        !reminders.asked && !reminders.enabled && model.history.results.contains { $0.source == "ios-app" }
    }

    private var reminderAsk: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Remind you in the evening?").font(.headline)
            Text("At 7:30 PM, only on days something on your shelf is still unplayed. Change the time in More.")
                .font(.subheadline).foregroundStyle(Theme.muted)
            HStack {
                Button("Yes, remind me") { Task { _ = await reminders.turnOn() } }
                    .buttonStyle(.borderedProminent).tint(Theme.violet)
                    .accessibilityIdentifier("reminder-yes")
                Button("Not now") { reminders.asked = true }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("reminder-no")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Welcome to Game Shelf").font(.headline)
            Text("Play Slate, Parity, Rungs or Quotle on this \(Device.name) and the result lands here on its own: no copying, no pasting. Every other daily game you log by pasting its share text.")
                .font(.subheadline).foregroundStyle(Theme.muted)
        }
        .card()
        .accessibilityIdentifier("welcome")
    }

    private var emptyShelf: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Your shelf is empty").font(.headline)
            Button("Find games in Discover") { nav.tab = .discover }
                .buttonStyle(.borderedProminent).tint(Theme.violet)
                .accessibilityIdentifier("empty-discover")
        }
        .card()
    }
}

/// How many of today's games are done, against the goal.
struct GoalRing: View {
    let done: Int
    let goal: Int

    var body: some View {
        let f = goal == 0 ? 0 : min(1, Double(done) / Double(goal))
        ZStack {
            Circle().stroke(Theme.line, lineWidth: 7)
            Circle().trim(from: 0, to: f)
                .stroke(f >= 1 ? Theme.good : Theme.lavender, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(.spring(duration: 0.6), value: f)
            Text("\(done)/\(goal)").font(.system(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
        }
        .frame(width: 62, height: 62)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(done) of \(goal) played today")
        .accessibilityIdentifier("goal-ring")
    }
}

/// One game on Today: its result, or Play.
struct GameCard: View {
    @ObservedObject var model: HubModel
    let game: ShelfGame

    var body: some View {
        let results = model.todayResults(game.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PageLink(page: .game(game.id), tab: .today) {
                    HStack(spacing: 12) {
                        GameIcon(game: game)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(title(results)).font(.headline).foregroundStyle(.white)
                                if let r = results.first { SourceTag(source: r.source) }
                            }
                            if results.isEmpty {
                                Text("Not played yet").font(.subheadline).foregroundStyle(Theme.muted)
                            } else {
                                ForEach(results) { r in
                                    (Text(r.won ? "Solved" : "Not solved").foregroundStyle(r.won ? Theme.good : Theme.bad).bold()
                                     + Text(" · " + detail(r)).foregroundStyle(Theme.muted))
                                        .font(.subheadline)
                                }
                            }
                        }
                        Spacer(minLength: 4)
                        if !results.isEmpty {
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Theme.muted)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("card-\(game.id)")
                if results.isEmpty {
                    Button("Play") { model.open(game.id) }
                        .buttonStyle(.borderedProminent).tint(Theme.violet).buttonBorderShape(.capsule)
                        .accessibilityIdentifier("play-\(game.id)")
                }
            }
            if let grid = results.first?.grid, grid.count <= 80 {
                Text(grid).font(.system(size: 13)).lineSpacing(1).padding(.leading, 52)
            }
        }
        .card()
        .chosenBorder(.game(game.id))
        .overlay(alignment: .topLeading) {
            if model.justArrived.contains(game.id) {
                RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.good, lineWidth: 2)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.4), value: model.justArrived)
    }

    private func title(_ results: [ShelfResult]) -> String {
        if let n = results.first?.puzzleNumber { return "\(game.name) #\(n)" }
        return game.name
    }

    private func detail(_ r: ShelfResult) -> String {
        var s = r.summary
        if let m = r.mode, m.hasSuffix(" daily") { s = m.replacingOccurrences(of: " daily", with: "").capitalized + " · " + s }
        if r.perfect, r.won { s += " ⭐" }
        return s
    }
}

/// Where a result came from: the game's app wrote it, or it was pasted.
struct SourceTag: View {
    let source: String
    var body: some View {
        Text(source == "paste" ? "pasted" : source == "ios-app" ? "from the app" : "from the web")
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Theme.lavender)
            .padding(.horizontal, 5).padding(.vertical, 1)
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.lavender.opacity(0.45), lineWidth: 1))
    }
}
