import GameKit
import UIKit

/// Game Center: who the player is, the leaderboards and the achievements. Everything here fails quietly: Quotle plays
/// the same with Game Center off, signed out, or not yet set up in App Store Connect.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    /// Leaderboard ids, as set up in App Store Connect. Scores sort low to high (lower is better).
    enum Board: String, CaseIterable {
        case dailyEasy = "quotle.daily.easy"     // tries used, resets every day
        case dailyHard = "quotle.daily.hard"     // tries used, resets every day
        case streak = "quotle.streak"            // best streak, high to low
    }

    enum Achievement: String, CaseIterable {
        case firstWin = "quotle.first_win"
        case bullseye = "quotle.bullseye"
        case streak7 = "quotle.streak_7"
        case streak30 = "quotle.streak_30"
        case hardHero = "quotle.hard_10"
        case mixup = "quotle.mixup"
        case scholar = "quotle.wins_50"
        case everyEra = "quotle.every_era"
    }

    /// How many different eras a win in each of earns "Every Era".
    nonisolated static let eraGoal = 6

    @Published private(set) var signedIn = false
    @Published private(set) var playerName: String?

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-QuotleNoGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                if let vc { Self.present(vc) }
                self?.signedIn = GKLocalPlayer.local.isAuthenticated
                self?.playerName = GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.displayName : nil
            }
        }
    }

    /// Sends a finished daily game: its leaderboard (tries used, fewer is better), the streak, and achievement progress.
    func report(_ game: Game, stats: Stats) {
        guard signedIn, !game.practice else { return }
        let local = GKLocalPlayer.local
        if game.won {
            let board: Board = game.mode == .easy ? .dailyEasy : .dailyHard
            GKLeaderboard.submitScore(game.attempts, context: 0, player: local, leaderboardIDs: [board.rawValue]) { _ in }
        }
        GKLeaderboard.submitScore(stats.maxStreak, context: 0, player: local, leaderboardIDs: [Board.streak.rawValue]) { _ in }
        let list = Self.progress(stats: stats).filter { $0.1 > 0 }.map { a, p -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; return g
        }
        GKAchievement.report(list) { _ in }
    }

    /// Each achievement's progress, 0 to 100, from the lifetime stats alone (so a reinstall can't lose or fake one).
    nonisolated static func progress(stats: Stats) -> [(Achievement, Double)] {
        func pct(_ have: Int, _ need: Int) -> Double { min(100, Double(have) / Double(need) * 100) }
        return [
            (.firstWin, pct(stats.gamesWon, 1)),
            (.bullseye, pct(stats.firstTryWins, 1)),
            (.streak7, pct(stats.maxStreak, 7)),
            (.streak30, pct(stats.maxStreak, 30)),
            (.hardHero, pct(stats.hardModeWins, 10)),
            (.mixup, pct(stats.mixupsSpotted, 1)),
            (.scholar, pct(stats.gamesWon, 50)),
            (.everyEra, pct(stats.periodWins.filter { $0.value > 0 }.count, eraGoal)),
        ]
    }

    struct Standing: Equatable { let rank: Int; let players: Int; var topPercent: Int { max(1, Int((Double(rank) / Double(max(players, 1)) * 100).rounded(.up))) } }

    /// The player's place on today's leaderboard, if Game Center knows it.
    func todayStanding(mode: Mode) async -> Standing? {
        guard signedIn else { return nil }
        let id = (mode == .easy ? Board.dailyEasy : Board.dailyHard).rawValue
        guard let board = try? await GKLeaderboard.loadLeaderboards(IDs: [id]).first,
              let entries = try? await board.loadEntries(for: .global, timeScope: .today, range: NSRange(location: 1, length: 1)),
              let me = entries.0 else { return nil }
        return Standing(rank: me.rank, players: entries.2)
    }

    /// Opens Game Center's own leaderboards screen.
    func showLeaderboards() {
        guard signedIn else { signIn(); return }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
