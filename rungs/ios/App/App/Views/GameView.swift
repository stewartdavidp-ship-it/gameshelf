import SwiftUI

struct GameView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @State private var showMenu = false
    @State private var showPast = false
    @State private var showTutorialCards = false
    @Namespace private var words
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { geo in
            let layout = GameLayout(width: geo.size.width, height: geo.size.height)
            Group {
                if layout.sideBySide {
                    // Sideways on a tablet: the ladder on the left; the tries, words and buttons on the right.
                    VStack(spacing: 0) {
                        header(layout)
                        HStack(alignment: .center, spacing: GameLayout.gutter) {
                            LadderView(model: model, words: words, layout: layout)
                                .frame(maxWidth: GameLayout.paneMax)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            VStack(spacing: 0) {
                                Spacer(minLength: 0)
                                meta(layout)
                                if let line = topLine(layout) { line.padding(.top, 14) }
                                if model.isPractice || model.isTutorial { modeBar.padding(.top, 14) }
                                noteLine(layout).padding(.top, 10)
                                PoolView(model: model, words: words, layout: layout).padding(.top, 14)
                                footer(layout).padding(.top, 22)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: GameLayout.paneMax)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 24)
                } else {
                    // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
                    VStack(spacing: 0) {
                        header(layout)
                        meta(layout).padding(.top, 10)
                        if let line = topLine(layout) { line.padding(.top, 8) }
                        if model.isPractice || model.isTutorial { modeBar.padding(.top, 8) }
                        LadderView(model: model, words: words, layout: layout)
                            .padding(.top, 10)
                            .frame(maxHeight: .infinity)
                        noteLine(layout)
                        PoolView(model: model, words: words, layout: layout)
                            .padding(.top, layout.wide ? 12 : 6)
                        footer(layout).padding(.top, layout.wide ? 20 : 12)
                    }
                    .frame(maxWidth: layout.wide ? layout.columnWidth : .infinity)
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, layout.wide ? 16 : 6)
            .frame(width: geo.size.width, height: geo.size.height)
            .overlay { Sparks(trigger: model.celebrate, x: layout.ladderX).allowsHitTesting(false) }
            .overlay { PeekCard(picture: model.peek, size: layout.wide ? 340 : 240) }
        }
        // A hardware keyboard (an iPad's, mostly) moves an outline over the words and rungs: see GameModel.
        .background(KeyCatcher(active: !sheetShown) { keyPress($0) })
        .background(NightBackground())
        .overlay(alignment: .top) { toast }
        .sheet(isPresented: $model.showFinish) { FinishView(model: model, store: store).presentationDetents([.large]) }
        .sheet(isPresented: $model.showLadderQuestion) {
            LadderQuestionView(model: model).presentationDetents([.height(380)]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showMenu) {
            MenuView(model: model, store: store, openPast: { showMenu = false; Task { try? await Task.sleep(for: .milliseconds(450)); showPast = true } },
                     replayTutorial: { showMenu = false; Task { try? await Task.sleep(for: .milliseconds(450)); showTutorialCards = true } })
        }
        .sheet(isPresented: $showPast) { PastClimbsView(model: model, store: store) }
        .onChange(of: model.openedFromLink) { _, _ in showMenu = false; showPast = false }
        .fullScreenCover(isPresented: $showTutorialCards) {
            TutorialView(start: { store.tutorialDone = true; showTutorialCards = false; model.startTutorial() },
                         skip: { store.tutorialDone = true; showTutorialCards = false })
        }
        .onAppear {
            Haptics.shared.prepare()
            if !store.tutorialDone && !ProcessInfo.processInfo.arguments.contains("-RungsSkipTutorial") { showTutorialCards = true }
        }
        .onChange(of: phase) { _, p in if p == .active { model.refreshDay() } }
    }

    private var sheetShown: Bool {
        showMenu || showPast || showTutorialCards || model.showFinish || model.showLadderQuestion
    }

    private func keyPress(_ key: KeyCatcher.Key) {
        guard !sheetShown else { return }
        switch key {
        case .enter: model.keyReturn()
        case .space: model.keySpace()
        case .erase: model.keyErase()
        case let .move(rows, cols): model.keyMove(rows: rows, cols: cols)
        case let .moveRung(up): model.keyMoveRung(up: up)
        case let .letter(ch): model.keyLetter(ch)
        }
    }

    // MARK: Top

    private func header(_ layout: GameLayout) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Rungs")
                    .font(Theme.title(32 * layout.textScale))
                    .foregroundStyle(Theme.cream)
                    .shadow(color: Theme.gold.opacity(0.2), radius: 10)
                Text(subtitle)
                    .font(.system(size: 12 * layout.textScale, weight: .semibold)).tracking(1.5)
                    .foregroundStyle(Theme.muted)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            HStack(spacing: 10) {
                HintButton(model: model)
                circleButton("trophy.fill", label: "Leaderboards", id: "leaderboards") {
                    if GameCenter.available { GameCenter.shared.showLeaderboards() }
                    else { model.say("Leaderboards are in Game Center. Sign in under Settings, Game Center.", .info) }
                }
                circleButton("ellipsis", label: "Menu", id: "menu") { showMenu = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }
        .padding(.top, 6)
        .clearOfWindowControls()
    }

    private var subtitle: String {
        if model.isTutorial { return "PRACTICE LADDER" }
        let f = DateFormatter(); f.dateFormat = "MMM d"
        let date = f.string(from: model.game.day.date()).uppercased()
        return model.isPractice ? "PRACTICE · \(date) · #\(model.game.puzzleNumber)" : "\(date) · #\(model.game.puzzleNumber)"
    }

    private func circleButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color(white: 0.84))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.07), in: Circle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func meta(_ layout: GameLayout) -> some View {
        let g = model.game
        return HStack {
            HStack(spacing: 6) {
                ForEach(0..<Rungs.maxAttempts, id: \.self) { i in
                    Circle()
                        .fill(i < g.attemptsUsed ? Theme.badText.opacity(0.85) : (g.won && i == g.attemptsUsed ? Theme.goodText : .clear))
                        .overlay(Circle().strokeBorder(i == g.attemptsUsed && !g.over ? Theme.gold : Color.white.opacity(0.3), lineWidth: 1.5))
                        .frame(width: 11 * layout.textScale, height: 11 * layout.textScale)
                        .shadow(color: i == g.attemptsUsed && !g.over ? Theme.gold.opacity(0.6) : .clear, radius: 4)
                }
            }
            Spacer()
            Text(triesText).font(.system(size: 13 * layout.textScale, weight: .medium)).foregroundStyle(Theme.muted)
                .contentTransition(.numericText()).animation(.spring, value: triesText)
            Spacer()
            Text(g.puzzle.difficulty == "tutorial" ? "PRACTICE" : g.puzzle.difficulty.uppercased())
                .font(.system(size: 11.5 * layout.textScale, weight: .bold)).tracking(1)
                .foregroundStyle(Theme.gold)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(Theme.gold.opacity(0.12), in: Capsule())
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tries")
    }

    private var triesText: String {
        let g = model.game
        if g.won { return "Climbed in \(g.tries)" }
        if g.over { return "Out of tries" }
        return g.attemptsUsed == 0 ? "4 tries" : "\(g.triesLeft) \(g.triesLeft == 1 ? "try" : "tries") left"
    }

    /// Today's hint, or the ladder's name once it's found.
    private func topLine(_ layout: GameLayout) -> AnyView? {
        let g = model.game
        if g.ladderFound && !g.over {
            return AnyView(Label("Ladder: \(g.puzzle.stackName)", systemImage: "checkmark.seal.fill")
                .font(.system(size: 14 * layout.textScale, weight: .semibold)).foregroundStyle(Theme.keyGlow)
                .accessibilityIdentifier("ladder-found"))
        }
        if g.hintUsed && !g.over {
            return AnyView(Text("💡 \(g.puzzle.hintText)")
                .font(.system(size: 13.5 * layout.textScale)).foregroundStyle(Theme.cream.opacity(0.9))
                .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8).card()
                .accessibilityIdentifier("hint-line"))
        }
        return nil
    }

    private var modeBar: some View {
        HStack {
            Image(systemName: model.isTutorial ? "graduationcap.fill" : "clock.arrow.circlepath")
            Text(model.isTutorial ? "Practice · pair each size with a word" : "Practice · doesn't count")
            Spacer()
            Button(model.isTutorial ? "Skip" : "Back to today") { model.backToToday() }.fontWeight(.bold)
                .accessibilityIdentifier("back-to-today")
        }
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .card()
    }

    // MARK: Bottom

    @ViewBuilder private func noteLine(_ layout: GameLayout) -> some View {
        let text = model.note ?? guide
        Text(text)
            .font(.system(size: 13 * layout.textScale)).foregroundStyle(model.note == nil ? Theme.muted : Theme.cream)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 34)
            .padding(.top, 8)
            .accessibilityIdentifier("note")
            .animation(.easeInOut(duration: 0.2), value: text)
    }

    private var guide: String {
        let g = model.game
        if g.over { return g.won ? "Climbed. See you tomorrow." : "Out of tries. Here's how it climbs." }
        if g.full { return "Drag a rung to reorder, least at the bottom. Then Climb." }
        if model.selected != nil { return "Now tap its partner." }
        if g.filledCount == 0 && model.isTutorial { return "Tap SMALL, then TALK: small talk. Or drag one onto the other." }
        if g.puzzle.hasPictures { return "Drag a picture onto its partner, or tap two. Hold a picture to see it bigger." }
        return "Drag a word onto its partner, or tap two. Tap a rung to flip it, swipe to take it apart."
    }

    @ViewBuilder private func footer(_ layout: GameLayout) -> some View {
        let g = model.game
        if g.over {
            VStack(spacing: 10) {
                if g.counts { NextPuzzleCountdown() }
                if model.isTutorial {
                    GoldButton(title: "Play today's puzzle", symbol: "arrow.right", height: layout.button) { model.backToToday() }
                        .accessibilityIdentifier("play-today")
                } else {
                    GoldButton(title: "See results", height: layout.button) { model.showFinish = true }.accessibilityIdentifier("see-results")
                }
            }
        } else {
            HStack(spacing: 10) {
                Button { model.resetBoard() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 18, weight: .bold))
                        .frame(width: 64, height: layout.button)
                        .foregroundStyle(Theme.cream)
                        .background(.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .disabled(g.filledCount == 0 || model.busy)
                .opacity(g.filledCount == 0 ? 0.4 : 1)
                .accessibilityLabel("Take every rung apart")
                .accessibilityIdentifier("reset")
                if g.canGuessLadder {
                    Button { model.showLadderQuestion = true } label: {
                        Image(systemName: "questionmark.bubble.fill")
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 64, height: layout.button)
                            .foregroundStyle(Theme.keyGlow)
                            .background(Theme.gold.opacity(0.14), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .accessibilityLabel("Name the ladder")
                    .accessibilityIdentifier("name-ladder")
                }
                GoldButton(title: "Climb", symbol: "arrow.up", enabled: g.canClimb && !model.busy, height: layout.button) { model.climb() }
                    .accessibilityIdentifier("climb")
                    .accessibilityHint(g.canClimb ? "" : "Fill all four rungs first")
            }
        }
    }

    @ViewBuilder private var toast: some View {
        if let t = model.toast {
            Text(t.text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(t.tone == .bad ? Theme.badText : t.tone == .good ? Theme.goodText : Theme.cream)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
                .padding(.top, 62).padding(.horizontal, 20)
                .allowsHitTesting(false)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
                .accessibilityIdentifier("toast")
        }
    }
}

private extension View {
    /// In a resized iPad window, iPadOS draws its close, minimize and full-screen buttons over the window's top left corner:
    /// the game's name moves over to make room. A full-screen window has none, and nothing moves. (Parity's fix.)
    @ViewBuilder func clearOfWindowControls() -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad { containerCornerOffset(.leading, sizeToFit: true) }
        else { self }
    }
}

