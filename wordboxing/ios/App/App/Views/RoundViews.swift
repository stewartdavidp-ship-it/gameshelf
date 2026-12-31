import SwiftUI

/// Between rounds: who took it, and both words.
struct RoundOverView: View {
    var title: String
    var subtitle: String
    var winner: Corner
    var redName: String
    var blueName: String
    var redWord: String
    var blueWord: String
    var redWins: Int
    var blueWins: Int
    var button: String?
    var waiting: String?
    var onNext: () -> Void
    @Environment(\.gameLayout) private var layout

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Text(title).font(Theme.title(40)).foregroundStyle(Theme.corner(winner))
                .shadow(color: Theme.corner(winner).opacity(0.5), radius: 20)
                .accessibilityIdentifier("round-title")
            Text(subtitle).font(Theme.text(16, .semibold)).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            VStack(spacing: 14) {
                word(redName, redWord, .red)
                word(blueName, blueWord, .blue)
            }
            .padding(.top, 10)
            Text("\(redName) \(redWins) – \(blueWins) \(blueName)").font(Theme.text(18, .heavy)).foregroundStyle(Theme.ink)
                .padding(.top, 6)
            if layout.wide { Spacer().frame(height: 24) } else { Spacer() }
            if let button { BigButton(title: button, id: "next-round", action: onNext).padding(.horizontal, 20) }
            if let waiting { Text(waiting).font(Theme.text(15, .semibold)).foregroundStyle(Theme.muted) }
            if layout.wide { Spacer() } else { Spacer().frame(height: 30) }
        }
        .readingWidth()
    }

    private func word(_ name: String, _ w: String, _ c: Corner) -> some View {
        VStack(spacing: 6) {
            Text(name.uppercased()).font(Theme.label()).tracking(1.6).foregroundStyle(Theme.corner(c))
            TileRow(letters: Array(w).map { Optional($0) }, looks: Array(repeating: .plain, count: 5), size: layout.roundTile, points: true, id: "final-\(c.rawValue)")
        }
    }
}

/// The finish: a big K.O. card, the score, the rating change online, and "Saved ✓" once Game Shelf has the result.
struct FinishView: View {
    var won: Bool
    var headline: String
    var line: String
    var redName: String
    var blueName: String
    var redWord: String?
    var blueWord: String?
    var rating: OnlineAccount.Change?
    var saved: Bool
    var shareText: String
    var rematchTitle: String = "Rematch"
    var rematchEnabled = true
    var waiting: String?
    var onRematch: () -> Void
    var onHome: () -> Void

    @State private var confetti = false
    @State private var sharing = false
    @Environment(\.gameLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                VStack(spacing: 6) {
                    Text(won ? "K.O.!" : "DOWN").font(Theme.title(64)).foregroundStyle(won ? Theme.gold : Theme.red)
                        .shadow(color: (won ? Theme.gold : Theme.red).opacity(0.45), radius: 24)
                        .accessibilityIdentifier("finish-title")
                    Text(headline).font(Theme.text(18, .heavy)).foregroundStyle(Theme.ink).multilineTextAlignment(.center)
                        .accessibilityIdentifier("finish-headline")
                    Text(line).font(Theme.text(15, .semibold)).foregroundStyle(Theme.muted)
                        .accessibilityIdentifier("finish-line")
                }
                .padding(.vertical, 26).padding(.horizontal, 20).frame(maxWidth: .infinity)
                .background(RadialGradient(colors: [(won ? Theme.gold : Theme.red).opacity(0.3), .clear], center: .top, startRadius: 0, endRadius: 220))
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 26))
                .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder((won ? Theme.gold : Theme.red).opacity(0.35)))
                .padding(.horizontal, 20).padding(.top, 30)

                if let redWord, let blueWord, !redWord.isEmpty, !blueWord.isEmpty {
                    HStack(spacing: 18) {
                        words(redName, redWord, .red)
                        words(blueName, blueWord, .blue)
                    }
                    .padding(.top, 20)
                }

                VStack(spacing: 0) {
                    if let rating {
                        row("Rating", "\(rating.before) → \(rating.after) (\(rating.delta >= 0 ? "+" : "")\(rating.delta))",
                            color: rating.delta >= 0 ? Theme.ok : Theme.red, id: "finish-rating")
                    }
                    row("Game Shelf", saved ? "Saved ✓" : "Not saved", color: saved ? Theme.ok : Theme.muted, id: "finish-saved")
                }
                .padding(.horizontal, 18).padding(.vertical, 4)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal, 20).padding(.top, 20)

                VStack(spacing: 10) {
                    BigButton(title: rematchTitle, id: "finish-rematch", enabled: rematchEnabled, action: onRematch)
                    if let waiting { Text(waiting).font(Theme.text(14, .semibold)).foregroundStyle(Theme.muted).accessibilityIdentifier("finish-waiting") }
                    Button { sharing = true } label: {
                        Text("Share").font(Theme.text(17, .heavy)).frame(maxWidth: .infinity).frame(height: 56)
                            .foregroundStyle(Theme.ink).background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                    }
                    .accessibilityIdentifier("finish-share")
                    .sheet(isPresented: $sharing) {
                        ShareSheet(items: [shareText], link: URL(string: "https://gameshelf.co/wordboxing/")!)
                            .presentationDetents([.medium, .large])
                    }
                    BigButton(title: "Home", style: .plain, id: "finish-home", action: onHome)
                }
                .padding(.horizontal, 20).padding(.top, 22).padding(.bottom, 30)
            }
            .readingWidth()
            .frame(minHeight: layout.wide ? layout.height : 0)
        }
        .overlay(alignment: .top) { if won { Confetti(on: confetti).allowsHitTesting(false) } }
        .onAppear { confetti = true }
    }

    private func words(_ name: String, _ w: String, _ c: Corner) -> some View {
        VStack(spacing: 6) {
            Text(name.uppercased()).font(Theme.label()).tracking(1.4).foregroundStyle(Theme.corner(c)).lineLimit(1)
            TileRow(letters: Array(w).map { Optional($0) }, looks: Array(repeating: .plain, count: 5), size: layout.finishTile, id: "end-\(c.rawValue)")
        }
    }

    private func row(_ l: String, _ v: String, color: Color, id: String) -> some View {
        HStack {
            Text(l).font(Theme.text(15)).foregroundStyle(Theme.ink)
            Spacer()
            Text(v).font(Theme.text(15, .heavy)).foregroundStyle(color).accessibilityIdentifier(id)
        }
        .padding(.vertical, 12)
    }
}

/// A burst of gold, red and blue paper.
struct Confetti: View {
    var on: Bool
    @Environment(\.gameLayout) private var layout
    var body: some View {
        GeometryReader { g in
            ForEach(0..<46, id: \.self) { i in
                let x = CGFloat((i * 73) % 100) / 100 * g.size.width
                let color = [Theme.gold, Theme.red, Theme.blue, .white][i % 4]
                RoundedRectangle(cornerRadius: 2).fill(color)
                    .frame(width: 7, height: 12)
                    .rotationEffect(.degrees(on ? Double(i * 47 % 360) + 400 : 0))
                    .position(x: x, y: on ? g.size.height * (0.55 + CGFloat(i % 7) * 0.06) : -20)
                    .opacity(on ? 0 : 1)
                    .animation(.easeIn(duration: 1.6 + Double(i % 5) * 0.25).delay(Double(i % 9) * 0.05), value: on)
            }
        }
        .frame(height: layout.wide ? layout.height : 700)
        .accessibilityHidden(true)
    }
}
