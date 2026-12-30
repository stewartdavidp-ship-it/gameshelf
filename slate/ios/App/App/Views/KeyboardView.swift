import SwiftUI

/// One keyboard for both moves: tap a letter to put it in the gold square (free), or hold it to show it in every word (+1).
struct KeyboardView: View {
    @ObservedObject var model: GameModel
    /// A key's width (GameLayout: up to 52 on a phone, 72 on a tablet) and the space between keys.
    let key: CGFloat
    var gap: CGFloat = 6

    private let rows: [[Character]] = [Array("BCDFGHJ"), Array("KLMNPQR"), Array("STVWXYZ")]

    var body: some View {
        VStack(spacing: gap + 1) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: gap) {
                    ForEach(row, id: \.self) { l in
                        KeyView(letter: l, size: CGSize(width: key, height: key * 0.98), used: !model.game.canPlace(l),
                                tap: { model.tapKey(l) }, hold: { model.holdKey(l) })
                    }
                }
            }
        }
        .disabled(model.game.over)
    }
}

private struct KeyView: View {
    let letter: Character
    let size: CGSize
    let used: Bool
    let tap: () -> Void
    let hold: () -> Void

    @State private var pressing = false
    @State private var progress: CGFloat = 0
    @State private var ticks: Task<Void, Never>?
    private let holdTime = 0.55

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size.width * 0.19, style: .continuous)
                .fill(LinearGradient(colors: pressing ? [Theme.gold, Theme.goldDeep] : [Color(red: 0.23, green: 0.27, blue: 0.30), Color(red: 0.19, green: 0.22, blue: 0.25)],
                                     startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.5), radius: 0, x: 0, y: pressing ? 0 : 2)
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .trim(from: 0, to: progress)
                .stroke(Theme.gold, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .padding(-3)
                .opacity(pressing ? 1 : 0)
            Text(String(letter))
                .font(.system(size: size.width * 0.42, weight: .heavy, design: .rounded))
                .foregroundStyle(pressing ? Color(red: 0.16, green: 0.14, blue: 0.06) : Color(white: 0.94))
        }
        .frame(width: size.width, height: size.height)
        .opacity(used ? 0.32 : 1)
        .offset(y: pressing ? 1 : 0)
        .overlay(alignment: .top) {
            if pressing {
                Text("Show \(String(letter)) everywhere · +1")
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(red: 0.14, green: 0.12, blue: 0.05))
                    .fixedSize()
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Theme.gold, in: Capsule())
                    .shadow(color: .black.opacity(0.5), radius: 10, y: 6)
                    .offset(y: -size.height - 10)
                    .transition(.opacity.combined(with: .scale(scale: 0.8, anchor: .bottom)))
                    .allowsHitTesting(false)
            }
        }
        .zIndex(pressing ? 1 : 0)
        .contentShape(Rectangle())
        .onTapGesture { tap() }
        .onLongPressGesture(minimumDuration: holdTime, maximumDistance: 24) {
            finishHold(); hold()
        } onPressingChanged: { down in
            if down && !used { startHold() } else if !down { finishHold() }
        }
        .accessibilityLabel(String(letter))
        .accessibilityHint(used ? "Already showing" : "Double-tap to put in the picked square. Hold to show it in every word, Word Cost plus 1.")
        .accessibilityAction(named: "Show everywhere, plus 1") { hold() }
        .accessibilityIdentifier("key-\(letter)")
    }

    private func startHold() {
        // Only show the ring once it's clearly a hold, not a tap.
        ticks?.cancel()
        ticks = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.12)) { pressing = true }
            withAnimation(.linear(duration: holdTime - 0.12)) { progress = 1 }
            for step in 1...2 {
                try? await Task.sleep(for: .seconds((holdTime - 0.12) / 3))
                guard !Task.isCancelled else { return }
                Haptics.shared.charge(step)
            }
        }
    }

    private func finishHold() {
        ticks?.cancel()
        withAnimation(.easeOut(duration: 0.15)) { pressing = false }
        progress = 0
    }
}
