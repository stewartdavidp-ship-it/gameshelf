import SwiftUI

struct GameView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @ObservedObject var source: QuoteSource
    @State private var showMenu = false
    @State private var showStats = false
    @State private var showTutorial = false
    @State private var confirmGiveUp = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        GeometryReader { geo in
            // The on-screen keyboard takes height away here and gives it back as a bottom inset. Adding the inset keeps
            // the choice about the screen, so typing on an upright iPad doesn't make it look wider than tall.
            let layout = GameLayout(width: geo.size.width, height: geo.size.height + geo.safeAreaInsets.bottom)
            screen(layout, headerShift: layout.headerShift(windowButtons(geo)))
        }
    }

    /// The corner a resized iPad window's close, minimize and full-screen buttons take up (iPadOS 26 and later); nothing
    /// anywhere else. Measured out here because the header is inside a scrolling list when upright, and in there iPadOS
    /// doesn't say: containerCornerOffset, which the other games use, does nothing (docs/tablet-pattern.md).
    private func windowButtons(_ geo: GeometryProxy) -> CGSize {
        guard #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad else { return .zero }
        return geo.containerCornerInsets.topLeading
    }

    private func screen(_ layout: GameLayout, headerShift: CGFloat) -> some View {
        content(layout, headerShift: headerShift)
            .background(RoomBackground())
            .overlay(alignment: .top) { toast }
            .overlay { GoldLeaf(trigger: model.celebrate, firstTry: model.game.attempts == 1).allowsHitTesting(false) }
            .overlay { if let name = model.mixup { MixupCard(name: name, quote: model.game.quote) { model.mixup = nil } } }
            .modifier(Sheets(model: model, store: store, layout: layout, showMenu: $showMenu, showStats: $showStats, showTutorial: $showTutorial))
            .modifier(GiveUpQuestion(shown: $confirmGiveUp, wide: layout.wide) { model.giveUp() })
            .environment(\.wide, layout.wide)
            .onAppear {
                Haptics.shared.prepare()
                if !store.tutorialDone && !ProcessInfo.processInfo.arguments.contains("-QuotleSkipTutorial") { showTutorial = true }
            }
            .onChange(of: phase) { _, p in if p == .active { model.refreshDay() } }
            .onChange(of: layout.sideBySide) { _, side in
                // Turned upright with a guess half made: open the list so it's still in front of you.
                if !side && !model.game.over && (model.chosen != nil || !model.query.isEmpty) { model.showPicker = true }
            }
    }

    @ViewBuilder private func content(_ layout: GameLayout, headerShift: CGFloat) -> some View {
        if layout.sideBySide {
            // Sideways on a tablet: the quote and what you know on the left, the list of people on the right.
            VStack(spacing: 10) {
                header.padding(.leading, headerShift)
                if model.isPractice { practiceBar }
                HStack(alignment: .top, spacing: GameLayout.gap) {
                    ScrollView {
                        VStack(spacing: 14) {
                            quoteAndClues(layout)
                            if !model.game.over { quillButtons }
                        }
                        .padding(.bottom, 24)
                    }
                    .scrollIndicators(.hidden)
                    .frame(width: layout.quoteWidth)
                    people.frame(width: layout.peopleWidth)
                }
            }
            .frame(width: layout.quoteWidth + GameLayout.gap + layout.peopleWidth)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            // One column: the phone layout, or on a tablet held upright the same column grown to a top size.
            ScrollView {
                VStack(spacing: layout.wide ? 18 : 14) {
                    header.padding(.leading, headerShift)
                    if model.isPractice { practiceBar }
                    quoteAndClues(layout)
                    if model.game.over { finished } else { controls }
                }
                .frame(maxWidth: layout.wide ? layout.quoteWidth : .infinity)
                .padding(.top, layout.topGap)
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder private func quoteAndClues(_ layout: GameLayout) -> some View {
        QuoteCard(quote: model.game.quote, layout: layout, inkKey: model.inkKey,
                  animate: !model.game.hasStarted && !model.game.over && !(layout.wide && model.inkedKey == model.inkKey),
                  onInk: { model.inkedKey = model.inkKey })
        if !model.game.guesses.isEmpty || model.flipping != nil { KnowCard(model: model) }
        ClueCard(game: model.game)
    }

    /// The right side of a tablet held sideways: the list to guess from, and after the game how it went and the story.
    private var people: some View {
        VStack(spacing: 10) {
            if model.game.over {
                ScrollView {
                    VStack(spacing: 14) {
                        finished
                        // Not behind the results, which show the same story.
                        if !model.showFinish { StorySection(model: model) }
                    }
                    .padding(.top, 10).padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            } else {
                HStack(spacing: 14) {
                    TriesDots(game: model.game)
                    Spacer(minLength: 0)
                    quills
                    if !model.game.guesses.isEmpty { giveUpButton }
                }
                .padding(.horizontal, 4).padding(.top, 10)
                PickerView(model: model, beside: true)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.line))
                    .padding(.bottom, 12)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center) {
            circleButton("line.3.horizontal", label: "Menu", id: "menu") { showMenu = true }
            Spacer()
            VStack(spacing: 0) {
                Text("Quotle").serifFont(30).foregroundStyle(Theme.gold)
                    .shadow(color: Theme.gold.opacity(0.25), radius: 10)
                Text(subtitle).bodyFont(12, .semibold).tracking(1.2).foregroundStyle(Theme.muted)
            }
            .accessibilityElement(children: .combine)
            Spacer()
            circleButton(model.streak > 0 ? "flame.fill" : "chart.bar.fill", label: "Statistics", id: "stats") { showStats = true }
        }
        .padding(.top, 6)
    }

    private var subtitle: String {
        let f = DateFormatter(); f.dateFormat = "MMM d"
        return "\(f.string(from: model.game.day.date()).uppercased()) · #\(model.game.quote.number) · \(model.game.mode.label.uppercased())"
    }

    private func circleButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(symbol == "flame.fill" ? Color.orange : Theme.muted)
                .frame(width: 42, height: 42)
                .background(.white.opacity(0.06), in: Circle())
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private var practiceBar: some View {
        HStack {
            Image(systemName: "clock.arrow.circlepath")
            Text("Practice · doesn't count")
            Spacer()
            Button("Back to today") { model.backToToday() }.fontWeight(.bold).accessibilityIdentifier("back-to-today")
        }
        .bodyFont(14, .medium)
        .foregroundStyle(Theme.gold)
        .padding(.horizontal, 14).padding(.vertical, 10)
        .card()
    }

    // MARK: Playing

    private var controls: some View {
        VStack(spacing: 12) {
            quillButtons
            Button { model.openPicker() } label: {
                Text("Who said it?").goldButton()
            }
            .keyboardShortcut(model.mixup == nil ? .defaultAction : nil)   // Return, on a keyboard
            .accessibilityIdentifier("who-said-it")
            HStack(spacing: 14) {
                TriesDots(game: model.game)
                Spacer()
                quills
            }
            .padding(.horizontal, 4)
            if !model.game.guesses.isEmpty { giveUpButton }
        }
    }

    @ViewBuilder private var quillButtons: some View {
        if !model.game.firstLetterUsed || !model.game.narrowUsed {
            HStack(spacing: 10) {
                HoldToSpend(title: "First letter", cost: Game.firstLetterCost, used: model.game.firstLetterUsed,
                            id: "quill-letter", say: { model.say($0, .info) }) { model.spendFirstLetter() }
                HoldToSpend(title: "Down to five", cost: Game.narrowCost, used: model.game.narrowUsed,
                            id: "quill-five", say: { model.say($0, .info) }) { model.spendNarrow() }
            }
        }
    }

    private var quills: some View {
        Label("\(store.quills) \(store.quills == 1 ? "quill" : "quills")", systemImage: "pencil.and.scribble")
            .bodyFont(14, .medium).foregroundStyle(Theme.muted)
            .accessibilityIdentifier("quills")
    }

    private var giveUpButton: some View {
        Button("Give up") { confirmGiveUp = true }
            .bodyFont(15, .medium).foregroundStyle(Theme.muted)
            .accessibilityIdentifier("give-up")
    }

    private var finished: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Monogram(name: model.game.quote.name, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(model.game.quote.name).serifFont(20).foregroundStyle(Theme.text)
                    Text(model.game.won ? "Got it in \(model.game.attempts)" : model.game.gaveUp ? "You gave up" : "Not this time")
                        .bodyFont(14).foregroundStyle(Theme.muted)
                }
                Spacer()
            }
            .padding(14).card()
            Button { model.showFinish = true } label: { Text("The story behind it").goldButton() }
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("see-story")
            if !model.isPractice { NextQuoteCountdown() }
        }
    }

    @ViewBuilder private var toast: some View {
        if let t = model.toast {
            Text(t.text)
                .bodyFont(15, .semibold)
                .foregroundStyle(t.tone == .bad ? Theme.bad : t.tone == .good ? Theme.good : Theme.text)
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

/// Everything that opens over the game.
private struct Sheets: ViewModifier {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    let layout: GameLayout
    @Binding var showMenu: Bool
    @Binding var showStats: Bool
    @Binding var showTutorial: Bool

    func body(content: Content) -> some View {
        content
            // Beside the quote (an iPad sideways) the list is already on screen, so its sheet stays away.
            .sheet(isPresented: Binding(get: { model.showPicker && !layout.sideBySide }, set: { model.showPicker = $0 })) {
                PickerView(model: model).presentationDetents([.large]).presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $model.showFinish) { FinishView(model: model, store: store).presentationDetents([.large]).presentationDragIndicator(.visible) }
            .sheet(isPresented: $showMenu) { MenuView(model: model, store: store) }
            .sheet(isPresented: $showStats) {
                NavigationStack {
                    StatsView(store: store).toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showStats = false }.keyboardShortcut(.cancelAction).accessibilityIdentifier("stats-done")
                        }
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .fullScreenCover(isPresented: $showTutorial) { TutorialView { store.tutorialDone = true; showTutorial = false } }
    }
}

/// "Give up today's quote?": from the bottom of a phone, in the middle of a tablet (where the phone's kind would be a
/// small bubble pointing at nothing).
private struct GiveUpQuestion: ViewModifier {
    @Binding var shown: Bool
    let wide: Bool
    let giveUp: () -> Void

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Give up today's quote?", isPresented: when(!wide), titleVisibility: .visible) { choices } message: { note }
            .alert("Give up today's quote?", isPresented: when(wide)) { choices } message: { note }
    }

    private func when(_ mine: Bool) -> Binding<Bool> { Binding(get: { shown && mine }, set: { if mine { shown = $0 } }) }
    private var note: some View { Text("It counts as a loss and ends your streak.") }
    @ViewBuilder private var choices: some View {
        Button("Give up and see who said it", role: .destructive, action: giveUp).accessibilityIdentifier("confirm-give-up")
        Button("Keep guessing", role: .cancel) {}
    }
}

// MARK: - The quote

/// The quote on warm paper. A new quote inks in a word at a time; hold it to hear it read aloud.
struct QuoteCard: View {
    let quote: Quote
    let layout: GameLayout
    let inkKey: Int
    let animate: Bool
    let onInk: () -> Void
    @State private var shown = Int.max
    @StateObject private var voice = Voice()

    var body: some View {
        let words = quote.shownText.split(separator: " ").map(String.init)
        VStack(alignment: .leading, spacing: 12) {
            Text(attributed(words))
                .font(Theme.serif(layout.quoteSize(words: words.count), .medium).italic())
                .foregroundStyle(Theme.inkOnPaper)
                .lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(quote.shownText)
                .accessibilityIdentifier("quote")
            HStack {
                Text("\(icon) \(quote.category)")
                    .bodyFont(12, .medium).foregroundStyle(Color(red: 0.35, green: 0.27, blue: 0.21))
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(.black.opacity(0.07), in: Capsule())
                Spacer()
                Image(systemName: voice.speaking ? "speaker.wave.2.fill" : "speaker.wave.2")
                    .font(.system(size: 13)).foregroundStyle(Color(red: 0.45, green: 0.36, blue: 0.28))
                    .accessibilityLabel(voice.speaking ? "Reading aloud" : "Hold the quote to hear it")
                    .accessibilityIdentifier("speaker")
            }
        }
        .padding(.horizontal, 20).padding(.top, 26).padding(.bottom, 16)
        .background(LinearGradient(colors: [Color(red: 0.953, green: 0.918, blue: 0.843), Theme.paperDeep], startPoint: .top, endPoint: .bottom),
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(alignment: .topLeading) {
            Text("\u{201C}").font(.system(size: 64, weight: .bold, design: .serif)).foregroundStyle(Theme.wine)
                .offset(x: 12, y: -18).accessibilityHidden(true)
        }
        .shadow(color: .black.opacity(0.5), radius: 18, y: 10)
        .padding(.top, 10)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.4) { voice.toggle(quote.shownText) }
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: "Read aloud") { voice.toggle(quote.shownText) }
        .accessibilityIdentifier("quote-card")
        .onAppear { if animate { inkIn(words.count) } }
        .onChange(of: inkKey) { _, _ in if animate { inkIn(words.count) } else { shown = .max } }
    }

    private var icon: String {
        switch quote.category {
        case "Literature": return "📚"
        case "Speech": return "🎤"
        case "Philosophy": return "🧠"
        case "Science": return "🔬"
        case "Business": return "💼"
        case "Sports": return "🏅"
        case "Film": return "🎬"
        case "Music": return "🎵"
        case "Art": return "🎨"
        case "Activism": return "✊"
        default: return "📜"
        }
    }

    /// Words not yet inked are still there, clear, so the layout never jumps.
    private func attributed(_ words: [String]) -> AttributedString {
        var out = AttributedString()
        for (i, w) in words.enumerated() {
            var piece = AttributedString(w + (i < words.count - 1 ? " " : ""))
            if i >= shown { piece.foregroundColor = .clear }
            out += piece
        }
        return out
    }

    private func inkIn(_ count: Int) {
        onInk()
        shown = 0
        Task { @MainActor in
            for i in 0..<count {
                try? await Task.sleep(for: .milliseconds(55))
                withAnimation(.easeOut(duration: 0.2)) { shown = i + 1 }
                if i < 40 { Haptics.shared.tick(i) }
            }
            shown = .max
        }
    }
}

