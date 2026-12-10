import GameKit
import UIKit

/// Game Center: who the player is, the leaderboards and the achievements. Everything here fails quietly: Rungs plays
/// the same with Game Center off, signed out, or not yet set up in App Store Connect. The ids match the app's
/// ServiceHouse record (ios.game_center), which is where ios.py makes them from.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    enum Board: String, CaseIterable {
        case daily = "rungs.daily"      // today's climb: fewest tries, low to high, resets every day
        case streak = "rungs.streak"    // best streak, high to low
        case climbs = "rungs.climbs"    // daily puzzles climbed, high to low
    }

    enum Achievement: String, CaseIterable {
        case firstClimb = "rungs.first_climb"
        case firstTry = "rungs.first_try"
        case namedLadder = "rungs.named_ladder"
        case hardClimb = "rungs.hard_climb"
        case allKinds = "rungs.all_kinds"
        case lastTry = "rungs.last_try"
        case streak7 = "rungs.streak_7"
        case streak30 = "rungs.streak_30"
    }

    @Published private(set) var signedIn = false

    func signIn() {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-RungsNoGameCenter") { return }
        #endif
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                if let vc { Self.present(vc) }
                self?.signedIn = GKLocalPlayer.local.isAuthenticated
            }
        }
    }

    /// What a finished daily game earns, as achievement ids and percent complete. No Game Center needed, so it's tested.
    nonisolated static func earned(_ game: Game, stats: Stats) -> [(Achievement, Double)] {
        var list: [(Achievement, Double)] = []
        if game.won {
            list.append((.firstClimb, 100))
            if game.perfect { list.append((.firstTry, 100)) }
            if game.puzzle.difficulty == "hard" { list.append((.hardClimb, 100)) }
            if game.tries == Rungs.maxAttempts { list.append((.lastTry, 100)) }
        }
        if game.ladderFound { list.append((.namedLadder, 100)) }
        let kinds = Double(stats.kindsClimbed.count) / Double(Kind.allCases.count) * 100
        if kinds > 0 { list.append((.allKinds, min(100, kinds))) }
        for (a, n) in [(Achievement.streak7, 7.0), (.streak30, 30.0)] where stats.currentStreak > 0 {
            list.append((a, min(100, Double(stats.currentStreak) / n * 100)))
        }
        return list
    }

    /// Sends a finished daily game: today's board, the streak, climbs, and any achievements it earned.
    func report(_ game: Game, stats: Stats) {
        guard signedIn, game.counts else { return }
        let local = GKLocalPlayer.local
        if game.won {
            GKLeaderboard.submitScore(game.tries, context: 0, player: local, leaderboardIDs: [Board.daily.rawValue]) { _ in }
        }
        GKLeaderboard.submitScore(stats.maxStreak, context: 0, player: local, leaderboardIDs: [Board.streak.rawValue]) { _ in }
        GKLeaderboard.submitScore(stats.gamesWon, context: 0, player: local, leaderboardIDs: [Board.climbs.rawValue]) { _ in }
        let list = Self.earned(game, stats: stats).map { a, p -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; return g
        }
        GKAchievement.report(list) { _ in }
    }

    struct Standing: Equatable { let rank: Int; let players: Int; var topPercent: Int { max(1, Int((Double(rank) / Double(max(players, 1)) * 100).rounded(.up))) } }

    /// The player's place on today's leaderboard, if Game Center knows it.
    func todayStanding() async -> Standing? {
        guard signedIn else { return nil }
        guard let board = try? await GKLeaderboard.loadLeaderboards(IDs: [Board.daily.rawValue]).first,
              let entries = try? await board.loadEntries(for: .global, timeScope: .today, range: NSRange(location: 1, length: 1)),
              let me = entries.0 else { return nil }
        return Standing(rank: me.rank, players: entries.2)
    }

    /// Opens Game Center's own leaderboards screen.
    func showLeaderboards() {
        guard signedIn else { signIn(); return }
        GKAccessPoint.shared.trigger(state: .leaderboards) {}
    }

    /// Opens Game Center's achievements screen.
    func showAchievements() {
        guard signedIn else { signIn(); return }
        GKAccessPoint.shared.trigger(state: .achievements) {}
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
