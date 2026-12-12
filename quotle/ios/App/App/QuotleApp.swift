import SwiftUI
import UserNotifications

@main
struct QuotleApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var store: Store
    @StateObject private var source: QuoteSource
    @StateObject private var model: GameModel
    @Environment(\.scenePhase) private var phase

    init() {
        let store = Store()
        let source = QuoteSource.shared
        _store = StateObject(wrappedValue: store)
        _source = StateObject(wrappedValue: source)
        _model = StateObject(wrappedValue: GameModel(store: store, source: source))
    }

    var body: some Scene {
        WindowGroup {
            GameView(model: model, store: store, source: source)
                .preferredColorScheme(.dark)
                .tint(Theme.gold)
                .onOpenURL { url in if Quotle.isTodayURL(url) { model.openToday() } }
                .onAppear {
                    #if DEBUG
                    let args = ProcessInfo.processInfo.arguments
                    if let i = args.firstIndex(of: "-QuotleDemo"), i + 1 < args.count, let wrong = Int(args[i + 1]) {
                        model.playDemo(wrong: wrong)
                    }
                    if let i = args.firstIndex(of: "-QuotleNameCard"), i + 1 < args.count {
                        GameCenter.shared.showNameCardForTesting(args[i + 1])
                    }
                    #endif
                }
        }
        .onChange(of: phase) { _, p in
            guard p == .active else { return }
            Task {
                await source.refresh()
                await source.prefetch(from: GameModel.startDay)
            }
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

    /// The reminder isn't shown while Quotle is already open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
}