// MARK: - What you know

/// Three tiles (gender, category, era) that stay lit as you learn them, and each guess with its clues.
struct KnowCard: View {
    @ObservedObject var model: GameModel

    var body: some View {
        let game = model.game
        VStack(alignment: .leading, spacing: 10) {
            Text("WHAT YOU KNOW").bodyFont(11, .semibold).tracking(1.4).foregroundStyle(Theme.muted)
            HStack(spacing: 8) {
                ForEach(Array(Knowledge(game: game, pending: model.flipping?.guess).tiles.enumerated()), id: \.offset) { _, t in
                    tile(t)
                }
            }
            ForEach(Array(game.guesses.enumerated().reversed()), id: \.offset) { i, g in
                GuessRow(guess: g, shown: model.flipping?.guess == g && i == game.guesses.count - 1 ? model.flipping!.shown : 3)
            }
        }
        .padding(14)
        .card()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("know-card")
    }

    private func tile(_ t: Knowledge.Tile) -> some View {
        Text(t.text)
            .bodyFont(12.5, .semibold)
            .lineLimit(1).minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 36)
            .foregroundStyle(t.state == .match ? Theme.good : t.state == .miss ? Theme.bad : Theme.muted.opacity(0.7))
            .background(RoundedRectangle(cornerRadius: 10).fill(t.state == .match ? Theme.sage.opacity(0.18) : t.state == .miss ? Theme.wine.opacity(0.15) : Color.black.opacity(0.15)))
            .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(t.state == .match ? Theme.sage : t.state == .miss ? Theme.wine.opacity(0.6) : Theme.line,
                                                                      style: StrokeStyle(lineWidth: 1, dash: t.state == .unknown ? [4, 3] : [])))
            .animation(.spring(duration: 0.4), value: t.text)
    }
}

