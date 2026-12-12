import SwiftUI

/// Game Shelf's own look: the website's deep ink and violet (app/index.html's --bg-primary and --accent-purple), a
/// wooden plank for the shelf. Deliberately unlike the games' looks, so it reads as its own app.
enum Theme {
    static let ink = Color(red: 0.039, green: 0.039, blue: 0.059)        // #0a0a0f
    static let card = Color(red: 0.071, green: 0.071, blue: 0.102)       // #12121a
    static let line = Color(red: 0.137, green: 0.137, blue: 0.184)       // #23232f
    static let raised = Color(red: 0.118, green: 0.118, blue: 0.165)     // #1e1e2a
    static let violet = Color(red: 0.400, green: 0.494, blue: 0.918)     // #667eea
    static let lavender = Color(red: 0.545, green: 0.608, blue: 1.0)     // #8b9bff
    static let gold = Color(red: 1.0, green: 0.843, blue: 0.0)
    static let good = Color(red: 0.282, green: 0.733, blue: 0.471)       // #48bb78
    static let bad = Color(red: 0.961, green: 0.396, blue: 0.396)        // #f56565
    static let muted = Color(red: 0.604, green: 0.604, blue: 0.690)      // #9a9ab0
    static let plankTop = Color(red: 0.42, green: 0.29, blue: 0.18)
    static let plankBottom = Color(red: 0.24, green: 0.16, blue: 0.10)
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

/// A game's square icon: its emoji on its color.
struct GameIcon: View {
    let game: ShelfGame
    var size: CGFloat = 40

    var body: some View {
        Text(game.icon)
            .font(.system(size: size * 0.52))
            .frame(width: size, height: size)
            .background(game.color, in: RoundedRectangle(cornerRadius: size * 0.27, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A big number with a label under it.
struct StatTile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 22, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).font(.caption2).foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(Theme.line, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }
}

/// A short message at the bottom of the screen, for what a tap did.
struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16).padding(.vertical, 11)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().stroke(Theme.line, lineWidth: 1))
            .padding(.horizontal, 24)
            .accessibilityIdentifier("toast")
    }
}
