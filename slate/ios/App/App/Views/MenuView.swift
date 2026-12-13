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
                    NavigationLink { TutorialView(replay: true) } label: { Label("How to play", systemImage: "questionmark.circle") }
                        .accessibilityIdentifier("menu-how")
                    NavigationLink { StatsView(store: store) } label: { Label("Statistics", systemImage: "chart.bar") }
                        .accessibilityIdentifier("menu-stats")
                    Button { GameCenter.shared.showLeaderboards() } label: { Label("Leaderboards and achievements", systemImage: "trophy") }
                        .accessibilityIdentifier("menu-leaderboards")
                }
                Section {
                    DatePicker("Puzzle", selection: $pastDay, in: Slate.launch.date()...DayKey.today.adding(days: -1).date(),
                               displayedComponents: .date)
                        .accessibilityIdentifier("past-date")
                    Button {
                        model.startPractice(DayKey(pastDay)); dismiss()
                    } label: { Label("Play #\(Puzzle.number(for: DayKey(pastDay))) as practice", systemImage: "clock.arrow.circlepath") }
                        .accessibilityIdentifier("start-practice")
                } header: { Text("Past puzzles") } footer: {
                    Text("Practice games don't change your stats, streak or leaderboards. \(store.practiceStats.played) played, \(store.practiceStats.won) solved.")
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
                         : "Easy: a solved word's consonants appear free in the other words. Hard: they don't, so every consonant counts.")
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
                    Text("The reminder is set on your phone. It's skipped on days you've already played.")
                }
                Section {
                    NavigationLink { AboutView() } label: { Label("About Slate", systemImage: "info.circle") }
                        .accessibilityIdentifier("menu-about")
                }
            }
            .scrollContentBackground(.hidden)
            .background(SlateBackground())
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
                    stat("\(s.winPercent)%", "Solved")
                    stat("\(s.liveStreak())", "Streak")
                    stat("\(s.maxStreak)", "Best streak")
                }
                HStack(spacing: 10) {
                    stat(s.bestScore.map(String.init) ?? "–", "Best score")
                    stat(s.averageScore.map { String(format: "%.1f", $0) } ?? "–", "Average")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("RATINGS").font(.system(size: 12, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Theme.muted)
                    let most = max(1, s.ratingDistribution.values.max() ?? 1)
                    ForEach(Rating.keys, id: \.self) { k in
                        let n = s.ratingDistribution[k] ?? 0
                        HStack {
                            Text(k).font(.system(size: 13, weight: .medium, design: .rounded)).foregroundStyle(Theme.chalk)
                                .frame(width: 92, alignment: .leading)
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: 4).fill(n > 0 ? Theme.sage : Color.white.opacity(0.08))
                                    .frame(width: max(18, g.size.width * CGFloat(n) / CGFloat(most)))
                                    .overlay(alignment: .trailing) {
                                        Text("\(n)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.white).padding(.trailing, 5)
                                    }
                            }
                            .frame(height: 20)
                        }
                    }
                }
                .padding(16).card()
            }
            .padding(18)
        }
        .background(SlateBackground())
        .navigationTitle("Statistics")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 26, weight: .heavy, design: .rounded)).foregroundStyle(Theme.chalk)
            Text(label).font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(Theme.muted)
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
                Link("Slate on the web", destination: Slate.gameURL)
                Link("More games: Game Shelf", destination: URL(string: "https://gameshelf.co")!)
                Link("Privacy", destination: URL(string: "https://gameshelf.co/privacy/")!)
            } footer: {
                Text("Slate keeps your games on this phone. It collects nothing, and has no sign-in or ads. Leaderboards are Apple's Game Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(SlateBackground())
        .navigationTitle("About Slate")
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
                section("The goal", "Find all 8 five-letter words. The vowels are filled in. Lower score is better.")
                section("Guessing", "Tap a square, then a letter. Tap a letter you placed to erase it. When a word is full, it's checked. A made-up word just clears, at no cost. A real word that's wrong adds 1 point (below).")
                section("What adds points", "A real word that's wrong, or a letter clue (hold a letter until the gold ring fills, and it shows in every word). Each one adds 1 point to every word you haven't solved yet. Word Cost, at the top, shows what the next word you solve will add.")
                section("Solve early", "Words you solve before any mistakes or clues score 0.")
                section("Easy mode", "Solve a word and its letters show up in the other words for free. Hard mode doesn't do that.")
                section("The limit", "The game ends at 50 points, or as soon as you can't finish under 50.")
            }
            .padding(20)
        }
        .background(SlateBackground())
        .navigationTitle("All the rules")
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(Theme.gold)
            Text(text).font(.system(size: 15, design: .rounded)).foregroundStyle(Theme.chalk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).card()
    }
}

/// The first launch: three short cards, then play.
/// The four intro cards. On first launch they open full screen (with Skip); from the menu's How to play they
/// replay inside the menu, with a link to the full rules instead of Skip.
struct TutorialView: View {
    var replay = false
    var done: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    private func finish() { if replay { dismiss() } else { done() } }

    private let pages: [(String, String, String)] = [
        ("Find 8 words", "Eight five-letter words, the same for everyone today. The vowels are filled in for you.", "square.grid.3x3.fill"),
        ("Lower score wins", "A wrong word or a letter clue adds 1 point to every word you haven't solved yet. So solve words early.", "arrow.down.circle.fill"),
        ("Tap to guess, hold for a clue", "Tap a square, then a letter. Tap it again to erase. A made-up word costs nothing. Hold a letter to show it in every word: that's a clue.", "hand.tap.fill"),
        ("Easy mode helps", "Solve a word and its letters show up in the other words for free. Hard mode doesn't do that.", "sparkles"),
    ]

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            Image(systemName: pages[page].2).font(.system(size: 64)).foregroundStyle(Theme.gold)
                .contentTransition(.symbolEffect(.replace))
            Text(pages[page].0).font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(Theme.chalk)
                .multilineTextAlignment(.center)
            Text(pages[page].1).font(.system(size: 17, design: .rounded)).foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center).padding(.horizontal, 30)
            Spacer()
            HStack(spacing: 8) {
                ForEach(0..<pages.count, id: \.self) { i in
                    Capsule().fill(i == page ? Theme.gold : Color.white.opacity(0.2)).frame(width: i == page ? 22 : 8, height: 8)
                }
            }
            Button {
                if page < pages.count - 1 { withAnimation(.spring) { page += 1 }; Haptics.shared.select() } else { finish() }
            } label: {
                Text(page < pages.count - 1 ? "Next" : (replay ? "Got it" : "Let's play"))
                    .font(.system(size: 18, weight: .heavy, design: .rounded))
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.04))
                    .background(Theme.gold, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityIdentifier("tutorial-next")
            .padding(.horizontal, 24)
            Group {
                if replay {
                    NavigationLink("All the rules") { HowToPlayView() }.accessibilityIdentifier("tutorial-rules")
                } else {
                    Button("Skip") { done() }.accessibilityIdentifier("tutorial-skip")
                }
            }
            .foregroundStyle(Theme.muted).padding(.bottom, 12)
        }
        .frame(maxWidth: 560)   // on an iPad, the cards keep a phone's reading width in the middle of the screen
        .frame(maxWidth: .infinity)
        .background(SlateBackground())
    }
}
