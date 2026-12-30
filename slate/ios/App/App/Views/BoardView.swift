import SwiftUI

/// The eight words. Each row has its word score on the right once solved.
struct BoardView: View {
    @ObservedObject var model: GameModel
    let tileSize: CGFloat

    var body: some View {
        VStack(spacing: tileSize * 0.13) {
            ForEach(0..<Slate.wordCount, id: \.self) { r in
                RowView(model: model, row: r, tileSize: tileSize)
            }
        }
    }
}

private struct RowView: View {
    @ObservedObject var model: GameModel
    let row: Int
    let tileSize: CGFloat
    @State private var shakes: CGFloat = 0

    var body: some View {
        let game = model.game
        let flash = model.flash[row]
        HStack(spacing: tileSize * 0.13) {
            ForEach(0..<Slate.wordLength, id: \.self) { c in
                let spot = Spot(row: row, col: c)
                TileView(cell: game.cells[row][c], size: tileSize, selected: model.selected == spot, flash: flash,
                         delay: model.appearDelay[spot] ?? 0)
                    .onTapGesture { model.tap(spot) }
                    .accessibilityElement()
                    .accessibilityLabel(label(game.cells[row][c], c))
                    .accessibilityAddTraits(game.canSelect(spot) ? .isButton : [])
                    .accessibilityAddTraits(model.selected == spot ? .isSelected : [])
                    .accessibilityIdentifier("tile-\(row)-\(c)")
            }
            badge(game)
                .frame(width: tileSize * 0.9, height: tileSize)   // a fixed height: an empty badge would stretch the row on a tall screen
        }
        .modifier(Shake(animatableData: shakes))
        .onChange(of: flash) { _, f in
            if f == .wrong || f == .notAWord { withAnimation(.linear(duration: 0.4)) { shakes += 1 } }
        }
    }

    @ViewBuilder private func badge(_ game: Game) -> some View {
        if let s = game.rowScores[row] {
            Text("✓ \(s)")
                .font(.system(size: tileSize * 0.3, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.good)
                .transition(.scale(scale: 0.3).combined(with: .opacity))
                .accessibilityLabel("Solved for \(s)")
        } else if game.over && !game.won {
            Text("✗").font(.system(size: tileSize * 0.32, weight: .bold)).foregroundStyle(Theme.bad)
        } else if model.selected?.row == row {
            Text("now").font(.system(size: tileSize * 0.28, weight: .bold, design: .rounded)).foregroundStyle(Theme.gold)
        } else {
            Color.clear
        }
    }

    private func label(_ cell: Cell, _ c: Int) -> String {
        let pos = "Word \(row + 1), letter \(c + 1)"
        switch cell.kind {
        case .empty: return "\(pos), blank"
        case .guess: return "\(pos), your \(cell.letter)"
        default: return "\(pos), \(cell.letter)"
        }
    }
}

struct TileView: View {
    let cell: Cell
    let size: CGFloat
    var selected = false
    var flash: GameModel.Flash? = nil
    var delay: Double = 0

    @State private var shown = true

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                .fill(fill)
                .shadow(color: .black.opacity(isRecessed ? 0 : 0.45), radius: 0, x: 0, y: 2)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                        .strokeBorder(isRecessed ? Color.black.opacity(0.35) : Color.white.opacity(0.13), lineWidth: 1)
                )
            if selected {
                RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
                    .strokeBorder(Theme.gold, lineWidth: 2.5)
                    .shadow(color: Theme.gold.opacity(0.55), radius: 9)
            }
            Text(cell.letter)
                .font(Theme.letter(size * 0.52))
                .foregroundStyle(textColor)
                .scaleEffect(shown ? 1 : 1.35)
                .blur(radius: shown ? 0 : 5)
                .opacity(shown ? 1 : 0)
        }
        .frame(width: size, height: size)
        .scaleEffect(flash == .right ? 1.08 : 1)
        .animation(.spring(response: 0.3, dampingFraction: 0.55), value: flash)
        .animation(.easeOut(duration: 0.18), value: selected)
        .contentShape(Rectangle())
        .onChange(of: cell.letter) { old, new in
            guard !new.isEmpty, old != new else { return }
            shown = false
            withAnimation(.spring(response: 0.35, dampingFraction: 0.7).delay(delay)) { shown = true }
        }
    }

    private var isRecessed: Bool { cell.kind == .empty }

    private var fill: AnyShapeStyle {
        if let flash {
            switch flash {
            case .right: return AnyShapeStyle(Theme.sage)
            case .wrong: return AnyShapeStyle(Theme.bad.opacity(0.85))
            case .notAWord: return AnyShapeStyle(Theme.warn)
            }
        }
        switch cell.kind {
        case .vowel: return AnyShapeStyle(LinearGradient(colors: [Theme.sage, Theme.sageDeep], startPoint: .top, endPoint: .bottom))
        case .empty: return AnyShapeStyle(selected ? Theme.gold.opacity(0.10) : Color.black.opacity(0.28))
        case .guess: return AnyShapeStyle(LinearGradient(colors: [Theme.tile, Theme.tileDeep], startPoint: .top, endPoint: .bottom))
        case .fixed: return AnyShapeStyle(LinearGradient(colors: [Theme.free.opacity(1.1), Theme.free.opacity(0.85)], startPoint: .top, endPoint: .bottom))
        case .solved: return AnyShapeStyle(LinearGradient(colors: [Theme.tile.opacity(1.1), Theme.tileDeep], startPoint: .top, endPoint: .bottom))
        case .failed: return AnyShapeStyle(Theme.bad.opacity(0.35))
        }
    }

    private var textColor: Color {
        switch cell.kind {
        case .fixed: return Color(red: 0.81, green: 0.89, blue: 0.96)
        case .solved: return .white
        case .failed: return Theme.chalk.opacity(0.8)
        case .guess: return Theme.gold.opacity(0.95)
        default: return Theme.chalk
        }
    }
}
