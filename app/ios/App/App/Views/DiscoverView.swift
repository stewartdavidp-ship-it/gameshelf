import SwiftUI

/// The catalog: how many daily games there are, how many are new since your last visit, search and categories.
struct DiscoverView: View {
    @ObservedObject var model: HubModel
    @State private var query = ""
    @State private var category: String?
    @State private var showNewOnly = false

    var body: some View {
        let shown = self.shown
        let rows = shown.map { HubPage.catalog($0.id) }
        HubScreen(model: model, tab: .discover, items: rows, fallback: rows.first) {
            DiscoverList(model: model, shown: shown, query: $query, category: $category, showNewOnly: $showNewOnly)
        }
    }

    private var shown: [CatalogGame] {
        model.catalog.filter { g in
            (category == nil || g.category == category)
            && (!showNewOnly || model.newGames.contains(g.id))
            && (query.isEmpty || g.name.localizedCaseInsensitiveContains(query) || (g.description ?? "").localizedCaseInsensitiveContains(query)
                || (g.category ?? "").localizedCaseInsensitiveContains(query))
        }
    }
}

/// Search, categories and the games: the list side of the Discover tab.
struct DiscoverList: View {
    @ObservedObject var model: HubModel
    let shown: [CatalogGame]
    @Binding var query: String
    @Binding var category: String?
    @Binding var showNewOnly: Bool
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    @Environment(\.chosenPage) private var chosen

    var body: some View {
        ScrollViewReader { proxy in
            List {
                Section {
                    HStack(spacing: 8) {
                        StatTile(value: "\(model.catalog.count)", label: "daily games")
                        Button { showNewOnly.toggle(); Haptics.shared.select() } label: {
                            StatTile(value: "\(model.newGames.count)", label: newLabel)
                                .overlay(RoundedRectangle(cornerRadius: 13).stroke(showNewOnly ? Theme.gold : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                        .disabled(model.newGames.isEmpty)
                        .accessibilityIdentifier("new-count")
                        StatTile(value: "\(model.shelf.count)", label: "on your shelf")
                    }
                    .listRowInsets(EdgeInsets(top: 4, leading: edge, bottom: 8, trailing: edge))
                    .listRowBackground(Color.clear)
                    .id("top")
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            chip("All", selected: category == nil) { category = nil }
                            ForEach(categories, id: \.self) { c in chip(c, selected: category == c) { category = c } }
                        }
                        .padding(.horizontal, edge)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                Section {
                    if shown.isEmpty {
                        Text(query.isEmpty ? "No games here." : "No game matches “\(query)”.").foregroundStyle(Theme.muted)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(shown) { g in row(g) }
                } footer: {
                    Text("The list is gameshelf.co's catalog, updated as new games are found.").padding(.top, 8)
                        .listRowBackground(layout.wide ? Theme.ink : nil)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.ink)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search games")
            .modifier(KeepsTabsWhileSearching())
            .contentMargins(.horizontal, layout.listMargin, for: .scrollContent)
            .modifier(ListScroll(tab: .discover, proxy: proxy))
            .refreshable { await model.loadCatalog() }
        }
        .navigationTitle("Discover")
        .modifier(SolidBar())
        .sheet(item: gameSheet) { g in CatalogDetailView(model: model, game: g).presentationDetents([.medium, .large]).modifier(HoldsKeys()) }
    }

    /// On a phone the chosen game is a sheet; on a wide screen it's in the right pane.
    private var gameSheet: Binding<CatalogGame?> {
        Binding(get: {
            guard !layout.twoPanes, case .catalog(let id) = nav.picks[.discover] else { return nil }
            return model.catalog.first { $0.id == id }
        }, set: { new in if !layout.twoPanes { nav.choose(new.map { .catalog($0.id) }, in: .discover) } })
    }

    /// Beside another pane the tiles and categories keep the rows' own margin.
    private var edge: CGFloat { layout.twoPanes ? 20 : 0 }

    private var newLabel: String {
        guard let v = model.previousVisit else { return "new" }
        return "new since " + v.formatted(.dateTime.weekday(.abbreviated))
    }

    private var categories: [String] {
        var seen = Set<String>()
        return model.catalog.compactMap(\.category).filter { seen.insert($0).inserted }
    }

    private func chip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button { action(); Haptics.shared.select() } label: {
            Text(title).font(.footnote.weight(.semibold))
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(selected ? Theme.violet : Theme.raised, in: Capsule())
                .foregroundStyle(selected ? .white : Color(white: 0.8))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("chip-\(title)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func row(_ g: CatalogGame) -> some View {
        HStack(spacing: 12) {
            Button { nav.choose(.catalog(g.id), in: .discover) } label: {
                HStack(spacing: 12) {
                    GameIcon(game: g.shelfGame)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(g.name).font(.headline)
                            if model.newGames.contains(g.id) {
                                Text("NEW").font(.system(size: 9, weight: .black)).foregroundStyle(Theme.ink)
                                    .padding(.horizontal, 4).padding(.vertical, 1).background(Theme.gold, in: RoundedRectangle(cornerRadius: 4))
                            }
                        }
                        Text(g.description ?? g.category ?? "").font(.footnote).foregroundStyle(Theme.muted).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("catalog-\(g.id)")
            .accessibilityAddTraits(chosen == .catalog(g.id) ? .isSelected : [])
            let on = model.onShelf(g.id)
            Button {
                Haptics.shared.select()
                if on { model.remove(g.id) } else { model.add(g.id, fromDiscover: true) }
                model.toast = on ? "\(g.name) is off your shelf." : "\(g.name) is on your shelf."
            } label: {
                Image(systemName: on ? "checkmark" : "plus")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 32, height: 32)
                    .background(on ? Theme.good : Theme.raised, in: Circle())
                    .foregroundStyle(on ? Theme.ink : Theme.lavender)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(on ? "Remove \(g.name) from your shelf" : "Add \(g.name) to your shelf")
            .accessibilityIdentifier("toggle-\(g.id)")
        }
        .listRowBackground(chosen == .catalog(g.id) ? Theme.raised : Color.clear)
        .listRowSeparatorTint(Theme.line)
    }
}

/// A game from the catalog as a sheet, on a phone.
struct CatalogDetailView: View {
    @ObservedObject var model: HubModel
    let game: CatalogGame
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView { CatalogInfo(model: model, game: game).padding(20) }
                .background(Theme.ink)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction).accessibilityIdentifier("catalog-done")
                    }
                }
        }
    }
}

/// A game from the catalog beside the list, with more of its kind under it.
struct CatalogPane: View {
    @ObservedObject var model: HubModel
    @EnvironmentObject private var nav: HubNav
    let game: CatalogGame

    var body: some View {
        let more = model.catalog.filter { $0.category == game.category && $0.id != game.id }.prefix(12)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CatalogInfo(model: model, game: game)
                if let c = game.category, !more.isEmpty {
                    Text("More in \(c)").font(.headline).padding(.top, 14)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 10)], spacing: 10) {
                        ForEach(more) { g in
                            Button { nav.choose(.catalog(g.id), in: .discover) } label: {
                                HStack(spacing: 10) {
                                    GameIcon(game: g.shelfGame, size: 32)
                                    Text(g.name).font(.subheadline.weight(.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                }
                                .card()
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("more-like-\(g.id)")
                        }
                    }
                }
            }
            .padding(20)
            .reading(HubLayout.detailMax)
        }
        .background(Theme.ink)
        .accessibilityIdentifier("catalog-pane")
    }
}

