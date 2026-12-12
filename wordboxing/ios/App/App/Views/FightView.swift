import SwiftUI

/// Everything the fight screen shows, from one corner's eyes. Built from a local Duel or an online game alike.
struct FightSnapshot: Equatable {
    var me: Corner
    var redName: String
    var blueName: String
    var redWins: Int
    var blueWins: Int
    var round: Int
    /// Their word as I see it.
    var theirs: [Character?]
    /// Which of those I got free (shared letters) rather than by jabbing.
    var free: [Bool]
    var myWord: String
    /// Which letters of my word they've uncovered.
    var myDamage: [Bool]
    var guessed: [Character]
    var myTurn: Bool
    /// A line under the corners: whose turn, what just happened.
    var banner: String
    var thinking = false

    var theirName: String { me == .red ? blueName : redName }
    var lettersIn: Set<Character> { Set(theirs.compactMap { $0 }) }

    static func local(_ d: Duel, viewer c: Corner) -> FightSnapshot {
        FightSnapshot(me: c, redName: d.red.name, blueName: d.blue.name, redWins: d.red.wins, blueWins: d.blue.wins,
                      round: d.round, theirs: d.view(of: c), free: d.free(for: c), myWord: d[c].word,
                      myDamage: d[c.other].revealed, guessed: d[c].guessed, myTurn: d.phase == .fight && d.turn == c, banner: "")
    }
}

struct FightView: View {
    var snap: FightSnapshot
    /// The positions the last jab uncovered in their word, to flip them with a punch.
    var landed: [Int] = []
    var landedID: UUID?
    var onGuess: (Character) -> Void
    var onSolve: (String) -> Void
    var footer: AnyView? = nil

    @State private var solving = false
    @State private var entry: [Character?] = Array(repeating: nil, count: 5)
    @State private var punch = 0
    @State private var hold: CGFloat = 0
    @State private var holding = false
    @State private var shake = 0

    static let holdTime = 0.8

