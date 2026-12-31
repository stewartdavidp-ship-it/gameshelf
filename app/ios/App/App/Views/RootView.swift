import SwiftUI

/// Four tabs. Tapping the tab you're on goes back to its top.
struct RootView: View {
    @ObservedObject var model: HubModel
    @ObservedObject var nav: HubNav

    var body: some View {
        TabView(selection: Binding(get: { nav.tab }, set: { nav.select($0) })) {
            TodayView(model: model)
                .tabItem { Label("Today", systemImage: "sun.max") }.tag(Tab.today)
            HistoryView(model: model)
                .tabItem { Label("History", systemImage: "calendar") }.tag(Tab.history)
            DiscoverView(model: model)
                .tabItem { Label("Discover", systemImage: "sparkle.magnifyingglass") }.tag(Tab.discover)
            MoreView(model: model)
                .tabItem { Label("More", systemImage: "ellipsis.circle") }.tag(Tab.more)
        }
        .environmentObject(nav)
        .overlay(alignment: .bottom) {
            if let t = model.toast {
                ToastView(text: t)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onTapGesture { model.toast = nil }
                    .task(id: t) {
                        try? await Task.sleep(for: .seconds(3))
                        if model.toast == t { withAnimation { model.toast = nil } }
                    }
            }
        }
        .animation(.spring(duration: 0.3), value: model.toast)
        .onOpenURL { url in
            // gameshelf://today, gameshelf://play/<game> (the widget's links)
            let parts = url.pathComponents.filter { $0 != "/" }
            if url.host == "play", let id = parts.first { model.open(id) }
            nav.tab = .today
        }
    }
}

/// The menu a hardware keyboard shows when Command is held.
struct HubCommands: Commands {
    @ObservedObject var model: HubModel
    @ObservedObject var nav: HubNav

    var body: some Commands {
        CommandMenu("Go") {
            Button("Today") { nav.select(.today) }.keyboardShortcut("1")
            Button("History") { nav.select(.history) }.keyboardShortcut("2")
            Button("Discover") { nav.select(.discover) }.keyboardShortcut("3")
            Button("More") { nav.select(.more) }.keyboardShortcut("4")
            Divider()
            Button("Refresh") { model.refresh() }.keyboardShortcut("r")
        }
    }
}
