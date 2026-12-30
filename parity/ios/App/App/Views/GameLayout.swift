import SwiftUI

/// The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md).
///
/// - Under 600 points across: the phone layout, exactly as on iPhone. An iPad in split screen at half width or less
///   gets this too.
/// - 600 and up (an iPad, or a wide window): one column, at most 680 across, with the board grown to a top size of 680.
/// - 600 and up and wider than tall (an iPad sideways): the board on the left; the number, message, path and buttons in
///   a panel on the right.
///
/// The same numbers are in the Android app's GameLayout.kt (dp) and the website's CSS (px, from 768).
struct GameLayout: Equatable {
    static let wideFrom: CGFloat = 600
    /// The board is a square; on a 13-inch iPad this is a tile of about 200 points, against 107 on an iPhone.
    static let boardMax: CGFloat = 680
    static let boardMin: CGFloat = 180
    static let panelMin: CGFloat = 340, panelMax: CGFloat = 440
    static let gutter: CGFloat = 40, side: CGFloat = 24
    /// What is above and below the board sideways: the header and the bottom padding.
    static let sidewaysChrome: CGFloat = 84
    /// What is above and below it upright: the header, the number and its meter, the message, the path
    /// and the buttons, at the wide sizes, with the gaps between them. Today's button (practice boards only) is not counted:
    /// the board view shrinks to the room it is given.
    static let uprightChrome: CGFloat = 480

    let wide: Bool
    let sideBySide: Bool
    /// The most the board may take, each way. It still shrinks if there is less room than that.
    let board: CGFloat
    /// The panel beside the board, sideways.
    let panel: CGFloat
    /// The column's width when wide and upright; the board, gutter and panel together sideways; else the whole width.
    let columnWidth: CGFloat

    init(width: CGFloat, height: CGFloat) {
        wide = width >= Self.wideFrom
        sideBySide = wide && width > height
        if !wide {
            board = max(0, width - 32)          // the phone layout: as wide as the screen, less its padding
            panel = 0
            columnWidth = width
        } else if sideBySide {
            let p = min(Self.panelMax, max(Self.panelMin, width * 0.34))
            let b = max(Self.boardMin, min(Self.boardMax, width - 2 * Self.side - Self.gutter - p, height - Self.sidewaysChrome))
            panel = p
            board = b
            columnWidth = b + Self.gutter + p
        } else {
            let column = min(width - 64, Self.boardMax)
            panel = 0
            board = max(Self.boardMin, min(column, height - Self.uprightChrome))
            columnWidth = column
        }
    }

    /// Text grows a little on a wide screen.
    var textScale: CGFloat { wide ? 1.2 : 1 }
    /// The space between tiles, and around them.
    var tileGap: CGFloat { wide ? 16 : 10 }
    var boardCorner: CGFloat { wide ? 36 : 26 }
}
