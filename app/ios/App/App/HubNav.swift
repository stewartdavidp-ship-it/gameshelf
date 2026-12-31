import SwiftUI

enum Tab: Hashable, CaseIterable { case today, history, discover, more }

/// Something a list can show: beside the list on a wide screen, over it on a phone.
enum HubPage: Hashable {
    case game(String), day(DayKey), catalog(String), shelf, about

    /// The game Return opens, for the pages that are about one.
    var gameId: String? {
        switch self {
        case .game(let id), .catalog(let id): id
        default: nil
        }
    }
    /// On a phone a day and a catalog game are sheets; the rest are pushed.
    var isSheet: Bool {
        switch self {
        case .day, .catalog: true
        default: false
        }
    }
    /// The list row it belongs to, for scrolling there.
    var rowId: String {
        switch self {
        case .game(let id): "row-\(id)"
        case .catalog(let id): id
        case .day: "calendar"
        case .shelf: "row-shelf"
        case .about: "row-about"
        }
    }
}

/// A key the lists answer to.
enum HubKey: Equatable { case up, down, left, right, next, previous, enter, escape }

/// Which tab is showing and what's chosen in each. It outlives a turn of the iPad and a change of window width, so the
/// chosen game stays chosen whether it's beside the list or pushed over it.
@MainActor
final class HubNav: ObservableObject {
    @Published var tab: Tab = .today
    /// Goes up when the tab you're on is tapped again: its list goes to the top.
    @Published private(set) var toTop: [Tab: Int] = [:]
    /// What the player chose in each tab. On one pane, that's the page over the list.
    @Published var picks: [Tab: HubPage] = [:]
    /// Where the arrow keys are on a one-pane list; nothing until a key is pressed.
    @Published private(set) var cursor: [Tab: HubPage] = [:]
    /// Goes up when a key moved the choice, so the list scrolls to it (a tap needs no scrolling).
    @Published private(set) var keyMoves = 0
    /// Sheets that are up. The lists hear no keys then, so Escape closes the sheet.
    @Published var sheets = 0

    func select(_ new: Tab) {
        if new == tab { toTop[new, default: 0] += 1 } else { Haptics.shared.select() }
        tab = new
    }

    func choose(_ page: HubPage?, in tab: Tab) { picks[tab] = page }

    /// The marked row: the choice (or the first thing in the list) with two panes, the keyboard's place with one.
    func marked(_ tab: Tab, fallback: HubPage?, twoPanes: Bool) -> HubPage? {
        twoPanes ? picks[tab] ?? fallback : cursor[tab]
    }

    /// One key, for the tab in front. Returns the game to open, when that's what the key means.
    /// - items: the list's rows, top to bottom.
    func press(_ key: HubKey, items: [HubPage], fallback: HubPage?, twoPanes: Bool, today: DayKey) -> String? {
        let pushed = twoPanes ? nil : picks[tab]
        if let pushed {
            switch key {
            case .enter: return pushed.gameId
            case .escape: picks[tab] = nil
            default: break
            }
            return nil
        }
        let now = marked(tab, fallback: fallback, twoPanes: twoPanes)
        switch key {
        case .enter:
            if twoPanes { return now?.gameId }
            picks[tab] = now
        case .escape:
            cursor[tab] = nil
        default:
            guard let to = Self.step(from: now, key, in: items, days: tab == .history, today: today), to != now else { return nil }
            if twoPanes { picks[tab] = to } else { cursor[tab] = to }
            keyMoves += 1
        }
        return nil
    }

    /// Where a key goes from here. Up and down follow the list and stop at its ends. In History the calendar sits above
    /// the games: on a day, left and right are a day, up and down a week, and going down past today reaches the games.
    nonisolated static func step(from now: HubPage?, _ key: HubKey, in items: [HubPage], days: Bool, today: DayKey) -> HubPage? {
        if days, case .day(let d) = now {
            switch key {
            case .left: return .day(d.adding(days: -1))
            case .right: return .day(min(today, d.adding(days: 1)))
            case .up: return .day(d.adding(days: -7))
            case .down: return d.adding(days: 7) <= today ? .day(d.adding(days: 7)) : items.first ?? now
            case .next: return items.first ?? now
            default: return now
            }
        }
        guard let now, let i = items.firstIndex(of: now) else {
            switch key {
            case .down, .next: return items.first
            case .up, .previous: return days ? .day(today) : items.last
            default: return now
            }
        }
        switch key {
        case .down, .next: return items[min(items.count - 1, i + 1)]
        case .up, .previous: return i > 0 ? items[i - 1] : days ? .day(today) : now
        default: return now
        }
    }
}

/// On a sheet's content: the lists stop hearing keys while it's up.
struct HoldsKeys: ViewModifier {
    @EnvironmentObject private var nav: HubNav
    func body(content: Content) -> some View {
        content.onAppear { nav.sheets += 1 }.onDisappear { nav.sheets -= 1 }
    }
}
