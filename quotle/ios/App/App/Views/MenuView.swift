import SwiftUI

struct MenuView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var haptics = Haptics.shared.enabled
    @State private var pastDay = DayKey.today.adding(days: -1).date()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { HowToPlayView() } label: { Label("How to play", systemImage: "questionmark.circle") }
                        .accessibilityIdentifier("menu-how")
                    NavigationLink { StatsView(store: store) } label: { Label("Statistics", systemImage: "chart.bar") }
                        .accessibilityIdentifier("menu-stats")
                    Button { GameCenter.shared.showLeaderboards() } label: { Label("Leaderboards and achievements", systemImage: "trophy") }
                        .accessibilityIdentifier("menu-leaderboards")
                }
                Section {
                    DatePicker("Day", selection: $pastDay, in: Quotle.launch.date()...DayKey.today.adding(days: -1).date(),
                               displayedComponents: .date)
                        .accessibilityIdentifier("past-date")
                    Button {
                        model.startPractice(DayKey(pastDay)); dismiss()
                    } label: { Label("Play #\(model.library.quote(for: DayKey(pastDay)).number) as practice", systemImage: "clock.arrow.circlepath") }
                        .accessibilityIdentifier("start-practice")
                } header: { Text("Past quotes") } footer: {
                    Text("Practice games don't change your stats, streak, quills or leaderboards. \(store.practiceStats.played) played, \(store.practiceStats.won) won.")
                }
                Section {
                    Picker("Mode", selection: Binding(get: { store.mode }, set: { model.setMode($0) })) {
                        ForEach(Mode.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("mode")
                } header: { Text("Mode") } footer: {
                    Text(model.hasStarted && !model.game.over
                         ? "Today's game keeps \(model.game.mode.label). A change starts with your next game."
                         : "Easy: each miss takes non-matching people out of the list, and you get a fact after 2 misses and a place after 3. Hard: no help.")
                }
                Section {
                    Toggle("Haptics", isOn: $haptics).onChange(of: haptics) { _, v in Haptics.shared.enabled = v }
                        .accessibilityIdentifier("haptics-toggle")
                    Toggle("Daily reminder", isOn: Binding(get: { reminders.enabled }, set: { on in
                        Task {
                            if on { _ = await reminders.turnOn() } else { reminders.turnOff() }
                            await reminders.reschedule(playedToday: store.stats.lastPlayedDate == DayKey.today.description,
                                                       streak: store.stats.liveStreak())
                        }
                    }))
                    .accessibilityIdentifier("menu-reminder")
                    if reminders.enabled {
                        DatePicker("Time", selection: Binding(get: { reminders.time }, set: { t in
                            reminders.time = t
                            Task { await reminders.reschedule(playedToday: store.stats.lastPlayedDate == DayKey.today.description,
                                                              streak: store.stats.liveStreak()) }
                        }), displayedComponents: .hourAndMinute)
                    }
                } header: { Text("Settings") } footer: {
                    Text("The reminder is set on your \(Device.name). It's skipped on days you've already played. Hold the quote to hear it read aloud.")
                }
                Section {
                    NavigationLink { AboutView(quotePage: model.finishedQuotePage) } label: { Label("About Quotle", systemImage: "info.circle") }
                        .accessibilityIdentifier("menu-about")
                }
            }
            .scrollContentBackground(.hidden)
            .background(RoomBackground())
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("menu-done") } }
        }
    }
}

struct StatsView: View {
    @ObservedObject var store: Store

    var body: some View {
        let s = store.stats
        ScrollView {
            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    stat("\(s.gamesPlayed)", "Played")
                    stat("\(s.winPercent)%", "Won")
                    stat("\(s.liveStreak())", "Streak")
                    stat("\(s.maxStreak)", "Best streak")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("WINS BY TRIES").font(Theme.body(12, .bold)).tracking(1).foregroundStyle(Theme.muted)
                    let most = max(1, s.guessDistribution.values.max() ?? 1)
                    let today = s.history[DayKey.today.description]
                    ForEach(1...Quotle.tries, id: \.self) { k in
                        let n = s.guessDistribution["\(k)"] ?? 0
                        let mine = today?.won == true && today?.attempts == k
                        HStack {
                            Text("\(k)").font(Theme.body(14, .semibold)).foregroundStyle(Theme.text).frame(width: 18)
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: 4).fill(mine ? Theme.gold : n > 0 ? Theme.sage : Color.white.opacity(0.08))
                                    .frame(width: max(22, g.size.width * CGFloat(n) / CGFloat(most)))
                                    .overlay(alignment: .trailing) {
                                        Text("\(n)").font(Theme.body(12, .bold)).foregroundStyle(.white).padding(.trailing, 6)
                                    }
                            }
                            .frame(height: 22)
                        }
                    }
                }
                .padding(16).card()
                VStack(alignment: .leading, spacing: 8) {
                    Text("WINS BY ERA").font(Theme.body(12, .bold)).tracking(1).foregroundStyle(Theme.muted)
                    let eras = Theme.eras.filter { (s.periodWins[$0] ?? 0) > 0 }
                    if eras.isEmpty {
                        Text("Win a day to start filling this in. Win in \(GameCenter.eraGoal) different eras for the Every Era achievement.")
                            .font(Theme.body(14)).foregroundStyle(Theme.muted)
                    }
                    ForEach(eras, id: \.self) { e in
                        HStack {
                            Circle().fill(Theme.era(e)).frame(width: 10, height: 10)
                            Text(Theme.eraLabel(e)).font(Theme.body(14)).foregroundStyle(Theme.text)
                            Spacer()
                            Text("\(s.periodWins[e] ?? 0)").font(Theme.body(14, .semibold)).foregroundStyle(Theme.text)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16).card()
                HStack(spacing: 10) {
                    stat("\(store.quills)", "Quills")
                    stat("\(s.hardModeWins)", "Hard wins")
                    stat("\(s.mixupsSpotted)", "Mix-ups")
                }
            }
            .padding(18)
        }
        .background(RoomBackground())
        .navigationTitle("Statistics")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.serif(24)).foregroundStyle(Theme.text)
            Text(label).font(Theme.body(11.5, .semibold)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).card()
        .accessibilityElement(children: .combine)
    }
}

