import GameKit
import SwiftUI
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

    /// The shared App Group key (servicehouse ios-apps.md section 11): set once the player has answered the name card in
    /// any Game Shelf game, so no other game asks again.
    nonisolated static let nameAskedKey = "gamecenter.nameAsked"
    nonisolated static var sharedDefaults: UserDefaults { UserDefaults(suiteName: ShelfStore.group) ?? .standard }
    /// Whether to show "On leaderboards you'll appear as …": only while no Game Shelf game has asked on this phone.
    nonisolated static func shouldAskName(_ defaults: UserDefaults) -> Bool { !defaults.bool(forKey: nameAskedKey) }

    private var started = false
    private var waiting: [() -> Void] = []
    private var profileCloser: ProfileCloser?

    /// Signs in to Game Center, then runs `then`. Never called at launch (David, 2026-12-09): signing in makes Apple show
    /// "Welcome back, <nickname>", and a nickname Apple made up looks like someone else's account. So it waits for the
    /// first finished game of the session, or a tap on the leaderboards. Apple's own sign-in screen, if needed, shows then.
    func signIn(then: (() -> Void)? = nil) {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-QuotleNoGameCenter") { return }
        #endif
        if signedIn { then?(); return }
        if let then { waiting.append(then) }
        guard !started else { return }
        started = true
        GKLocalPlayer.local.authenticateHandler = { [weak self] vc, _ in
            Task { @MainActor in
                guard let self else { return }
                if let vc { Self.present(vc); return }  // Apple's sign-in screen; the handler runs again when it's done
                let wasSignedIn = self.signedIn
                self.signedIn = GKLocalPlayer.local.isAuthenticated
                self.playerName = self.signedIn ? GKLocalPlayer.local.displayName : nil
                guard self.signedIn else { self.waiting.removeAll(); return }
                let run = self.waiting
                self.waiting.removeAll()
                run.forEach { $0() }
                if !wasSignedIn { self.askNameOnce() }
            }
        }
    }

    /// A finished game: signs in if this is the session's first, then sends a daily game's scores. `then` runs once the
    /// scores are sent (or right away when Game Center is off), for anything that reads the leaderboard back.
    func finished(_ game: Game, stats: Stats, then: @escaping () -> Void = {}) {
        signIn { [weak self] in
            if !game.practice { self?.report(game, stats: stats) }
            then()
        }
    }

    /// Sends a finished daily game: its leaderboard (tries used, fewer is better), the streak, and achievement progress.
    private func report(_ game: Game, stats: Stats) {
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

    /// Once per phone, across every Game Shelf game: the name the player shows as, with a way to change it.
    private func askNameOnce() {
        guard Self.shouldAskName(Self.sharedDefaults), let name = playerName, !name.isEmpty else { return }
        presentNameCard(name)
    }

    nonisolated static func markNameAsked(_ defaults: UserDefaults) { defaults.set(true, forKey: nameAskedKey) }

    /// Same card as Slate's (gameshelf PR 70), in Quotle's look. Answered with a button, so it can't be swiped away.
    private func presentNameCard(_ name: String) {
        let card = UIHostingController(rootView: NameCard(name: name, change: { [weak self] in
            Self.markNameAsked(Self.sharedDefaults)
            Self.dismissTop { self?.showProfile() }
        }, keep: {
            Self.markNameAsked(Self.sharedDefaults)
            Self.dismissTop {}
        }))
        card.view.backgroundColor = .clear
        card.overrideUserInterfaceStyle = .dark
        card.isModalInPresentation = true
        card.modalPresentationStyle = .pageSheet
        card.sheetPresentationController?.detents = [.medium()]
        Self.present(card)
    }

    #if DEBUG
    /// -QuotleNameCard <name>: shows the card with a made-up name, for the UI test (real sign-in is off in tests).
    func showNameCardForTesting(_ name: String) { presentNameCard(name) }
    #endif

    /// Apple's own profile screen, where the nickname is changed.
    private func showProfile() {
        let vc = GKGameCenterViewController(state: .localPlayerProfile)
        let closer = ProfileCloser { [weak self] in
            vc.dismiss(animated: true)
            self?.playerName = GKLocalPlayer.local.displayName
            self?.profileCloser = nil
        }
        profileCloser = closer
        vc.gameCenterDelegate = closer
        Self.present(vc)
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
        signIn { GKAccessPoint.shared.trigger(state: .leaderboards) {} }
    }

    private static func top() -> UIViewController? {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        var top = scene?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }

    /// Shown over whatever is up (after a game that's usually the story sheet).
    private static func present(_ vc: UIViewController) { top()?.present(vc, animated: true) }

    private static func dismissTop(then: @escaping () -> Void) {
        guard let t = top(), t.presentingViewController != nil else { then(); return }
        t.dismiss(animated: true, completion: then)
    }
}

/// GKGameCenterViewController wants an NSObject to tell it's done.
private final class ProfileCloser: NSObject, GKGameCenterControllerDelegate {
    let done: () -> Void
    init(done: @escaping () -> Void) { self.done = done }
    func gameCenterViewControllerDidFinish(_ gameCenterViewController: GKGameCenterViewController) { done() }
}

/// "On leaderboards you'll appear as …", in Quotle's own look.
struct NameCard: View {
    let name: String
    let change: () -> Void
    let keep: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 46)).foregroundStyle(Theme.gold)
                .padding(.top, 28)
            Text("Your leaderboard name").font(Theme.serif(23)).foregroundStyle(Theme.text)
            (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(Theme.gold) + Text("."))
                .font(Theme.body(17)).foregroundStyle(Theme.text.opacity(0.9)).multilineTextAlignment(.center)
                .padding(.horizontal, 6)
                .accessibilityIdentifier("name-card-text")
            Spacer(minLength: 0)
            Button(action: change) { Text("Change name").goldButton() }.accessibilityIdentifier("name-change")
            Button("Keep it", action: keep).font(Theme.body(16, .medium)).foregroundStyle(Theme.muted)
                .accessibilityIdentifier("name-keep").padding(.bottom, 16)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoomBackground())
    }
}
