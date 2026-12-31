import SwiftUI

struct MenuView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject private var reminders = Reminders.shared
    @Environment(\.dismiss) private var dismiss
    @State private var haptics = Haptics.shared.enabled

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Level", selection: Binding(get: { store.level }, set: { model.switchLevel($0) })) {
                        ForEach(Level.allCases) { Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("level")
                } header: { Text("Level") } footer: {
                    Text(levelFooter)
                }
                Section {
                    Button { model.newDaily(); dismiss() } label: { Label("Today’s board", systemImage: "calendar") }
                        .accessibilityIdentifier("play-daily")
                    Picker("Shortest solution", selection: $store.freeTarget) {
                        ForEach(3...Tables.get(store.level.rules).maxDist, id: \.self) { Text("\($0) moves").tag($0) }
                    }
                    .pickerStyle(.wheel)
                    .frame(height: 110)
                    .accessibilityIdentifier("free-length")
                    Button { model.newFree(); dismiss() } label: { Label("New free board, \(store.freeTarget) moves", systemImage: "shuffle") }
                        .accessibilityIdentifier("play-free")
                } header: { Text("Play") } footer: {
                    Text("Free boards don’t change your streak or the leaderboards.")
                }
                Section {
                    NavigationLink { HowToPlayView(model: model, close: { dismiss() }) } label: { Label("How to play", systemImage: "questionmark.circle") }
                        .accessibilityIdentifier("menu-how")
                    NavigationLink { StatsView(store: store) } label: { Label("Statistics", systemImage: "chart.bar") }
                        .accessibilityIdentifier("menu-stats")
                    Button { GameCenter.shared.showLeaderboards() } label: { Label("Leaderboards and achievements", systemImage: "trophy") }
                        .accessibilityIdentifier("menu-leaderboards")
                }
                Section {
                    Toggle("Haptics", isOn: $haptics).onChange(of: haptics) { _, v in Haptics.shared.enabled = v }
                        .accessibilityIdentifier("haptics-toggle")
                    Toggle("Daily reminder", isOn: Binding(get: { reminders.enabled }, set: { on in
                        Task {
                            if on { _ = await reminders.turnOn() } else { reminders.turnOff() }
                            await reminders.reschedule(playedToday: store.stats.playedDaily(GameModel.startDay), streak: store.stats.liveStreak())
                        }
                    }))
                    .accessibilityIdentifier("menu-reminder")
                    if reminders.enabled {
                        DatePicker("Time", selection: Binding(get: { reminders.time }, set: { t in
                            reminders.time = t
                            Task { await reminders.reschedule(playedToday: store.stats.playedDaily(GameModel.startDay), streak: store.stats.liveStreak()) }
                        }), displayedComponents: .hourAndMinute)
                    }
                } header: { Text("Settings") } footer: {
                    Text("Haptics include a crisp tick when a move takes you closer to home and a flat one when it takes you further. The reminder is set on this device and skipped on days you’ve played.")
                }
                Section {
                    NavigationLink { AboutView() } label: { Label("About Parity", systemImage: "info.circle") }
                        .accessibilityIdentifier("menu-about")
                }
            }
            .scrollContentBackground(.hidden)
            .background(ParityBackground())
            .navigationTitle("Menu")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("menu-done") } }
        }
    }

    private var levelFooter: String {
        switch store.level {
        case .starter: return "Starter: the Easy rules on short boards, \(Level.starterLadder.map(String.init).joined(separator: ", ")) moves, one step up per win."
        case .easy: return "Easy: the 5 can jump to the center from anywhere. The daily board runs from 10 moves on Monday to 26 on Sunday."
        case .hard: return "Hard: no 5 power. The daily board runs from 24 moves on Monday to 52 on Sunday."
        }
    }
}

struct StatsView: View {
    @ObservedObject var store: Store

