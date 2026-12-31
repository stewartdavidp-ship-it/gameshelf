import SwiftUI

/// The 3 × 3 board. Drag a tile to where it can go (the squares it can take light up), or tap it and then tap one.
struct BoardView: View {
    @ObservedObject var model: GameModel
    /// The space between tiles and around them, and the board's corner: a little more on a tablet.
    var gap: CGFloat = 10, corner: CGFloat = 26
    @State private var drag: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var pad: CGFloat { gap }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let cell = (side - 2 * pad - 2 * gap) / 3
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: corner, style: .continuous).fill(Color(hex: 0x0D1E29))
                    .overlay(RoundedRectangle(cornerRadius: corner, style: .continuous).strokeBorder(Theme.line))
                ForEach(0..<9, id: \.self) { sq in
                    RoundedRectangle(cornerRadius: cell * 0.2, style: .continuous).fill(Color.black.opacity(0.22))
                        .frame(width: cell, height: cell)
                        .position(center(sq, cell))
                }
                if let g = model.game {
                    ForEach(1...9, id: \.self) { v in
                        let sq = g.board.firstIndex(of: v)!
                        tile(v, sq, g, cell)
                    }
                }
            }
            .frame(width: side, height: side)
            .coordinateSpace(name: "board")
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("board")
        }
    }

    private func center(_ sq: Int, _ cell: CGFloat) -> CGPoint {
        CGPoint(x: pad + CGFloat(sq % 3) * (cell + gap) + cell / 2, y: pad + CGFloat(sq / 3) * (cell + gap) + cell / 2)
    }

    private func square(at p: CGPoint, _ cell: CGFloat) -> Int? {
        let c = Int(((p.x - pad + gap / 2) / (cell + gap)).rounded(.down))
        let r = Int(((p.y - pad + gap / 2) / (cell + gap)).rounded(.down))
        guard (0..<3).contains(c), (0..<3).contains(r) else { return nil }
        return r * 3 + c
    }

    @ViewBuilder
    private func tile(_ v: Int, _ sq: Int, _ g: Game, _ cell: CGFloat) -> some View {
        let lifted = model.dragging == sq
        let active = model.dragging ?? model.selected
        let targets = active.map { model.targets(of: $0) } ?? []
        TileView(value: v, size: cell, home: Parity.goal[sq] == v,
                 lifted: lifted, picked: model.selected == sq,
                 target: targets.contains(sq), hover: model.hover == sq,
                 hint: model.hintSquares.contains(sq),
                 lit: g.over && model.cascade >= v, cursor: model.cursor == sq)
            .position(center(sq, cell))
            .offset(lifted ? drag : .zero)
            .zIndex(lifted ? 10 : (model.selected == sq ? 5 : 0))
            .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.78), value: sq)
            .gesture(
                DragGesture(minimumDistance: 6, coordinateSpace: .named("board"))
                    .onChanged { value in
                        drag = value.translation
                        model.dragChanged(sq, over: square(at: value.location, cell))
                    }
                    .onEnded { value in
                        let to = square(at: value.location, cell)
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { drag = .zero }
                        model.dragEnded(sq, at: to)
                    }
            )
            .onTapGesture { model.tap(sq) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(v, sq))
            .accessibilityValue(model.hintSquares.contains(sq) ? "hint" : targets.contains(sq) ? "can go here" : "")
            .accessibilityAddTraits(model.selected == sq ? [.isButton, .isSelected] : .isButton)
            .accessibilityIdentifier("tile-\(v)")
            .accessibilityActions {
                ForEach(model.targets(of: sq), id: \.self) { t in
                    Button("Swap with \(g.board[t])") { model.tap(sq); model.tap(t) }
                }
            }
    }

    private func label(_ v: Int, _ sq: Int) -> String {
        "\(v), \(v % 2 == 1 ? "odd" : "even"), row \(sq / 3 + 1) column \(sq % 3 + 1)\(Parity.goal[sq] == v ? ", home" : "")"
    }
}

/// One tile: a weighted piece with a base under it, its pair's color, and grooves that show which way it moves.
struct TileView: View {
    let value: Int
    let size: CGFloat
    var home = false, lifted = false, picked = false, target = false, hover = false, hint = false, lit = false, cursor = false
    @State private var pulse = false

    var body: some View {
        let color = Theme.pair(value)
        let r = size * 0.2
        let k = size > 130 ? size / 110 : 1   // a tablet's tile: its fine lines grow with it
        ZStack {
            RoundedRectangle(cornerRadius: r, style: .continuous).fill(Theme.tileBase)
                .offset(y: lifted ? 9 : 5)
            RoundedRectangle(cornerRadius: r, style: .continuous)
                .fill(LinearGradient(colors: [lit ? Theme.okDeep : Theme.tileTop, Theme.tileBottom], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Grooves(odd: value % 2 == 1).stroke(color.opacity(0.2), lineWidth: 2 * k).padding(size * 0.14))
                .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).strokeBorder(Theme.tileEdge, lineWidth: 1))
                .overlay(alignment: .bottom) {
                    Capsule().fill(color.opacity(0.9)).frame(width: size * 0.62, height: 4 * k).padding(.bottom, size * 0.08)
                }
                .overlay(alignment: .topTrailing) {
                    if home { Circle().fill(Theme.ok).frame(width: 9 * k, height: 9 * k).shadow(color: Theme.ok, radius: 5).padding(size * 0.1) }
                }
            Text("\(value)").font(Theme.numeral(size * 0.52)).foregroundStyle(lit ? Theme.ink : color)
                .shadow(color: .black.opacity(0.35), radius: 1, y: 1)
        }
        .frame(width: size, height: size)
        .overlay {
            if target || picked || hint {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .strokeBorder(hint ? Theme.accent : picked ? color : Theme.ok, lineWidth: (hover ? 5 : 3) * k)
                    .background(RoundedRectangle(cornerRadius: r, style: .continuous).fill((hint ? Theme.accent : Theme.ok).opacity(hover ? 0.22 : 0.08)))
                    .shadow(color: (hint ? Theme.accent : Theme.ok).opacity(0.6), radius: hover ? 14 : 8)
                    .scaleEffect(hint && pulse ? 1.06 : 1)
            }
        }
        .overlay {
            // Where the arrow keys are: a white ring just inside the tile, so it reads on a picked or lit one too.
            if cursor {
                RoundedRectangle(cornerRadius: r * 0.8, style: .continuous).strokeBorder(Theme.ink, lineWidth: 3 * k).padding(5 * k)
            }
        }
        .scaleEffect(lifted ? 1.1 : lit ? 1.0 : (picked ? 1.04 : 1))
        .rotationEffect(.degrees(lifted ? -3 : 0))
        .shadow(color: .black.opacity(lifted ? 0.55 : 0.3), radius: lifted ? 16 : 6, y: lifted ? 14 : 6)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: lifted)
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: lit)
        .onChange(of: hint) { _, on in
            if on { withAnimation(.easeInOut(duration: 0.45).repeatCount(5, autoreverses: true)) { pulse = true } } else { pulse = false }
        }
    }
}

/// Sideways grooves on odd tiles, upright ones on even tiles.
struct Grooves: Shape {
    let odd: Bool
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let n = 5
        for i in 0..<n {
            let f = (CGFloat(i) + 0.5) / CGFloat(n)
            if odd {
                p.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * f)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * f))
            } else {
                p.move(to: CGPoint(x: rect.minX + rect.width * f, y: rect.minY)); p.addLine(to: CGPoint(x: rect.minX + rect.width * f, y: rect.maxY))
            }
        }
        return p
    }
}
