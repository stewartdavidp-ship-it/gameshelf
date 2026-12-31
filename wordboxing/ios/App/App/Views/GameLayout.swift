import SwiftUI

/// The match screens' sizes, from the space they have: one layout that adapts by width (docs/tablet-pattern.md).
///
/// - Under 600 points across: the phone layout, exactly as on iPhone. An iPad in split screen at half width or less
///   gets this too.
/// - 600 and up (an iPad, or a wide window): one column, at most 720 across, with the tiles and keys grown to a top size
///   (their word's tiles 112, keys 62 x 64), so neither gets huge on a 13-inch iPad.
/// - 600 and up and wider than tall (an iPad sideways): the words on the left, the buttons and keyboard on the right.
///
/// The same rules are in the Android app's GameLayout.kt (dp) and the website's CSS (px, from 768).
struct GameLayout: Equatable {
    static let wideFrom: CGFloat = 600
    static let columnMax: CGFloat = 720
    /// Menus, forms and messages keep a width that's easy to read.
    static let readingMax: CGFloat = 560
    static let tabletTile: CGFloat = 112, minTile: CGFloat = 44
    static let phoneKey: CGFloat = 36, tabletKey: CGFloat = 62
    static let gutter: CGFloat = 40, side: CGFloat = 24
    /// Five tiles and the four gaps between them, in tiles.
    static let wordWide: CGFloat = 5.52
    /// Their word above yours: two rows of tiles, yours at 0.72 of theirs, each 1.13 times as tall as wide.
    static let wordsTall: CGFloat = 1.13 * (1 + mine)
    static let mine: CGFloat = 0.72

    let width: CGFloat, height: CGFloat
    let wide: Bool
    let sideBySide: Bool
    /// What the keyboard and the words each have across.
    let pane: CGFloat
    /// The fight: their word's tiles and yours. Picking: the word's tiles, and the three-word plan's.
    let theirTile: CGFloat, myTile: CGFloat, pickTile: CGFloat, planTile: CGFloat
    let key: CGFloat, keyHeight: CGFloat, keyGap: CGFloat

    init(width: CGFloat, height: CGFloat) {
        self.width = width; self.height = height
        wide = width >= Self.wideFrom
        sideBySide = wide && width > height
        guard wide else {
            // The phone layout, unchanged.
            pane = width
            theirTile = 60; myTile = 44; pickTile = 58; planTile = 44
            keyGap = 5; keyHeight = 48
            key = max(0, min(Self.phoneKey, (width - 12 - 9 * 5 - 8) / 10))
            return
        }
        pane = sideBySide ? (width - 2 * Self.side - Self.gutter) / 2 : min(width - 2 * Self.side, Self.columnMax)
        keyGap = 8
        key = min(Self.tabletKey, (pane - 9 * 8) / 10)
        keyHeight = height < 640 ? 52 : 64
        // What the names, banner, labels and notes take of the height, and upright the knockout and the keyboard too.
        let fightChrome: CGFloat = sideBySide ? 300 : 340 + 3 * 64 + 2 * 10
        let tile = max(Self.minTile, min(Self.tabletTile, pane / Self.wordWide, (height - fightChrome) / Self.wordsTall))
        theirTile = tile; myTile = tile * Self.mine
        pickTile = max(Self.minTile, min(Self.tabletTile, pane / Self.wordWide, (height - (sideBySide ? 320 : 560)) / 1.13))
        // Each plan row is its tiles plus 40 points for the R1/R2/R3 label and padding; three rows, their padding and gaps.
        planTile = max(34, min(72, (pane - 56) / Self.wordWide, (height - (sideBySide ? 330 : 620)) / (3 * 1.13)))
    }

    /// Text grows a little on a wide screen.
    var textScale: CGFloat { wide ? 1.2 : 1 }
    var rowGap: CGFloat { wide ? 10 : 8 }
    var keyboardHeight: CGFloat { 3 * keyHeight + 2 * rowGap }
    /// The words between rounds and at the finish.
    var roundTile: CGFloat { wide ? min(68, (height - 420) / (2 * 1.13)) : 44 }
    var finishTile: CGFloat { wide ? 42 : 28 }
}

private struct GameLayoutKey: EnvironmentKey { static let defaultValue = GameLayout(width: 393, height: 760) }
private struct KeysLiveKey: EnvironmentKey { static let defaultValue = true }

extension EnvironmentValues {
    /// The space the app's window has, set once at the top (RootView).
    var gameLayout: GameLayout {
        get { self[GameLayoutKey.self] }
        set { self[GameLayoutKey.self] = newValue }
    }
    /// False while a question or a card is over the match: a hardware keyboard then types nothing into it.
    var keysLive: Bool {
        get { self[KeysLiveKey.self] }
        set { self[KeysLiveKey.self] = newValue }
    }
}

/// A match screen in three pieces: what's on top (names, the banner), the words, and the buttons with the keyboard. On a
/// phone they stack from the top with the keyboard at the bottom, as always. On an iPad upright it's the same stack in a
/// centered column; sideways the words and the keyboard sit next to each other. The screen that uses this keeps the
/// typed letters itself, so turning the iPad never loses them.
struct MatchPanes<Top: View, Words: View, Controls: View>: View {
    @Environment(\.gameLayout) private var layout
    /// The least space between the words and the controls on a phone.
    var minGap: CGFloat = 8
    @ViewBuilder var top: Top
    @ViewBuilder var words: Words
    @ViewBuilder var controls: Controls

    var body: some View {
        if layout.sideBySide {
            VStack(spacing: 0) {
                top.frame(maxWidth: GameLayout.columnMax)
                HStack(spacing: GameLayout.gutter) {
                    VStack(spacing: 0) { words }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    VStack(spacing: 0) { controls }.frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .padding(.horizontal, GameLayout.side)
            }
        } else if layout.wide {
            VStack(spacing: 0) {
                top
                Spacer(minLength: 8)
                words
                Spacer(minLength: 8)
                controls
            }
            .frame(width: layout.pane)
            .padding(.bottom, 16)
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 0) {
                top
                words
                Spacer(minLength: minGap)
                controls
            }
        }
    }
}

extension View {
    /// Keeps menus, forms and messages to a reading width in the middle of a wide screen. Nothing changes on a phone.
    func readingWidth(_ max: CGFloat = GameLayout.readingMax) -> some View { modifier(ReadingWidth(max: max)) }

    /// In a resized iPad window (iPadOS 26 and later), the system draws its close, minimize and full-screen buttons over the
    /// window's top left corner. The row with Back or Leave moves over to make room. In a full-screen window, and on iPhone, nothing changes.
    /// It does nothing inside a scrolling list (docs/tablet-pattern.md).
    @ViewBuilder func clearOfWindowControls() -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad { containerCornerOffset(.leading, sizeToFit: true) }
        else { self }
    }
}

private struct ReadingWidth: ViewModifier {
    @Environment(\.gameLayout) private var layout
    var max: CGFloat
    func body(content: Content) -> some View {
        content.frame(maxWidth: layout.wide ? max : .infinity).frame(maxWidth: .infinity)
    }
}
