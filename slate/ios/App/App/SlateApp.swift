import SwiftUI
import UserNotifications

@main
struct SlateApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: Store
    @StateObject private var model: GameModel
    @Environment(\.scenePhase) private var phase

    init() {
        let store = Store()
        _store = StateObject(wrappedValue: store)
        _model = StateObject(wrappedValue: GameModel(store: store))
    }

    var body: some Scene {
        WindowGroup {
            GameView(model: model, store: store)
                .modifier(DebugNarrow())
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
                .onAppear {
                    #if DEBUG
                    let args = ProcessInfo.processInfo.arguments
                    if let i = args.firstIndex(of: "-SlateDemo"), i + 3 < args.count,
                       let before = Int(args[i + 1]), let clues = Int(args[i + 2]), let after = Int(args[i + 3]) {
                        model.playDemo(before: before, clues: clues, after: after)
                    }
                    if let i = args.firstIndex(of: "-SlateNameCard"), i + 1 < args.count {
                        GameCenter.shared.showNameCardForTesting(args[i + 1])
                    }
                    #endif
                }
        }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            Task {
                await Reminders.shared.reschedule(playedToday: store.stats.lastPlayedDate == DayKey.today.description,
                                                  streak: store.stats.liveStreak())
            }
        }
    }
}

/// Debug builds only: `-SlateNarrow 507` shows the game in a column that many points wide, the width iPad split screen
/// gives at half a 13-inch screen. The simulator can't split its screen from a test, so the tap test uses this to
/// check the narrow-window layout. Release builds ignore it.
struct DebugNarrow: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-SlateNarrow"), i + 1 < args.count, let w = Double(args[i + 1]) {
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

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// The reminder isn't shown while Slate is already open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
}