/// What the guesses so far say about the answer, as three tiles.
struct Knowledge {
    enum State { case unknown, match, miss }
    struct Tile: Equatable { let text: String; let state: State }
    let tiles: [Tile]

    init(game: Game, pending: Guess? = nil) {
        // A guess whose tiles are still turning over doesn't count yet.
        let guesses = game.guesses.filter { $0 != pending }
        let q = game.quote
        func pick(_ matched: (Guess) -> Bool, _ known: String, _ unknown: String, _ not: (Guess) -> String) -> Tile {
            if guesses.contains(where: { matched($0) }) { return Tile(text: known, state: .match) }
            if let last = guesses.last { return Tile(text: not(last), state: .miss) }
            return Tile(text: unknown, state: .unknown)
        }
        let man = q.gender == "Male"
        tiles = [
            // Gender is one of two in the game's data, so any guess, right or wrong, tells you the answer's.
            guesses.isEmpty ? Tile(text: "Who?", state: .unknown) : Tile(text: man ? "♂ A man" : "♀ A woman", state: .match),
            pick({ $0.categoryMatch }, q.category, "Field?", { "Not \($0.category)" }),
            pick({ $0.periodMatch }, q.period, "When?", { "Not \($0.period)" }),
        ]
    }
}

struct GuessRow: View {
    let guess: Guess
    /// How many of the three clue chips have turned over (3 once settled).
    let shown: Int

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: guess.correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(guess.correct ? Theme.sage : Theme.wine)
            Text(guess.author).bodyFont(14.5, .medium).foregroundStyle(Theme.text).lineLimit(1).minimumScaleFactor(0.8)
            Spacer(minLength: 4)
            chip(guess.gender == "Male" ? "♂" : "♀", guess.genderMatch, 0)
            chip(guess.category, guess.categoryMatch, 1)
            chip(guess.period, guess.periodMatch, 2)
        }
        .padding(.top, 8)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private func chip(_ text: String, _ match: Bool, _ i: Int) -> some View {
        let up = i < shown
        let ok = guess.correct || match
        return Text(up ? text : " ")
            .bodyFont(11, .semibold).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 4)
            .foregroundStyle(ok ? Theme.good : Theme.bad)
            .background(Capsule().fill(up ? (ok ? Theme.sage.opacity(0.2) : Theme.wine.opacity(0.18)) : Theme.line))
            .overlay(alignment: .bottom) {
                if up && i == 2 { Capsule().fill(Theme.era(guess.period)).frame(height: 2).padding(.horizontal, 6) }
            }
            .rotation3DEffect(.degrees(up ? 0 : 90), axis: (x: 1, y: 0, z: 0))
            .animation(.spring(duration: 0.45), value: up)
    }
}

