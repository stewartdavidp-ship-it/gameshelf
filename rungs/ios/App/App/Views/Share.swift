import SwiftUI
import UIKit

struct ShareItems: Identifiable { let id = UUID(); let text: String; let image: UIImage }

/// iOS's own share sheet, with the result's text and picture.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    /// The game's page. Facebook throws away any text an app hands it, so the "Try it:" line never reaches the post
    /// and nothing in it can be tapped. So Facebook, and only Facebook, gets this link alone: it makes a card from the
    /// page's preview picture that opens the game. Every other app gets the text and the picture as before, and the
    /// text already ends with the same link, so it is never given twice.
    var link: URL? = nil
    func makeUIViewController(context: Context) -> UIActivityViewController {
        guard let link else { return UIActivityViewController(activityItems: items, applicationActivities: nil) }
        let vc = UIActivityViewController(activityItems: items.map(NotForFacebook.init) + [OnlyForFacebook(link)], applicationActivities: nil)
        vc.excludedActivityTypes = [.addToReadingList]  // it would be offered for the link, and get nothing
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

/// Facebook's own share extension and the system's older Facebook entry both have "facebook" in their name.
private func isFacebook(_ type: UIActivity.ActivityType?) -> Bool {
    type?.rawValue.localizedCaseInsensitiveContains("facebook") ?? false
}

/// The text or the picture, for every app but Facebook.
private final class NotForFacebook: NSObject, UIActivityItemSource {
    let item: Any
    init(_ item: Any) { self.item = item }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { item }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? nil : item
    }
}

/// The game's link, for Facebook only.
private final class OnlyForFacebook: NSObject, UIActivityItemSource {
    let url: URL
    init(_ url: URL) { self.url = url }
    func activityViewControllerPlaceholderItem(_ vc: UIActivityViewController) -> Any { url }
    func activityViewController(_ vc: UIActivityViewController, itemForActivityType type: UIActivity.ActivityType?) -> Any? {
        isFacebook(type) ? url : nil
    }
}

/// The picture that goes with a shared result: a ladder whose rungs light by try, with no words (nothing to spoil).
struct ShareCard: View {
    let game: Game
    let streak: Int

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                Text("Rungs").font(Theme.title(36)).foregroundStyle(Theme.cream)
                Spacer()
                Text("#\(game.puzzleNumber)").font(.system(size: 22, weight: .bold)).foregroundStyle(Theme.muted)
            }
            HStack(alignment: .center, spacing: 30) {
                ZStack {
                    HStack {
                        RoundedRectangle(cornerRadius: 5).fill(Theme.rail).frame(width: 10)
                        Spacer()
                        RoundedRectangle(cornerRadius: 5).fill(Theme.rail).frame(width: 10)
                    }
                    VStack(spacing: 10) {
                        ForEach((0..<Rungs.maxAttempts).reversed(), id: \.self) { i in
                            RoundedRectangle(cornerRadius: 8).fill(color(i)).frame(height: 30).padding(.horizontal, 8)
                        }
                    }
                    .padding(.vertical, 10)
                }
                .frame(width: 190)
                VStack(spacing: 6) {
                    Text(game.won ? "\(game.tries)/4" : "X/4")
                        .font(.system(size: 80, weight: .black))
                        .foregroundStyle(game.won ? Theme.cream : Theme.badText)
                    Text(game.won ? (game.tries == 1 ? "Climbed first try" : "Climbed in \(game.tries)") : "Out of tries")
                        .font(.system(size: 20, weight: .heavy)).foregroundStyle(Theme.gold)
                    if game.usedHelp { Text("💡 with a hint").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.muted) }
                    if streak > 1 { Text("🔥 \(streak) days").font(.system(size: 18, weight: .bold)).foregroundStyle(.orange) }
                }
                .frame(minWidth: 220)
            }
            HStack {
                Text(game.puzzle.difficulty.capitalized)
                Spacer()
                Text("gameshelf.co/rungs")
            }
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.muted)
        }
        .padding(34)
        .frame(width: 600)
        .background(NightBackground())
    }

    /// Rung i (bottom first) is a try: green for the winning try, red for a missed one, dim for tries not needed.
    private func color(_ i: Int) -> Color {
        if !game.won { return Theme.bad }
        if i < game.tries - 1 { return Theme.bad.opacity(0.85) }
        if i == game.tries - 1 { return Theme.good }
        return Color.white.opacity(0.08)
    }

    @MainActor static func render(game: Game, streak: Int) -> UIImage {
        let r = ImageRenderer(content: ShareCard(game: game, streak: streak).environment(\.colorScheme, .dark))
        r.scale = 2
        return r.uiImage ?? UIImage()
    }
}
