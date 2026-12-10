import GameKit
import SwiftUI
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

    /// Slate doesn't sign in at launch, where Apple would greet the player with a made-up nickname out of nowhere
    /// (servicehouse ios-apps.md section 11). It signs in after the first finished game, or on a leaderboard tap.
    private var started = false
    private var whenSignedIn: [() -> Void] = []

    /// Signs in (once per launch) and runs `then` when signed in. Already signed in: runs it now.
    func signIn(then: (() -> Void)? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-SlateNoGameCenter") { return }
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

    // MARK: The one-time name card

    /// Shared by every Game Shelf game, so a player who answers in one game isn't asked again in another.
    static let nameAskedKey = "gamecenter.nameAsked"
    static var sharedDefaults: UserDefaults { UserDefaults(suiteName: ShelfStore.group) ?? .standard }

    static func shouldAskName(_ d: UserDefaults) -> Bool { !d.bool(forKey: nameAskedKey) }
    static func markNameAsked(_ d: UserDefaults) { d.set(true, forKey: nameAskedKey) }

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
        func gameCenterViewControllerDidFinish(_ vc: GKGameCenterViewController) { vc.dismiss(animated: true) }
    }

    #if DEBUG
    /// Debug-only: show the card with a made-up name, for the UI test and screenshots.
    func showNameCardForTesting(_ name: String) {
        playerName = name
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.presentNameCard() }
    }
    #endif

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
        signIn { GKAccessPoint.shared.trigger(state: .leaderboards) {} }
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
