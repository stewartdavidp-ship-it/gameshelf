import SwiftUI

struct GameView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @State private var showMenu = false
    @State private var showStats = false
    @State private var showTutorial = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { geo in
            let layout = GameLayout(width: geo.size.width, height: geo.size.height, iPad: UIDevice.current.userInterfaceIdiom == .pad)
            Group {
                if layout.sideBySide {
                    // Sideways on a tablet: the board on the left, the scores and the keyboard on the right.
                    VStack(spacing: 0) {
                        header(layout)
                        HStack(alignment: .center, spacing: 40) {
                            board(layout).frame(maxWidth: .infinity, maxHeight: .infinity)
                            VStack(spacing: 14) {
                                Spacer(minLength: 0)
                                pills(layout)
                                if model.isPractice { practiceBar }
                                footer(layout).padding(.top, 10)
                                Spacer(minLength: 0)
                            }
                            .frame(maxWidth: 560)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .padding(.horizontal, 24)
                } else {
                    // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
                    VStack(spacing: 0) {
                        header(layout)
                        pills(layout).padding(.top, 10)
                        if model.isPractice { practiceBar.padding(.top, 8) }
                        Spacer(minLength: 8)
                        board(layout)
                        Spacer(minLength: 8)
                        footer(layout)
                    }
                    .frame(maxWidth: layout.wide ? layout.columnWidth : .infinity)
                    .padding(.horizontal, 16)
                }
            }
            .padding(.bottom, 6)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        // A hardware keyboard (an iPad's, mostly) types guesses: see keyPress.
        .background(KeyCatcher(active: !sheetShown) { keyPress($0) })
        .background(SlateBackground())
        .overlay(alignment: .top) { toast }
        .overlay { bigMessage.allowsHitTesting(false) }
        .overlay { ChalkDust(trigger: model.celebrate).allowsHitTesting(false) }
        .sheet(isPresented: $model.showFinish) { FinishView(model: model, store: store).presentationDetents([.large]) }
        .sheet(isPresented: $showMenu) { MenuView(model: model, store: store) }
        .sheet(isPresented: $showStats) { NavigationStack { StatsView(store: store) } .presentationDetents([.medium, .large]) }
        .fullScreenCover(isPresented: $showTutorial) { TutorialView { store.tutorialDone = true; showTutorial = false } }
        .onOpenURL { url in
            // From the Game Shelf app: today's puzzle, with any menu or stats sheet closed so it's in view.
            if model.open(url) { showMenu = false; showStats = false; model.showFinish = false }
        }
        .onAppear {
            Haptics.shared.prepare()
            if !store.tutorialDone && !ProcessInfo.processInfo.arguments.contains("-SlateSkipTutorial") { showTutorial = true }
        }
        .onChange(of: phase) { _, p in if p == .active { model.refreshDay() } }
    }

    private func board(_ layout: GameLayout) -> some View {
        BoardView(model: model, tileSize: layout.tile)
            .padding(.leading, layout.tile * 0.9 + layout.tile * 0.13)   // balance the score column on the right
    }

    private var sheetShown: Bool { showMenu || showStats || showTutorial || model.showFinish }

    /// Keys from a hardware keyboard: a letter fills the gold square (Shift and a letter shows it in every word, +1),
    /// Delete takes the last letter back out, Return moves to the next word (or opens the results once the game is
    /// over), and the arrow keys move the gold square. Words check themselves when full, as with taps.
    private func keyPress(_ key: KeyCatcher.Key) {
        guard !sheetShown else { return }
        switch key {
        case .enter: model.keyReturn()
        case .erase: model.keyErase()
        case let .move(rows, cols): model.keyMove(rows: rows, cols: cols)
        case let .letter(ch, shift): model.keyLetter(ch, clue: shift)
        }
    }

    private func header(_ layout: GameLayout) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text("SLATE")
                    .font(.system(size: 30 * layout.textScale, weight: .black, design: .rounded))
                    .tracking(4)
                    .foregroundStyle(Theme.chalk)
                    .shadow(color: Theme.chalk.opacity(0.18), radius: 9)
                Text(subtitle)
                    .font(.system(size: 12 * layout.textScale, weight: .semibold, design: .rounded)).tracking(1.5)
                    .foregroundStyle(Theme.muted)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            HStack(spacing: 10) {
                circleButton(model.streak > 0 ? "flame.fill" : "chart.bar.fill", label: "Statistics", id: "stats") { showStats = true }
                circleButton("trophy.fill", label: "Leaderboards", id: "leaderboards") { GameCenter.shared.showLeaderboards() }
                circleButton("ellipsis", label: "Menu", id: "menu") { showMenu = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }
        .padding(.top, 6)
        .clearOfWindowControls()
    }

    private var subtitle: String {
        let f = DateFormatter(); f.dateFormat = "MMM d"
        return "\(f.string(from: model.game.day.date()).uppercased()) · #\(model.game.puzzleNumber)"
    }

    private func circleButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(symbol == "flame.fill" ? Color.orange : Color(white: 0.82))
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.07), in: Circle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func pills(_ layout: GameLayout) -> some View {
        HStack(spacing: 8) {
            pill("SCORE", "\(model.game.score)", Theme.chalk, layout)
            pill("WORDS", "\(model.game.wordsCompleted)/8", Theme.chalk, layout)
            pill("WORD COST", "\(model.game.consonantCount)", Theme.gold, layout)
        }
    }

    private func pill(_ title: String, _ value: String, _ color: Color, _ layout: GameLayout) -> some View {
        VStack(spacing: 1) {
            Text(title).font(.system(size: 10.5 * layout.textScale, weight: .bold, design: .rounded)).tracking(1).foregroundStyle(Theme.muted)
            Text(value).font(.system(size: 21 * layout.textScale, weight: .heavy, design: .rounded)).foregroundStyle(color)
                .contentTransition(.numericText())
                .animation(.spring, value: value)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var practiceBar: some View {
        HStack {
            Image(systemName: "clock.arrow.circlepath")
            Text("Practice · doesn't count")
            Spacer()
            Button("Back to today") { model.backToToday() }.fontWeight(.bold).accessibilityIdentifier("back-to-today")
        }
        .font(.system(size: 14, weight: .medium, design: .rounded))
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 14).padding(.vertical, 9)
        .card()
        .accessibilityElement(children: .contain).accessibilityIdentifier("practice-bar")
    }

    @ViewBuilder private func footer(_ layout: GameLayout) -> some View {
        if model.game.over {
            VStack(spacing: 12) {
                Text(model.game.won ? "Solved · score \(model.game.score)" : "Not this time")
                    .font(.system(size: 18 * layout.textScale, weight: .bold, design: .rounded)).foregroundStyle(Theme.chalk)
                if !model.isPractice { NextPuzzleCountdown() }
                Button { model.showFinish = true } label: {
                    Text("See results").font(.system(size: 18, weight: .heavy, design: .rounded))
                        .frame(maxWidth: layout.wide ? 420 : .infinity, minHeight: 52)
                        .foregroundStyle(Color(red: 0.14, green: 0.11, blue: 0.04))
                        .background(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                                    in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .accessibilityIdentifier("see-results")
            }
            .padding(.bottom, 8)
        } else {
            VStack(spacing: 8) {
                Text(model.selected == nil ? "Tap a square, then a letter. A wrong real word adds 1.\nHold a letter for a clue: it shows in every word."
                                           : "Tap a letter to fill the gold square. A wrong real word adds 1.\nHold a letter for a clue: it shows in every word.")
                    .font(.system(size: 13 * layout.textScale, design: .rounded)).multilineTextAlignment(.center).foregroundStyle(Theme.muted)
                KeyboardView(model: model, key: layout.key, gap: layout.keyGap)
            }
        }
    }

    /// A checked word that was wrong: a big card over the board, so a made-up word (free) and a wrong real word (+1)
    /// read differently at a glance.
    @ViewBuilder private var bigMessage: some View {
        if let t = model.toast, let detail = t.detail {
            let costs = t.tone == .bad
            VStack(spacing: 8) {
                Text(t.text)
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.chalk)
                Text(detail)
                    .font(.system(size: 19, weight: .semibold, design: .rounded))
                    .foregroundStyle(costs ? Color(red: 1, green: 0.66, blue: 0.62) : Theme.gold)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 30).padding(.vertical, 22)
            .frame(maxWidth: 340)
            .background(Color(red: 0.10, green: 0.12, blue: 0.14).opacity(0.96), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(costs ? Theme.bad : Theme.warn, lineWidth: 3))
            .shadow(color: .black.opacity(0.5), radius: 18, y: 6)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
            .id(t.id)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("toast")
            .accessibilityAddTraits(.updatesFrequently)
        }
    }

    @ViewBuilder private var toast: some View {
        if let t = model.toast, t.detail == nil {
            Text(t.text)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(t.tone == .bad ? Color(red: 1, green: 0.85, blue: 0.82) : t.tone == .good ? Theme.good : Theme.chalk)
                .padding(.horizontal, 16).padding(.vertical, 10)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.1)))
                .padding(.top, 4)
                .transition(.move(edge: .top).combined(with: .opacity))
                .id(t.id)
                .accessibilityIdentifier("toast")
                .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

struct NextPuzzleCountdown: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let cal = Calendar.current
            let next = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: ctx.date)!)
            let s = Int(next.timeIntervalSince(ctx.date))
            Text("Next Slate in \(s / 3600)h \(s % 3600 / 60)m \(s % 60)s")
                .font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.muted)
        }
    }
}

/// Chalk dust that bursts across the screen on a win.
struct ChalkDust: View {
    let trigger: Int
    @State private var start: Date?

    var body: some View {
        TimelineView(.animation(paused: start == nil)) { ctx in
            Canvas { g, size in
                guard let start else { return }
                let t = ctx.date.timeIntervalSince(start)
                guard t < 2.2 else { return }
                var rng = SplitMix(seed: UInt64(trigger) &* 977)
                for _ in 0..<140 {
                    let angle = Double(rng.next() % 6283) / 1000
                    let speed = 120 + Double(rng.next() % 520)
                    let size0 = 2 + Double(rng.next() % 5)
                    let origin = CGPoint(x: size.width / 2, y: size.height * 0.42)
                    let x = origin.x + cos(angle) * speed * t
                    let y = origin.y + sin(angle) * speed * t + 260 * t * t
                    let alpha = max(0, 1 - t / 2.2)
                    let gold = rng.next() % 4 == 0
                    g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: size0, height: size0)),
                           with: .color((gold ? Theme.gold : Theme.chalk).opacity(alpha)))
                }
            }
        }
        .onChange(of: trigger) { _, _ in
            start = Date()
            Task { try? await Task.sleep(for: .seconds(2.3)); start = nil }
        }
    }
}
