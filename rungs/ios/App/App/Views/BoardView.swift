import SwiftUI

/// The ladder: two rails and four rungs, least at the bottom. Drag a rung up or down to reorder it, swipe it sideways to
/// take it apart, tap it to flip its words.
struct LadderView: View {
    @ObservedObject var model: GameModel
    let words: Namespace.ID
    let layout: GameLayout

    @State private var dragging: Int?
    @State private var axis: Axis?
    @State private var offset: CGSize = .zero
    @State private var target: Int?

    var body: some View {
        GeometryReader { geo in
            let (rungHeight, gap) = layout.rungs(in: geo.size.height)
            let pitch = rungHeight + gap
            ZStack {
                rails
                VStack(spacing: gap) {
                    ForEach((0..<Rungs.rungCount).reversed(), id: \.self) { i in
                        rung(i, height: rungHeight, pitch: pitch)
                            .zIndex(dragging == i ? 2 : 0)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
                ends
            }
            .frame(width: geo.size.width, height: pitch * 4 - gap + 24)
            .frame(maxHeight: .infinity, alignment: .center)
        }
    }

    private var rails: some View {
        HStack {
            rail
            Spacer()
            rail
        }
        .padding(.horizontal, 2)
    }

    private var rail: some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(LinearGradient(colors: [Theme.woodDeep, Theme.rail, Theme.wood], startPoint: .leading, endPoint: .trailing))
            .frame(width: 13)
            .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
    }

    /// "MOST" at the top rail, "LEAST" at the bottom: rungs always climb from least to most.
    private var ends: some View {
        VStack {
            Text("MOST").padding(.top, -10)
            Spacer()
            Text("LEAST").padding(.bottom, -10)
        }
        .font(.system(size: 9.5 * layout.textScale, weight: .bold)).tracking(1.4)
        .foregroundStyle(Theme.muted.opacity(0.8))
        .accessibilityHidden(true)
    }

    // MARK: One rung

    @ViewBuilder
    private func rung(_ i: Int, height: CGFloat, pitch: CGFloat) -> some View {
        let g = model.game
        if let pair = g.rungs[i] {
            let pi = g.puzzle.pairIndex(of: pair)
            let lit = g.pairsFound && pi != nil
            let mark = g.mark(i)
            let flash = model.flash[i]
            let lifted = dragging == i
            RungShape(height: height, style: style(lit: lit, mark: mark, flash: flash), glow: model.light == i, lifted: lifted) {
                HStack(spacing: 10) {
                    if lit, let pi {
                        let runs = g.puzzle.phrase(pi, lit: true)
                        ForEach(Array(g.puzzle.pairs[pi].enumerated()), id: \.element) { k, id in
                            PhraseText(words: [runs[k]], size: fontSize(height))
                                .matchedGeometryEffect(id: id, in: words)
                        }
                    } else {
                        word(pair[0], height: height)
                        Text("·").font(.system(size: fontSize(height) * 0.8, weight: .medium)).foregroundStyle(Theme.gold.opacity(0.7))
                        word(pair[1], height: height)
                    }
                }
                .padding(.horizontal, 30)
                .overlay(alignment: .trailing) {
                    if let mark, !lit, mark || g.over {
                        Image(systemName: mark ? "checkmark" : "xmark")
                            .font(.system(size: 14, weight: .heavy))
                            .foregroundStyle(mark ? Theme.goodText : Theme.badText)
                            .padding(.trailing, 12)
                    }
                }
            }
            .keyboardOutline(model.cursor == .rung(i), corner: 14)
            .modifier(Shake(animatableData: CGFloat(model.cracks[i] ?? 0)))
            .offset(lifted ? offset : .zero)
            .contentShape(Rectangle())
            .onTapGesture { model.flip(i) }
            .gesture(drag(i, pitch: pitch))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(i, pair: pair, lit: lit, mark: mark))
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Tap to flip the words")
            .accessibilityIdentifier("rung-\(i)")
            .accessibilityValue(mark == nil ? "" : (mark! ? "holds" : "cracked"))
            .accessibilityActions {
                if i < g.filledCount - 1 { Button("Move up") { model.move(i, to: i + 1) } }
                if i > 0 { Button("Move down") { model.move(i, to: i - 1) } }
                Button("Take apart") { model.takeApart(i) }
            }
            .overlay(alignment: .trailing) {
                // A cracked rung shows a ✕ to take it apart, so nobody has to know about the sideways swipe.
                if mark == false, !lit, !g.over, !model.busy, !lifted {
                    Button { model.takeApart(i) } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(Theme.badText)
                            .frame(width: 30, height: 30)
                            .background(.black.opacity(0.28), in: Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .padding(.trailing, 3)
                    .transition(.opacity)
                    .accessibilityLabel("Take apart " + pair.map { g.puzzle.word($0) }.joined(separator: " "))
                    .accessibilityIdentifier("take-apart-\(i)")
                }
            }
        } else {
            let next = g.rungs.firstIndex(where: { $0 == nil }) == i && !g.over
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Theme.cream.opacity(next ? 0.22 : 0.1), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .background(Color.white.opacity(0.015), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .frame(height: height)
                .overlay {
                    if next {
                        Text(g.filledCount == 0 ? "FIRST PAIR LANDS HERE" : "NEXT PAIR LANDS HERE")
                            .font(.system(size: 11 * layout.textScale, weight: .semibold)).tracking(1.4)
                            .foregroundStyle(Theme.muted.opacity(0.8))
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Empty rung \(i + 1)")
                .accessibilityIdentifier("rung-\(i)-empty")
        }
    }

    private func word(_ id: Int, height: CGFloat) -> some View {
        Text(model.game.puzzle.word(id))
            .font(Theme.word(fontSize(height)))
            .tracking(0.4)
            .foregroundStyle(Theme.cream)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .matchedGeometryEffect(id: id, in: words)
    }

    private func fontSize(_ height: CGFloat) -> CGFloat { min(layout.rungFontMax, max(15, height * 0.27)) }

    private func style(lit: Bool, mark: Bool?, flash: GameModel.Flash?) -> RungStyle {
        if flash == .wrong { return .bad }
        if flash == .right { return .good }
        if lit { return .good }
        if mark == false { return .bad }
        return .wood
    }

    private func label(_ i: Int, pair: [Int], lit: Bool, mark: Bool?) -> String {
        let w = pair.map { model.game.puzzle.word($0) }.joined(separator: " ")
        let where_ = i == 0 ? "Bottom rung" : i == 3 ? "Top rung" : "Rung \(i + 1)"
        return "\(where_): \(w)" + (lit ? ", pair holds" : mark == true ? ", pair holds" : mark == false ? ", cracked" : "")
    }

    // MARK: Dragging a rung

    private func drag(_ i: Int, pitch: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 10)
            .onChanged { v in
                guard !model.game.over, !model.busy else { return }
                if dragging == nil {
                    dragging = i
                    axis = abs(v.translation.width) > abs(v.translation.height) ? .horizontal : .vertical
                    target = i
                    Haptics.shared.select()
                }
                if axis == .horizontal {
                    offset = CGSize(width: v.translation.width, height: 0)
                } else {
                    offset = CGSize(width: 0, height: v.translation.height)
                    let filled = model.game.filledCount
                    let t = min(max(0, i + Int((-v.translation.height / pitch).rounded())), filled - 1)
                    if t != target { target = t; model.passed() }
                }
            }
            .onEnded { v in
                defer {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { offset = .zero; dragging = nil }
                    axis = nil; target = nil
                }
                guard dragging == i else { return }
                if axis == .horizontal {
                    if abs(v.translation.width) > 90 || abs(v.predictedEndTranslation.width) > 200 { model.takeApart(i) }
                } else if let t = target, t != i {
                    offset = .zero
                    model.move(i, to: t)
                }
            }
    }
}

/// A rung's plank: wood, green when its pair holds, red-brown when it cracked.
enum RungStyle { case wood, good, bad }

struct RungShape<Content: View>: View {
    let height: CGFloat
    let style: RungStyle
    let glow: Bool
    let lifted: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        let (top, bottom, edge): (Color, Color, Color) = switch style {
        case .wood: (Theme.wood, Theme.woodDeep, Theme.woodEdge)
        case .good: (Theme.good, Theme.goodDeep, Color(red: 0.11, green: 0.23, blue: 0.17))
        case .bad: (Theme.bad, Theme.badDeep, Color(red: 0.23, green: 0.10, blue: 0.08))
        }
        content()
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
                    .shadow(color: edge, radius: 0, y: 3)
                    .shadow(color: style == .good ? Theme.goodText.opacity(0.35) : .black.opacity(0.45), radius: style == .good ? 12 : 8, y: 6)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Theme.gold, lineWidth: glow || lifted ? 2.5 : 0)
                    .shadow(color: Theme.gold.opacity(glow ? 0.9 : 0.5), radius: glow ? 14 : 8)
            )
            .scaleEffect(lifted ? 1.035 : 1)
            .animation(.spring(duration: 0.25), value: lifted)
    }
}

