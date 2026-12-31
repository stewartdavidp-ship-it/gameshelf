import SwiftUI
import UIKit

/// Rungs' look: a warm wooden ladder at night. Walnut word tiles, cream letters, gold for the lit key words and your move.
enum Theme {
    static let cream = Color(red: 0.953, green: 0.902, blue: 0.800)       // #F3E6CC
    static let muted = Color(red: 0.61, green: 0.58, blue: 0.52)
    static let gold = Color(red: 0.941, green: 0.722, blue: 0.353)        // #F0B85A
    static let goldDeep = Color(red: 0.83, green: 0.60, blue: 0.24)
    static let keyGlow = Color(red: 1.0, green: 0.85, blue: 0.54)          // lit key words
    static let wood = Color(red: 0.48, green: 0.33, blue: 0.19)
    static let woodDeep = Color(red: 0.37, green: 0.25, blue: 0.15)
    static let woodEdge = Color(red: 0.23, green: 0.15, blue: 0.09)
    static let rail = Color(red: 0.54, green: 0.38, blue: 0.22)
    static let tile = Color(red: 0.17, green: 0.165, blue: 0.165)
    static let tileDeep = Color(red: 0.13, green: 0.125, blue: 0.125)
    static let good = Color(red: 0.25, green: 0.48, blue: 0.37)
    static let goodDeep = Color(red: 0.18, green: 0.36, blue: 0.27)
    static let goodText = Color(red: 0.50, green: 0.82, blue: 0.64)
    static let bad = Color(red: 0.48, green: 0.23, blue: 0.18)
    static let badDeep = Color(red: 0.36, green: 0.17, blue: 0.13)
    static let badText = Color(red: 0.94, green: 0.60, blue: 0.53)
    static let card = Color.white.opacity(0.055)
    static let ink = Color(red: 0.17, green: 0.11, blue: 0.02)             // text on gold

    static func word(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .default) }
    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .serif) }
}

/// The night behind the ladder: deep blue fading to black, a warm glow at the top.
struct NightBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.082, green: 0.094, blue: 0.13), Color(red: 0.063, green: 0.071, blue: 0.10),
                                    Color(red: 0.047, green: 0.051, blue: 0.075)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.gold.opacity(0.11), .clear], center: .init(x: 0.5, y: -0.08), startRadius: 0, endRadius: 460)
            Stars().opacity(0.55)
        }
        .ignoresSafeArea()
    }
}

/// A few faint fixed stars, drawn once.
struct Stars: View {
    var body: some View {
        Canvas { g, size in
            var rng = SplitMix(seed: 11)
            for _ in 0..<70 {
                let x = CGFloat(rng.next() % 1000) / 1000 * size.width
                let y = CGFloat(rng.next() % 1000) / 1000 * size.height * 0.75
                let r = 0.4 + CGFloat(rng.next() % 100) / 100 * 0.9
                let a = 0.15 + Double(rng.next() % 100) / 100 * 0.45
                g.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
            }
        }
        .allowsHitTesting(false)
    }
}

struct SplitMix: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// A rounded card.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.07)))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

/// The gold button style used for the main action on each screen.
struct GoldButton: View {
    let title: String
    var symbol: String?
    var enabled = true
    var height: CGFloat = 52
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                if let symbol { Image(systemName: symbol) }
            }
            .font(.system(size: 18, weight: .heavy))
            .frame(maxWidth: .infinity, minHeight: height)
            .foregroundStyle(Theme.ink)
            .background(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .opacity(enabled ? 1 : 0.4)
        }
        .disabled(!enabled)
    }
}

/// Plays a view's shake when `animatableData` changes (a cracked rung).
struct Shake: GeometryEffect {
    var amount: CGFloat = 7
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * 4), y: 0))
    }
}

/// A phrase drawn from runs, with the ladder's step lit gold.
struct PhraseText: View {
    let words: [[Puzzle.Run]]
    let size: CGFloat
    var plain: Color = Theme.cream

    var body: some View {
        words.enumerated().reduce(Text("")) { acc, w in
            let word = w.element.reduce(Text("")) { t, run in
                t + Text(run.text).foregroundColor(run.lit ? Theme.keyGlow : plain)
            }
            return w.offset == 0 ? acc + word : acc + Text("  ") + word
        }
        .font(Theme.word(size))
        .tracking(0.4)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}
