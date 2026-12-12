import SwiftUI
import UIKit

struct ShareItems: Identifiable { let id = UUID(); let text: String; let image: UIImage }

/// iOS's own share sheet, with the result's text and picture.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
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
