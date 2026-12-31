import SwiftUI

/// Your path home: how far from home you were after each move, against par's straight line down. Drag along it to go
/// back (undo) and forward again (redo); the dot marks your best.
struct PathView: View {
    @ObservedObject var model: GameModel
    /// On a tablet the chart is taller and the words a little bigger.
    var wide = false

    var body: some View {
        if let g = model.game {
            VStack(spacing: 4) {
                HStack {
                    Text("Your path · drag back to undo").font(Theme.text(wide ? 14.5 : 12)).foregroundStyle(Theme.muted)
                    Spacer()
                    Button { model.backToBest() } label: { Label("Best", systemImage: "scope").font(Theme.text(wide ? 14.5 : 12, .semibold)) }
                        .foregroundStyle(Theme.ok).accessibilityIdentifier("path-best")
                }
                HStack(spacing: 8) {
                    Button { model.undo() } label: { Image(systemName: "arrow.uturn.backward").frame(width: wide ? 44 : 34, height: 44) }
                        .accessibilityLabel("Undo").accessibilityIdentifier("undo")
                    PathChart(dists: g.dists, cursor: g.moves, par: g.par)
                        .frame(height: wide ? 80 : 54)
                        .contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { v in scrub(v.location.x, g) })
                        .background(GeometryReader { geo in Color.clear.preference(key: WidthKey.self, value: geo.size.width) })
                        .onPreferenceChange(WidthKey.self) { width = $0 }
                        .accessibilityElement()
                        .accessibilityLabel("Your path")
                        .accessibilityValue("Move \(g.moves) of \(g.lineLength), \(g.distance) from home")
                        .accessibilityAdjustableAction { d in d == .increment ? model.redo() : model.undo() }
                        .accessibilityIdentifier("path")
                    Button { model.redo() } label: { Image(systemName: "arrow.uturn.forward").frame(width: wide ? 44 : 34, height: 44) }
                        .accessibilityLabel("Redo").accessibilityIdentifier("redo")
                }
                .foregroundStyle(Theme.ink)
            }
            .padding(.horizontal, 10).padding(.vertical, 8)
            .panel()
        }
    }

    @State private var width: CGFloat = 1

    private func scrub(_ x: CGFloat, _ g: Game) {
        let span = CGFloat(PathChart.span(g.dists, g.par))
        let i = Int((x / max(width, 1) * span).rounded())
        model.step(to: min(max(i, 0), g.lineLength))
    }
}

private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 1
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = nextValue() }
}

/// The chart itself, used on the board, the finish screen and the share picture.
struct PathChart: View {
    let dists: [Int]
    let cursor: Int
    let par: Int
    var color: Color = Theme.ok
    var lineWidth: CGFloat = 3
    var showCursor = true

    static func span(_ dists: [Int], _ par: Int) -> Int { max(par, dists.count - 1, 1) }

    var body: some View {
        Canvas { ctx, size in
            let span = CGFloat(Self.span(dists, par))
            let top = CGFloat(max(dists.max() ?? par, par, 1))
            func pt(_ i: Int, _ d: Int) -> CGPoint {
                CGPoint(x: 4 + CGFloat(i) / span * (size.width - 8), y: 4 + (1 - CGFloat(d) / top) * (size.height - 8))
            }
            var parLine = Path(); parLine.move(to: pt(0, par)); parLine.addLine(to: pt(par, 0))
            ctx.stroke(parLine, with: .color(Color(hex: 0x2F5A72)), style: StrokeStyle(lineWidth: 2, dash: [4, 4]))
            func line(_ range: ClosedRange<Int>) -> Path {
                var p = Path()
                for i in range { i == range.lowerBound ? p.move(to: pt(i, dists[i])) : p.addLine(to: pt(i, dists[i])) }
                return p
            }
            if cursor < dists.count - 1 {
                ctx.stroke(line(cursor...(dists.count - 1)), with: .color(color.opacity(0.3)), style: StrokeStyle(lineWidth: lineWidth, lineJoin: .round))
            }
            ctx.stroke(line(0...cursor), with: .color(color), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
            if let b = dists.firstIndex(of: dists.min() ?? 0) {
                let p = pt(b, dists[b])
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4.5, y: p.y - 4.5, width: 9, height: 9)), with: .color(color))
            }
            if showCursor {
                let c = pt(cursor, dists[cursor])
                ctx.fill(Path(roundedRect: CGRect(x: c.x - 3, y: 0, width: 6, height: size.height), cornerRadius: 3), with: .color(Theme.ink))
            }
        }
        .accessibilityHidden(true)
    }
}
