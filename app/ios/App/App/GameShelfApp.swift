import SwiftUI
import UserNotifications

@main
struct GameShelfApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = HubModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .preferredColorScheme(.dark)
                .tint(Theme.lavender)
                .onAppear {
                    #if DEBUG
                    let args = ProcessInfo.processInfo.arguments
                    if let i = args.firstIndex(of: "-GSNameCard"), i + 1 < args.count {
                        GameCenter.shared.showNameCardForTesting(args[i + 1])
                    }
                    #endif
                }
                .task { await model.loadCatalog() }
        }
        .onChange(of: phase) { _, p in
            switch p {
            // Back from playing a game: its result is in the shared folder now.
            case .active: model.refresh()
            case .background: model.endVisit()
            default: break
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// The reminder isn't shown while Game Shelf is already open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
}
