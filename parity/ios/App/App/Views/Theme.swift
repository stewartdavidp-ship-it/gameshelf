import SwiftUI
import UIKit

/// Parity's look: the website's deep navy, slab-serif numerals, and one color per pair that adds up to 10.
enum Theme {
    static let bg = Color(hex: 0x0A1720)
    static let bgDeep = Color(hex: 0x061018)
    static let panel = Color(hex: 0x102330)
    static let line = Color(hex: 0x22394A)
    static let ink = Color(hex: 0xE3EDF2)
    static let muted = Color(hex: 0x8FA8B6)
    static let ok = Color(hex: 0x5BC49A)
    static let okDeep = Color(hex: 0x2F7F62)
    static let accent = Color(hex: 0xE8805F)
    static let tileTop = Color(hex: 0x1C3341)
    static let tileBottom = Color(hex: 0x13242F)
    static let tileEdge = Color(hex: 0x2B4657)
    static let tileBase = Color(hex: 0x081219)

    /// 1 and 9, 2 and 8, 3 and 7, 4 and 6 share a color; the 5, with no partner, is ivory.
    static func pair(_ n: Int) -> Color {
        switch min(n, 10 - n) {
        case 1: return Color(hex: 0xF08A6B)
        case 2: return Color(hex: 0x4CC3B3)
        case 3: return Color(hex: 0xF0BE55)
        case 4: return Color(hex: 0xA894F0)
        default: return Color(hex: 0xF3E7C7)
        }
    }

    static func numeral(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .serif) }
    static func label(_ size: CGFloat) -> Font { .system(size: size, weight: .semibold, design: .monospaced) }
    static func text(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// The background: deep navy with a faint glow from the top.
struct ParityBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bg, Theme.bgDeep], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Color(hex: 0x2F5A72).opacity(0.28), .clear], center: .init(x: 0.5, y: -0.1),
                           startRadius: 0, endRadius: 480)
        }
        .ignoresSafeArea()
    }
}

/// A rounded panel.
struct Panel: ViewModifier {
    var radius: CGFloat = 18
    func body(content: Content) -> some View {
        content
            .background(Theme.panel, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Theme.line))
    }
}

extension View {
    func panel(_ radius: CGFloat = 18) -> some View { modifier(Panel(radius: radius)) }
}

/// A big, thumb-sized button.
struct BigButton: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.text(17, .semibold))
            .frame(maxWidth: .infinity, minHeight: 54)
            .foregroundStyle(primary ? Color(hex: 0x06231A) : Theme.ink)
            .background(primary ? Theme.ok : Theme.panel, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(primary ? Theme.ok : Theme.line))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}
