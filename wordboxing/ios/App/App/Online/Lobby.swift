import Foundation

/// The public lobby (`lobby/<CODE>`), live: matches waiting for a challenger. Entries older than ten minutes are stale
/// and ignored, as on the website.
@MainActor
final class Lobby: ObservableObject {
    @Published private(set) var entries: [LobbyEntry] = []
    @Published private(set) var loaded = false
    private var tree: JSONValue = .null
    private var task: Task<Void, Never>?
    private let fb: Firebase
    private let me: String?

    init(fb: Firebase, me: String?) { self.fb = fb; self.me = me }

    func start() {
        guard task == nil else { return }
        task = Task { [weak self, fb] in
            for await e in fb.listen("lobby") {
                guard let self else { return }
                switch e {
                case .put(let p, let v): self.tree.put(p, v)
                case .patch(let p, let v): self.tree.patch(p, v)
                }
                self.refresh()
            }
        }
    }

    func stop() { task?.cancel(); task = nil }

    private func refresh() {
        loaded = true
        let now = Date().timeIntervalSince1970 * 1000
        entries = (tree.object ?? [:]).compactMap { LobbyEntry(code: $0.key, $0.value) }
            .filter { now - $0.createdAt < 10 * 60 * 1000 && $0.hostId != me }
            .sorted { $0.createdAt > $1.createdAt }
    }
}
