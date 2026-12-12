import SwiftUI

/// The arena: a dark ring under a warm spotlight, red and blue corners lit from the sides, gold for what lands.
enum Theme {
    static let red = Color(hex: 0xE5484D)
    static let blue = Color(hex: 0x3E8BFF)
    static let gold = Color(hex: 0xF5C451)
    static let goldTop = Color(hex: 0xF6D27A)
    static let goldBottom = Color(hex: 0xE1A93C)
    static let goldInk = Color(hex: 0x2A1A00)
    static let ink = Color(hex: 0xF3EFE6)
    static let muted = Color(hex: 0x98A0AB)
    static let ok = Color(hex: 0x5FD38D)
    static let tileTop = Color(hex: 0x2B2E36)
    static let tileBottom = Color(hex: 0x1F2128)
    static let key = Color(hex: 0x3A3E48)
    static let keyUsed = Color(hex: 0x1F2127)
    static let keyGot = Color(hex: 0x6A5A2A)
    static let card = Color.white.opacity(0.06)
    static let cardLine = Color.white.opacity(0.08)

    static func corner(_ c: Corner) -> Color { c == .red ? red : blue }

    static func title(_ size: CGFloat) -> Font { .system(size: size, weight: .black, design: .default).italic() }
    static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .rounded) }
    static func label(_ size: CGFloat = 11) -> Font { .system(size: size, weight: .heavy, design: .rounded) }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

/// The arena background, behind every screen.
struct Arena: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                LinearGradient(colors: [Color(hex: 0x17181D), Color(hex: 0x0F1014)], startPoint: .top, endPoint: .bottom)
                RadialGradient(colors: [Color(hex: 0xFFECBE, opacity: 0.13), .clear], center: UnitPoint(x: 0.5, y: -0.07),
                               startRadius: 0, endRadius: g.size.width * 1.0)
                RadialGradient(colors: [Theme.red.opacity(0.12), .clear], center: UnitPoint(x: -0.1, y: 1), startRadius: 0, endRadius: g.size.width)
                RadialGradient(colors: [Theme.blue.opacity(0.12), .clear], center: UnitPoint(x: 1.1, y: 1), startRadius: 0, endRadius: g.size.width)
            }
        }
        .ignoresSafeArea()
    }
}

/// The ring ropes: red, white and blue lines under the title.
struct Ropes: View {
    var body: some View {
        VStack(spacing: 2) {
            Rectangle().fill(Theme.red).frame(height: 3)
            Rectangle().fill(Color(hex: 0xECECEC)).frame(height: 3)
            Rectangle().fill(Theme.blue).frame(height: 3)
        }
        .opacity(0.5)
        .accessibilityHidden(true)
    }
}

/// A letter tile.
struct Tile: View {
    enum Look: Equatable { case blank, plain, hit, free, mine, damaged, entry, wrong }
    var letter: Character?
    var look: Look
    var size: CGFloat = 60
    var points: Int?
    var ring = false

    var body: some View {
        let r = size * 0.23
        ZStack {
            RoundedRectangle(cornerRadius: r).fill(background)
                .shadow(color: shadow, radius: 0, x: 0, y: size * 0.06)
            RoundedRectangle(cornerRadius: r).strokeBorder(border, lineWidth: look == .damaged ? 2 : 1)
            if let letter {
                Text(String(letter)).font(.system(size: size * 0.52, weight: .black, design: .rounded)).foregroundStyle(ink)
            }
            if let points, letter != nil {
                Text("\(points)").font(.system(size: size * 0.18, weight: .heavy, design: .rounded)).foregroundStyle(ink.opacity(0.6))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing).padding(size * 0.09)
            }
            if ring {
                RoundedRectangle(cornerRadius: r + 4).strokeBorder(Theme.goldTop.opacity(0.6), lineWidth: 3).padding(-6)
            }
        }
        .frame(width: size, height: size * 1.13)
    }

    private var background: LinearGradient {
        let c: [Color]
        switch look {
        case .hit: c = [Theme.goldTop, Theme.goldBottom]
        case .free: c = [Color(hex: 0x5B6577), Color(hex: 0x454E5E)]
        case .mine: c = [Color(hex: 0x3A1F24), Color(hex: 0x2A171B)]
        case .damaged: c = [Color(hex: 0x7A2A30), Color(hex: 0x5A1D22)]
        case .entry: c = [Color(hex: 0x33363F), Color(hex: 0x262931)]
        case .wrong: c = [Color(hex: 0x4A2226), Color(hex: 0x351A1D)]
        case .blank, .plain: c = [Theme.tileTop, Theme.tileBottom]
        }
        return LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)
    }
    private var ink: Color {
        switch look {
        case .hit: return Theme.goldInk
        case .free: return Color(hex: 0xE9EEF7)
        case .mine: return Color(hex: 0xF3C9CB)
        case .damaged: return .white
        default: return Theme.ink
        }
    }
    private var shadow: Color {
        switch look {
        case .hit: return Color(hex: 0x8A5A12)
        case .damaged: return Color(hex: 0x2A0C0F)
        default: return Color(hex: 0x0C0D10)
        }
    }
    private var border: Color {
        switch look {
        case .damaged: return Theme.red.opacity(0.7)
        case .entry: return Theme.gold.opacity(0.7)
        case .wrong: return Theme.red.opacity(0.8)
        case .hit: return .white.opacity(0.4)
        default: return .white.opacity(0.08)
        }
    }
}

