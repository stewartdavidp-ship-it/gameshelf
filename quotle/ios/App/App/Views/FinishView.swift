import SwiftUI

/// After the game: the answer pressed in with a wax seal, how you did, and the story behind the quote from quotle.info.
struct FinishView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var sharing: ShareItems?
    @State private var pressed = false

    var body: some View {
        let game = model.game
        let s = store.stats
        ScrollView {
            VStack(spacing: 0) {
                Text("QUOTLE #\(game.quote.number) · \(game.won ? "GOT IT IN \(game.attempts)" : game.gaveUp ? "GAVE UP" : "NOT THIS TIME")")
                    .font(Theme.body(13, .bold)).tracking(1).foregroundStyle(Theme.muted)
                    .padding(.top, 26)
                seal(game).padding(.top, 14)
                Text(game.quote.name).font(Theme.serif(28)).foregroundStyle(Theme.gold)
                    .multilineTextAlignment(.center).padding(.top, 10)
                    .accessibilityIdentifier("answer")
                Text("\(game.quote.category) · \(game.quote.period == "Ancient" ? "Ancient times" : "The \(game.quote.period)")")
                    .font(Theme.body(14)).foregroundStyle(Theme.muted).padding(.top, 2)
                Text("\u{201C}\(game.quote.shownText)\u{201D}")
                    .font(Theme.serif(16, .medium).italic()).foregroundStyle(Theme.text.opacity(0.85))
                    .multilineTextAlignment(.center).padding(.top, 12).padding(.horizontal, 6)

                if game.practice {
                    row("clock.arrow.circlepath", .gray, "Practice game", "Doesn't change your stats, streak or quills").padding(.top, 18)
                } else {
                    HStack(spacing: 8) {
                        stat("\(s.gamesPlayed)", "Played")
                        stat("\(s.winPercent)%", "Won")
                        stat("\(s.currentStreak)", "Streak")
                        stat(model.quillsEarned > 0 ? "+\(model.quillsEarned)" : "\(store.quills)", model.quillsEarned > 0 ? "Quills" : "Quills left")
                    }
                    .padding(.top, 18)
                }

                StorySection(model: model).padding(.top, 18)

                if !game.practice {
                    VStack(spacing: 10) {
                        row("trophy.fill", Theme.good, "Today's leaderboard", standingDetail,
                            trailing: AnyView(Text(model.standing.map { "Top \($0.topPercent)%" } ?? "")
                                .font(Theme.body(14, .bold)).foregroundStyle(Theme.good)))
                            .onTapGesture { GameCenter.shared.showLeaderboards() }
                            .accessibilityIdentifier("standing")
                        row("books.vertical.fill", Color(red: 0.55, green: 0.7, blue: 0.85),
                            model.savedForShelf ? "Saved for Game Shelf" : "Not saved for Game Shelf",
                            model.savedForShelf ? "Shows up there with no copying or pasting" : "This copy of the app can't reach Game Shelf's folder",
                            trailing: AnyView(Image(systemName: model.savedForShelf ? "checkmark" : "exclamationmark.triangle")
                                .foregroundStyle(model.savedForShelf ? Theme.good : Theme.gold)))
                        if game.won || reminders.asked || reminders.enabled {
                            row("alarm.fill", Color(red: 0.7, green: 0.6, blue: 0.95), "Remind me tomorrow", reminderDetail,
                                trailing: AnyView(Toggle("", isOn: reminderBinding).labelsHidden().tint(Theme.sage)
                                    .accessibilityIdentifier("reminder-toggle")))
                        }
                    }
                    .padding(.top, 18)
                }

                Button { sharing = ShareItems(text: model.shareText, image: ShareCard.render(game: game, streak: store.stats.currentStreak)) } label: {
                    Label("Share result", systemImage: "square.and.arrow.up").goldButton()
                }
                .accessibilityIdentifier("share")
                .padding(.top, 18)

                Button("Back to the quote") { dismiss() }
                    .font(Theme.body(16, .medium)).foregroundStyle(Theme.muted)
                    .padding(.vertical, 14)
                    .accessibilityIdentifier("close-finish")
                if !game.practice { NextQuoteCountdown().padding(.bottom, 20) }
            }
            .padding(.horizontal, 20)
        }
        .background(RoomBackground())
        // Always in reach, however far down the story you've read (David, 2026-12-09: the only way out was at the very bottom).
        .overlay(alignment: .topTrailing) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 15, weight: .bold)).foregroundStyle(Theme.text)
                    .frame(width: 34, height: 34).background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(Theme.line, lineWidth: 1))
            }
            .padding(.top, 14).padding(.trailing, 16)
            .accessibilityLabel("Close the story")  // not "Close": the tap test finds the share sheet's Close by that name
            .accessibilityIdentifier("finish-x")
        }
        .sheet(item: $sharing) { ShareSheet(items: [$0.text, $0.image], link: Quotle.gameURL) }
        .onAppear { model.resultsShown() }
        .onAppear { withAnimation(.spring(response: 0.35, dampingFraction: 0.5).delay(0.15)) { pressed = true } }
    }

    /// The wax seal: pressed in on a win, cracked gray on a loss.
    private func seal(_ game: Game) -> some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: game.won ? [Color(red: 0.84, green: 0.31, blue: 0.31), Color(red: 0.56, green: 0.15, blue: 0.15)]
                                                     : [Color(red: 0.42, green: 0.38, blue: 0.36), Color(red: 0.25, green: 0.22, blue: 0.21)],
                                     center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: 52))
                .shadow(color: (game.won ? Theme.wine : .black).opacity(0.55), radius: 14, y: 6)
            Circle().strokeBorder(.white.opacity(0.12), lineWidth: 5).padding(6)
            Text(Monogram.initial(game.quote.name)).font(Theme.serif(36)).foregroundStyle(Color(red: 0.95, green: 0.83, blue: 0.75))
        }
        .frame(width: 88, height: 88)
        .scaleEffect(pressed ? 1 : 1.6)
        .opacity(pressed ? 1 : 0)
        .accessibilityHidden(true)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.serif(22)).foregroundStyle(Theme.text)
            Text(label.uppercased()).font(Theme.body(10, .semibold)).tracking(0.8).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10).card()
        .accessibilityElement(children: .combine)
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

    private func row(_ symbol: String, _ color: Color, _ title: String, _ detail: String, trailing: AnyView = AnyView(EmptyView())) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(color)
                .frame(width: 36, height: 36).background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(Theme.body(15, .semibold)).foregroundStyle(Theme.text)
                Text(detail).font(Theme.body(12.5)).foregroundStyle(Theme.muted)
            }
            Spacer()
            trailing
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .card()
        .accessibilityElement(children: .combine)
    }
}

