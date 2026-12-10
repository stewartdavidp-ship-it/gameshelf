import GameKit
import UIKit

/// Game Center: leaderboards and achievements. It never gates play, and everything here fails quietly: Word Boxing plays
/// the same with Game Center off, signed out, or not yet set up in App Store Connect.
@MainActor
final class GameCenter: ObservableObject {
    static let shared = GameCenter()

    /// Leaderboard ids, as set up in App Store Connect by ios.py from the record.
    enum Board: String, CaseIterable {
        case rating = "wordboxing.rating"            // the online rating, latest
        case matchWins = "wordboxing.match_wins"     // matches won, all time
        case bestStreak = "wordboxing.best_streak"   // longest win streak
    }

    enum Achievement: String, CaseIterable {
        case firstKO = "wordboxing.first_ko"            // win a match
        case flawless = "wordboxing.flawless"           // win 2-0
        case beatChamp = "wordboxing.beat_champ"        // beat the Champ computer
        case onlineWin = "wordboxing.online_win"        // win an online match
        case advancedWin = "wordboxing.advanced_win"    // win in Advanced
        case oneLetter = "wordboxing.one_letter"        // knock out with one letter showing
        case streak5 = "wordboxing.streak_5"            // five match wins in a row
        case passPlay = "wordboxing.pass_play"          // finish a Pass & Play match
    }

    @Published private(set) var signedIn = false
    /// The name Game Center shows for this player, when the one-time "you'll appear as" card should show; nil otherwise.
    @Published var nameCard: String?

    /// Where every Game Shelf game remembers that the player answered the name card (servicehouse ios-apps.md 11).
    static let sharedDefaults = UserDefaults(suiteName: "group.com.runmast.gameshelf")
    static let nameAskedKey = "gamecenter.nameAsked"

    /// The card shows once per phone, across all Game Shelf games: only while the shared key is unset.
    static func shouldAskName(_ defaults: UserDefaults?) -> Bool {
        !(defaults?.bool(forKey: nameAskedKey) ?? false)
    }

    private var started = false
    private var pending: [(MatchResult, Stats, Int?)] = []
    private var afterSignIn: (() -> Void)?

    /// Signs in to Game Center. Never at launch: only after the first finished match of the session, or when the player
    /// opens the leaderboards, so Apple's "Welcome back" banner shows when Game Center is actually being used.
    func signIn(then next: (() -> Void)? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-WordBoxingNoGameCenter") { return }
        #endif
        if signedIn { next?(); return }
        if let next { afterSignIn = next }
        guard !started else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                guard let self else { return }
                if let vc { Self.present(vc); return }
                let was = self.signedIn
                self.signedIn = GKLocalPlayer.local.isAuthenticated
                guard self.signedIn, !was else { return }
                let queued = self.pending; self.pending = []
                for (r, stats, rating) in queued { self.send(r, stats: stats, rating: rating) }
                if Self.shouldAskName(Self.sharedDefaults) { self.nameCard = GKLocalPlayer.local.displayName }
                self.afterSignIn?(); self.afterSignIn = nil
            }
        }
    }

    /// The name card's answer (either button): remembered for every Game Shelf game on this phone.
    func answerNameCard(change: Bool) {
        Self.sharedDefaults?.set(true, forKey: Self.nameAskedKey)
        nameCard = nil
        guard change else { return }
        let vc = GKGameCenterViewController(state: .localPlayerProfile)
        vc.gameCenterDelegate = Dismisser.shared
        Self.present(vc)
    }

    #if DEBUG
    /// Debug-only: show the card with a made-up name (-WordBoxingNameCard <name>), for the tap test and screenshots.
    /// "Keep it" still writes the shared key, so the test uses a fresh simulator's App Group or none at all.
    func showNameCardForTesting(_ name: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self.nameCard = name }
    }
    #endif

    private final class Dismisser: NSObject, GKGameCenterControllerDelegate {
        static let shared = Dismisser()
        func gameCenterViewControllerDidFinish(_ vc: GKGameCenterViewController) { vc.dismiss(animated: true) }
    }

    /// Sends a finished match: the leaderboards and any achievements it earned.
    /// The first finished match of a session is what signs in; its result is sent once sign-in completes.
    func report(_ r: MatchResult, stats: Stats, rating: Int?) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-WordBoxingNoGameCenter") { return }
        #endif
        // Sign in once the finish screen is up (600 ms, as Slate does after its results sheet appears), so Apple's sign-in
        // screen never presents in the middle of the screen change or over the share sheet.
        guard signedIn else {
            pending.append((r, stats, rating))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.signIn() }
            return
        }
        send(r, stats: stats, rating: rating)
    }

    private func send(_ r: MatchResult, stats: Stats, rating: Int?) {
        let local = GKLocalPlayer.local
        GKLeaderboard.submitScore(stats.wins, context: 0, player: local, leaderboardIDs: [Board.matchWins.rawValue]) { _ in }
        GKLeaderboard.submitScore(stats.bestStreak, context: 0, player: local, leaderboardIDs: [Board.bestStreak.rawValue]) { _ in }
        if let rating { GKLeaderboard.submitScore(rating, context: 0, player: local, leaderboardIDs: [Board.rating.rawValue]) { _ in } }

        var done: [Achievement] = []
        if r.kind == .passPlay { done.append(.passPlay) }
        if r.won && r.kind != .passPlay {
            done.append(.firstKO)
            if r.flawless { done.append(.flawless) }
            if r.mode == .advanced { done.append(.advancedWin) }
            if case .online = r.kind { done.append(.onlineWin) }
            if r.kind == .computer(.champ) { done.append(.beatChamp) }
        }
        if r.oneLetterKO && r.kind != .passPlay { done.append(.oneLetter) }
        var list = done.map { a -> GKAchievement in
            let g = GKAchievement(identifier: a.rawValue); g.percentComplete = 100; g.showsCompletionBanner = true; return g
        }
        let p = min(100, Double(stats.bestStreak) / 5 * 100)
        if p > 0 { let g = GKAchievement(identifier: Achievement.streak5.rawValue); g.percentComplete = p; g.showsCompletionBanner = p >= 100; list.append(g) }
        GKAchievement.report(list) { _ in }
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
