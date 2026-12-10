import SwiftUI
import UIKit

/// Slate's look: a dark slate board, chalk-white letters, sage vowels, gold for "your move".
enum Theme {
    static let chalk = Color(red: 0.957, green: 0.925, blue: 0.863)       // #F4ECDC
    static let muted = Color(red: 0.56, green: 0.60, blue: 0.65)
    static let gold = Color(red: 0.949, green: 0.831, blue: 0.541)        // #F2D48A
    static let goldDeep = Color(red: 0.84, green: 0.70, blue: 0.37)
    static let sage = Color(red: 0.37, green: 0.54, blue: 0.38)
    static let sageDeep = Color(red: 0.29, green: 0.44, blue: 0.31)
    static let tile = Color(red: 0.23, green: 0.26, blue: 0.30)
    static let tileDeep = Color(red: 0.18, green: 0.22, blue: 0.25)
    static let free = Color(red: 0.30, green: 0.35, blue: 0.41)            // letters the game filled for you
    static let good = Color(red: 0.62, green: 0.83, blue: 0.64)
    static let bad = Color(red: 0.84, green: 0.38, blue: 0.36)
    static let warn = Color(red: 0.66, green: 0.48, blue: 0.29)
    static let card = Color.white.opacity(0.06)

    static func letter(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

/// The slate itself: a deep blue-gray gradient with a fine grain, drawn once.
struct SlateBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.12, green: 0.15, blue: 0.18), Color(red: 0.086, green: 0.106, blue: 0.125),
                                    Color(red: 0.07, green: 0.086, blue: 0.10)], startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(red: 0.47, green: 0.59, blue: 0.67).opacity(0.12), .clear],
                           center: .init(x: 0.2, y: -0.05), startRadius: 0, endRadius: 520)
            RadialGradient(colors: [Theme.sage.opacity(0.10), .clear], center: .init(x: 1.1, y: 1.1), startRadius: 0, endRadius: 520)
            Image(uiImage: Grain.image).resizable(resizingMode: .tile).opacity(0.5).blendMode(.overlay)
        }
        .ignoresSafeArea()
    }
}

enum Grain {
    /// 192×192 of soft random grain, tiled across the screen.
    static let image: UIImage = {
        let size = 192
        var rng = SplitMix(seed: 7)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
        return renderer.image { ctx in
            for _ in 0..<2600 {
                let x = CGFloat(rng.next() % UInt64(size)), y = CGFloat(rng.next() % UInt64(size))
                let a = CGFloat(rng.next() % 1000) / 1000 * 0.22
                UIColor(white: rng.next() % 2 == 0 ? 1 : 0, alpha: a).setFill()
                ctx.fill(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
    }()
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

/// A rounded card on the slate.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.08)))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

/// Plays a view's shake when `trigger` changes (a wrong word).
struct Shake: GeometryEffect {
    var amount: CGFloat = 7
    var animatableData: CGFloat
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: amount * sin(animatableData * .pi * 4), y: 0))
    }
}