struct AboutView: View {
    /// The finished quote's page on quotle.info. Before you finish it stays nil, so this link can't give the answer away.
    var quotePage: URL? = nil

    var body: some View {
        List {
            Section {
                row("Version", AppInfo.version)
                row("Build", AppInfo.build)
                row("Made by", "runMast")
            } footer: { Text("When you report a problem, please include the version and build.") }
            Section {
                Link("Quotle on the web", destination: Quotle.gameURL)
                if let quotePage {
                    Link("Who really said today's quote: quotle.info", destination: quotePage)
                } else {
                    Link("Who really said it: quotle.info", destination: URL(string: "https://quotle.info")!)
                }
                Link("More games: Game Shelf", destination: URL(string: "https://gameshelf.co")!)
                Link("Privacy", destination: URL(string: "https://gameshelf.co/privacy/")!)
            } footer: {
                Text("Quotle keeps your games on this \(Device.name). It collects nothing, and has no sign-in or ads. It asks quotle.info for new quotes and their stories. Leaderboards are Apple's Game Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(RoomBackground())
        .navigationTitle("About Quotle")
        .accessibilityIdentifier("about")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).accessibilityIdentifier("about-\(k.lowercased())") }
    }
}

struct HowToPlayView: View {
    @Environment(\.wide) private var wide

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section("The goal", "Name who said today's quote. You have 4 tries. It's the same quote for everyone, and on gameshelf.co/quotle.")
                section("Each guess is a clue", "A wrong guess shows whether that person matches on gender, field (Literature, Speech, Science…) and era. What you've learned stays lit on the What You Know card.")
                section("Easy mode helps", "After each miss, people who can't be the answer leave the list. After 2 misses you get a fact about them, after 3 where they lived. Hard mode has none of that.")
                section("Popular mix-ups", "Some quotes get pinned on the wrong person all the time. Guess one of them and you're told so, with a clue, and it doesn't use a try.")
                section("Quills", "Win to earn quills: 3 for a first-try win, 2 for a second, 1 after that, and 1 more on a 7-day streak. Hold a clue button to spend them: the first letter costs 1, narrowing it to five people costs 2.")
                section("After the game", "Read the story behind the quote from quotle.info: where it really comes from and who it gets wrongly credited to. Hold the quote to hear it read aloud.")
                if wide {
                    section("With a keyboard", "Type a name and press Return to pick the first match, or move the pick with the up and down arrows. Press Return again to guess.")
                }
            }
            .padding(20)
        }
        .background(RoomBackground())
        .navigationTitle("How to play")
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.serif(18)).foregroundStyle(Theme.gold)
            Text(text).font(Theme.body(15)).foregroundStyle(Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).card()
    }
}

/// The first launch: three short cards, then play.
struct TutorialView: View {
    let done: () -> Void
    @State private var page = 0
    @Environment(\.wide) private var wide

    private var pages: [(String, String, String)] { [
        ("Who said it?", "One quote a day, the same for everyone. Name the person in 4 tries.", "quote.opening"),
        ("Every miss is a clue", "A wrong guess tells you if that person matches on gender, field and era. It all stays on the What You Know card.", "lightbulb.fill"),
        // Sideways on an iPad the list is always open, so there's no button to name.
        ("No typing", (wide ? "Pick a person" : "Tap Who Said It, then pick") + " from a list sorted by era. In Easy mode your clues take people out of it.", "hand.tap.fill"),
        ("Watch for mix-ups", "Guess someone a quote is famously misattributed to and you'll get a clue, free.", "exclamationmark.bubble.fill"),
    ] }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: pages[page].2).font(.system(size: 60)).foregroundStyle(Theme.gold)
                .contentTransition(.symbolEffect(.replace))
            Text(pages[page].0).font(Theme.serif(30)).foregroundStyle(Theme.text)
                .multilineTextAlignment(.center)
            Text(pages[page].1).font(Theme.body(17)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
            HStack(spacing: 8) {
                ForEach(0..<pages.count, id: \.self) { i in
                    Capsule().fill(i == page ? Theme.gold : Color.white.opacity(0.2)).frame(width: i == page ? 22 : 8, height: 8)
                }
            }
            Button {
                if page < pages.count - 1 { withAnimation(.spring) { page += 1 }; Haptics.shared.select() } else { done() }
            } label: {
                Text(page < pages.count - 1 ? "Next" : "Let's play").goldButton()
            }
            .accessibilityIdentifier("tutorial-next")
            .padding(.horizontal, 24)
            Button("Skip") { done() }.foregroundStyle(Theme.muted).accessibilityIdentifier("tutorial-skip")
                .padding(.bottom, 12)
        }
        .frame(maxWidth: 560)   // on an iPad the cards keep a phone's reading width, in the middle of the screen
        .frame(maxWidth: .infinity)
        .background(RoomBackground())
    }
}
