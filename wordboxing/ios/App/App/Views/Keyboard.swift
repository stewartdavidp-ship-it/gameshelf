import SwiftUI

/// The letter keyboard. Picking a word, each key shows its points; fighting, each key shows what that letter did.
struct LetterKeyboard: View {
    enum KeyState: Equatable { case normal, got, missed, off }
    static let rows = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var showPoints = false
    var state: (Character) -> KeyState = { _ in .normal }
    var onKey: (Character) -> Void
    var onDelete: (() -> Void)?
    var selected: Character?
    @Environment(\.gameLayout) private var layout

    var body: some View {
        GeometryReader { g in
            let w = layout.wide ? layout.key : min(36, (g.size.width - 9 * 5 - 8) / 10)
            VStack(spacing: layout.rowGap) {
                ForEach(Array(Self.rows.enumerated()), id: \.offset) { i, row in
                    HStack(spacing: layout.keyGap) {
                        ForEach(Array(row), id: \.self) { ch in key(ch, w) }
                        if i == 2, let onDelete {
                            Button {
                                Haptics.shared.key(); onDelete()
                            } label: {
                                Image(systemName: "delete.left").font(.system(size: layout.wide ? 24 : 18, weight: .semibold))
                                    .frame(width: w * 1.5 + layout.keyGap, height: layout.keyHeight)
                                    .background(Theme.key.opacity(0.7), in: RoundedRectangle(cornerRadius: 9))
                                    .foregroundStyle(Theme.ink)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("key-delete")
                            .accessibilityLabel("Delete")
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .frame(height: layout.keyboardHeight)
    }

    private func key(_ ch: Character, _ w: CGFloat) -> some View {
        let s = state(ch)
        let sel = selected == ch
        return Button { onKey(ch) } label: {
            ZStack(alignment: .topTrailing) {
                Text(String(ch)).font(.system(size: layout.wide ? 26 : 19, weight: .bold, design: .rounded))
                    .frame(width: w, height: layout.keyHeight)
                if showPoints, let p = Words.points[ch] {
                    Text("\(p)").font(.system(size: layout.wide ? 12 : 8.5, weight: .bold)).opacity(0.6).padding(.top, layout.wide ? 5 : 3).padding(.trailing, layout.wide ? 7 : 4)
                }
            }
            .foregroundStyle(sel ? Theme.goldInk : fg(s))
            .background(sel ? Theme.gold : bg(s), in: RoundedRectangle(cornerRadius: 9))
            .shadow(color: s == .normal ? Color(hex: 0x15171B) : .clear, radius: 0, y: 2)
            .scaleEffect(sel ? 1.12 : 1).offset(y: sel ? -6 : 0)
        }
        .buttonStyle(.plain)
        .disabled(s == .off || s == .missed)
        .accessibilityIdentifier("key-\(ch)")
        .accessibilityLabel(String(ch))
        .accessibilityValue(s == .normal ? "" : "\(s)")
    }

    private func bg(_ s: KeyState) -> Color {
        switch s { case .normal: return Theme.key; case .got: return Theme.keyGot; case .missed, .off: return Theme.keyUsed }
    }
    private func fg(_ s: KeyState) -> Color {
        switch s { case .normal: return Theme.ink; case .got: return Color(hex: 0xFFE9A8); case .missed, .off: return Color(hex: 0x4D525C) }
    }
}
