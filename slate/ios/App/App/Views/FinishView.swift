import SwiftUI

struct FinishView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var sharing: ShareItems?

    var streakTitle: String {
        let n = store.stats.currentStreak
        return n == 0 ? "No streak right now" : n == 1 ? "1-day streak" : "\(n)-day streak"
    }
    var streakDetail: String {
        let best = store.stats.maxStreak
        if store.stats.currentStreak == 0 { return best > 0 ? "Best: \(best) \(best == 1 ? "day" : "days"). Solve tomorrow's to start again." : "Solve tomorrow's to start one." }
        return "Best: \(best) \(best == 1 ? "day" : "days")"
    }

    var body: some View {
        let game = model.game
        ScrollView {
            VStack(spacing: 0) {
                Text("SLATE #\(game.puzzleNumber) · \(game.won ? "ALL 8 SOLVED" : "\(game.wordsCompleted) OF 8")")
                    .font(.system(size: 14, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Theme.muted)
                    .padding(.top, 26)
                MiniGrid(game: game, cell: 15).rotationEffect(.degrees(-2)).padding(.vertical, 12)
                Text(game.won ? "\(game.score)" : "✗")
                    .font(.system(size: 66, weight: .black, design: .rounded))
                    .foregroundStyle(game.won ? Theme.chalk : Theme.bad)
                    .shadow(color: Theme.chalk.opacity(0.25), radius: 16)
                if let r = game.rating {
                    Text(r.emoji).font(.system(size: 28)).padding(.top, 2)
                    Text(r.name).font(.system(size: 15, weight: .heavy, design: .rounded)).tracking(2).foregroundStyle(Theme.gold)
                    Text(Rating.messages[r.key] ?? "").font(.system(size: 14, design: .rounded)).foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center).padding(.top, 2)
                } else {
                    Text(game.lossReason ?? "").font(.system(size: 14, design: .rounded)).foregroundStyle(Theme.muted)
                }
                Text("FINAL SCORE · LOWER IS BETTER")
                    .font(.system(size: 12, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Theme.muted).padding(.top, 10)

                VStack(spacing: 10) {
                    if game.practice {
                        row("clock.arrow.circlepath", .gray, "Practice game", "Doesn't change your stats or streak", trailing: AnyView(EmptyView()))
                    } else {
                        row("trophy.fill", Theme.good, "Today's leaderboard", standingDetail,
                            trailing: AnyView(Text(model.standing.map { "Top \($0.topPercent)%" } ?? "")
                                .font(.system(size: 14, weight: .bold, design: .rounded)).foregroundStyle(Theme.good)))
                            .onTapGesture { GameCenter.shared.showLeaderboards() }
                        row("flame.fill", .orange, streakTitle, streakDetail,
                            trailing: AnyView(EmptyView()))
                        row("books.vertical.fill", Color(red: 0.55, green: 0.7, blue: 0.85),
                            model.savedForShelf ? "Saved for Game Shelf" : "Not saved for Game Shelf",
                            model.savedForShelf ? "Shows up there with no copying or pasting" : "This copy of the app can't reach Game Shelf's folder",
                            trailing: AnyView(Image(systemName: model.savedForShelf ? "checkmark" : "exclamationmark.triangle")
                                .foregroundStyle(model.savedForShelf ? Theme.good : Theme.gold)))
                        row("alarm.fill", Color(red: 0.7, green: 0.6, blue: 0.95), "Remind me tomorrow", reminderDetail,
                            trailing: AnyView(Toggle("", isOn: reminderBinding).labelsHidden().tint(Theme.sage)
                                .accessibilityIdentifier("reminder-toggle")))
                    }
                }
                .padding(.top, 18)

                Button { sharing = ShareItems(text: model.shareText, image: ShareCard.render(game: game, streak: store.stats.currentStreak)) } label: {
                    Label("Share result", systemImage: "square.and.arrow.up")
                        .font(.system(size: 18, weight: .heavy, design: .rounded))
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.04))
                        .background(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .accessibilityIdentifier("share")
                .padding(.top, 16)

                Button("Back to the board") { dismiss() }
                    .keyboardShortcut(.cancelAction)   // Escape, on an iPad's keyboard
                    .font(.system(size: 16, weight: .semibold, design: .rounded)).foregroundStyle(Theme.muted)
                    .padding(.vertical, 14)
                    .accessibilityIdentifier("close-finish")
                if !game.practice { NextPuzzleCountdown().padding(.bottom, 20) }
            }
            .padding(.horizontal, 22)
        }
        .background(SlateBackground())
        .onAppear { model.resultsShown() }
        .sheet(item: $sharing) { ShareSheet(items: [$0.text, $0.image], link: Slate.gameURL) }
    }

    private var standingDetail: String {
        if !GameCenter.shared.signedIn { return "Sign in to Game Center to see where you placed" }
        guard let s = model.standing else { return "Game Center" }
        return "Game Center · \(s.players.formatted()) players"
    }

    private var reminderDetail: String {
        let f = DateFormatter(); f.timeStyle = .short
        return "\(f.string(from: reminders.time)), only if you haven't played"
    }

    private var reminderBinding: Binding<Bool> {
        Binding(get: { reminders.enabled }, set: { on in
            Task {
                if on { _ = await reminders.turnOn() } else { reminders.turnOff() }
                await reminders.reschedule(playedToday: true, streak: store.stats.currentStreak)
            }
        })
    }

    private func row(_ symbol: String, _ color: Color, _ title: String, _ detail: String, trailing: AnyView) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(color)
                .frame(width: 36, height: 36).background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 15, weight: .semibold, design: .rounded)).foregroundStyle(Theme.chalk)
                Text(detail).font(.system(size: 12.5, design: .rounded)).foregroundStyle(Theme.muted)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// The finished grid as colored squares, with no letters (nothing to spoil).
struct MiniGrid: View {
    let game: Game
    let cell: CGFloat
    var body: some View {
        VStack(spacing: cell * 0.2) {
            ForEach(0..<Slate.wordCount, id: \.self) { r in
                HStack(spacing: cell * 0.2) {
                    ForEach(0..<Slate.wordLength, id: \.self) { c in
                        RoundedRectangle(cornerRadius: cell * 0.25).fill(color(r, c)).frame(width: cell, height: cell)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
    private func color(_ r: Int, _ c: Int) -> Color {
        if !game.isSolved(r) && game.over { return Theme.bad.opacity(0.7) }
        return Slate.isVowel(game.answer(r)[c]) ? Theme.sageDeep : Theme.tile
    }
}