    var body: some View {
        VStack(spacing: 0) {
            CornerBar(red: snap.redName, blue: snap.blueName, redWins: snap.redWins, blueWins: snap.blueWins, round: snap.round,
                      turn: snap.myTurn ? snap.me : snap.me.other)
                .padding(.horizontal, 20).padding(.top, 6)

            Text(snap.banner)
                .font(Theme.text(16, .heavy)).foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity).padding(.vertical, 10)
                .background(LinearGradient(colors: [Theme.corner(snap.myTurn ? snap.me : snap.me.other).opacity(0.35),
                                                    Theme.corner(snap.myTurn ? snap.me : snap.me.other).opacity(0.12)],
                                           startPoint: .leading, endPoint: .trailing), in: RoundedRectangle(cornerRadius: 14))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.corner(snap.myTurn ? snap.me : snap.me.other).opacity(0.5)))
                .padding(.horizontal, 20).padding(.top, 12)
                .accessibilityIdentifier("fight-banner")

            Text(solving ? "THROW THE KNOCKOUT: FILL THE BLANKS" : "\(snap.theirName.uppercased())'S WORD")
                .font(Theme.label()).tracking(1.6).foregroundStyle(solving ? Theme.gold : Theme.muted).padding(.top, 16).padding(.bottom, 8)

            theirWord
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("their-word")

            Text("YOUR WORD").font(Theme.label()).tracking(1.6).foregroundStyle(Theme.muted).padding(.top, 18).padding(.bottom, 8)
            TileRow(letters: Array(snap.myWord).map { Optional($0) },
                    looks: (0..<5).map { snap.myDamage.indices.contains($0) && snap.myDamage[$0] ? .damaged : .mine }, size: 44, id: "mine")
            Text(damageNote).font(Theme.text(12.5)).foregroundStyle(Theme.muted).padding(.top, 8)
                .accessibilityIdentifier("damage-note")

            Spacer(minLength: 8)

            if let footer { footer.padding(.horizontal, 20).padding(.bottom, 10) }
            else if solving { solveButtons.padding(.horizontal, 20).padding(.bottom, 12) }
            else { knockoutButton.padding(.horizontal, 20).padding(.bottom, 12) }

            LetterKeyboard(state: keyState, onKey: tapped, onDelete: solving ? { deleteEntry() } : nil)
                .padding(.horizontal, 6).padding(.bottom, 10)
                .opacity(snap.myTurn || solving ? 1 : 0.55)
                .allowsHitTesting(snap.myTurn && footer == nil)
        }
        .onChange(of: landedID) { _, _ in if !landed.isEmpty { punch += 1 } }
        .onChange(of: snap.myTurn) { _, mine in if !mine { solving = false } }
    }

    private var theirWord: some View {
        HStack(spacing: 8) {
            ForEach(0..<5, id: \.self) { i in
                let known = snap.theirs[i]
                let typed = entry[i]
                Tile(letter: known ?? (solving ? typed : nil),
                     look: known != nil ? (snap.free[i] ? .free : .hit) : (solving ? (i == nextBlank ? .entry : .plain) : .blank),
                     size: 60, ring: landed.contains(i) && punch > 0)
                    .scaleEffect(landed.contains(i) && punch > 0 ? 1.0 : 1)
                    .rotation3DEffect(.degrees(landed.contains(i) ? Double(punch % 2 == 0 ? 0 : 360) : 0), axis: (x: 1, y: 0, z: 0))
                    .animation(.spring(response: 0.45, dampingFraction: 0.6), value: punch)
                    .accessibilityIdentifier("their-\(i)")
                    .accessibilityLabel(known.map { String($0) } ?? (solving ? typed.map { String($0) } ?? "blank" : "hidden"))
            }
        }
        .modifier(Shake(amount: CGFloat(shake)))
        .animation(.default, value: shake)
    }

    private var damageNote: String {
        let n = snap.myDamage.filter { $0 }.count
        return n == 0 ? "\(snap.theirName) can't see any of your letters yet" : "\(snap.theirName) can see \(n) of your 5 letters"
    }

    private var nextBlank: Int? { (0..<5).first { snap.theirs[$0] == nil && entry[$0] == nil } }

    private func keyState(_ c: Character) -> LetterKeyboard.KeyState {
        if solving { return .normal }
        if snap.lettersIn.contains(c) { return .got }
        if snap.guessed.contains(c) { return .missed }
        if Set(snap.myWord).contains(c) { return .missed }   // a letter of your own word would already show
        return .normal
    }

    private func tapped(_ c: Character) {
        if solving {
            guard let i = nextBlank else { Haptics.shared.nope(); return }
            Haptics.shared.key()
            entry[i] = c
        } else {
            onGuess(c)
        }
    }

    private func deleteEntry() {
        if let i = (0..<5).last(where: { entry[$0] != nil }) { entry[i] = nil }
    }

    /// Hold to throw: the bar fills over 0.8 s, then the blanks open for typing.
    private var knockoutButton: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 20).fill(Theme.red.opacity(0.22))
                RoundedRectangle(cornerRadius: 20).fill(Theme.red).frame(width: g.size.width * hold)
                RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.red.opacity(0.7))
                HStack(spacing: 8) {
                    Text("🥊").font(.system(size: 22))
                    Text("HOLD TO THROW THE KNOCKOUT").font(Theme.text(15, .black))
                }
                .foregroundStyle(Theme.ink).frame(maxWidth: .infinity)
            }
        }
        .frame(height: 60)
        .opacity(snap.myTurn ? 1 : 0.4)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: Self.holdTime, maximumDistance: 40) {
            guard snap.myTurn else { return }
            Haptics.shared.holdSnap()
            hold = 0; holding = false
            entry = Array(repeating: nil, count: 5)
            withAnimation(.spring(response: 0.3)) { solving = true }
        } onPressingChanged: { pressing in
            guard snap.myTurn else { return }
            holding = pressing
            if pressing {
                Haptics.shared.holdStart(duration: Self.holdTime)
                withAnimation(.linear(duration: Self.holdTime)) { hold = 1 }
            } else {
                Haptics.shared.holdCancel()
                withAnimation(.easeOut(duration: 0.2)) { hold = 0 }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Hold to throw the knockout")
        .accessibilityIdentifier("knockout")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if snap.myTurn { entry = Array(repeating: nil, count: 5); solving = true } }
    }

    private var solveButtons: some View {
        let word = (0..<5).map { snap.theirs[$0] ?? entry[$0] }
        let full = !word.contains(nil)
        return HStack(spacing: 12) {
            BigButton(title: "Cancel", style: .plain, id: "solve-cancel") { solving = false; Haptics.shared.tick() }
                .frame(width: 110)
            BigButton(title: "Throw it", style: .red, id: "solve-throw", enabled: full) {
                let w = String(word.compactMap { $0 })
                guard Words.isWord(w) else { shake += 1; Haptics.shared.nope(); return }
                solving = false
                onSolve(w)
            }
        }
    }
}

/// Pass & Play: "Pass to Blue. Eyes away." The next player holds to reveal, so a word never flashes at the wrong person.
struct HandoffView: View {
    var to: Corner
    var name: String
    var detail: String
    var onReveal: () -> Void
    @State private var hold: CGFloat = 0

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            Circle().fill(Theme.corner(to)).frame(width: 64, height: 64)
                .overlay(Text("🥊").font(.system(size: 30)))
            Text("Pass to \(name)").font(Theme.title(36)).foregroundStyle(Theme.ink)
                .accessibilityIdentifier("handoff-title")
            Text("Eyes away, \(to.other == .red ? "Red" : "Blue").").font(Theme.text(17, .semibold)).foregroundStyle(Theme.muted)
            Text(detail).font(Theme.text(14)).foregroundStyle(Theme.muted).multilineTextAlignment(.center).padding(.horizontal, 40)
            Spacer()
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 20).fill(Theme.corner(to).opacity(0.22))
                    RoundedRectangle(cornerRadius: 20).fill(Theme.corner(to)).frame(width: g.size.width * hold)
                    Text("\(name): hold to reveal").font(Theme.text(16, .black)).foregroundStyle(Theme.ink).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 60)
            .contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 0.6, maximumDistance: 40) {
                Haptics.shared.holdSnap(); hold = 0; onReveal()
            } onPressingChanged: { p in
                if p { Haptics.shared.holdStart(duration: 0.6); withAnimation(.linear(duration: 0.6)) { hold = 1 } }
                else { Haptics.shared.holdCancel(); withAnimation(.easeOut(duration: 0.2)) { hold = 0 } }
            }
            .accessibilityElement()
            .accessibilityLabel("Hold to reveal")
            .accessibilityIdentifier("handoff-reveal")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onReveal() }
            .padding(.horizontal, 20).padding(.bottom, 30)
        }
    }
}