/// The 💡 button: hold it until the ring fills to see how today's ladder hides. A tap only explains.
///
/// A Button, not a drag gesture: on an iPad, SwiftUI tells a DragGesture about a still finger three quarters of a second
/// late, so a hold of a second counted as a tap and the hint never came. A button hears the finger at once.
struct HintButton: View {
    @ObservedObject var model: GameModel
    @State private var progress: CGFloat = 0
    @State private var charging: Task<Void, Never>?
    @State private var gaveHint = false

    var body: some View {
        let used = model.game.hintUsed
        Button {
            // Lifting the finger after the hint came isn't also a tap.
            if gaveHint { gaveHint = false; return }
            guard !model.game.over else { return }
            model.say(used ? "💡 \(model.game.puzzle.hintText)" : "Hold 💡 to see how today's ladder hides. It marks your result with 💡.", .info)
        } label: {
            Image(systemName: used ? "lightbulb.fill" : "lightbulb")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(used ? Theme.keyGlow : Color(white: 0.84))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.07), in: Circle())
                .overlay(Circle().trim(from: 0, to: progress).stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90)).padding(1.5))
                .contentShape(Circle())
        }
        .buttonStyle(Holdable { down in down ? charge() : release() })
        .accessibilityElement()
        .accessibilityLabel(used ? "Hint: \(model.game.puzzle.hintText)" : "Hint. Hold to see how today's ladder hides")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.useHint() }
        .accessibilityIdentifier("hint")
    }

    private func charge() {
        gaveHint = false
        guard !model.game.hintUsed, !model.game.over else { return }
        withAnimation(.linear(duration: 0.8)) { progress = 1 }
        charging = Task {
            for s in 0..<3 {
                try? await Task.sleep(for: .milliseconds(260))
                if Task.isCancelled { return }
                model.hintCharge(s)
            }
            gaveHint = true
            model.useHint()
            withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
        }
    }

    private func release() {
        charging?.cancel()
        charging = nil
        withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
    }

    /// Says when the finger goes down and when it lifts or slides off.
    private struct Holdable: ButtonStyle {
        let pressed: (Bool) -> Void
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.onChange(of: configuration.isPressed) { _, down in pressed(down) }
        }
    }
}

