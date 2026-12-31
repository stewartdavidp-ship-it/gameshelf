import SwiftUI

/// The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md).
///
/// - Under 600 points across: the phone layout, exactly as on iPhone. An iPad in split screen at half width or less
///   gets this too.
/// - 600 and up (an iPad, or a wide window): one column, at most 720 across, with the board and the keyboard grown to a
///   top size (tiles 84, keys 72), so neither gets huge on a 13-inch iPad.
/// - 600 and up and wider than tall (an iPad sideways): the board on the left, the scores and keyboard on the right.
///
/// The same numbers are in the Android app's GameLayout.kt (dp) and the website's CSS (px, from 768).
struct GameLayout {
    static let wideFrom: CGFloat = 600
    static let phoneTile: CGFloat = 58, tabletTile: CGFloat = 84
    static let phoneKey: CGFloat = 52, tabletKey: CGFloat = 72
    static let columnMax: CGFloat = 720
    static let minTile: CGFloat = 34
    /// The board is about 7.6 tiles wide (5 squares, their gaps, the score column and the matching space on the left)
    /// and 8.91 tiles tall (8 rows and their gaps).
    static let boardWide: CGFloat = 7.6, boardTall: CGFloat = 8.91

    let wide: Bool
    let sideBySide: Bool
    let tile: CGFloat
    let key: CGFloat
    /// The column's width when wide and upright; the whole width otherwise.
    let columnWidth: CGFloat

    /// `iPad`: a narrow window there can be much taller than any iPhone, and then the phone layout's tiles are limited only by
    /// the width, where the score column and its matching space don't quite fit: the board would push the header off both
    /// sides. So on an iPad the whole board has to fit. An iPhone keeps the sizes it has.
    init(width: CGFloat, height: CGFloat, iPad: Bool = false) {
        wide = width >= Self.wideFrom
        sideBySide = wide && width > height
        if !wide {
            // The phone layout, unchanged: tiles as big as fit, 5 tiles + the score column across, and the board's
            // share of the height.
            let whole = iPad ? (width - 32) / Self.boardWide : .infinity
            tile = max(Self.minTile, min(Self.phoneTile, (width - 48) / 5.9 - 6, (height - 360) / 8.9, whole))
            key = min(Self.phoneKey, (width - 16 - 6 * 6) / 7)
            columnWidth = width
        } else if sideBySide {
            let pane = (width - 48 - 40) / 2          // padding at the sides, and a gutter between the halves
            tile = max(Self.minTile, min(Self.tabletTile, pane / Self.boardWide, (height - 96) / Self.boardTall))
            key = max(30, min(Self.tabletKey, (min(pane, 560) - 6 * 8) / 7))
            columnWidth = width
        } else {
            let column = min(width - 64, Self.columnMax)
            // Header, scores, the hint and a keyboard of 72-point keys take about 470 points of the height.
            tile = max(Self.minTile, min(Self.tabletTile, column / Self.boardWide, (height - 470) / Self.boardTall))
            key = min(Self.tabletKey, (min(column, 560) - 6 * 8) / 7)
            columnWidth = column
        }
    }

    /// Text grows a little on a wide screen.
    var textScale: CGFloat { wide ? 1.15 : 1 }
    var keyGap: CGFloat { wide ? 8 : 6 }
}

extension View {
    /// In a resized iPad window (iPadOS 26 and later), the system draws its close, minimize and full-screen buttons over the
    /// window's top left corner. The header moves over to make room. In a full-screen window, and on iPhone, nothing changes.
    /// It does nothing inside a scrolling list (docs/tablet-pattern.md).
    @ViewBuilder func clearOfWindowControls() -> some View {
        if #available(iOS 26.0, *), UIDevice.current.userInterfaceIdiom == .pad { containerCornerOffset(.leading, sizeToFit: true) }
        else { self }
    }
}
