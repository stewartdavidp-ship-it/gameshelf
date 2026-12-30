import SwiftUI

/// Today's games as books on a shelf. A spine is lit, with a check, once that game has a result today; a result that just
/// arrived from its app makes the spine hop as it lights. Tap a spine for that game.
struct ShelfView: View {
    @ObservedObject var model: HubModel

    var body: some View {
        let games = model.shelfGames
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(Array(games.enumerated()), id: \.element.id) { i, g in
                    PageLink(page: .game(g.id), tab: .today) {
                        Spine(game: g, played: model.playedToday.contains(g.id), arrived: model.justArrived.contains(g.id), index: i)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("spine-\(g.id)")
                }
            }
            .padding(.horizontal, 10).padding(.top, 12)
            .background(alignment: .bottom) { Plank().offset(y: 9) }
            .padding(.bottom, 10)
        }
        .scrollClipDisabled()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Your shelf")
    }
}

struct Spine: View {
    let game: ShelfGame
    let played: Bool
    let arrived: Bool
    let index: Int
    @State private var hop = false

    /// Books of a few heights, steady for each game.
    private var height: CGFloat {
        let h: [CGFloat] = [104, 96, 110, 100, 92, 88, 106, 98]
        let sum = game.id.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return h[sum % h.count]
    }
    private var width: CGFloat { Original.find(game.id) != nil ? 44 : 36 }

    var body: some View {
        VStack(spacing: 0) {
            Text(game.icon).font(.system(size: width * 0.4))
            Spacer(minLength: 4)
            Text(game.name.uppercased())
                .font(.system(size: 9, weight: .heavy))
                .tracking(1)
                .lineLimit(1)
                .fixedSize()
                .rotationEffect(.degrees(-90))
                .frame(width: 14, height: height - 46)
            Spacer(minLength: 4)
        }
        .padding(.top, 8)
        .frame(width: width, height: height)
        .background(
            LinearGradient(colors: [game.color.opacity(1), game.color.opacity(0.75)], startPoint: .leading, endPoint: .trailing),
            in: UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 2, bottomTrailingRadius: 2, topTrailingRadius: 5))
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 2).padding(.top, 18) }
        .saturation(played ? 1 : 0.25)
        .brightness(played ? 0 : -0.25)
        .overlay(alignment: .topTrailing) {
            if played {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(Color.black.opacity(0.85), Theme.good)
                    .offset(x: 7, y: -8)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .offset(y: hop ? -12 : 0)
        .animation(.spring(response: 0.35, dampingFraction: 0.5), value: hop)
        .animation(.spring(duration: 0.4), value: played)
        .onAppear { if arrived { bounce() } }
        .onChange(of: arrived) { _, now in if now { bounce() } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(game.name), \(played ? "played today" : "not played yet")")
    }

    private func bounce() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3 + Double(index) * 0.05) {
            hop = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { hop = false }
        }
    }
}

/// The plank the books stand on.
struct Plank: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(LinearGradient(colors: [Theme.plankTop, Theme.plankBottom], startPoint: .top, endPoint: .bottom))
            .frame(height: 10)
            .shadow(color: .black.opacity(0.7), radius: 7, y: 6)
    }
}