/// The eight words, dealt in the website's order. A word that's on a rung leaves an empty slot.
struct PoolView: View {
    @ObservedObject var model: GameModel
    let words: Namespace.ID
    let layout: GameLayout

    @State private var frames: [Int: CGRect] = [:]
    @State private var dragging: Int?
    @State private var offset: CGSize = .zero
    @State private var over: Int?
    /// The picture a finger is resting on; it shows big until the finger lifts or moves.
    @GestureState private var held: Int?
    @State private var heldEnded = Date.distantPast

    var body: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: layout.tileGap), count: 4)
        LazyVGrid(columns: cols, spacing: layout.tileGap) {
            ForEach(model.game.dealt, id: \.self) { id in
                slot(id)
            }
        }
        .coordinateSpace(name: "pool")
        .onChange(of: held) { _, now in
            if let now {
                model.peek = model.game.puzzle.word(now)
                Haptics.shared.select()
            } else {
                model.peek = nil
                heldEnded = Date()
            }
        }
    }

    /// Hold a picture still for a moment to see it big. Moving the finger puts it away, so a drag still drags.
    private func peek(_ id: Int) -> some Gesture {
        LongPressGesture(minimumDuration: 0.35, maximumDistance: 6)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($held) { value, state, _ in
                guard case .second(true, let drag) = value else { return }
                let moved = drag.map { hypot($0.translation.width, $0.translation.height) > 6 } ?? false
                state = moved ? nil : id
            }
    }

    /// The lift that ends a hold also reads as a tap; it mustn't pick the tile too.
    private func tap(_ id: Int) {
        if held == id || Date().timeIntervalSince(heldEnded) < 0.4 { return }
        model.tapWord(id)
    }

    @ViewBuilder
    private func slot(_ id: Int) -> some View {
        let g = model.game
        if g.stacked.contains(id) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.08), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                .frame(height: layout.tile)
                .accessibilityHidden(true)
        } else {
            let picked = model.selected == id
            let target = over == id
            let picture = g.puzzle.isPicture(id)
            Text(g.puzzle.word(id))
                .font(.system(size: picture ? layout.pictureFont : layout.wordFont, weight: .heavy))
                .tracking(0.3)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .padding(.horizontal, 6)
                .foregroundStyle(picked ? Theme.ink : Theme.cream)
                .matchedGeometryEffect(id: id, in: words)
                .frame(maxWidth: .infinity, minHeight: layout.tile)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(picked ? AnyShapeStyle(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom))
                                     : AnyShapeStyle(LinearGradient(colors: [Theme.tile, Theme.tileDeep], startPoint: .top, endPoint: .bottom)))
                        .shadow(color: picked ? Theme.gold.opacity(0.5) : .black.opacity(0.6), radius: picked ? 10 : 0, y: picked ? 0 : 2)
                )
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(target ? Theme.keyGlow : .white.opacity(0.08), lineWidth: target ? 2.5 : 1))
                .keyboardOutline(model.cursor == .word(id), corner: 12)
                .scaleEffect(dragging == id ? 1.08 : (target ? 1.05 : 1))
                .rotationEffect(.degrees(dragging == id ? -3 : 0))
                .offset(dragging == id ? offset : .zero)
                .zIndex(dragging == id ? 3 : 0)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("pool")) } action: { frames[id] = $0 }
                .contentShape(Rectangle())
                .onTapGesture { tap(id) }
                .gesture(drag(id))
                .simultaneousGesture(peek(id), including: picture ? .all : .subviews)
                .animation(.spring(duration: 0.22), value: target)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(g.puzzle.word(id))
                .accessibilityValue(model.cursor == .word(id) ? "outlined" : "")
                .accessibilityAddTraits(picked ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier("word-\(g.puzzle.word(id))")
        }
    }

    private func drag(_ id: Int) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("pool"))
            .onChanged { v in
                guard !model.game.over, !model.busy else { return }
                if dragging == nil { dragging = id; model.pickedUp(id) }
                offset = v.translation
                let hit = frames.first { k, f in k != id && !model.game.stacked.contains(k) && f.contains(v.location) }?.key
                if hit != over { over = hit; if hit != nil { Haptics.shared.select() } }
            }
            .onEnded { _ in
                let onto = over
                over = nil
                if let onto {
                    dragging = nil; offset = .zero
                    model.drop(id, onto: onto)
                } else {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) { offset = .zero; dragging = nil }
                }
            }
    }
}

extension View {
    /// Where a hardware keyboard is: a gold ring just outside the tile or rung. Nothing shows until a key is used.
    func keyboardOutline(_ on: Bool, corner: CGFloat) -> some View {
        overlay(RoundedRectangle(cornerRadius: corner + 5, style: .continuous)
            .strokeBorder(Theme.keyGlow, lineWidth: 3)
            .padding(-6)
            .opacity(on ? 1 : 0)
            .allowsHitTesting(false))
    }
}

/// A held picture, shown big in the middle of the screen. It never takes touches: the finger stays on its tile.
struct PeekCard: View {
    let picture: String?
    let size: CGFloat

    var body: some View {
        ZStack {
            if let picture {
                Text(picture)
                    .font(.system(size: size * 0.625))
                    .frame(width: size, height: size)
                    .background(
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.tile, Theme.tileDeep], startPoint: .top, endPoint: .bottom))
                            .shadow(color: .black.opacity(0.6), radius: 24, y: 10)
                    )
                    .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Theme.gold, lineWidth: 2))
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                    .accessibilityIdentifier("peek")
            }
        }
        .animation(.spring(duration: 0.2), value: picture)
        .allowsHitTesting(false)
    }
}