/// The story behind the quote, read natively: quotle.info's research when it can be had, else the website's own
/// short history of the author.
struct StorySection: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let quote = model.game.quote
        VStack(alignment: .leading, spacing: 14) {
            if let story = model.story {
                if !story.isVerified {
                    callout(story.rightPerson(quote) ? "🧐 Right person, but not quite these words"
                                                     : "🧐 " + (Rich.text(story.answer?.label ?? "").isEmpty ? "The attribution is disputed" : Rich.text(story.answer!.label!)),
                            story.answer?.sourceLine)
                } else if let line = story.answer?.sourceLine {
                    section("📜 Where it comes from", [line])
                }
                if let check = story.misattribution, check.intro != nil || !(check.items ?? []).isEmpty {
                    section("🔀 " + (Rich.text(check.heading ?? "").isEmpty ? "The fact-check" : Rich.text(check.heading!)),
                            [check.intro].compactMap { $0 } + (check.items ?? []).map { item in
                                (item.who.map { "<strong>\($0)</strong>" } ?? "") + (item.tag.map { " <em>(\($0))</em>" } ?? "")
                                    + (item.who != nil || item.tag != nil ? " — " : "") + (item.why ?? "")
                            })
                }
                if let ctx = story.context, !ctx.lead.isEmpty {
                    section("💬 " + (Rich.text(ctx.heading ?? "").isEmpty ? "The story behind it" : Rich.text(ctx.heading!)), ctx.lead)
                }
                if let bio = story.author?.bio {
                    section("👤 About " + (Rich.text(story.author?.name ?? "").isEmpty ? quote.name : Rich.text(story.author!.name!)), [bio])
                }
                if let slug = quote.slug ?? model.library.quote(number: quote.number)?.slug {
                    Link(destination: Quotle.pageURL(slug: slug)) {
                        Label("Sources on quotle.info", systemImage: "magnifyingglass")
                            .font(Theme.body(15, .semibold)).foregroundStyle(Theme.gold)
                    }
                    .accessibilityIdentifier("quotle-info-link")
                }
            } else if model.storyLoading {
                HStack(spacing: 10) { ProgressView(); Text("Finding the story…").foregroundStyle(Theme.muted) }
            } else if let ctx = model.source.fallbackContext(for: quote) {
                section("💡 About \(quote.name)", ctx.components(separatedBy: "\n\n"), plain: true)
                Text("Connect to the internet for the full story from quotle.info.").font(Theme.body(12.5)).foregroundStyle(Theme.muted)
            } else {
                Text("The full story from quotle.info shows here when you're online.").font(Theme.body(14)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("story")
    }

    private func section(_ title: String, _ paragraphs: [String], plain: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(Theme.serif(17)).foregroundStyle(Theme.gold)
            ForEach(Array(paragraphs.enumerated()), id: \.offset) { _, p in
                Text(plain ? AttributedString(p) : Rich.attributed(p))
                    .font(Theme.body(15)).foregroundStyle(Theme.text.opacity(0.9)).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .tint(Theme.gold)
            }
        }
    }

    private func callout(_ title: String, _ line: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.body(15, .bold)).foregroundStyle(Theme.text)
            if let line { Text(Rich.attributed(line)).font(Theme.body(14.5)).foregroundStyle(Theme.text.opacity(0.9)).tint(Theme.gold) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.gold.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .leading) { Rectangle().fill(Theme.gold).frame(width: 4) }
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
