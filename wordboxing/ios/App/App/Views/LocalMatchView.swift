import SwiftUI

/// A match on this phone, against the computer or Pass & Play.
struct LocalMatchView: View {
    @ObservedObject var match: LocalMatch
    var onRematch: (LocalMatch) -> Void
    var onHome: () -> Void
    @State private var confirmForfeit = false
    @Environment(\.keysLive) private var keysLive

    var body: some View {
        VStack(spacing: 0) {
            if match.stage != .matchOver {
                HStack {
                    BackButton(title: "Leave") { if match.duel.guessCount == 0 && match.duel.round == 1 { onHome() } else { confirmForfeit = true } }
                    Spacer()
                    Text(match.isPassPlay ? "PASS & PLAY" : "VS \(match.duel.blue.name.uppercased())")
                        .font(Theme.label(12)).tracking(1.6).foregroundStyle(Theme.muted)
                    Spacer()
                    Text(match.duel.mode.label).font(Theme.label(12)).foregroundStyle(Theme.muted).frame(width: 70, alignment: .trailing)
                }
                .clearOfWindowControls()
                .padding(.horizontal, 16)
            }
            content.environment(\.keysLive, keysLive && !confirmForfeit)
        }
        .confirmationDialog("Leave this match?", isPresented: $confirmForfeit, titleVisibility: .visible) {
            Button("Forfeit the match", role: .destructive) { match.forfeit() }
            Button("Keep boxing", role: .cancel) {}
        } message: {
            Text(match.isPassPlay ? "The corner whose turn it is loses the match." : "It counts as a loss.")
        }
    }

    @ViewBuilder private var content: some View {
        let d = match.duel
        switch match.stage {
        case .pick(let c):
            if d.mode == .advanced && d.round == 1 {
                PlanWordsView(corner: c, name: d[c].name) { match.submit(plan: $0, for: c) }.id("plan-\(c)")
            } else {
                PickWordView(corner: c, name: d[c].name, round: d.round, note: nil) { match.submit(word: $0, for: c) }.id("pick-\(c)-\(d.round)")
            }
        case .handoff(let to, let then):
            HandoffView(to: to, name: d[to].name,
                        detail: then == .pick ? "\(d[to].name) picks a secret word next." : "\(d[to].name)'s turn to swing.",
                        onReveal: match.revealed)
        case .fight:
            let me = match.viewer
            FightView(snap: snapshot(me), landed: match.beat?.by == me ? match.beat!.hit : [], landedID: match.beat?.id,
                      onGuess: { match.guess($0) }, onSolve: { match.solve($0) },
                      footer: match.waitingToPass ? AnyView(BigButton(title: "Pass to \(d[d.turn].name)", id: "pass-phone") { match.pass() }) : nil)
        case .roundOver:
            let w = d.winner ?? .red
            RoundOverView(title: roundTitle(w), subtitle: roundSubtitle(w), winner: w, redName: d.red.name, blueName: d.blue.name,
                          redWord: d.red.word, blueWord: d.blue.word, redWins: d.red.wins, blueWins: d.blue.wins,
                          button: d.mode == .advanced ? "Round \(d.round + 1): ding ding" : "Next round", waiting: nil, onNext: match.nextRound)
        case .matchOver:
            finish
        }
    }

    private var finish: some View {
        let d = match.duel
        let r = match.result
        let w = d.winner ?? .red
        let headline: String = match.isPassPlay ? "\(d[w].name) wins the match" : (w == .red ? "You beat the \(d.blue.name)" : "The \(d.blue.name) wins this one")
        return FinishView(
            won: match.isPassPlay || w == .red, headline: headline,
            line: match.forfeited ? "Forfeit" : "\(d.red.wins) – \(d.blue.wins)",
            redName: d.red.name, blueName: d.blue.name, redWord: d.red.word, blueWord: d.blue.word, rating: nil,
            saved: match.savedToShelf,
            shareText: r.map { ShelfStore.shareText($0, streak: 0) } ?? "🥊 Word Boxing",
            onRematch: { onRematch(match.rematch()) }, onHome: onHome)
    }

    private func snapshot(_ me: Corner) -> FightSnapshot {
        var s = FightSnapshot.local(match.duel, viewer: me)
        s.banner = banner(me)
        s.thinking = match.thinking
        return s
    }

    private func banner(_ me: Corner) -> String {
        let d = match.duel
        if match.waitingToPass {
            if let b = match.beat, let l = b.letter { return b.hit.isEmpty ? "No \(l). Pass the \(AppInfo.device)." : "\(l) lands \(b.hit.count == 1 ? "once" : "\(b.hit.count) times")! Pass the \(AppInfo.device)." }
            return "Pass the \(AppInfo.device)."
        }
        if d.turn == me {
            if !match.isPassPlay, let b = match.beat, b.by == .blue, let l = b.letter {
                return b.hit.isEmpty ? "\(d.blue.name) jabbed \(l) and missed. Your swing." : "\(d.blue.name) landed \(l)! Your swing."
            }
            if let b = match.beat, b.by == me, let l = b.letter, !match.isPassPlay { return b.hit.isEmpty ? "No \(l)." : "\(l) lands!" }
            return match.isPassPlay ? "\(d[me].name), your swing" : "Your swing"
        }
        if let b = match.beat, b.by == me, let l = b.letter {
            return b.hit.isEmpty ? "No \(l). \(d[me.other].name) is thinking…" : "\(l) lands! \(d[me.other].name) is thinking…"
        }
        return "\(d[me.other].name) is thinking…"
    }

    private func roundTitle(_ w: Corner) -> String {
        if match.isPassPlay { return "\(match.duel[w].name) takes it" }
        return w == .red ? "You take the round" : "\(match.duel.blue.name) takes it"
    }
    private func roundSubtitle(_ w: Corner) -> String {
        guard case .roundOver(_, let how) = match.duel.phase else { return "" }
        let loser = match.duel[w.other].name
        return how == .wrongSolve ? "\(loser) threw a wrong knockout." : "\(match.duel[w].name) found the word."
    }
}
