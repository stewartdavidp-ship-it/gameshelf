import SwiftUI
import UserNotifications

@main
struct GameShelfApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var model = HubModel()
    @StateObject private var nav = HubNav()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView(model: model, nav: nav)
                .modifier(DebugNarrow())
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
        .commands { HubCommands(model: model, nav: nav) }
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

/// Debug builds only: `-GSNarrow 507` shows the app in a column that many points wide, the width iPad split screen gives at
/// half a 13-inch screen. The simulator can't split its screen from a test, so the tap test uses this to check the
/// narrow-window layout. Release builds ignore it.
struct DebugNarrow: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-GSNarrow"), i + 1 < args.count, let w = Double(args[i + 1]) {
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

    /// The reminder isn't shown while Game Shelf is already open.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions { [] }
}