/// A row of tiles for a word, with an optional shake.
struct TileRow: View {
    var letters: [Character?]
    var looks: [Tile.Look]
    var size: CGFloat = 60
    var points = false
    var shake = 0
    var id = "tiles"

    var body: some View {
        HStack(spacing: size * 0.13) {
            ForEach(0..<letters.count, id: \.self) { i in
                Tile(letter: letters[i], look: i < looks.count ? looks[i] : .plain, size: size,
                     points: points ? letters[i].flatMap { Words.points[$0] } : nil)
                    .accessibilityIdentifier("\(id)-\(i)")
                    .accessibilityLabel(letters[i].map { String($0) } ?? "blank")
            }
        }
        .modifier(Shake(amount: CGFloat(shake)))
        .animation(.default, value: shake)
    }
}

struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat { get { amount } set { amount = newValue } }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 9 * sin(amount * .pi * 4), y: 0))
    }
}

/// The big gold button, and its quiet partner.
struct BigButton: View {
    enum Style { case gold, plain, red }
    var title: String
    var style: Style = .gold
    var id: String
    var enabled = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title).font(Theme.text(17, .heavy))
                .frame(maxWidth: .infinity).frame(height: 56)
                .foregroundStyle(style == .gold ? Theme.goldInk : Theme.ink)
                .background(background, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(style == .red ? Theme.red.opacity(0.7) : .clear))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.45)
        .accessibilityIdentifier(id)
    }

    private var background: AnyShapeStyle {
        switch style {
        case .gold: return AnyShapeStyle(LinearGradient(colors: [Theme.goldTop, Theme.goldBottom], startPoint: .top, endPoint: .bottom))
        case .plain: return AnyShapeStyle(Color.white.opacity(0.08))
        case .red: return AnyShapeStyle(LinearGradient(colors: [Theme.red.opacity(0.45), Theme.red.opacity(0.2)], startPoint: .leading, endPoint: .trailing))
        }
    }
}

/// A card on the home screen.
struct ChoiceCard: View {
    var icon: String
    var title: String
    var detail: String
    var tint: Color
    var hot = false
    var chip: String?
    var id: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Text(icon).font(.system(size: 24))
                    .frame(width: 46, height: 46)
                    .background(tint.opacity(0.22), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(title).font(Theme.text(18, .heavy)).foregroundStyle(Theme.ink)
                        if let chip { Text(chip).font(Theme.label()).padding(.horizontal, 7).padding(.vertical, 3)
                            .background(Theme.gold.opacity(0.15), in: RoundedRectangle(cornerRadius: 8)).foregroundStyle(Theme.gold) }
                    }
                    Text(detail).font(Theme.text(13)).foregroundStyle(Theme.muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.muted)
            }
            .padding(.horizontal, 18).padding(.vertical, 14)
            .background(hot ? AnyShapeStyle(LinearGradient(colors: [Theme.red.opacity(0.28), Theme.red.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Theme.card),
                        in: RoundedRectangle(cornerRadius: 20))
            .overlay(RoundedRectangle(cornerRadius: 20).strokeBorder(hot ? Theme.red.opacity(0.45) : Theme.cardLine))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// The back button every pushed screen uses (the tap test looks for "BackButton").
struct BackButton: View {
    var title = "Back"
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) { Image(systemName: "chevron.left"); Text(title) }
                .font(Theme.text(16, .semibold)).foregroundStyle(Theme.ink)
                .padding(.vertical, 8).padding(.trailing, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("BackButton")
    }
}

/// Two corners' names and round wins, across the top of a fight.
struct CornerBar: View {
    var red: String
    var blue: String
    var redWins: Int
    var blueWins: Int
    var round: Int
    var turn: Corner?

    var body: some View {
        HStack {
            side(.red, red, redWins)
            Spacer()
            Text("ROUND \(round)").font(Theme.label(12)).tracking(2).foregroundStyle(Theme.muted)
                .accessibilityIdentifier("round-label")
            Spacer()
            side(.blue, blue, blueWins)
        }
    }

    private func side(_ c: Corner, _ name: String, _ wins: Int) -> some View {
        let dots = HStack(spacing: 4) {
            ForEach(0..<Rules.winsNeeded, id: \.self) { i in
                Circle().fill(i < wins ? Theme.corner(c) : .clear).overlay(Circle().strokeBorder(i < wins ? Theme.corner(c) : .white.opacity(0.3), lineWidth: 2))
                    .frame(width: 14, height: 14)
            }
        }
        let label = HStack(spacing: 8) {
            Circle().fill(Theme.corner(c)).frame(width: 12, height: 12)
                .overlay(Circle().strokeBorder(.white, lineWidth: turn == c ? 2 : 0))
            Text(name).font(Theme.text(15, .heavy)).foregroundStyle(Theme.ink).lineLimit(1)
        }
        return HStack(spacing: 8) {
            if c == .red { label; dots } else { dots; label }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("\(c.rawValue)-wins-\(wins)")
    }
}