// MARK: - Clues

struct ClueCard: View {
    let game: Game

    var body: some View {
        let lines = clues
        if !lines.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(lines, id: \.1) { icon, text in
                    HStack(alignment: .top, spacing: 10) {
                        Text(icon).font(.system(size: 16))
                        Text(text).bodyFont(14.5).foregroundStyle(Theme.text).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(14)
            .background(Theme.gold.opacity(0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.gold.opacity(0.35)))
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("clues")
        }
    }

    private var clues: [(String, String)] {
        guard !game.over else { return [] }
        var out: [(String, String)] = []
        if game.showsFact, let h = game.quote.hint { out.append(("💡", h)) }
        if game.showsPlace, let p = game.placeLine { out.append(("📍", p)) }
        if let l = game.firstLetter { out.append(("🔤", "Their name starts with \(l).")) }
        if let five = game.narrowList { out.append(("👥", "It's one of these: \(five.joined(separator: ", ")).")) }
        return out
    }
}

struct TriesDots: View {
    let game: Game
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<Quotle.tries, id: \.self) { i in
                Circle().fill(i < game.guesses.count ? (game.guesses[i].correct ? Theme.sage : Theme.wine) : Theme.line)
                    .frame(width: 11, height: 11)
            }
            Text("\(game.triesLeft) \(game.triesLeft == 1 ? "try" : "tries") left").bodyFont(14, .medium).foregroundStyle(Theme.muted)
                .padding(.leading, 4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tries")
    }
}

