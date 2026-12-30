import GameController
import SwiftUI

/// Who said it: everyone you can guess, grouped by era, with an era rail down the side. No typing needed; search is
/// there for people who know. In Easy mode your clues have already trimmed the list.
struct PickerView: View {
    @ObservedObject var model: GameModel
    /// Always open beside the quote (an iPad sideways) instead of in its own sheet.
    var beside = false
    @FocusState private var searching: Bool
    @Environment(\.wide) private var wide
    @State private var hasKeyboard = GCKeyboard.coalesced != nil
    private var query: String { model.query }
    private var chosen: String? { model.chosen }

    var body: some View {
        let game = model.game
        let library = model.library
        let all = game.candidates(library)
        let listed = model.listed
        let eras = listed.map(\.id)

        VStack(spacing: 0) {
            VStack(spacing: 10) {
                if !beside {
                    HStack {
                        Text("Who said it?").serifFont(22).foregroundStyle(Theme.gold)
                        Spacer()
                        Button("Close") { model.showPicker = false }.foregroundStyle(Theme.muted)
                            .keyboardShortcut(.cancelAction).accessibilityIdentifier("picker-close")
                    }
                }
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                    TextField("Search \(all.count) \(all.count == 1 ? "person" : "people")", text: $model.query)
                        .focused($searching)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .onSubmit(submitted)
                        .onKeyPress(.downArrow) { model.keyMove(1); return .handled }
                        .onKeyPress(.upArrow) { model.keyMove(-1); return .handled }
                        .accessibilityIdentifier("search")
                    if !query.isEmpty {
                        Button { model.query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                            .accessibilityLabel("Clear search").accessibilityIdentifier("clear-search")
                    }
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                // Beside the quote, What You Know is already in view and the search box says how many are left.
                if !beside || game.mode == .hard { chips(game: game, left: all.count) }
            }
            .padding(.horizontal, 16).padding(.top, beside ? 14 : 18).padding(.bottom, 8)

            ScrollViewReader { proxy in
                ZStack(alignment: .trailing) {
                    List {
                        ForEach(listed) { era in
                            Section {
                                ForEach(era.names, id: \.self) { name in row(name, library: library, game: game) }
                            } header: {
                                Text(Theme.eraLabel(era.id).uppercased()).bodyFont(11.5, .semibold).tracking(1.4)
                                    .foregroundStyle(Theme.era(era.id))
                            }
                            .id(era.id)
                        }
                        if listed.isEmpty {
                            Text(query.isEmpty ? beside ? "Nobody left. Look at your clues." : "Nobody left. Close this and look at your clues." : "Nobody called “\(query)” is in today's list.")
                                .bodyFont(15).foregroundStyle(Theme.muted).listRowBackground(Color.clear)
                        }
                        Color.clear.frame(height: chosen == nil ? 20 : 90).listRowBackground(Color.clear)
                            .listRowSeparator(beside ? .hidden : .automatic)   // no line under nothing
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .scrollDismissesKeyboard(.immediately)
                    .onChange(of: chosen) { _, name in
                        // Picked from the keyboard: bring the row into view.
                        if let name, searching { withAnimation { proxy.scrollTo(name, anchor: .center) } }
                    }
                    if eras.count > 2 && query.isEmpty {
                        VStack(spacing: 2) {
                            ForEach(eras, id: \.self) { era in
                                Button {
                                    Haptics.shared.select()
                                    withAnimation { proxy.scrollTo(era, anchor: .top) }
                                } label: {
                                    Text(Theme.shortEra(era)).bodyFont(10, .bold).foregroundStyle(Theme.era(era))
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
        // In the sheet, the keyboard covers the bottom of the list instead of pushing the header (and Close) off the top.
        // Beside the quote the list gets shorter instead, so the Guess button stays above the keyboard.
        .ignoresSafeArea(beside ? [] : .keyboard, edges: .bottom)
        .safeAreaInset(edge: .bottom) {
            if let chosen {
                Button {
                    model.guess(chosen)
                } label: {
                    Text("Guess \(chosen)").lineLimit(1).minimumScaleFactor(0.7).goldButton()
                }
                .keyboardShortcut(searching ? nil : .defaultAction)   // while typing, Return is the search box's
                .accessibilityIdentifier("guess-button")
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.ultraThinMaterial)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: chosen)
        .onAppear { focusForKeyboard() }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidConnect)) { _ in hasKeyboard = true; focusForKeyboard() }
        .onReceive(NotificationCenter.default.publisher(for: .GCKeyboardDidDisconnect)) { _ in hasKeyboard = false }
    }

    /// With a hardware keyboard on a tablet, just type: the search box is ready without a tap.
    private func focusForKeyboard() {
        guard wide, hasKeyboard else { return }
        Task { @MainActor in searching = true }
    }

    /// Return in the search box. A phone's Done key only puts the keyboard away, as it always has.
    private func submitted() {
        guard wide || hasKeyboard else { return }
        model.keyReturn()
        focusForKeyboard()
    }

    private func row(_ name: String, library: Library, game: Game) -> some View {
        let p = library.profile(of: name)
        let guessed = game.guesses.first { $0.author == name }
        return Button {
            if guessed == nil { searching = false }
            model.pick(name)
            if guessed == nil { focusForKeyboard() }
        } label: {
            HStack(spacing: 12) {
                Monogram(name: name, size: 32)
                VStack(alignment: .leading, spacing: 1) {
                    Text(name).bodyFont(16, chosen == name ? .semibold : .regular)
                        .foregroundStyle(guessed != nil ? Theme.muted : Theme.text)
                    Text(guessed != nil ? "Already guessed" : (p?.category ?? ""))
                        .bodyFont(12).foregroundStyle(Theme.muted)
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
                        .bodyFont(12, .medium)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .foregroundStyle(t.state == .match ? Theme.good : Theme.bad)
                        .overlay(Capsule().strokeBorder(t.state == .match ? Theme.sage : Theme.wine.opacity(0.6)))
                }
                Text(game.mode == .easy || game.narrowUsed ? "\(left) left" : "Hard mode: nobody is taken out")
                    .bodyFont(12, .medium).foregroundStyle(Theme.muted)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .overlay(Capsule().strokeBorder(Theme.line))
            }
        }
        .accessibilityIdentifier("chips")
    }
}