    var body: some View {
        let s = store.stats
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 10) {
                    stat("\(s.played)", "Played"); stat("\(s.solved)", "Solved"); stat("\(s.perfect)", "Perfect")
                }
                HStack(spacing: 10) {
                    stat("\(s.liveStreak())", "Streak"); stat("\(s.maxStreak)", "Best streak")
                    stat(s.starterDone ? "Done" : "\(s.starterStep) of \(Level.starterLadder.count)", "Starter")
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("FINISHED BOARDS").font(Theme.label(11)).tracking(1).foregroundStyle(Theme.muted)
                    let most = max(1, s.dist.values.max() ?? 1)
                    ForEach(Stats.distRows, id: \.key) { r in
                        let n = s.dist[r.key] ?? 0
                        HStack {
                            Text(r.label).font(Theme.label(12)).foregroundStyle(Theme.ink).frame(width: 90, alignment: .leading)
                            GeometryReader { g in
                                RoundedRectangle(cornerRadius: 4).fill(n > 0 ? (r.key == "shown" ? Theme.accent : Theme.ok) : Color.white.opacity(0.08))
                                    .frame(width: max(20, g.size.width * CGFloat(n) / CGFloat(most)))
                                    .overlay(alignment: .trailing) { Text("\(n)").font(Theme.label(11)).foregroundStyle(Theme.bgDeep).padding(.trailing, 5) }
                            }
                            .frame(height: 20)
                        }
                    }
                }
                .padding(16).panel()
            }
            .padding(18)
        }
        .background(ParityBackground())
        .navigationTitle("Statistics")
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(Theme.numeral(26)).foregroundStyle(Theme.ink)
            Text(label).font(Theme.text(11.5, .semibold)).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 12).panel(14)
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
                Link("Parity on the web", destination: Parity.gameURL)
                Link("More games: Game Shelf", destination: URL(string: "https://gameshelf.co")!)
                Link("Privacy", destination: URL(string: "https://gameshelf.co/privacy/")!)
            } footer: {
                Text("Parity keeps your games on this device. It collects nothing, and has no sign-in or ads. Leaderboards are Apple's Game Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(ParityBackground())
        .navigationTitle("About Parity")
        .accessibilityIdentifier("about")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).accessibilityIdentifier("about-\(k.lowercased())") }
    }
}

struct HowToPlayView: View {
    @ObservedObject var model: GameModel
    let close: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                section("The goal", "Put the nine tiles in order, 1 2 3 / 4 5 6 / 7 8 9, in as few moves as you can. Par is the fewest possible.")
                rule("Odd", "1, 3, 5, 7, 9 move sideways", "Swap with the tile left or right of it, if the two differ by exactly 1.")
                rule("Even", "2, 4, 6, 8 move up and down", "Swap with the tile above or below it, if the two differ by exactly 1.")
                rule("Sum 10", "Partners trade from anywhere", "1 and 9, 2 and 8, 3 and 7, 4 and 6 swap across the whole board. They share a color.")
                rule("Easy", "The 5 jumps to the center", "From anywhere, trading with whatever is there. Starter and Easy only.")
                section("Moves from home", "The big number is the fewest moves left from where you stand. Your path shows it after every move; drag back along it to undo.")
                section("Don’t count tiles in place", "Five of nine home can still be 30 moves out. Sum-10 trades reach across the board and pull rows apart. Moves from home is the only honest score.")
                section("Watch the 5", "It has no partner and only steps sideways itself, so it changes rows only when a 4 or 6 moves it. Easy hands you that jump.")
                Button { close(); model.startLessons() } label: { Label("Play the lessons again", systemImage: "hand.draw") }
                    .buttonStyle(BigButton(primary: true)).accessibilityIdentifier("play-lessons")
            }
            .padding(20)
        }
        .background(ParityBackground())
        .navigationTitle("How to play")
    }

    private func section(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.text(17, .bold)).foregroundStyle(Theme.ok)
            Text(text).font(Theme.text(15)).foregroundStyle(Theme.ink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16).panel()
    }

    private func rule(_ tag: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(tag.uppercased()).font(Theme.label(10)).foregroundStyle(Theme.accent)
                .padding(.horizontal, 6).padding(.vertical, 3).overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(Theme.accent))
                .frame(width: 70, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(Theme.text(16, .bold)).foregroundStyle(Theme.ink)
                Text(text).font(Theme.text(14.5)).foregroundStyle(Theme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14).panel()
    }
}
