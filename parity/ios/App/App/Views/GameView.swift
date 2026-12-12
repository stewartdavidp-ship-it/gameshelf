import SwiftUI

struct GameView: View {
    @ObservedObject var model: GameModel
    @ObservedObject var store: Store
    @State private var showMenu = false
    @State private var holding = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 12) {
            header
            if let g = model.game {
                if !g.kind.isDaily && !g.kind.isLesson { todayButton }
                if let l = model.lesson { lessonHeader(l) } else { hero(g) }
                BoardView(model: model)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxHeight: .infinity)
                Text(model.message.text)
                    .font(Theme.label(12.5)).multilineTextAlignment(.center)
                    .foregroundStyle(model.message.tone == .good ? Theme.ok : model.message.tone == .warn ? Theme.accent : Theme.muted)
                    .frame(minHeight: 36)
                    .accessibilityIdentifier("message")
                if model.inLesson { lessonDock } else if g.over { finishedDock } else { PathView(model: model); dock }
            } else {
                Spacer()
                ProgressView().tint(Theme.ok)
                Text(model.message.text).font(Theme.label(13)).foregroundStyle(Theme.muted)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .background(ParityBackground())
        .sheet(isPresented: $showMenu) { MenuView(model: model, store: store) }
        .sheet(isPresented: $model.showFinish) { FinishView(model: model, store: store).presentationDetents([.large]) }
        .task { await model.boot() }
        .onChange(of: phase) { _, p in if p == .active { model.refreshDay() } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("Parity").font(Theme.numeral(28)).foregroundStyle(Theme.ink)
            if let g = model.game, !g.kind.isLesson {
                Text(chip(g)).font(Theme.label(11)).tracking(1.2).foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.accent))
                    .accessibilityIdentifier("chip")
            }
            Spacer()
            if model.inLesson {
                Button("Skip") { model.skipLessons() }.font(Theme.text(16, .semibold)).foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("lesson-skip")
            } else {
                Button { showMenu = true } label: {
                    Image(systemName: "line.3.horizontal").font(.system(size: 18, weight: .semibold))
                        .frame(width: 42, height: 42).panel(12)
                }
                .foregroundStyle(Theme.ink)
                .accessibilityLabel("Menu").accessibilityIdentifier("menu")
            }
        }
        .padding(.top, 6)
    }

    private func chip(_ g: Game) -> String {
        switch g.kind {
        case .starter:
            let s = store.stats.starterStep
            return s >= Level.starterLadder.count ? "PRACTICE" : "PRACTICE · \(min(s + 1, Level.starterLadder.count)) OF \(Level.starterLadder.count)"
        case .daily(let d): return "TODAY #\(Daily.number(for: d)) · \(g.rules.label.uppercased())"
        case .free: return "PRACTICE · \(g.rules.label.uppercased()) · FREE"
        case .lesson: return ""
        }
    }

    /// On practice and free boards: the way to today's puzzle, big enough that nobody wonders which board they're on.
    private var todayButton: some View {
        let t = model.today
        return Button { model.playToday() } label: {
            HStack(spacing: 8) {
                Image(systemName: t.done ? "checkmark.circle.fill" : "calendar").font(.system(size: 16, weight: .semibold))
                Text(t.done ? "Today’s puzzle: done" : "Play today’s puzzle").font(Theme.text(16, .bold))
                Text("#\(t.number) · par \(t.par)").font(Theme.text(13)).opacity(0.8)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
            }
            .lineLimit(1)
            .foregroundStyle(t.done ? Theme.ok : Theme.bgDeep)
            .padding(.horizontal, 14)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(t.done ? Theme.ok.opacity(0.14) : Theme.accent, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(t.done ? Theme.ok : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(t.done ? "Today’s puzzle, number \(t.number): done. See your result" : "Play today’s puzzle, number \(t.number), \(t.rules.label), par \(t.par)")
        .accessibilityIdentifier("play-today")
    }

    private func hero(_ g: Game) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(g.over ? "0" : "\(g.distance)")
                    .font(Theme.numeral(62)).foregroundStyle(g.over ? Theme.ok : Theme.ink)
                    .contentTransition(.numericText(value: Double(g.distance)))
                    .animation(.snappy, value: model.moveTick)
                    .accessibilityIdentifier("distance")
                VStack(alignment: .leading, spacing: 2) {
                    Text(g.over ? (g.shown ? "home, shown" : "home!") : "moves from home").font(Theme.text(15)).foregroundStyle(Theme.muted)
                    Text("**\(g.moves)** made · par **\(g.par)** · best yet **\(g.best)**\(g.adrift > 0 ? " · \(g.adrift) adrift" : "")")
                        .font(Theme.text(14)).foregroundStyle(Theme.ink.opacity(0.85))
                }
                .padding(.bottom, 6)
                Spacer()
            }
            GeometryReader { geo in
                let f = g.par == 0 ? 1 : CGFloat(max(0, g.par - g.distance)) / CGFloat(g.par)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(hex: 0x132A38))
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0x2F6F8F), Theme.ok], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(8, geo.size.width * f))
                        .animation(.spring(response: 0.4), value: g.distance)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
        }
    }

    private func lessonHeader(_ l: Lessons.Lesson) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ForEach(0..<Lessons.all.count, id: \.self) { i in
                    let on: Bool = { if case .lesson(let n) = model.game?.kind { return n == i }; return false }()
                    Capsule().fill(on ? Theme.ink : Theme.line).frame(width: on ? 22 : 8, height: 8)
                }
            }
            Text(l.title).font(Theme.numeral(28)).foregroundStyle(Theme.ink)
                .accessibilityIdentifier("lesson-title")
            Text(l.text).font(Theme.text(16)).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var dock: some View {
        HStack(spacing: 10) {
            Button { model.hint() } label: { Label("Hint", systemImage: "lightbulb") }
                .buttonStyle(BigButton()).accessibilityIdentifier("hint")
            showMe
        }
    }

    /// Hold to play the answer; the longer you hold, the faster it plays. Let go to stop.
    private var showMe: some View {
        HStack(spacing: 6) {
            Image(systemName: model.playing ? "stop.fill" : "play.fill")
            Text(model.playing ? "Playing…" : "Show me")
            Text("hold").font(Theme.text(12)).foregroundStyle(Theme.muted)
        }
        .font(Theme.text(17, .semibold))
        .frame(maxWidth: .infinity, minHeight: 54)
        .foregroundStyle(model.playing ? Theme.accent : Theme.ink)
        .background(model.playing ? Theme.accent.opacity(0.18) : Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(model.playing ? Theme.accent : Theme.line))
        .scaleEffect(holding ? 0.97 : 1)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.5, maximumDistance: 40) {
            model.startPlayback()
        } onPressingChanged: { pressing in
            holding = pressing
            if !pressing {
                if model.playing { model.stopPlayback() } else if model.game?.over == false { model.tapShowMe() }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Show me")
        .accessibilityHint("Hold to play the answer. It ends the board as shown, not solved.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.tapShowMe() }
        .accessibilityAction(named: "Play the whole answer") { model.startPlayback() }
        .accessibilityIdentifier("show-me")
    }

    private var finishedDock: some View {
        HStack(spacing: 10) {
            Button { model.showFinish = true } label: { Label("Result", systemImage: "flag.checkered") }
                .buttonStyle(BigButton(primary: true)).accessibilityIdentifier("see-results")
            Button { model.nextBoard() } label: { Text("New board") }
                .buttonStyle(BigButton()).accessibilityIdentifier("next-board")
        }
    }

    private var lessonDock: some View {
        Button { model.hint() } label: { Label("Show me where", systemImage: "lightbulb") }
            .buttonStyle(BigButton()).accessibilityIdentifier("hint")
    }
}
