import SwiftUI

struct FinishView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @ObservedObject private var gameCenter = GameCenter.shared
    @Environment(\.dismiss) private var dismiss
    @State private var sharing: ShareItems?

    var streakTitle: String {
        let n = store.stats.currentStreak
        return n == 0 ? "No streak right now" : n == 1 ? "1-day streak" : "\(n)-day streak"
    }
    var streakDetail: String {
        let best = store.stats.maxStreak
        if store.stats.currentStreak == 0 { return best > 0 ? "Best: \(best) \(best == 1 ? "day" : "days"). Climb tomorrow's to start again." : "Climb tomorrow's to start one." }
        return "Best: \(best) \(best == 1 ? "day" : "days")"
    }

    var body: some View {
        content.onAppear { model.resultsShown() }
    }

    @ViewBuilder private var content: some View {
        let game = model.game
        ScrollView {
            VStack(spacing: 0) {
                Text(headline(game))
                    .font(.system(size: 13, weight: .bold)).tracking(1.5).foregroundStyle(Theme.muted)
                    .padding(.top, 26)
                Text(game.puzzle.stackName)
                    .font(Theme.title(32)).foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
                    .accessibilityIdentifier("answer-name")
                if let line = game.puzzle.ladder, !line.isEmpty {
                    Text(line).font(.system(size: 13.5)).foregroundStyle(Theme.goldDeep.opacity(0.95))
                        .multilineTextAlignment(.center).padding(.top, 4).padding(.horizontal, 10)
                }
                AnswerLadder(puzzle: game.puzzle).padding(.top, 16)
                Text(game.grid).font(.system(size: 24)).padding(.top, 14).accessibilityHidden(true)
                Text(resultLine(game))
                    .font(.system(size: 14)).foregroundStyle(Theme.muted).padding(.top, 4)

                VStack(spacing: 10) {
                    if game.tutorial {
                        row("graduationcap.fill", Theme.gold, "That's how Rungs works", "Every day there's a new ladder. Your stats start with today's.", trailing: AnyView(EmptyView()))
                    } else if game.practice {
                        row("clock.arrow.circlepath", .gray, "Practice game", "Doesn't change your stats, streak or leaderboards", trailing: AnyView(EmptyView()))
                    } else {
                        row("trophy.fill", Theme.goodText, "Today's leaderboard", standingDetail,
                            trailing: AnyView(Text(model.standing.map { "Top \($0.topPercent)%" } ?? "")
                                .font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.goodText)))
                            .onTapGesture { GameCenter.shared.showLeaderboards() }
                        row("flame.fill", .orange, streakTitle, streakDetail, trailing: AnyView(EmptyView()))
                        row("books.vertical.fill", Color(red: 0.55, green: 0.7, blue: 0.85),
                            model.savedForShelf ? "Saved for Game Shelf" : "Not saved for Game Shelf",
                            model.savedForShelf ? "Shows up there with no copying or pasting" : "This copy of the app can't reach Game Shelf's folder",
                            trailing: AnyView(Image(systemName: model.savedForShelf ? "checkmark" : "exclamationmark.triangle")
                                .foregroundStyle(model.savedForShelf ? Theme.goodText : Theme.gold)))
                        if game.won || reminders.enabled {
                            row("alarm.fill", Color(red: 0.7, green: 0.6, blue: 0.95), "Remind me tomorrow", reminderDetail,
                                trailing: AnyView(Toggle("", isOn: reminderBinding).labelsHidden().tint(Theme.good)
                                    .accessibilityIdentifier("reminder-toggle")))
                        }
                    }
                }
                .padding(.top, 18)

                if game.tutorial {
                    GoldButton(title: "Play today's puzzle", symbol: "arrow.right") { dismiss(); model.backToToday() }
                        .accessibilityIdentifier("play-today-finish")
                        .padding(.top, 16)
                } else {
                    Button { sharing = ShareItems(text: model.shareText, image: ShareCard.render(game: game, streak: model.shareStreak)) } label: {
                        Label("Share result", systemImage: "square.and.arrow.up")
                            .font(.system(size: 18, weight: .heavy))
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .foregroundStyle(Theme.ink)
                            .background(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .accessibilityIdentifier("share")
                    .padding(.top, 16)
                }

                Button("Back to the ladder") { dismiss() }
                    .font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.muted)
                    .padding(.vertical, 14)
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("close-finish")
                if game.counts { NextPuzzleCountdown().padding(.bottom, 20) }
            }
            .padding(.horizontal, 22)
        }
        .background(NightBackground())
        .sheet(item: $sharing) { ShareSheet(items: [$0.text, $0.image], link: Rungs.gameURL) }
    }

    private func headline(_ g: Game) -> String {
        let name = g.tutorial ? "PRACTICE LADDER" : "RUNGS #\(g.puzzleNumber)"
        return "\(name) · " + (g.won ? "CLIMBED IN \(g.tries)" : "OUT OF TRIES")
    }

    private func resultLine(_ g: Game) -> String {
        if !g.won { return "Here's how it climbs, top rung first." }
        return "Solved in \(g.tries) \(g.tries == 1 ? "try" : "tries")" + (g.usedHelp ? ", with a hint." : ".")
    }

    private var standingDetail: String {
        if !gameCenter.signedIn { return "Sign in to Game Center to see where you placed" }
        guard let s = model.standing else { return "Game Center · fewest tries" }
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
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.cream)
                Text(detail).font(.system(size: 12.5)).foregroundStyle(Theme.muted)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// The solved ladder, top rung first, each step lit (the website's answerLadderHTML).
