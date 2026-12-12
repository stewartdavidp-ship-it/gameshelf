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

/// The picture that goes with a shared result: the grid without letters, the score and the rating.
struct ShareCard: View {
    let game: Game
    let streak: Int

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Text("SLATE").font(.system(size: 30, weight: .black, design: .rounded)).tracking(5).foregroundStyle(Theme.chalk)
                Spacer()
                Text("#\(game.puzzleNumber)").font(.system(size: 22, weight: .bold, design: .rounded)).foregroundStyle(Theme.muted)
            }
            HStack(alignment: .center, spacing: 28) {
                MiniGrid(game: game, cell: 26)
                VStack(spacing: 6) {
                    Text(game.won ? "\(game.score)" : "✗")
                        .font(.system(size: 88, weight: .black, design: .rounded))
                        .foregroundStyle(game.won ? Theme.chalk : Theme.bad)
                    if let r = game.rating {
                        Text(r.emoji).font(.system(size: 30))
                        Text(r.name).font(.system(size: 18, weight: .heavy, design: .rounded)).tracking(2).foregroundStyle(Theme.gold)
                    } else {
                        Text("\(game.wordsCompleted) of 8").font(.system(size: 20, weight: .bold, design: .rounded)).foregroundStyle(Theme.muted)
                    }
                    if streak > 1 {
                        Text("🔥 \(streak) days").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(.orange)
                    }
                }
                .frame(minWidth: 170)
            }
            HStack {
                let d = game.difficulty
                Text("\(game.mode.label) · \(String(repeating: "★", count: d.stars)) \(d.label)")
                Spacer()
                Text("gameshelf.co/slate")
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .foregroundStyle(Theme.muted)
        }
        .padding(34)
        .frame(width: 600)
        .background(SlateBackground())
    }

    @MainActor static func render(game: Game, streak: Int) -> UIImage {
        let r = ImageRenderer(content: ShareCard(game: game, streak: streak).environment(\.colorScheme, .dark))
        r.scale = 2
        return r.uiImage ?? UIImage()
    }
}
