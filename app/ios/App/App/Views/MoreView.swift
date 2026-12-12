import SwiftUI

struct MoreView: View {
    @ObservedObject var model: HubModel
    @ObservedObject private var reminders = Reminders.shared
    let toTop: Int
    let goDiscover: () -> Void
    @State private var haptics = Haptics.shared.enabled
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                Form {
                    Section {
                        NavigationLink { EditShelfView(model: model, goDiscover: goDiscover) } label: {
                            LabeledContent("Your shelf", value: "\(model.shelf.count) games")
                        }
                        .accessibilityIdentifier("more-shelf")
                        Stepper(value: Binding(get: { model.goalCount }, set: { model.setGoal($0) }), in: 1...max(1, max(model.shelf.count, model.goalCount))) {
                            LabeledContent("Daily goal", value: "\(model.goalCount) games")
                        }
                        .accessibilityIdentifier("goal-stepper")
                    } header: { Text("Shelf").id("top") }

                    Section {
                        Toggle("Evening reminder", isOn: Binding(get: { reminders.enabled }, set: { on in
                            if on { Task { if !(await reminders.turnOn()) { model.toast = "Notifications are off for Game Shelf in Settings." } } }
                            else { reminders.turnOff() }
                        }))
                        .accessibilityIdentifier("reminder-toggle")
                        if reminders.enabled {
                            DatePicker("Time", selection: Binding(get: { reminders.time }, set: { reminders.time = $0; model.refresh(animate: false) }),
                                       displayedComponents: .hourAndMinute)
                                .accessibilityIdentifier("reminder-time")
                        }
                    } footer: { Text("Only on days something on your shelf is still unplayed.") }

                    Section {
                        Toggle("Haptics", isOn: $haptics)
                            .onChange(of: haptics) { _, on in Haptics.shared.enabled = on; Haptics.shared.select() }
                            .accessibilityIdentifier("haptics-toggle")
                        Button {
                            if !GameCenter.shared.show() { model.toast = "Signing in to Game Center. If nothing opens, sign in from the Settings app." }
                        } label: { Label("Game Center", systemImage: "trophy") }
                            .accessibilityIdentifier("more-gamecenter")
                    }

                    Section {
                        Link(destination: feedbackURL) { Label("Send feedback", systemImage: "envelope") }
                            .accessibilityIdentifier("more-feedback")
                        NavigationLink { AboutView() } label: { Label("About Game Shelf", systemImage: "info.circle") }
                            .accessibilityIdentifier("more-about")
                        Link(destination: URL(string: "https://gameshelf.co/privacy/")!) { Label("Privacy", systemImage: "hand.raised") }
                            .accessibilityIdentifier("more-privacy")
                    }

                    Section {
                        Button("Reset Game Shelf", role: .destructive) { confirmReset = true }
                            .accessibilityIdentifier("more-reset")
                    } footer: { Text("Clears pasted results and settings. Each game keeps its own results.") }
                }
                .scrollContentBackground(.hidden)
                .background(Theme.ink)
                .modifier(ScrollTop(trigger: toTop, proxy: proxy))
            }
            .navigationTitle("More")
            .confirmationDialog("Reset Game Shelf?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset", role: .destructive) { model.reset() }
                    .accessibilityIdentifier("reset-confirm")
            } message: {
                Text("Pasted results and your shelf go back to the start. Results the game apps saved stay.")
            }
        }
    }

    private var feedbackURL: URL {
        let subject = "Game Shelf for iPhone \(AppInfo.version) (\(AppInfo.build))"
        let q = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return URL(string: "mailto:support@gameshelf.co?subject=\(q)")!
    }
}

/// Add, remove and reorder the shelf.
struct EditShelfView: View {
    @ObservedObject var model: HubModel
    let goDiscover: () -> Void

    var body: some View {
        List {
            Section {
                ForEach(model.shelf, id: \.self) { id in
                    let g = model.game(id)
                    HStack(spacing: 12) { GameIcon(game: g, size: 32); Text(g.name) }
                }
                .onMove { model.move(from: $0, to: $1) }
                .onDelete { idx in for i in idx.sorted(by: >) { model.remove(model.shelf[i]) } }
            } footer: { Text("Drag to reorder. Swipe left to take a game off. Its results stay in History.") }
            Section {
                Button { goDiscover() } label: { Label("Add games from Discover", systemImage: "plus.circle") }
                    .accessibilityIdentifier("shelf-add")
                ForEach(Original.all.filter { !model.onShelf($0.id) }) { o in
                    Button { model.add(o.id) } label: { Label("Add \(o.name)", systemImage: "plus") }
                        .accessibilityIdentifier("shelf-add-\(o.id)")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .scrollContentBackground(.hidden)
        .background(Theme.ink)
        .navigationTitle("Your shelf")
        .accessibilityIdentifier("edit-shelf")
    }
}

enum AppInfo {
    static var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?" }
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
                Link("Game Shelf on the web", destination: URL(string: "https://gameshelf.co/app/")!)
                Link("Privacy", destination: URL(string: "https://gameshelf.co/privacy/")!)
            } footer: {
                Text("Game Shelf keeps everything on this phone. It reads the results the Game Shelf games save on this iPhone, collects nothing, and has no sign-in or ads. Leaderboards are Apple's Game Center.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.ink)
        .navigationTitle("About Game Shelf")
        .accessibilityIdentifier("about")
    }

    private func row(_ k: String, _ v: String) -> some View {
        HStack { Text(k); Spacer(); Text(v).foregroundStyle(.secondary).accessibilityIdentifier("about-\(k.lowercased())") }
    }
}
