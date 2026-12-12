import SwiftUI
import UIKit

/// Quotle's look: a reading room at night. Dark leather and ink, the quote on warm paper, gold serif type,
/// sage for "matches", oxblood for "doesn't".
enum Theme {
    static let paper = Color(red: 0.937, green: 0.902, blue: 0.824)       // #EFE6D2
    static let paperDeep = Color(red: 0.894, green: 0.839, blue: 0.725)
    static let inkOnPaper = Color(red: 0.165, green: 0.114, blue: 0.078)  // #2A1D14
    static let text = Color(red: 0.937, green: 0.902, blue: 0.824)
    static let muted = Color(red: 0.66, green: 0.61, blue: 0.54)          // #A89C8A
    static let gold = Color(red: 0.831, green: 0.686, blue: 0.216)        // #D4AF37
    static let goldDeep = Color(red: 0.69, green: 0.55, blue: 0.16)
    static let wine = Color(red: 0.639, green: 0.227, blue: 0.227)        // #A33A3A
    static let sage = Color(red: 0.498, green: 0.612, blue: 0.478)        // #7F9C7A
    static let good = Color(red: 0.81, green: 0.89, blue: 0.79)
    static let bad = Color(red: 0.89, green: 0.70, blue: 0.70)
    static let line = Color(red: 0.231, green: 0.196, blue: 0.176)
    static let card = Color(red: 0.165, green: 0.137, blue: 0.125)        // #2A2320
    static let sheet = Color(red: 0.106, green: 0.090, blue: 0.078)

    static func serif(_ size: CGFloat, _ weight: Font.Weight = .bold) -> Font { .system(size: size, weight: weight, design: .serif) }
    static func body(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }

    /// One color per era, so a run of guesses shows how close you got in time.
    static func era(_ period: String) -> Color {
        switch period {
        case "Ancient": return Color(red: 0.76, green: 0.55, blue: 0.33)
        case "1200s", "1300s", "1400s", "1500s": return Color(red: 0.64, green: 0.52, blue: 0.70)
        case "1600s": return Color(red: 0.47, green: 0.60, blue: 0.76)
        case "1700s": return Color(red: 0.42, green: 0.66, blue: 0.64)
        case "1800s": return Color(red: 0.58, green: 0.68, blue: 0.42)
        case "1900s": return Color(red: 0.84, green: 0.66, blue: 0.32)
        default: return Color(red: 0.82, green: 0.47, blue: 0.40)
        }
    }

    /// Eras in time order, for the list of people and its index rail.
    static let eras = ["Ancient", "1200s", "1300s", "1400s", "1500s", "1600s", "1700s", "1800s", "1900s", "2000s"]
    static func eraLabel(_ period: String) -> String { period == "Ancient" ? "Ancient times" : "The \(period)" }
    static func shortEra(_ period: String) -> String { period == "Ancient" ? "ANC" : String(period.prefix(4)) }
}

/// The room: dark leather with a warm lamp glow from above and a fine grain, drawn once.
struct RoomBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.13, green: 0.10, blue: 0.09), Color(red: 0.08, green: 0.067, blue: 0.06),
                                    Color(red: 0.055, green: 0.047, blue: 0.043)], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(red: 0.85, green: 0.62, blue: 0.32).opacity(0.16), .clear],
                           center: .init(x: 0.5, y: -0.08), startRadius: 0, endRadius: 480)
            RadialGradient(colors: [Theme.wine.opacity(0.10), .clear], center: .init(x: 1.1, y: 1.05), startRadius: 0, endRadius: 460)
            Image(uiImage: Grain.image).resizable(resizingMode: .tile).opacity(0.45).blendMode(.overlay)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

enum Grain {
    /// 192×192 of soft random grain, tiled across the screen.
    static let image: UIImage = {
        let size = 192
        var rng = SplitMix(seed: 11)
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

/// A leather card on the desk.
struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.line))
    }
}

/// The big gold button.
struct GoldButton: ViewModifier {
    func body(content: Content) -> some View {
        content
            .font(.system(size: 18, weight: .semibold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(Color(red: 0.11, green: 0.086, blue: 0.06))
            .background(LinearGradient(colors: [Theme.gold, Theme.goldDeep], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
    func goldButton() -> some View { modifier(GoldButton()) }
}

/// A round seal with the person's initial, pressed in on a win.
struct Monogram: View {
    let name: String
    var size: CGFloat = 30
    var body: some View {
        Text(Monogram.initial(name))
            .font(Theme.serif(size * 0.45, .semibold))
            .foregroundStyle(Theme.gold)
            .frame(width: size, height: size)
            .background(Color(red: 0.18, green: 0.15, blue: 0.13), in: Circle())
            .overlay(Circle().strokeBorder(Color(red: 0.29, green: 0.25, blue: 0.22)))
    }

    /// The initial of the family name where there is one ("Albert Einstein" → E), else the first letter.
    static func initial(_ name: String) -> String {
        // "Augustine of Hippo", "Catherine of Siena": the name before "of" is the one people know.
        let base = name.components(separatedBy: " of ").first ?? name
        let parts = base.split(separator: " ").filter { p in !["Jr.", "Sr.", "II", "III", "of", "the", "de", "von", "van"].contains(String(p)) }
        let pick = parts.count > 1 ? parts.last! : (parts.first ?? Substring(name))
        return pick.first.map { String($0).uppercased() } ?? "?"
    }
}
