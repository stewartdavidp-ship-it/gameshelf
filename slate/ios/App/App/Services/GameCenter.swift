import GameKit
import UIKit

/// Game Center: who the player is, the leaderboards and the achievements. Everything here fails quietly: Slate plays
/// the same with Game Center off, signed out, or not yet set up in App Store Connect.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    /// Leaderboard ids, as set up in App Store Connect. Scores sort low to high (lower is better).
    enum Board: String, CaseIterable {
        case dailyEasy = "slate.daily.easy"     // resets every day
        case dailyHard = "slate.daily.hard"     // resets every day
        case streak = "slate.streak"            // best streak, high to low
    }

    enum Achievement: String, CaseIterable {
        case firstWin = "slate.first_win"
        case perfect = "slate.perfect"
        case master = "slate.master"
        case noReveals = "slate.no_reveals"
        case hardWin = "slate.hard_win"
        case streak3 = "slate.streak_3"
        case streak7 = "slate.streak_7"
        case streak30 = "slate.streak_30"
    }

    @Published private(set) var signedIn = false
    @Published private(set) var playerName: String?

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SlateNoGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                if let vc { Self.present(vc) }
                self?.signedIn = GKLocalPlayer.local.isAuthenticated
                self?.playerName = GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.displayName : nil
            }
        }
    }

    /// Sends a finished daily game: its leaderboard, the streak, and any achievements it earned.
    func report(_ game: Game, stats: Stats) {
        guard signedIn, !game.practice else { return }
        let local = GKLocalPlayer.local
        if game.won {
            let board: Board = game.mode == .easy ? .dailyEasy : .dailyHard
            GKLeaderboard.submitScore(game.score, context: 0, player: local, leaderboardIDs: [board.rawValue]) { _ in }
        }
        GKLeaderboard.submitScore(stats.maxStreak, context: 0, player: local, leaderboardIDs: [Board.streak.rawValue]) { _ in }

        var done: [Achievement] = []
        if game.won {
            done.append(.firstWin)
            if game.score == 0 { done.append(.perfect) }
            if let r = game.rating, ["Perfect", "Master"].contains(r.key) { done.append(.master) }
            if game.revealCount == 0 { done.append(.noReveals) }
            if game.mode == .hard { done.append(.hardWin) }
        }
        let streakSteps: [(Achievement, Int)] = [(.streak3, 3), (.streak7, 7), (.streak30, 30)]
        let streakProgress = streakSteps.map { a, n in (a, min(100, Double(stats.currentStreak) / Double(n) * 100)) }
        var list = done.map { a -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = 100; g.showsCompletionBanner = true; return g
        }
        list += streakProgress.filter { $0.1 > 0 }.map { a, p in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; return g
        }
        GKAchievement.report(list) { _ in }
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
