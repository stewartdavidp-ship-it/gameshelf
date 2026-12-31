import SwiftUI

struct MenuView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    let openPast: () -> Void
    let replayTutorial: () -> Void
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var haptics = Haptics.shared.enabled

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { HowToPlayView() } label: { Label("How to play", systemImage: "questionmark.circle") }
                        .accessibilityIdentifier("menu-how")
                    Button(action: openPast) { Label("Past climbs", systemImage: "calendar") }
                        .accessibilityIdentifier("menu-past")
                    NavigationLink { StatsView(store: store) } label: { Label("Statistics", systemImage: "chart.bar") }
                        .accessibilityIdentifier("menu-stats")
                    Button { GameCenter.shared.showLeaderboards() } label: { Label("Leaderboards", systemImage: "trophy") }
                        .accessibilityIdentifier("menu-leaderboards")
                    Button { GameCenter.shared.showAchievements() } label: { Label("Achievements", systemImage: "rosette") }
                        .accessibilityIdentifier("menu-achievements")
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
                    Text("The reminder is set on this device. It's skipped on days you've already played.")
                }
                Section {
                    Button(action: replayTutorial) { Label("Replay the tutorial", systemImage: "graduationcap") }
                        .accessibilityIdentifier("menu-tutorial")
                    NavigationLink { AboutView() } label: { Label("About Rungs", systemImage: "info.circle") }
                        .accessibilityIdentifier("menu-about")
                }
            }
            .scrollContentBackground(.hidden)
            .background(NightBackground())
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
                    stat("\(s.winPercent)%", "Climbed")
                    stat("\(s.liveStreak())", "Streak")
                    stat("\(s.maxStreak)", "Best streak")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("TRIES TO CLIMB").font(.system(size: 12, weight: .bold)).tracking(1).foregroundStyle(Theme.muted)
                    let most = max(1, s.dist.values.max() ?? 1)
                    let today = s.history[DayKey.today.description]
                    ForEach(Stats.rows, id: \.self) { k in
                        let n = s.dist[k] ?? 0
                        let mine = today.map { ($0.won ? "\($0.tries)" : "X") == k } ?? false
                        HStack {
                            Text(k == "X" ? "Missed" : k).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.cream)
                                .frame(width: 56, alignment: .leading)
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: 4).fill(mine ? Theme.gold : n > 0 ? Theme.good : Color.white.opacity(0.08))
                                    .frame(width: max(18, g.size.width * CGFloat(n) / CGFloat(most)))
                                    .overlay(alignment: .trailing) {
                                        Text("\(n)").font(.system(size: 12, weight: .bold)).foregroundStyle(mine ? Theme.ink : .white).padding(.trailing, 5)
                                    }
                            }
                            .frame(height: 20)
                        }
                    }
                    if let avg = s.averageTries {
                        Text(String(format: "Average: %.1f tries", avg)).font(.system(size: 13)).foregroundStyle(Theme.muted).padding(.top, 4)
                    }
                }
                .padding(16).card()
                HStack(spacing: 10) {
                    stat("\(s.kindsClimbed.count)/\(Kind.allCases.count)", "Kinds climbed")
                    stat("\(store.practiceStats.played)", "Practice played")
                }
            }
            .padding(18)
        }
        .background(NightBackground())
        .navigationTitle("Statistics")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 26, weight: .heavy)).foregroundStyle(Theme.cream)
            Text(label).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).card()
        .accessibilityElement(children: .combine)
    }
}

struct AboutView: View {
    var body: some View {
        List {
            Section {
                row("Version", AppInfo.version)
                row("Build", AppInfo.build)
                row("Made by", "runMast")
            } footer: { Text("When you report a problem, please include the version and build.") }
            Section {
                Link("Rungs on the web", destination: Rungs.gameURL)
                Link("More games: Game Shelf", destination: URL(string: "https://gameshelf.co")!)
                Link("Privacy", destination: URL(string: "https://gameshelf.co/privacy/")!)
            } footer: {
                Text("Rungs keeps your games on this device. It collects nothing, and has no sign-in or ads. Leaderboards are Apple's Game Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(NightBackground())
        .navigationTitle("About Rungs")
        .accessibilityIdentifier("about")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).accessibilityIdentifier("about-\(k.lowercased())") }
    }
}

struct HowToPlayView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                section("The goal", "Pair the eight tiles into four pairs (most days, phrases), then stack them on the ladder from least at the bottom to most at the top. You have four tries.")
                section("Pairing", "Drag a word onto its partner, or tap two words. The pair lands on the lowest open rung. Hold a picture to see it bigger.")
                section("Moving rungs", "Drag a rung up or down to reorder it. Swipe it sideways to take it apart. Tap it to flip its two words.")
                section("Climbing", "Tap Climb to check. A cracked rung holds two words that belong with other partners. Once all four pairs hold, you'll see how many rungs are in the right place.")
                section("The hidden ladder", "One word in each phrase is a step on a ladder: PUPPY LOVE, FIFTEEN MINUTES, THIRTY SOMETHING, FORTY WINKS climb tennis scores. Some days it hides another way: the whole phrase, a scrambled word, initials, a word hidden inside, or letters across the gap.")
                section("Name it, or ask", "Once the pairs hold, you can name the ladder for free. Hold 💡 to see how today's ladder hides. Either one marks your result with 💡.")
            }
            .padding(20)
        }
        .background(NightBackground())
        .navigationTitle("How to play")
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.gold)
            Text(text).font(.system(size: 15)).foregroundStyle(Theme.cream)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).card()
    }
}

/// The first launch: three short cards, then a hands-on practice ladder (or straight to today's).
struct TutorialView: View {
    let start: () -> Void
    let skip: () -> Void
    @State private var page = 0

    private let pages: [(String, String, String)] = [
        ("Pair the words", "Eight tiles make four pairs, most days phrases. Drag a tile onto its partner, or tap two.", "link"),
        ("Climb least to most", "Stack the four pairs on the ladder, the smallest at the bottom. Tap Climb to check. Four tries.", "stairs"),
        ("Find the hidden ladder", "One word in each phrase is a step on a hidden ladder. Name it for free once your pairs hold.", "sparkles"),
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: pages[page].2).font(.system(size: 64)).foregroundStyle(Theme.gold)
                .contentTransition(.symbolEffect(.replace))
            Text(pages[page].0).font(Theme.title(30)).foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)
            Text(pages[page].1).font(.system(size: 17)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
            HStack(spacing: 8) {
                ForEach(0..<pages.count, id: \.self) { i in
                    Capsule().fill(i == page ? Theme.gold : Color.white.opacity(0.2)).frame(width: i == page ? 22 : 8, height: 8)
                }
            }
            GoldButton(title: page < pages.count - 1 ? "Next" : "Try a practice ladder") {
                if page < pages.count - 1 { withAnimation(.spring) { page += 1 }; Haptics.shared.select() } else { start() }
            }
            .accessibilityIdentifier("tutorial-next")
            .padding(.horizontal, 24)
            Button(page < pages.count - 1 ? "Skip" : "Skip to today's puzzle") { skip() }.foregroundStyle(Theme.muted)
                .accessibilityIdentifier("tutorial-skip")
                .padding(.bottom, 12)
        }
        .frame(maxWidth: 560)   // on an iPad, the cards keep a phone's reading width in the middle of the screen
        .frame(maxWidth: .infinity)
        .background(NightBackground())
    }
}
