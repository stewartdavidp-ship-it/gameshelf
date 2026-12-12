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
