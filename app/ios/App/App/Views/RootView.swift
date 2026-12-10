import SwiftUI

enum Tab: Hashable { case today, history, discover, more }

/// Four tabs. Tapping the tab you're on goes back to its top.
struct RootView: View {
    @ObservedObject var model: HubModel
    @State private var tab: Tab = .today
    @State private var top: [Tab: Int] = [:]

    var body: some View {
        TabView(selection: Binding(get: { tab }, set: { new in
            if new == tab { top[new, default: 0] += 1 } else { Haptics.shared.select() }
            tab = new
        })) {
            TodayView(model: model, toTop: top[.today, default: 0], goDiscover: { tab = .discover })
                .tabItem { Label("Today", systemImage: "sun.max") }.tag(Tab.today)
            HistoryView(model: model, toTop: top[.history, default: 0])
                .tabItem { Label("History", systemImage: "calendar") }.tag(Tab.history)
            DiscoverView(model: model, toTop: top[.discover, default: 0])
                .tabItem { Label("Discover", systemImage: "sparkle.magnifyingglass") }.tag(Tab.discover)
            MoreView(model: model, toTop: top[.more, default: 0], goDiscover: { tab = .discover })
                .tabItem { Label("More", systemImage: "ellipsis.circle") }.tag(Tab.more)
        }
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
            tab = .today
        }
    }
}

/// Scrolls a tab's list to its top when its tab is tapped again.
struct ScrollTop: ViewModifier {
    let trigger: Int
    let proxy: ScrollViewProxy
    func body(content: Content) -> some View {
        content.onChange(of: trigger) { _, _ in withAnimation { proxy.scrollTo("top", anchor: .top) } }
    }
}
