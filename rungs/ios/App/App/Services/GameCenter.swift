import GameKit
import SwiftUI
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
    @Published private(set) var playerName: String?

    /// Rungs doesn't sign in at launch, where Apple would greet the player with a made-up nickname out of nowhere
    /// (servicehouse ios-apps.md section 11). It signs in after the first finished daily game, or on a leaderboard or
    /// achievements tap. The same model as Slate's, so every Game Shelf game behaves alike.
    private var started = false
    private var whenSignedIn: [() -> Void] = []

    /// Signs in (once per launch) and runs `then` when signed in. Already signed in: runs it now.
    func signIn(then: (() -> Void)? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-RungsNoGameCenter") { return }
        #endif
        if signedIn { then?(); return }
        if let then { whenSignedIn.append(then) }
        guard !started else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                guard let self else { return }
                if let vc { Self.present(vc) }
                let ok = GKLocalPlayer.local.isAuthenticated
                self.signedIn = ok
                self.playerName = ok ? GKLocalPlayer.local.displayName : nil
                guard ok else { return }
                let waiting = self.whenSignedIn; self.whenSignedIn = []
                waiting.forEach { $0() }
                if Self.shouldAskName(Self.sharedDefaults) { self.presentNameCard() }
            }
        }
    }

    /// Whether Game Center can be used in this run (false only in tests that turn it off).
    static var available: Bool {
        #if DEBUG
        return !ProcessInfo.processInfo.arguments.contains("-RungsNoGameCenter")
        #else
        return true
        #endif
    }

    // MARK: The one-time name card

    /// Shared by every Game Shelf game, so a player who answers in one game isn't asked again in another.
    nonisolated static let nameAskedKey = "gamecenter.nameAsked"
    nonisolated static var sharedDefaults: UserDefaults { UserDefaults(suiteName: ShelfStore.group) ?? .standard }

    nonisolated static func shouldAskName(_ d: UserDefaults) -> Bool { !d.bool(forKey: nameAskedKey) }
    nonisolated static func markNameAsked(_ d: UserDefaults) { d.set(true, forKey: nameAskedKey) }

    private var nameCard: UIViewController?

    /// Shown once, over whatever is on screen (often the results sheet, since sign-in follows the first finished game).
    private func presentNameCard() {
        guard nameCard == nil else { return }
        let host = UIHostingController(rootView: NameCardView(name: playerName ?? "",
                                                              keep: { [weak self] in self?.keepName() },
                                                              change: { [weak self] in self?.changeName() }))
        host.overrideUserInterfaceStyle = .dark
        host.isModalInPresentation = true   // answered with a button, so the answer is remembered
        host.sheetPresentationController?.detents = [.medium()]
        nameCard = host
        Self.present(host)
    }

    /// "Keep it": close the card for good.
    func keepName() {
        Self.markNameAsked(Self.sharedDefaults)
        nameCard?.dismiss(animated: true)
        nameCard = nil
    }

    /// "Change name": close the card for good and open Apple's profile screen, where the nickname is edited.
    func changeName() {
        Self.markNameAsked(Self.sharedDefaults)
        let open = {
            let vc = GKGameCenterViewController(state: .localPlayerProfile)
            vc.gameCenterDelegate = Self.closer
            Self.present(vc)
        }
        if let card = nameCard { card.dismiss(animated: true, completion: open) } else { open() }
        nameCard = nil
    }

    private static let closer = Closer()
    private final class Closer: NSObject, GKGameCenterControllerDelegate {
        nonisolated func gameCenterViewControllerDidFinish(_ vc: GKGameCenterViewController) {
            Task { @MainActor in vc.dismiss(animated: true) }
        }
    }

    #if DEBUG
    /// Debug-only: show the card with a made-up name, for the UI test and screenshots.
    func showNameCardForTesting(_ name: String) {
        playerName = name
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.presentNameCard() }
    }
    #endif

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

    /// Opens Game Center's own leaderboards screen, signing in first if need be.
    func showLeaderboards() {
        signIn { GKAccessPoint.shared.trigger(state: .leaderboards) {} }
    }

    /// Opens Game Center's achievements screen, signing in first if need be.
    func showAchievements() {
        signIn { GKAccessPoint.shared.trigger(state: .achievements) {} }
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
