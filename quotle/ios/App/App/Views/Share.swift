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

/// The picture that goes with a shared result: the quote on paper (never the author), the tries and the number.
struct ShareCard: View {
    let game: Game
    let streak: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text("Quotle").font(Theme.serif(34)).foregroundStyle(Theme.gold)
                Spacer()
                Text("#\(game.quote.number)").font(Theme.serif(24, .semibold)).foregroundStyle(Theme.muted)
            }
            Text("\u{201C}\(game.quote.shownText)\u{201D}")
                .font(Theme.serif(game.quote.shownText.count > 160 ? 20 : 26, .medium).italic())
                .foregroundStyle(Theme.inkOnPaper)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(24)
                .background(Theme.paper, in: RoundedRectangle(cornerRadius: 16))
            HStack(alignment: .center) {
                Text(game.grid).font(.system(size: 34))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(game.won ? "Got it in \(game.attempts)" : "Not this time")
                        .font(Theme.serif(24)).foregroundStyle(game.won ? Theme.text : Theme.bad)
                    if streak > 1 { Text("🔥 \(streak) days").font(Theme.body(18, .bold)).foregroundStyle(.orange) }
                }
            }
            HStack {
                Text("\(game.mode == .hard ? "💪" : "📖") \(game.mode.label) · Who said it?")
                Spacer()
                Text("gameshelf.co/quotle")
            }
            .font(Theme.body(17, .semibold))
            .foregroundStyle(Theme.muted)
        }
        .padding(34)
        .frame(width: 600)
        .background(RoomBackground())
    }

    @MainActor static func render(game: Game, streak: Int) -> UIImage {
        let r = ImageRenderer(content: ShareCard(game: game, streak: streak).environment(\.colorScheme, .dark))
        r.scale = 2
        return r.uiImage ?? UIImage()
    }
}