/// A clue button you hold to spend a quill, so nothing is spent by accident. A quick tap explains.
struct HoldToSpend: View {
    let title: String
    let cost: Int
    let used: Bool
    let id: String
    let say: (String) -> Void
    let spend: () -> Void
    @State private var progress: CGFloat = 0
    @State private var charging: Task<Void, Never>?
    @State private var pressedAt: Date?
    @State private var completed = false

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                ZStack {
                    Circle().stroke(Theme.line, lineWidth: 2.5)
                    Circle().trim(from: 0, to: progress).stroke(Theme.gold, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 16, height: 16)
                Text("\(cost) \(cost == 1 ? "quill" : "quills")").bodyFont(13, .bold).foregroundStyle(Theme.gold)
            }
            Text(used ? "\(title) · used" : title).bodyFont(12.5).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .card()
        .opacity(used ? 0.45 : 1)
        .contentShape(Rectangle())
        // One gesture for both: a quick tap explains, a full hold spends. (A separate tap gesture loses to the hold.)
        .onLongPressGesture(minimumDuration: 0.7, maximumDistance: 30, perform: {
            completed = true
            guard !used else { return }
            charging?.cancel(); progress = 0
            spend()
        }, onPressingChanged: { pressing in
            charging?.cancel()
            if pressing {
                pressedAt = Date(); completed = false
                guard !used else { return }
                withAnimation(.linear(duration: 0.7)) { progress = 1 }
                charging = Task { @MainActor in
                    for step in 1...2 {
                        try? await Task.sleep(for: .milliseconds(230))
                        if Task.isCancelled { return }
                        Haptics.shared.charge(step)
                    }
                }
            } else {
                withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
                if !completed, let at = pressedAt, Date().timeIntervalSince(at) < 0.4 {
                    say(used ? "Already used today." : "Hold to spend \(cost) \(cost == 1 ? "quill" : "quills").")
                    Haptics.shared.nudge()
                }
                pressedAt = nil
            }
        })
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(used ? "Already used" : "Hold to spend \(cost) \(cost == 1 ? "quill" : "quills")")
        .accessibilityAction { if !used { spend() } }
        .accessibilityIdentifier(id)
    }
}

