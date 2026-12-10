import GameKit
import UIKit

/// Game Center for the shelf as a whole, not any one game: the longest shelf streak and a few achievements. Fails
/// quietly: Game Shelf works the same signed out or before the items exist in App Store Connect.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    enum Board: String { case shelfStreak = "gameshelf.shelf_streak" }

    enum Achievement: String, CaseIterable {
        case firstResult = "gameshelf.first_result"   // a result arrived from a game app
        case allFour = "gameshelf.all_four"           // Slate, Parity, Rungs and Quotle on one day
        case streak7 = "gameshelf.streak_7"
        case streak30 = "gameshelf.streak_30"
        case games100 = "gameshelf.games_100"         // 100 results on the shelf
        case discovered = "gameshelf.discovered"      // a game added from Discover
    }

    @Published private(set) var signedIn = false

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GSNoGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                if let vc { Self.present(vc) }
                self?.signedIn = GKLocalPlayer.local.isAuthenticated
            }
        }
    }

    /// Sends what the history shows: the best shelf streak, and the achievements it has earned.
    func report(_ history: ShelfHistory, today: DayKey) {
        guard signedIn else { return }
        let best = history.bestShelfStreak(today: today)
        if best > 0 {
            GKLeaderboard.submitScore(best, context: 0, player: GKLocalPlayer.local, leaderboardIDs: [Board.shelfStreak.rawValue]) { _ in }
        }
        let current = history.shelfStreak(today: today)
        var progress: [(Achievement, Double)] = []
        if history.results.contains(where: { $0.source == "ios-app" }) { progress.append((.firstResult, 100)) }
        let four = Set(Original.appGames.map(\.id))
        if history.byDay.values.contains(where: { four.isSubset(of: Set($0.map(\.gameId))) }) { progress.append((.allFour, 100)) }
        progress.append((.streak7, min(100, Double(max(current, best)) / 7 * 100)))
        progress.append((.streak30, min(100, Double(max(current, best)) / 30 * 100)))
        progress.append((.games100, min(100, Double(history.results.count))))
        let list = progress.filter { $0.1 > 0 }.map { a, p -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; return g
        }
        GKAchievement.report(list) { _ in }
    }

    func discovered() {
        guard signedIn else { return }
        let g = GKAchievement(identifier: Achievement.discovered.rawValue)
        g.percentComplete = 100; g.showsCompletionBanner = true
        GKAchievement.report([g]) { _ in }
    }

    /// Game Center's own screen. Returns false when the player isn't signed in (then it asks iOS to sign in).
    @discardableResult
    func show() -> Bool {
        guard signedIn else { signIn(); return false }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
        return true
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
