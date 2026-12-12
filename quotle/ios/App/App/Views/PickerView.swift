import SwiftUI

/// Who said it: everyone you can guess, grouped by era, with an era rail down the side. No typing needed; search is
/// there for people who know. In Easy mode your clues have already trimmed the list.
struct PickerView: View {
    @ObservedObject var model: GameModel
    @State private var query = ""
    @State private var chosen: String?
    @FocusState private var searching: Bool

    var body: some View {
        let game = model.game
        let library = model.library
        let all = game.candidates(library)
        let shown = query.isEmpty ? all : all.filter { $0.localizedStandardContains(query.trimmingCharacters(in: .whitespaces)) }
        let groups = Dictionary(grouping: shown) { library.profile(of: $0)?.period ?? "2000s" }
        let eras = Theme.eras.filter { groups[$0] != nil }

        VStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack {
                    Text("Who said it?").font(Theme.serif(22)).foregroundStyle(Theme.gold)
                    Spacer()
                    Button("Close") { model.showPicker = false }.foregroundStyle(Theme.muted).accessibilityIdentifier("picker-close")
                }
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    TextField("Search \(all.count) \(all.count == 1 ? "person" : "people")", text: $query)
                        .focused($searching)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .accessibilityIdentifier("search")
                    if !query.isEmpty {
                        Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                            .accessibilityLabel("Clear search").accessibilityIdentifier("clear-search")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                chips(game: game, left: all.count)
            }
            .padding(.horizontal, 16).padding(.top, 18).padding(.bottom, 8)

            ScrollViewReader { proxy in
                ZStack(alignment: .trailing) {
                    List {
                        ForEach(eras, id: \.self) { era in
                            Section {
                                ForEach(groups[era]!, id: \.self) { name in row(name, library: library, game: game) }
                            } header: {
                                Text(Theme.eraLabel(era).uppercased()).font(Theme.body(11.5, .semibold)).tracking(1.4)
                                    .foregroundStyle(Theme.era(era))
                            }
                            .id(era)
                        }
                        if shown.isEmpty {
                            Text(query.isEmpty ? "Nobody left. Close this and look at your clues." : "Nobody called “\(query)” is in today's list.")
                                .font(Theme.body(15)).foregroundStyle(Theme.muted).listRowBackground(Color.clear)
                        }
                        Color.clear.frame(height: chosen == nil ? 20 : 90).listRowBackground(Color.clear)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    if eras.count > 2 && query.isEmpty {
                        VStack(spacing: 2) {
                            ForEach(eras, id: \.self) { era in
                                Button {
                                    Haptics.shared.select()
                                    withAnimation { proxy.scrollTo(era, anchor: .top) }
                                } label: {
                                    Text(Theme.shortEra(era)).font(Theme.body(10, .bold)).foregroundStyle(Theme.era(era))
                                        .frame(width: 34, height: 26)
                                }
                                .accessibilityLabel("Jump to \(Theme.eraLabel(era))")
                                .accessibilityIdentifier("rail-\(era)")
                            }
                        }
                        .padding(.vertical, 6)
                        .background(Theme.sheet.opacity(0.85), in: Capsule())
                        .padding(.trailing, 2)
                    }
                }
            }
        }
        .background(Theme.sheet.ignoresSafeArea())
        // The keyboard covers the bottom of the list instead of pushing the header (and Close) off the top.
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .safeAreaInset(edge: .bottom) {
            if let chosen {
                Button {
                    model.guess(chosen)
                } label: {
                    Text("Guess \(chosen)").lineLimit(1).minimumScaleFactor(0.7).goldButton()
                }
                .accessibilityIdentifier("guess-button")
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: chosen)
    }

    private func row(_ name: String, library: Library, game: Game) -> some View {
        let p = library.profile(of: name)
        let guessed = game.guesses.first { $0.author == name }
        return Button {
            guard guessed == nil else { model.say("You already guessed \(name).", .info); Haptics.shared.nudge(); return }
            searching = false
            chosen = chosen == name ? nil : name
            Haptics.shared.select()
        } label: {
            HStack(spacing: 12) {
                Monogram(name: name, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).font(Theme.body(16, chosen == name ? .semibold : .regular))
                        .foregroundStyle(guessed != nil ? Theme.muted : Theme.text)
                    Text(guessed != nil ? "Already guessed" : (p?.category ?? ""))
                        .font(Theme.body(12)).foregroundStyle(Theme.muted)
                }
                Spacer()
                if chosen == name { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.gold) }
                else if guessed != nil { Image(systemName: "xmark").foregroundStyle(Theme.wine) }
            }
            .padding(.trailing, 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(chosen == name ? Theme.gold.opacity(0.12) : Color.clear)
        .listRowSeparatorTint(Theme.line)
        .accessibilityIdentifier("person-\(name)")
    }

    /// The "What you know" tiles, so you can see why the list got shorter.
    private func chips(game: Game, left: Int) -> some View {
        let tiles = Knowledge(game: game).tiles.filter { $0.state != .unknown }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, t in
                    Text(t.state == .match ? "\(t.text) ✓" : t.text)
                        .font(Theme.body(12, .medium))
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .foregroundStyle(t.state == .match ? Theme.good : Theme.bad)
                        .overlay(Capsule().strokeBorder(t.state == .match ? Theme.sage : Theme.wine.opacity(0.6)))
                }
                Text(game.mode == .easy || game.narrowUsed ? "\(left) left" : "Hard mode: nobody is taken out")
                    .font(Theme.body(12, .medium)).foregroundStyle(Theme.muted)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .overlay(Capsule().strokeBorder(Theme.line))
            }
        }
        .accessibilityIdentifier("chips")
    }
}
