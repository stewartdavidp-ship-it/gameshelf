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

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// The reminder isn't shown while Slate is already open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
}
