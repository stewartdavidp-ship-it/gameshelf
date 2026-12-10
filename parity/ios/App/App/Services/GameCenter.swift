import GameKit
import UIKit

/// Game Center: who the player is, the leaderboards and the achievements. Everything here fails quietly: Parity plays
/// the same with Game Center off, signed out, or not yet set up in App Store Connect.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    /// Leaderboard ids, as set up in App Store Connect by ios.py from the record.
    enum Board: String, CaseIterable {
        case dailyEasy = "parity.daily.easy"     // moves on today's Easy board, fewer is better, resets every day
        case dailyHard = "parity.daily.hard"     // the same for Hard
        case streak = "parity.streak"            // best streak, high to low

        static func daily(_ r: Rules) -> Board { r == .easy ? .dailyEasy : .dailyHard }
    }

    enum Achievement: String, CaseIterable {
        case firstHome = "parity.first_home"
        case onPar = "parity.on_par"
        case hardHome = "parity.hard_home"
        case hardPar = "parity.hard_par"
        case ladder = "parity.ladder"
        case streak7 = "parity.streak_7"
        case sundayHard = "parity.sunday_hard"
        case unaided = "parity.unaided"
    }

    @Published private(set) var signedIn = false
    @Published private(set) var playerName: String?

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-ParityNoGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                if let vc { Self.present(vc) }
                self?.signedIn = GKLocalPlayer.local.isAuthenticated
                self?.playerName = GKLocalPlayer.local.isAuthenticated ? GKLocalPlayer.local.displayName : nil
            }
        }
    }

    /// Sends a finished daily board: its leaderboard, the streak, and any achievements it earned.
    func report(_ game: Game, stats: Stats) {
        guard signedIn, let day = game.kind.day else { return }
        let local = GKLocalPlayer.local
        if game.won {
            GKLeaderboard.submitScore(game.moves, context: 0, player: local, leaderboardIDs: [Board.daily(game.rules).rawValue]) { _ in }
        }
        GKLeaderboard.submitScore(stats.maxStreak, context: 0, player: local, leaderboardIDs: [Board.streak.rawValue]) { _ in }

        var done: [Achievement] = []
        if game.won {
            done.append(.firstHome)
            if game.perfect { done.append(.onPar) }
            if game.rules == .hard { done.append(.hardHome) }
            if game.rules == .hard && game.perfect { done.append(.hardPar) }
            if game.rules == .hard && day.weekday == 0 { done.append(.sundayHard) }
            if game.perfect && game.hintsUsed == 0 && game.backSteps == 0 { done.append(.unaided) }
        }
        if stats.starterDone { done.append(.ladder) }
        var list = done.map { a -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = 100; g.showsCompletionBanner = true; return g
        }
        let p = min(100, Double(stats.streak) / 7 * 100)
        if p > 0 { let g = GKAchievement(identifier: Achievement.streak7.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; list.append(g) }
        GKAchievement.report(list) { _ in }
    }

    /// The Starter ladder finished (not a daily board, so it's sent on its own).
    func reportLadder() {
        guard signedIn else { return }
        let g = GKAchievement(identifier: Achievement.ladder.rawValue); g.percentComplete = 100; g.showsCompletionBanner = true
        GKAchievement.report([g]) { _ in }
    }

    struct Standing: Equatable { let rank: Int; let players: Int; var topPercent: Int { max(1, Int((Double(rank) / Double(max(players, 1)) * 100).rounded(.up))) } }

    /// The player's place on today's leaderboard, if Game Center knows it.
    func todayStanding(rules: Rules) async -> Standing? {
        guard signedIn else { return nil }
        let id = Board.daily(rules).rawValue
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
