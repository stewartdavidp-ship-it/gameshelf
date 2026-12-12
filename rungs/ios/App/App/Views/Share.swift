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