struct NextQuoteCountdown: View {
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { ctx in
            let cal = Calendar.current
            let next = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: ctx.date)!)
            let s = Int(next.timeIntervalSince(ctx.date))
            Text("Next quote in \(s / 3600)h \(s % 3600 / 60)m \(s % 60)s")
                .bodyFont(14, .medium).monospacedDigit()
                .foregroundStyle(Theme.muted)
        }
    }
}

// MARK: - Popular mix-up!

/// A wrong guess that's a famous misattribution: stamped, a clue, and no try used.
struct MixupCard: View {
    let name: String
    let quote: Quote
    let close: () -> Void
    @State private var stamped = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 12) {
                Text("POPULAR MIX-UP!")
                    .bodyFont(14, .heavy).tracking(2)
                    .foregroundStyle(Color(red: 0.9, green: 0.55, blue: 0.55))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.wine, lineWidth: 2))
                    .rotationEffect(.degrees(-6))
                    .scaleEffect(stamped ? 1 : 1.8)
                    .opacity(stamped ? 1 : 0)
                Text("Not \(name)").serifFont(23).foregroundStyle(Theme.text).multilineTextAlignment(.center)
                Text("This line gets pinned on \(name), but it isn't theirs.")
                    .bodyFont(15).foregroundStyle(Theme.text.opacity(0.85)).multilineTextAlignment(.center)
                Text("Clue: the real author is from \(quote.period == "Ancient" ? "ancient times" : "the \(quote.period)").")
                    .bodyFont(15, .semibold).foregroundStyle(Theme.gold).multilineTextAlignment(.center)
                Label("That guess doesn't use a try", systemImage: "checkmark").bodyFont(13).foregroundStyle(Theme.sage)
                Button(action: close) { Text("Keep guessing").goldButton() }
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("mixup-close")
                    .padding(.top, 4)
            }
            .padding(22)
            .background(LinearGradient(colors: [Color(red: 0.18, green: 0.145, blue: 0.125), Color(red: 0.137, green: 0.11, blue: 0.094)],
                                       startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.gold.opacity(0.8)))
            .shadow(color: .black.opacity(0.7), radius: 30, y: 16)
            .frame(maxWidth: 480)
            .padding(.horizontal, 24)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("mixup")
        }
        .onAppear { withAnimation(.spring(response: 0.3, dampingFraction: 0.55).delay(0.1)) { stamped = true } }
    }
}

// MARK: - The win

/// Gold leaf drifting down on a win; a first-try win throws more of it.
struct GoldLeaf: View {
    let trigger: Int
    let firstTry: Bool
    @State private var start: Date?

    var body: some View {
        // Only on screen while it falls, so nothing animates (or keeps the app busy) the rest of the time.
        ZStack { if start != nil { leaves } }
            .onChange(of: trigger) { _, _ in
                start = Date()
                Task { try? await Task.sleep(for: .seconds(2.7)); start = nil }
            }
    }

    private var leaves: some View {
        TimelineView(.animation) { ctx in
            Canvas { g, size in
                guard let start else { return }
                let t = ctx.date.timeIntervalSince(start)
                guard t < 2.6 else { return }
                var rng = SplitMix(seed: UInt64(trigger) &* 1_013)
                for _ in 0..<(firstTry ? 150 : 80) {
                    let x0 = Double(rng.next() % 1000) / 1000 * size.width
                    let fall = 140 + Double(rng.next() % 260)
                    let sway = Double(rng.next() % 60) - 30
                    let spin = Double(rng.next() % 628) / 100
                    let w = 4 + Double(rng.next() % 7), h = 3 + Double(rng.next() % 5)
                    let y = -20 + fall * t + 40 * t * t
                    let x = x0 + sin(t * 3 + spin) * sway
                    let alpha = max(0, 1 - t / 2.6)
                    var leaf = g
                    leaf.translateBy(x: x, y: y)
                    leaf.rotate(by: .radians(spin + t * 2))
                    let bright = rng.next() % 3 == 0
                    leaf.fill(Path(CGRect(x: -w / 2, y: -h / 2, width: w, height: h)),
                              with: .color((bright ? Color(red: 1, green: 0.88, blue: 0.5) : Theme.gold).opacity(alpha)))
                }
            }
        }
    }
}
