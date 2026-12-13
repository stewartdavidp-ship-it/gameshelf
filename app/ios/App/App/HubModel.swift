import SwiftUI
import UIKit
import WidgetKit

/// Everything the screens show: the history from the games' files and pastes, the shelf, the catalog.
@MainActor
final class HubModel: ObservableObject {
    @Published private(set) var history = ShelfHistory(results: [])
    @Published private(set) var catalog: [CatalogGame] = []
    @Published private(set) var shelf: [String] = ShelfSettings.shelf
    @Published private(set) var today: DayKey = .today
    /// Games new since the visit before this one (fixed for the whole visit).
    @Published private(set) var newGames: Set<String> = []
    @Published private(set) var previousVisit: Date?
    /// Results that arrived since the shelf was last looked at: their spines light up with a tick.
    @Published private(set) var justArrived: Set<String> = []
    @Published var toast: String?
    @Published var goal: Int = ShelfSettings.goal

    init() {
        #if DEBUG
        DebugSetup.apply()
        // The property initializers above ran before the reset; read the settings again so the old ones aren't saved back.
        shelf = ShelfSettings.shelf
        goal = ShelfSettings.goal
        #endif
        previousVisit = Visits.lastVisit
        setCatalog(CatalogSource.offline())
        refresh(animate: false)
    }

    // MARK: Loading