/// What a catalog game is, and buttons to play it or shelve it.
struct CatalogInfo: View {
    @ObservedObject var model: HubModel
    let game: CatalogGame

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                GameIcon(game: game.shelfGame, size: 60)
                VStack(alignment: .leading, spacing: 3) {
                    Text(game.name).font(.title.bold())
                    Text(facts).font(.subheadline).foregroundStyle(Theme.muted)
                }
            }
            Text(game.description ?? "No description yet. It's a daily game: play it once a day, then paste its share text on Today.")
                .font(.body)
            if let host = game.link?.host { Text(host).font(.footnote).foregroundStyle(Theme.muted) }
            HStack(spacing: 8) {
                Button { model.open(game.id) } label: { Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).tint(Theme.violet).controlSize(.large)
                    .accessibilityIdentifier("catalog-play")
                let on = model.onShelf(game.id)
                Button {
                    if on { model.remove(game.id) } else { model.add(game.id, fromDiscover: true) }
                    model.toast = on ? "\(game.name) is off your shelf." : "\(game.name) is on your shelf."
                } label: {
                    Label(on ? "On your shelf" : "Add to shelf", systemImage: on ? "checkmark" : "plus").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered).controlSize(.large)
                .accessibilityIdentifier("catalog-shelf")
            }
        }
    }

    private var facts: String {
        var parts: [String] = []
        if let p = game.publisher { parts.append(p.uppercased() == "NYT" ? "The New York Times" : p.capitalized) }
        if let c = game.category { parts.append(c) }
        if let m = game.minutes { parts.append("about \(m) min") }
        return parts.joined(separator: " · ")
    }
}
