import GameKit
import SwiftUI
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
    @Published private(set) var playerName: String?

    /// Game Shelf doesn't sign in at launch, where Apple would greet the player with a made-up nickname out of nowhere
    /// (servicehouse ios-apps.md section 11). It signs in when a new result arrives (back from a game, or a paste) or on
    /// a tap of Game Center in More.
    private var started = false
    private var whenSignedIn: [() -> Void] = []

    /// Signs in (once per launch) and runs `then` when signed in. Already signed in: runs it now.
    func signIn(then: (() -> Void)? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-GSNoGameCenter") { return }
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
                if Self.shouldAskName(SharedFolder.defaults) { self.presentNameCard() }
            }
        }
    }

    // MARK: The one-time name card

    /// Shared by every Game Shelf app, so a player who answered in one game isn't asked again here.
    static let nameAskedKey = "gamecenter.nameAsked"
    static func shouldAskName(_ d: UserDefaults) -> Bool { !d.bool(forKey: nameAskedKey) }
    static func markNameAsked(_ d: UserDefaults) { d.set(true, forKey: nameAskedKey) }

    private var nameCard: UIViewController?

    private func presentNameCard() {
        guard nameCard == nil else { return }
        let host = UIHostingController(rootView: NameCardView(name: playerName ?? "",
                                                              keep: { [weak self] in self?.keepName() },
                                                              change: { [weak self] in self?.changeName() }))
        host.overrideUserInterfaceStyle = .dark
        host.isModalInPresentation = true   // answered with a button, so the answer is remembered
        host.sheetPresentationController?.detents = [.medium()]
        nameCard = host
        KeyCatcher.release()   // so Escape reaches the card
        Self.present(host)
    }

    /// "Keep it": close the card for good.
    func keepName() {
        Self.markNameAsked(SharedFolder.defaults)
        nameCard?.dismiss(animated: true) { KeyCatcher.wake() }
        nameCard = nil
    }

    /// "Change name": close the card for good and open Apple's profile screen, where the nickname is edited.
    func changeName() {
        Self.markNameAsked(SharedFolder.defaults)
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
        func gameCenterViewControllerDidFinish(_ vc: GKGameCenterViewController) { vc.dismiss(animated: true) { KeyCatcher.wake() } }
    }

    #if DEBUG
    /// Debug-only: show the card with a made-up name, for the UI test.
    func showNameCardForTesting(_ name: String) {
        playerName = name
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.presentNameCard() }
    }
    #endif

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

    /// Game Center's own screen. Returns false when the player isn't signed in yet: it signs in, and opens the screen
    /// once that's done.
    @discardableResult
    func show() -> Bool {
        let open = { GKAccessPoint.shared.trigger(state: .leaderboards) {} }
        guard signedIn else { signIn(then: open); return false }
        open()
        return true
    }

    private static func present(_ vc: UIViewController) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        top?.present(vc, animated: true)
    }
}
