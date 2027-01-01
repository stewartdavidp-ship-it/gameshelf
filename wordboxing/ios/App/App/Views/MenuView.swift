import SwiftUI

/// The menu: how to play, settings, leaderboards, the online profile and About.
struct MenuView: View {
    @ObservedObject var store: Store
    @ObservedObject var account: OnlineAccount
    var onBack: () -> Void

    @State private var haptics = Haptics.shared.enabled
    @State private var sound = Sound.shared.enabled
    @State private var page: Page?
    @State private var confirmDelete = false
    @State private var deleted = false
    enum Page: Hashable { case howTo, about, leaders }

    var body: some View {
        if let page {
            VStack(spacing: 0) {
                HStack { BackButton { self.page = nil }; Spacer() }.clearOfWindowControls().padding(.horizontal, 16)
                switch page {
                case .howTo: HowToView()
                case .about: AboutView()
                case .leaders: OnlineLeadersView(account: account)
                }
            }
        } else {
            main
        }
    }

    private var main: some View {
        VStack(spacing: 0) {
            HStack { BackButton(action: onBack); Spacer() }.clearOfWindowControls().padding(.horizontal, 16)
            List {
                Section {
                    row("How to play", "questionmark.circle", id: "menu-howto") { page = .howTo }
                    row("Game Center leaderboards", "trophy", id: "menu-gamecenter") { GameCenter.shared.showLeaderboards() }
                    row("Online leaderboard", "globe", id: "menu-leaders") { page = .leaders }
                }
                Section("Settings") {
                    Toggle("Haptics", isOn: $haptics).onChange(of: haptics) { _, v in Haptics.shared.enabled = v }
                        .accessibilityIdentifier("toggle-haptics")
                    Toggle("Sound", isOn: $sound).onChange(of: sound) { _, v in Sound.shared.enabled = v }
                        .accessibilityIdentifier("toggle-sound")
                }
                Section {
                    if account.signedIn {
                        LabeledContent("Ring name", value: account.ringName)
                        LabeledContent("Rating", value: "\(account.profile.rating)")
                        Button("Delete my online profile", role: .destructive) { confirmDelete = true }
                            .accessibilityIdentifier("menu-delete-profile")
                    } else {
                        Text(deleted ? "Your online profile was deleted." : "You haven't played online on this \(AppInfo.device).")
                            .foregroundStyle(.secondary).accessibilityIdentifier("menu-no-profile")
                    }
                } header: { Text("Online profile") } footer: {
                    Text("Deleting removes your ring name, rating and leaderboard entry from Word Boxing's server, and the guest sign-in itself. Matches against the computer and Pass & Play aren't affected.")
                }
                Section {
                    row("About Word Boxing", "info.circle", id: "menu-about") { page = .about }
                }
            }
            .scrollContentBackground(.hidden)
            .readingWidth(640)
        }
        .confirmationDialog("Delete your online profile?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { Task { deleted = await account.deleteEverything() } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Your rating and leaderboard entry are removed for good. This can't be undone.") }
    }

    private func row(_ title: String, _ icon: String, id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: icon).foregroundStyle(Theme.ink) }
            .accessibilityIdentifier(id)
    }
}

struct HowToView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("How to play").font(Theme.title(32)).foregroundStyle(Theme.ink)
                para("🥊", "Each corner picks a secret five-letter word. Letters score points like a word game; the lower total swings first.")
                para("🔍", "Any letter of their word that's also in yours shows from the start.")
                para("👊", "On your turn, tap a letter to jab. Every copy of it in their word is uncovered. Then it's their swing.")
                para("💥", "Think you know it? Hold the knockout button, fill in the blanks and throw it. Right wins the round. Wrong loses it.")
                para("🏆", "Win two rounds to win the match.")
                para("🎯", "Advanced: plan all three words up front, and no letter can be in two of them.")
                para("🌐", "Online, your rating goes up when you win and down when you lose, by more when the other boxer is rated higher.")
            }
            .padding(20)
            .readingWidth(640)
        }
        .accessibilityIdentifier("howto")
    }
    private func para(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(icon).font(.system(size: 22))
            Text(text).font(Theme.text(16)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AboutView: View {
    var body: some View {
        List {
            Section {
                LabeledContent("Version", value: AppInfo.version).accessibilityIdentifier("about-version")
                LabeledContent("Build", value: AppInfo.build).accessibilityIdentifier("about-build")
            }
            Section {
                Link("Play on the web", destination: URL(string: "https://gameshelf.co/wordboxing/")!)
                Link("Privacy policy", destination: URL(string: "https://gameshelf.co/privacy/")!)
                Link("More games at Game Shelf", destination: URL(string: "https://gameshelf.co/")!)
            } footer: {
                Text("Word Boxing by GameShelf. No ads and no tracking. Online play keeps your ring name, rating, record and online games.")
            }
        }
        .scrollContentBackground(.hidden)
        .readingWidth(640)
    }
}

struct OnlineLeadersView: View {
    @ObservedObject var account: OnlineAccount
    @State private var rows: [LeaderRow]?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Online leaderboard").font(Theme.title(30)).foregroundStyle(Theme.ink).padding(.horizontal, 20)
            if !account.signedIn {
                Text("Box online once to see the leaderboard.").font(Theme.text(15)).foregroundStyle(Theme.muted).padding(20)
                Spacer()
            } else if let rows {
                List(Array(rows.enumerated()), id: \.element.id) { i, r in
                    HStack {
                        Text("\(i + 1)").font(Theme.text(15, .heavy)).foregroundStyle(Theme.muted).frame(width: 30, alignment: .leading)
                        Text(r.name).font(Theme.text(16, r.id == account.uid ? .heavy : .regular))
                            .foregroundStyle(r.id == account.uid ? Theme.gold : Theme.ink)
                        Spacer()
                        Text("\(Elo.rank(r.rating).icon) \(r.rating)").font(Theme.text(16, .bold)).foregroundStyle(Theme.ink)
                    }
                }
                .scrollContentBackground(.hidden)
            } else {
                ProgressView().tint(Theme.gold).frame(maxWidth: .infinity).padding(40)
                Spacer()
            }
        }
        .readingWidth(640)
        .task { if account.signedIn { rows = await account.leaders() } }
    }
}
