import SwiftUI

/// One tab: its list alone on a phone, with pages pushed over it; the list beside what's chosen in it on a wide screen.
///
/// Not a NavigationSplitView: that one folds by size class, which says "regular" for a 600-point window on one iPad and
/// "compact" on another, and it builds the list again when it folds. Here the list is the same view at every width, so
/// a turn or a resize keeps its scroll position and whatever is typed in its search box.
struct HubScreen<Content: View>: View {
    @ObservedObject var model: HubModel
    @EnvironmentObject private var nav: HubNav
    @Environment(\.horizontalSizeClass) private var sizeClass
    let tab: Tab
    /// The list's rows, top to bottom, for the arrow keys.
    let items: [HubPage]
    /// What the right pane shows until something is chosen.
    let fallback: HubPage?
    @ViewBuilder let list: () -> Content

    var body: some View {
        GeometryReader { geo in
            let layout = HubLayout(width: geo.size.width)
            let marked = nav.marked(tab, fallback: fallback, twoPanes: layout.twoPanes)
            HStack(spacing: 0) {
                NavigationStack(path: path(layout)) {
                    list().navigationDestination(for: HubPage.self) { PageView(model: model, page: $0) }
                }
                .frame(width: layout.twoPanes ? layout.listWidth : nil)
                if layout.twoPanes {
                    Rectangle().fill(Theme.line).frame(width: 1).ignoresSafeArea()
                    ZStack {
                        Theme.ink.ignoresSafeArea()
                        if let marked {
                            PageView(model: model, page: marked).id(marked)
                                .safeAreaPadding(.top, tab.hasNavigationBar ? HubLayout.navigationBar : 0)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .environment(\.hubLayout, layout)
            .environment(\.chosenPage, marked)
            .environment(\.windowButtons, windowButtons(geo))
            .background(KeyCatcher(active: nav.tab == tab && nav.sheets == 0) { key in
                if let id = nav.press(key, items: items, fallback: fallback, twoPanes: layout.twoPanes, today: model.today) { model.open(id) }
            })
        }
        .background(Theme.ink.ignoresSafeArea())
    }

    /// How far the window's own buttons reach in from its left edge, where they'd cover the top of the list. In a wide
    /// window they sit beside the floating tabs, above the list, so nothing has to move. Measured here because inside a
    /// scrolling list iPadOS doesn't say (containerCornerOffset does nothing there).
    private func windowButtons(_ geo: GeometryProxy) -> CGFloat {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad, sizeClass == .compact else { return 0 }
        return geo.containerCornerInsets.topLeading.width
    }

    /// The pushed page on one pane; with two, nothing is ever pushed.
    private func path(_ layout: HubLayout) -> Binding<[HubPage]> {
        Binding(get: { layout.twoPanes ? [] : nav.picks[tab].flatMap { $0.isSheet ? nil : [$0] } ?? [] },
                set: { new in if !layout.twoPanes { nav.choose(new.last, in: tab) } })
    }
}

private extension Tab {
    /// Discover (its search box) and More have a navigation bar over the list. An iPad's floating tabs then sit in that
    /// bar and add nothing to the safe area, so the right pane, which has no bar, has to keep clear of them itself.
    var hasNavigationBar: Bool { self == .discover || self == .more }
}

/// What a page looks like, pushed or beside the list.
struct PageView: View {
    @ObservedObject var model: HubModel
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    let page: HubPage

    var body: some View {
        switch page {
        case .game(let id): GameDetailView(model: model, id: id)
        case .day(let day): DayPane(model: model, day: day)
        case .catalog(let id):
            if let g = model.catalog.first(where: { $0.id == id }) { CatalogPane(model: model, game: g) }
        case .shelf: titled("Your shelf") { EditShelfView(model: model, goDiscover: { nav.tab = .discover }) }
        case .about: titled("About Game Shelf") { AboutView() }
        }
    }

    /// Beside the list there's no navigation bar to carry the title.
    @ViewBuilder private func titled(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        if layout.twoPanes {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 28, weight: .heavy)).padding(.horizontal, 20).padding(.top, 16)
                content()
            }
            .frame(maxWidth: HubLayout.columnMax)
        } else {
            content()
        }
    }
}

/// A row that shows a page: the system's own link on a phone, a choice for the right pane on a wide screen.
struct PageLink<Label: View>: View {
    @EnvironmentObject private var nav: HubNav
    @Environment(\.hubLayout) private var layout
    @Environment(\.chosenPage) private var chosen
    let page: HubPage
    let tab: Tab
    @ViewBuilder let label: () -> Label

    var body: some View {
        if layout.twoPanes {
            Button { nav.choose(page, in: tab) } label: { label() }
                .accessibilityAddTraits(chosen == page ? .isSelected : [])
        } else {
            NavigationLink(value: page, label: label)
        }
    }
}

/// Marks the chosen row.
struct ChosenBorder: ViewModifier {
    @Environment(\.chosenPage) private var chosen
    let page: HubPage
    var radius: CGFloat = 16
    func body(content: Content) -> some View {
        content.overlay {
            if chosen == page { RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Theme.lavender, lineWidth: 2) }
        }
    }
}

extension View {
    func chosenBorder(_ page: HubPage, radius: CGFloat = 16) -> some View { modifier(ChosenBorder(page: page, radius: radius)) }
}

/// Scrolls a tab's list: to the top when its tab is tapped again, and to the chosen row when a key moved the choice.
struct ListScroll: ViewModifier {
    @EnvironmentObject private var nav: HubNav
    @Environment(\.chosenPage) private var chosen
    let tab: Tab
    let proxy: ScrollViewProxy
    func body(content: Content) -> some View {
        content
            .onChange(of: nav.toTop[tab]) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
            .onChange(of: nav.keyMoves) { _, _ in
                guard nav.tab == tab, let chosen else { return }
                withAnimation { proxy.scrollTo(chosen.rowId) }
            }
    }
}

/// On a wide screen the list scrolls under the search box and the iPad's floating tabs, which cover only part of it: a
/// solid strip above the list keeps rows from showing around them. (iPadOS 26 and up ignores a solid toolbarBackground.)
/// A phone keeps the system's own bar.
struct SolidBar: ViewModifier {
    @Environment(\.hubLayout) private var layout
    func body(content: Content) -> some View {
        // The same modifiers at every width: a branch here would build the list again as the window changes.
        content.overlay(alignment: .top) {
            Theme.ink.opacity(layout.wide ? 1 : 0)
                .ignoresSafeArea(edges: .top)
                .frame(height: 0)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// While someone searches, the system hides the bar around the search box. An iPad's tabs go with it and there's no Cancel
/// button, so there would be no way out of the search: on a wide screen the bar stays.
struct KeepsTabsWhileSearching: ViewModifier {
    @Environment(\.hubLayout) private var layout
    func body(content: Content) -> some View {
        if #available(iOS 17.1, *) { content.searchPresentationToolbarBehavior(layout.wide ? .avoidHidingContent : .automatic) }
        else { content }
    }
}

/// In a resized iPad window, iPadOS draws its close, minimize and full-screen buttons over the window's top left corner. A
/// title there, on a screen with no navigation bar, moves over to make room. In a full-screen window there are no buttons,
/// and nothing moves. The list's own side margin is already part of the way.
struct ClearOfWindowButtons: ViewModifier {
    @Environment(\.windowButtons) private var buttons
    func body(content: Content) -> some View { content.padding(.leading, max(0, buttons - 16)) }
}

/// What this device is called in a sentence.
enum Device {
    @MainActor static var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    @MainActor static var name: String { isPad ? "iPad" : "iPhone" }
}
