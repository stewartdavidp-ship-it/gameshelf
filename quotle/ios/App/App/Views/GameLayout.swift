import SwiftUI

/// The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md).
///
/// - Under 600 points across: the phone layout, exactly as on iPhone. An iPad in split screen at half width gets this too.
/// - 600 and up (an iPad, or a wide window): one column, at most 720 across, with the quote grown to a top size of 32.
/// - 600 and up and wider than tall (an iPad sideways): the quote and what you know on the left, the list of people,
///   always open, on the right.
///
/// The same numbers are in the Android app's GameLayout.kt (dp). The website has its own, in its CSS (px, from 768).
struct GameLayout: Equatable {
    static let wideFrom: CGFloat = 600
    static let columnMax: CGFloat = 720
    static let gap: CGFloat = 32, margin: CGFloat = 24
    static let quotePaneMax: CGFloat = 640, peoplePaneMax: CGFloat = 480, peoplePaneMin: CGFloat = 280
    /// About 40 letters of the italic serif fit a line when the paper is 20 times as wide as the type: easy to read.
    static let lettersAcross: CGFloat = 20
    static let topQuote: CGFloat = 32, smallestWideQuote: CGFloat = 20

    let wide: Bool
    let sideBySide: Bool
    /// The paper's width: the column when upright, the left side when sideways.
    let quoteWidth: CGFloat
    /// The list of people's width beside the quote. 0 when it opens as a sheet instead.
    let peopleWidth: CGFloat
    /// The quote's type size, and the smaller one for a quote over 30 words.
    let quoteSize: CGFloat, longQuoteSize: CGFloat
    /// Upright on a tall screen, the column starts a little lower, so it doesn't all hang from the top edge.
    let topGap: CGFloat
    /// Where the header starts, from the window's left edge.
    let headerLeft: CGFloat

    init(width: CGFloat, height: CGFloat) {
        wide = width >= Self.wideFrom
        sideBySide = wide && width > height
        guard wide else {
            quoteWidth = width - 32; peopleWidth = 0; quoteSize = 22; longQuoteSize = 19; topGap = 0; headerLeft = 16
            return
        }
        let inside = width - 2 * Self.margin
        if sideBySide {
            peopleWidth = min(Self.peoplePaneMax, max(Self.peoplePaneMin, (inside - Self.gap) * 0.45))
            quoteWidth = min(Self.quotePaneMax, inside - Self.gap - peopleWidth)
            topGap = 0
            headerLeft = (width - quoteWidth - Self.gap - peopleWidth) / 2
        } else {
            peopleWidth = 0
            quoteWidth = min(Self.columnMax, inside)
            topGap = min(140, max(0, (height - 820) * 0.3))
            headerLeft = (width - quoteWidth) / 2
        }
        quoteSize = min(Self.topQuote, max(Self.smallestWideQuote, quoteWidth / Self.lettersAcross))
        longQuoteSize = quoteSize * 0.86
    }

    func quoteSize(words: Int) -> CGFloat { words > 30 ? longQuoteSize : quoteSize }

    /// How far the header moves over so its menu button isn't under a resized iPad window's own buttons, which take up
    /// `buttons` of the top left corner. 0 when there are none, or when the header is clear of them already.
    func headerShift(_ buttons: CGSize) -> CGFloat { topGap >= buttons.height ? 0 : max(0, buttons.width - headerLeft) }
}

private struct WideKey: EnvironmentKey { static let defaultValue = false }

extension EnvironmentValues {
    /// True when the app has 600 points or more across. Text grows by 1.15 then.
    var wide: Bool {
        get { self[WideKey.self] }
        set { self[WideKey.self] = newValue }
    }
}

private struct ScaledFont: ViewModifier {
    let size: CGFloat, weight: Font.Weight, serif: Bool
    @Environment(\.wide) private var wide
    func body(content: Content) -> some View {
        let s = wide ? size * 1.15 : size
        content.font(serif ? Theme.serif(s, weight) : Theme.body(s, weight))
    }
}

extension View {
    /// Theme.body and Theme.serif, a little bigger on a wide screen.
    func bodyFont(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View { modifier(ScaledFont(size: size, weight: weight, serif: false)) }
    func serifFont(_ size: CGFloat, _ weight: Font.Weight = .bold) -> some View { modifier(ScaledFont(size: size, weight: weight, serif: true)) }
}

/// What to call the thing in your hands.
enum Device {
    @MainActor static var name: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "phone" }
}

/// Debug builds only: `-QuotleNarrow 507` draws the app in a column that wide, the width split screen gives it at half
/// a 13-inch iPad, because tests can't put the simulator into split screen. Release builds ignore it.
struct DebugNarrow: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "-QuotleNarrow"), i + 1 < args.count, let w = Double(args[i + 1]) {
            content.frame(width: w).environment(\.horizontalSizeClass, .compact)
                .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.ignoresSafeArea())
        } else {
            content
        }
        #else
        content
        #endif
    }
}
