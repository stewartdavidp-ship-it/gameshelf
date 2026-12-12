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

/// The picture that goes with a shared result: your path home against par. Never the board, so it spoils nothing.
struct ShareCard: View {
    let game: Game
    let streak: Int

    var body: some View {
        let pair = Theme.pair(3)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Parity").font(Theme.numeral(40)).foregroundStyle(Theme.ink)
                Text("#\(game.puzzleNumber ?? 0)").font(Theme.numeral(30)).foregroundStyle(Theme.muted)
                Spacer()
                if streak > 1 { Text("🔥 \(streak) days").font(Theme.text(20, .bold)).foregroundStyle(.orange) }
            }
            Text("\(game.rules.label) · \(game.moves) moves · par \(game.par)\(game.overPar == 0 ? " · perfect 🌟" : " (+\(game.overPar))")")
                .font(Theme.text(22, .semibold)).foregroundStyle(game.overPar == 0 ? Theme.ok : pair)
            PathChart(dists: game.path, cursor: game.moves, par: game.par, color: game.overPar == 0 ? Theme.ok : pair,
                      lineWidth: 4, showCursor: false)
                .frame(height: 200)
            HStack {
                HStack(spacing: 4) { ForEach(1...9, id: \.self) { v in RoundedRectangle(cornerRadius: 3).fill(Theme.pair(v)).frame(width: 14, height: 14) } }
                Spacer()
                Text("gameshelf.co/parity").font(Theme.text(18, .semibold)).foregroundStyle(Theme.muted)
            }
        }
        .padding(34)
        .frame(width: 600)
        .background(ParityBackground())
    }

    @MainActor static func render(game: Game, streak: Int) -> UIImage {
        let r = ImageRenderer(content: ShareCard(game: game, streak: streak).environment(\.colorScheme, .dark))
        r.scale = 2
        return r.uiImage ?? UIImage()
    }
}
