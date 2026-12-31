import SwiftUI

@main
struct WordBoxingApp: App {
    @StateObject private var store = Store()
    @StateObject private var account = OnlineAccount()

    var body: some Scene {
        WindowGroup {
            RootView(store: store, account: account)
                .modifier(DebugNarrow())
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
                .onAppear {
                    Haptics.shared.prepare()
                    #if DEBUG
                    let a = ProcessInfo.processInfo.arguments
                    if let i = a.firstIndex(of: "-WordBoxingNameCard"), i + 1 < a.count { GameCenter.shared.showNameCardForTesting(a[i + 1]) }
                    #endif
                }
        }
    }
}

/// Debug builds only: `-WordBoxingNarrow 507` shows the app in a column that many points wide, the width iPad split screen
/// gives at half a 13-inch screen. The simulator can't split its screen from a test, so the tap test uses this to check
/// the narrow-window layout. Release builds ignore it.
struct DebugNarrow: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-WordBoxingNarrow"), i + 1 < args.count, let w = Double(args[i + 1]) {
            content.frame(width: w).environment(\.horizontalSizeClass, .compact)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.ignoresSafeArea())
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Which screen is up. A plain switch rather than a navigation stack: every screen draws its own back button.
struct RootView: View {
    @ObservedObject var store: Store
    @ObservedObject var account: OnlineAccount

    enum Route { case home, setup(passPlay: Bool), local(LocalMatch), online, onlineMatch(OnlineMatch), menu }
    @State private var route: Route = .home
    @ObservedObject private var gameCenter = GameCenter.shared

    var body: some View {
        GeometryReader { g in
            screens
                .frame(width: g.size.width, height: g.size.height)
                .environment(\.gameLayout, GameLayout(width: g.size.width, height: g.size.height))
                .environment(\.keysLive, gameCenter.nameCard == nil)
        }
        .onOpenURL(perform: open)
    }

    private var screens: some View {
        ZStack {
            Arena()
            switch route {
            case .home:
                HomeView(store: store, account: account,
                         onComputer: { go(.setup(passPlay: false)) }, onPassPlay: { go(.setup(passPlay: true)) },
                         onOnline: { go(.online) }, onMenu: { go(.menu) })
            case .setup(let passPlay):
                SetupView(store: store, passPlay: passPlay, onStart: {
                    go(.local(LocalMatch(kind: passPlay ? .passPlay : .computer(store.level), mode: store.mode, store: store,
                                         seed: Self.seed ?? UInt64.random(in: 1...UInt64.max))))
                }, onBack: { go(.home) })
            case .local(let m):
                LocalMatchView(match: m, onRematch: { go(.local($0)) }, onHome: { go(.home) })
                    .id(ObjectIdentifier(m))
            case .online:
                OnlineHubView(account: account, onMatch: { go(.onlineMatch($0)) }, onBack: { go(.home) })
            case .onlineMatch(let m):
                OnlineMatchView(match: m, account: account, store: store, onHome: { m.stop(); go(.online) })
                    .id(ObjectIdentifier(m))
            case .menu:
                MenuView(store: store, account: account, onBack: { go(.home) })
            }
            if let name = gameCenter.nameCard { GameCenterNameCard(name: name, answer: gameCenter.answerNameCard) }
        }
    }

    /// The Game Shelf hub opens gameshelf-wordboxing://today (servicehouse ios-apps.md 11). Word Boxing has no daily
    /// game, so it opens the home screen, unless a match is under way: that is never thrown away by a link.
    private func open(_ url: URL) {
        guard DeepLink.opensHome(url) else { return }
        switch route {
        case .local, .onlineMatch: return
        default: go(.home)
        }
    }

    private func go(_ r: Route) { withAnimation(.easeInOut(duration: 0.2)) { route = r } }

    /// Tests can fix the computer's choices with -WordBoxingSeed <n>.
    static let seed: UInt64? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-WordBoxingSeed"), i + 1 < a.count else { return nil }
        return UInt64(a[i + 1])
    }()
}

/// Shown once per phone, across every Game Shelf game, after the first Game Center sign-in: Apple may have made up the
/// player's nickname, and this is where they learn they can change it (servicehouse ios-apps.md 11). Wording and
/// accessibility ids match Slate's card.
struct GameCenterNameCard: View {
    let name: String
    let answer: (_ change: Bool) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 16) {
                Image(systemName: "person.crop.circle.badge.checkmark").font(.system(size: 44)).foregroundStyle(Theme.gold)
                Text("Your leaderboard name").font(Theme.text(22, .heavy)).foregroundStyle(Theme.ink)
                (Text("On leaderboards you'll appear as ") + Text(name).bold().foregroundColor(Theme.ink) + Text("."))
                    .font(Theme.text(17)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
                    .accessibilityIdentifier("name-card-text")
                BigButton(title: "Change name", id: "name-change") { answer(true) }
                Button("Keep it") { answer(false) }.font(Theme.text(16, .semibold)).foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("name-keep")
            }
            .padding(24)
            .background(Color(hex: 0x1B1E26), in: RoundedRectangle(cornerRadius: 22))
            .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Theme.gold.opacity(0.35)))
            .padding(.horizontal, 28)
            .frame(maxWidth: 480)
        }
        .transition(.opacity)
    }
}

/// Links the app answers: gameshelf-wordboxing://today from the Game Shelf hub.
enum DeepLink {
    static let scheme = "gameshelf-wordboxing"

    static func opensHome(_ url: URL) -> Bool {
        url.scheme?.lowercased() == scheme && (url.host?.lowercased() == "today" || url.host == nil || url.host == "")
    }
}
