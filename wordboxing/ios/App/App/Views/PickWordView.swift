import SwiftUI

/// Pick your secret word on a keyboard that shows each letter's points. The total updates as you type; the lower total
/// swings first. 🎲 deals a random everyday word. Not a word: the tiles shake with a dull buzz. A blocked word (slurs and
/// crude words, which the other boxer would see) is refused the same way and says it isn't allowed.
struct PickWordView: View {
    var corner: Corner
    var name: String
    var round: Int
    var note: String?
    var onDone: (String) async -> Bool

    @State private var letters: [Character] = []
    @State private var shake = 0
    @State private var problem: String?
    @State private var sending = false

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text(round > 1 ? "ROUND \(round)" : "\(name.uppercased())'S CORNER").font(Theme.label(12)).tracking(2)
                    .foregroundStyle(Theme.corner(corner))
                Text("Pick your word").font(Theme.title(32)).foregroundStyle(Theme.ink)
                Text(note ?? "Five letters. Your opponent has to find it.").font(Theme.text(14)).foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 18)

            TileRow(letters: (0..<5).map { $0 < letters.count ? letters[$0] : nil },
                    looks: (0..<5).map { $0 < letters.count ? .plain : ($0 == letters.count ? .entry : .blank) },
                    size: 58, points: true, shake: shake, id: "pick")
                .padding(.top, 26)

            HStack(spacing: 14) {
                stat("\(Rules.score(String(letters)))", "POINTS", id: "pick-points")
                stat(problem ?? (letters.count == 5 ? Self.status(String(letters)) : "\(5 - letters.count) to go"),
                     "LOWER TOTAL SWINGS FIRST", id: "pick-status", small: true)
            }
            .padding(.horizontal, 20).padding(.top, 22)

            Spacer(minLength: 12)

            HStack(spacing: 12) {
                Button {
                    var g = SystemRandomNumberGenerator()
                    letters = Array(Words.everyday.randomElement(using: &g) ?? "BOXER")
                    problem = nil
                    Haptics.shared.tick()
                } label: {
                    Text("🎲").font(.system(size: 26)).frame(width: 56, height: 56)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("pick-random")
                .accessibilityLabel("Random word")
                BigButton(title: sending ? "Sending…" : "Lock it in", id: "pick-submit", enabled: letters.count == 5 && !sending) { Task { await submit() } }
            }
            .padding(.horizontal, 20).padding(.bottom, 14)

            LetterKeyboard(showPoints: true, onKey: { ch in
                guard letters.count < 5 else { Haptics.shared.nope(); return }
                Haptics.shared.key(); letters.append(ch); problem = nil
            }, onDelete: { if !letters.isEmpty { letters.removeLast(); problem = nil } })
            .padding(.horizontal, 6).padding(.bottom, 10)
        }
    }

    private func stat(_ v: String, _ l: String, id: String, small: Bool = false) -> some View {
        VStack(spacing: 2) {
            Text(v).font(Theme.text(small ? 17 : 26, .black)).foregroundStyle(Theme.gold).lineLimit(1).minimumScaleFactor(0.7)
                .accessibilityIdentifier(id)
            Text(l).font(Theme.label(10)).tracking(1).foregroundStyle(Theme.muted).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 58)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 14))
    }

    private static func status(_ w: String) -> String {
        Words.canPick(w) ? "✓ a word" : (Words.blocked.contains(w) ? "not allowed" : "not a word")
    }

    private func submit() async {
        let w = String(letters)
        guard Words.canPick(w) else {
            shake += 1; problem = Self.status(w); Haptics.shared.nope(); return
        }
        sending = true
        let ok = await onDone(w)
        sending = false
        if !ok { shake += 1; Haptics.shared.nope() }
    }
}

/// Advanced mode: plan all three words up front. No letter may appear in two of them; a repeated letter lights up in
/// both words as you type it. The message under the rows is the website's own (validatePlan).
struct PlanWordsView: View {
    var corner: Corner
    var name: String
    var onDone: ([String]) async -> Bool

    @State private var words = ["", "", ""]
    @State private var row = 0
    @State private var shake = 0
    @State private var sending = false

    var body: some View {
        let check = Rules.checkPlan(words)
        let repeated = Set(check.repeated)
        VStack(spacing: 0) {
            VStack(spacing: 6) {
                Text("\(name.uppercased())'S CORNER · ADVANCED").font(Theme.label(12)).tracking(2).foregroundStyle(Theme.corner(corner))
                Text("Plan three words").font(Theme.title(30)).foregroundStyle(Theme.ink)
                Text("One per round. No letter can be in two words.").font(Theme.text(14)).foregroundStyle(Theme.muted)
            }
            .padding(.top, 14)

            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { r in
                    let w = Array(words[r])
                    Button { row = r; Haptics.shared.tick() } label: {
                        HStack(spacing: 10) {
                            Text("R\(r + 1)").font(Theme.label(12)).foregroundStyle(row == r ? Theme.gold : Theme.muted).frame(width: 26)
                            TileRow(letters: (0..<5).map { $0 < w.count ? w[$0] : nil },
                                    looks: (0..<5).map { i -> Tile.Look in
                                        if i < w.count { return repeated.contains(w[i]) || check.badWords.contains(r) ? .wrong : .plain }
                                        return row == r && i == w.count ? .entry : .blank
                                    }, size: 44, shake: row == r ? shake : 0, id: "plan\(r)")
                        }
                        .padding(8)
                        .background(row == r ? Color.white.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("plan-row-\(r)")
                }
            }
            .padding(.top, 18)

            Text(words.allSatisfy(\.isEmpty) ? "Enter all 3 words" : check.message)
                .font(Theme.text(14, .semibold)).foregroundStyle(check.ok ? Theme.ok : (check.badWords.isEmpty && repeated.isEmpty ? Theme.muted : Theme.red))
                .multilineTextAlignment(.center).padding(.horizontal, 20).padding(.top, 12)
                .accessibilityIdentifier("plan-message")

            usedStrip.padding(.top, 10)

            Spacer(minLength: 8)

            BigButton(title: sending ? "Sending…" : "Lock in all three", id: "plan-submit", enabled: check.ok && !sending) {
                Task {
                    sending = true
                    let ok = await onDone(words)
                    sending = false
                    if !ok { shake += 1; Haptics.shared.nope() }
                }
            }
            .padding(.horizontal, 20).padding(.bottom, 14)

            LetterKeyboard(showPoints: true, onKey: { ch in
                guard words[row].count < 5 else { Haptics.shared.nope(); return }
                Haptics.shared.key()
                words[row].append(ch)
                if words[row].count == 5, let next = (0..<3).first(where: { words[$0].count < 5 }) { row = next }
            }, onDelete: {
                if words[row].isEmpty, row > 0 { row -= 1 }
                if !words[row].isEmpty { words[row].removeLast() }
            })
            .padding(.horizontal, 6).padding(.bottom, 10)
        }
    }

    /// Letters used so far, across all three words.
    private var usedStrip: some View {
        let used = Set(words.joined())
        return HStack(spacing: 2) {
            ForEach(Rules.alphabet, id: \.self) { c in
                Text(String(c)).font(.system(size: 11, weight: .heavy, design: .rounded))
                    .frame(width: 12)
                    .foregroundStyle(used.contains(c) ? Theme.gold : Theme.muted.opacity(0.35))
            }
        }
        .accessibilityHidden(true)
    }
}