struct NextPuzzleCountdown: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let cal = Calendar.current
            let next = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: ctx.date)!)
            let s = Int(next.timeIntervalSince(ctx.date))
            Text("Next Rungs in \(s / 3600)h \(s % 3600 / 60)m \(s % 60)s")
                .font(.system(size: 14, weight: .medium).monospacedDigit())
                .foregroundStyle(Theme.muted)
        }
    }
}

/// Gold sparks that burst up from the top of the ladder on a win.
struct Sparks: View {
    let trigger: Int
    /// How far across the screen the ladder's middle is.
    let x: CGFloat
    @State private var start: Date?

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { ctx in
            Canvas { g, size in
                guard let start else { return }
                let t = ctx.date.timeIntervalSince(start)
                guard t < 2.0 else { return }
                var rng = SplitMix(seed: UInt64(trigger) &* 977)
                let origin = CGPoint(x: size.width * x, y: size.height * 0.2)
                for _ in 0..<120 {
                    let angle = -Double.pi / 2 + (Double(rng.next() % 3000) / 1000 - 1.5)
                    let speed = 140 + Double(rng.next() % 420)
                    let r = 1.5 + Double(rng.next() % 4)
                    let x = origin.x + cos(angle) * speed * t
                    let y = origin.y + sin(angle) * speed * t + 300 * t * t
                    let alpha = max(0, 1 - t / 2.0)
                    let warm = rng.next() % 3 == 0
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)),
                           with: .color((warm ? Theme.keyGlow : Theme.gold).opacity(alpha)))
                }
            }
        }
        .onChange(of: trigger) { _, _ in
            start = Date()
            Task { try? await Task.sleep(for: .seconds(2.1)); start = nil }
        }
    }
}