struct AnswerLadder: View {
    let puzzle: Puzzle

    var body: some View {
        VStack(spacing: 8) {
            ForEach(Array(puzzle.order.enumerated().reversed()), id: \.offset) { _, pi in
                HStack(spacing: 8) {
                    PhraseText(words: puzzle.phrase(pi, lit: true), size: 16)
                    if let m = puzzle.marks?[pi] {
                        Text("→ \(m)").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.goodText)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 42)
                .padding(.horizontal, 12)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.good, Theme.goodDeep], startPoint: .top, endPoint: .bottom)))
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(alignment: .center) {
            HStack {
                RoundedRectangle(cornerRadius: 5).fill(Theme.rail).frame(width: 9)
                Spacer()
                RoundedRectangle(cornerRadius: 5).fill(Theme.rail).frame(width: 9)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("answer-ladder")
    }
}

/// On an iPad a sheet is a tall card; this one is short, so the card shrinks to it. An iPhone goes by the sheet's detents.
private struct CardToFit: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 18.0, *) {
            content.presentationSizing(.form.fitted(horizontal: false, vertical: true))
        } else {
            content
        }
    }
}

/// The question that opens once all four pairs hold: what is the hidden ladder? Free.
struct LadderQuestionView: View {
    @ObservedObject var model: GameModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let g = model.game
        VStack(alignment: .leading, spacing: 10) {
            Text(g.ladderFound ? "Ladder: \(g.puzzle.stackName)" : "All four pairs hold.")
                .font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.cream)
            Text(g.ladderFound ? "Now put the lowest at the bottom and climb."
                 : "The lit words climb a hidden ladder. What is it?")
                .font(.system(size: 14.5)).foregroundStyle(Theme.muted)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                ForEach(g.choiceOrder, id: \.self) { c in
                    let wrong = g.wrongChoices.contains(c)
                    let right = g.ladderFound && c == 0
                    Button { model.guessLadder(c) } label: {
                        Text(g.choiceNames[c])
                            .font(.system(size: 15, weight: .bold))
                            .strikethrough(wrong)
                            .lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 56)
                            .padding(.horizontal, 6)
                            .foregroundStyle(right ? Theme.ink : Theme.cream)
                            .background(right ? AnyShapeStyle(Theme.gold) : AnyShapeStyle(Color.white.opacity(0.07)),
                                        in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .opacity(wrong ? 0.35 : 1)
                    }
                    .disabled(wrong || g.ladderFound)
                    .accessibilityIdentifier("choice-\(c)")
                }
            }
            .padding(.top, 4)
            Text("Guessing is free. It doesn't use a try. Naming it marks your result with 💡.")
                .font(.system(size: 12)).foregroundStyle(Theme.muted)
                .frame(maxWidth: .infinity).padding(.top, 4)
        }
        .padding(22)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(red: 0.11, green: 0.105, blue: 0.125).ignoresSafeArea())
        .background {
            // Escape on a hardware keyboard closes the question; a swipe or a tap outside does it by touch.
            Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true)
        }
        .modifier(CardToFit())
        .accessibilityIdentifier("ladder-question")
    }
}

