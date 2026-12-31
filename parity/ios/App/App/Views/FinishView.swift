import SwiftUI

struct FinishView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var sharing: ShareItems?

    var body: some View {
        if let g = model.game {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(eyebrow(g)).font(Theme.label(12)).tracking(1.4).foregroundStyle(Theme.muted).padding(.top, 24)
                    Text(g.headline).font(Theme.numeral(48)).foregroundStyle(g.won ? Theme.ok : Theme.accent)
                        .accessibilityIdentifier("headline")
                    Text(detail(g)).font(Theme.text(17)).foregroundStyle(Theme.muted)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("YOUR PATH HOME").font(Theme.label(11)).tracking(1).foregroundStyle(Theme.muted)
                        PathChart(dists: g.path, cursor: g.moves, par: g.par, color: g.won ? Theme.ok : Theme.accent, showCursor: false)
                            .frame(height: 90)
                    }
                    .padding(14).panel()

                    distribution(today: g.distRow).padding(14).panel()

                    if let s = model.suggestion { suggestionBox(s) }

                    if g.kind.isDaily {
                        VStack(spacing: 0) {
                            row("trophy.fill", Theme.ok, "Today’s leaderboard", standingDetail,
                                trailing: AnyView(Text(model.standing.map { "#\($0.rank) of \($0.players.formatted())" } ?? "")
                                    .font(Theme.text(15, .bold)).foregroundStyle(Theme.ok)))
                                .onTapGesture { GameCenter.shared.showLeaderboards() }
                                .accessibilityIdentifier("finish-leaderboard")
                            Divider().overlay(Theme.line)
                            row("flame.fill", .orange, streakTitle, "Best: \(store.stats.maxStreak) \(store.stats.maxStreak == 1 ? "day" : "days")",
                                trailing: AnyView(EmptyView()))
                            Divider().overlay(Theme.line)
                            row("books.vertical.fill", Color(hex: 0x8CB3D9),
                                model.savedForShelf ? "Saved for Game Shelf" : "Not saved for Game Shelf",
                                model.savedForShelf ? "Shows up there with no copying or pasting"
                                    : (g.won ? "This copy of the app can't reach Game Shelf's folder" : "Only solved boards go to Game Shelf"),
                                trailing: AnyView(Image(systemName: model.savedForShelf ? "checkmark" : "minus")
                                    .foregroundStyle(model.savedForShelf ? Theme.ok : Theme.muted)))
                                .accessibilityIdentifier("finish-shelf")
                            Divider().overlay(Theme.line)
                            row("alarm.fill", Color(hex: 0xA894F0), "Remind me tomorrow", reminderDetail,
                                trailing: AnyView(Toggle("", isOn: reminderBinding).labelsHidden().tint(Theme.ok)
                                    .accessibilityIdentifier("reminder-toggle")))
                        }
                        .panel()
                    }

                    if g.kind.isDaily && g.won {
                        Button {
                            sharing = ShareItems(text: model.shareText, image: ShareCard.render(game: g, streak: store.stats.streak))
                        } label: { Label("Share result", systemImage: "square.and.arrow.up") }
                            .buttonStyle(BigButton(primary: true)).accessibilityIdentifier("share")
                    }
                    if !g.kind.isDaily && !model.today.done {
                        Button { model.playToday() } label: { Label("Play today’s puzzle #\(model.today.number)", systemImage: "calendar") }
                            .buttonStyle(BigButton()).accessibilityIdentifier("finish-today")
                    }
                    if model.suggestion == nil {
                        Button { model.nextBoard() } label: { Text(model.nextBoardLabel) }
                            .buttonStyle(BigButton(primary: !(g.kind.isDaily && g.won))).accessibilityIdentifier("finish-next")
                    }
                    Button("Back to the board") { dismiss() }
                        .font(Theme.text(16, .semibold)).foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .keyboardShortcut(.cancelAction)
                        .accessibilityIdentifier("close-finish")
                }
                .padding(.horizontal, 20).padding(.bottom, 24)
            }
            .background(ParityBackground())
            .sheet(item: $sharing) { ShareSheet(items: [$0.image, $0.text], link: Parity.gameURL) }
            .onAppear { model.resultsShown() }
        }
    }

    private func eyebrow(_ g: Game) -> String {
        switch g.kind {
        case .daily: return "PARITY #\(g.puzzleNumber ?? 0) · \(g.rules.label.uppercased())"
        case .starter: return "STARTER"
        case .free: return "FREE BOARD · \(g.rules.label.uppercased())"
        case .lesson: return "LESSON"
        }
    }

    private func detail(_ g: Game) -> String {
        if g.shown { return "The shortest line from where you were was played for you. Par was \(g.par)." }
        var s = "\(g.moves) moves against a par of \(g.par)"
        s += g.overPar == 0 ? ": the shortest line there is." : ", \(g.overPar) more than the best possible."
        if g.kind.isStarter, store.stats.starterStep < Level.starterLadder.count {
            s += " Next up: \(Level.starterLadder[store.stats.starterStep]) moves."
        }
        return s
    }

    private func distribution(today: String) -> some View {
        let d = store.stats.dist
        let rows = Stats.distRows.filter { $0.key != "shown" || (d["shown"] ?? 0) > 0 || today == "shown" }
        let most = max(1, rows.map { d[$0.key] ?? 0 }.max() ?? 1)
        return VStack(alignment: .leading, spacing: 5) {
            Text("EVERY BOARD YOU’VE FINISHED").font(Theme.label(11)).tracking(1).foregroundStyle(Theme.muted)
            ForEach(rows, id: \.key) { r in
                let n = d[r.key] ?? 0, on = r.key == today
                HStack(spacing: 8) {
                    Text(r.label).font(Theme.label(11)).foregroundStyle(Theme.muted).frame(width: 78, alignment: .trailing)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(on ? (r.key == "shown" ? Theme.accent : Theme.ok) : Color.white.opacity(0.12))
                            .frame(width: n == 0 ? 0 : max(20, geo.size.width * CGFloat(n) / CGFloat(most)))
                            .overlay(alignment: .trailing) {
                                if n > 0 { Text("\(n)").font(Theme.label(11)).foregroundStyle(on ? Theme.bgDeep : Theme.ink).padding(.trailing, 5) }
                            }
                    }
                    .frame(height: 16)
                    Text(on ? "◀ this one" : "").font(Theme.label(10)).foregroundStyle(Theme.muted).frame(width: 66, alignment: .leading)
                }
            }
        }
    }

    private func suggestionBox(_ s: Suggestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(s.text).font(Theme.text(16)).foregroundStyle(Theme.ink)
            HStack(spacing: 10) {
                Button(s.yes) { model.acceptSuggestion() }.buttonStyle(BigButton(primary: true)).accessibilityIdentifier("suggest-yes")
                Button(s.no) { model.declineSuggestion() }.buttonStyle(BigButton()).accessibilityIdentifier("suggest-no")
            }
        }
        .padding(14).panel()
    }

    private var streakTitle: String {
        let n = store.stats.streak
        return n <= 1 ? (n == 1 ? "1-day streak" : "No streak right now") : "\(n)-day streak"
    }

    private var standingDetail: String {
        if !GameCenter.shared.signedIn { return "Sign in to Game Center to see where you placed" }
        guard model.standing != nil else { return "Game Center" }
        return "Game Center, today"
    }

    private var reminderDetail: String {
        let f = DateFormatter(); f.timeStyle = .short
        return "\(f.string(from: reminders.time)), only if you haven't played"
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { reminders.enabled }, set: { on in
            Task {
                if on { _ = await reminders.turnOn() } else { reminders.turnOff() }
                await reminders.reschedule(playedToday: true, streak: store.stats.streak)
            }
        })
    }

    private func row(_ symbol: String, _ color: Color, _ title: String, _ detail: String, trailing: AnyView) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 16)).foregroundStyle(color)
                .frame(width: 34, height: 34).background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.text(15, .semibold)).foregroundStyle(Theme.ink)
                Text(detail).font(Theme.text(12.5)).foregroundStyle(Theme.muted)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}