    /// Reads every results file again. Called on launch, on every return to the front, and on pull to refresh.
    func refresh(animate: Bool = true) {
        today = .today
        history = ShelfHistory.load()
        let todayIds = Set(history.results(on: today).map(\.id))
        let seenKey = "seen-\(today)"
        let seen = Set(UserDefaults.standard.stringArray(forKey: seenKey) ?? [])
        let fresh = todayIds.subtracting(seen)
        UserDefaults.standard.set(Array(todayIds), forKey: seenKey)
        let freshGames = Set(history.results(on: today).filter { fresh.contains($0.id) }.map(\.gameId))
        if animate, !freshGames.isEmpty {
            justArrived = freshGames
            for (i, _) in freshGames.enumerated() {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 + Double(i) * 0.18) { Haptics.shared.arrived(i) }
            }
            // The arrival that finishes the day's goal, or lands on a streak milestone (the website's 7, 14, 30 …).
            let milestones: Set<Int> = [7, 14, 30, 50, 100, 200, 365]
            if shelfDone || milestones.contains(shelfStreak) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4 + Double(freshGames.count) * 0.18) { Haptics.shared.milestone() }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.justArrived = [] }
            // A new result is when Game Center signs in, never at launch (servicehouse ios-apps.md section 11).
            GameCenter.shared.signIn { [weak self] in
                guard let self else { return }
                GameCenter.shared.report(self.history, today: self.today)
            }
        }
        afterChange()
    }

    func loadCatalog() async {
        if let games = await CatalogSource.download() { setCatalog(games) }
    }

    private func setCatalog(_ games: [CatalogGame]) {
        catalog = games
        newGames = Set(Visits.newGames(games, since: previousVisit).map(\.id))
        ShelfSnapshot.write(shelfGames)
    }

    /// The visit ends when the app leaves the front: games seen now stop being "new" next time.
    func endVisit() { Visits.markVisited() }

    // MARK: The shelf

    func game(_ id: String) -> ShelfGame {
        if let o = Original.find(id) { return ShelfGame(id: id, name: o.name, icon: o.icon, color: o.color, url: o.web) }
        if let c = catalog.first(where: { $0.id == id }) { return c.shelfGame }
        let r = history.results(for: id).first
        return ShelfGame(id: id, name: r?.gameName ?? id.capitalized, icon: r?.gameIcon ?? "🎲", color: ShelfGame.color(for: id), url: nil)
    }

    var shelfGames: [ShelfGame] { shelf.map(game) }

    func onShelf(_ id: String) -> Bool { shelf.contains(id) }

    func add(_ id: String, fromDiscover: Bool = false) {
        guard !shelf.contains(id) else { return }
        shelf.append(id)
        saveShelf()
        if fromDiscover { GameCenter.shared.discovered() }
    }

    func remove(_ id: String) {
        shelf.removeAll { $0 == id }
        saveShelf()
    }

    func move(from: IndexSet, to: Int) {
        shelf.move(fromOffsets: from, toOffset: to)
        saveShelf()
    }

    func setGoal(_ n: Int) {
        goal = n
        ShelfSettings.goal = n
        afterChange()
    }

    private func saveShelf() {
        ShelfSettings.shelf = shelf
        ShelfSnapshot.write(shelfGames)
        afterChange()
    }

    // MARK: Today

    var playedToday: Set<String> { history.gamesPlayed(on: today) }
    var shelfPlayedToday: [String] { shelf.filter { playedToday.contains($0) } }
    var leftToday: [String] { shelf.filter { !playedToday.contains($0) } }
    var goalCount: Int { ShelfSettings.goalCount(shelfSize: shelf.count) }
    var shelfDone: Bool { !shelf.isEmpty && shelfPlayedToday.count >= goalCount }
    var shelfStreak: Int { history.shelfStreak(today: today) }

    /// Today's results for one game (Parity can have two: Easy and Hard).
    func todayResults(_ id: String) -> [ShelfResult] { history.results(on: today).filter { $0.gameId == id } }

    // MARK: Pasting

    /// Logs every result found in pasted text. Says what happened either way.
    func paste(_ text: String) {
        let found = Parser.shared.parse(text, day: today)
        guard !found.isEmpty else {
            Haptics.shared.nothing()
            toast = "No game result in what you pasted. Copy the share text from the game, then paste it here."
            return
        }
        PastedStore.add(found)
        for r in found where !shelf.contains(r.gameId) { shelf.append(r.gameId) }
        saveShelf()
        refresh(animate: true)
        Haptics.shared.logged()
        let names = found.map { game($0.gameId).name }
        toast = "Logged " + ListFormatter.localizedString(byJoining: names) + "."
    }

    func deletePasted(_ r: ShelfResult) {
        PastedStore.remove(r)
        refresh(animate: false)
    }

    // MARK: Opening a game

    /// Where Play goes, tried in order until one opens: one of our games opens its own app when it's installed
    /// (gameshelf-<id>://today), otherwise its App Store page, or its website when it has no listing yet. Other games open
    /// their link, which iOS hands to their app when it has one (the NYT and LinkedIn links do).
    nonisolated static func playTargets(_ id: String, web: URL?, originals: [Original] = Original.all) -> [URL] {
        guard let o = originals.first(where: { $0.id == id }) else { return web.map { [$0] } ?? [] }
        return [o.scheme, o.appStore ?? o.web]
    }

    func open(_ id: String) {
        let g = game(id)
        let targets = Self.playTargets(id, web: g.url)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GSNoOpen") {
            toast = "Would open \(g.name)"
            return
        }
        #endif
        guard !targets.isEmpty else {
            toast = "No link for \(g.name) yet."
            return
        }
        Self.openFirst(targets)
    }

    /// Opens the first URL that something on this phone answers. A gameshelf-<id> link fails when that game's app isn't
    /// installed; an https link always opens (in its app or in Safari).
    private static func openFirst(_ urls: [URL]) {
        guard let url = urls.first else { return }
        UIApplication.shared.open(url, options: [:]) { ok in
            if !ok { openFirst(Array(urls.dropFirst())) }
        }
    }

    // MARK: Sharing

    /// The day as text, in the website's shape (generateTodayRecapMessage): date, each game with its result, the streak.
    func shareText(for day: DayKey) -> String {
        let f = DateFormatter()
        f.dateFormat = "EEE MMM d"
        var lines = ["📚 My Game Shelf · \(f.string(from: day.date))", ""]
        let results = history.results(on: day)
        let order = shelf + results.map(\.gameId).filter { !shelf.contains($0) }
        for id in order {
            for r in results where r.gameId == id {
                let g = game(id)
                let mode = r.mode.map { " (\($0.replacingOccurrences(of: " daily", with: "")))" } ?? ""
                lines.append("\(g.icon) \(g.name)\(mode): \(r.won ? "" : "✗ ")\(r.summary)")
                if let grid = r.grid, grid.count <= 80 { lines.append(grid) }
            }
        }
        let streak = history.shelfStreak(today: day)
        lines.append("")
        if streak > 1 { lines.append("🔥 \(streak) days in a row") }
        lines.append("Try it: https://gameshelf.co/")
        return lines.joined(separator: "\n")
    }

    // MARK: After any change

    private func afterChange() {
        WidgetCenter.shared.reloadAllTimelines()
        let left = leftToday.map { game($0).name }
        let streak = shelfStreak
        Task { await Reminders.shared.reschedule(leftToday: left, streak: streak) }
        GameCenter.shared.report(history, today: today)
    }

    /// Clears what Game Shelf itself keeps: pasted results and settings. The games' own files are theirs and stay.
    func reset() {
        PastedStore.save([])
        ShelfSettings.reset()
        UserDefaults.standard.removeObject(forKey: "lastVisit")
        shelf = ShelfSettings.shelf
        goal = 0
        Reminders.shared.turnOff()
        Reminders.shared.asked = false
        saveShelf()
        refresh(animate: false)
        toast = "Game Shelf's own data is cleared. The games keep their results."
    }
}
