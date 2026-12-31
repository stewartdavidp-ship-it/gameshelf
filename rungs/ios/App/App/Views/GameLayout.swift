import SwiftUI

/// The game screen's sizes, from the space it has: one layout that adapts by width (docs/tablet-pattern.md).
///
/// - Under 600 points across: the phone layout, exactly as on iPhone. An iPad in split screen at half width or less
///   gets this too.
/// - 600 and up (an iPad, or a wide window): one column, at most 680 across, with the rungs and the word tiles grown to
///   a top size (rungs 124, tiles 92), so neither gets huge on a 13-inch iPad.
/// - 600 and up and wider than tall (an iPad sideways): the ladder on the left, the words and buttons on the right.
///
/// The ladder is the piece that gives: LadderView fits its four rungs into whatever height is left, between 46 points and
/// `rungMax`, so only the tiles need a height of their own here. The same numbers are in the Android app's GameLayout.kt.
struct GameLayout {
    static let wideFrom: CGFloat = 600
    static let columnMax: CGFloat = 680, paneMax: CGFloat = 560
    static let phoneTile: CGFloat = 52, tabletTile: CGFloat = 92
    static let phoneRung: CGFloat = 74, tabletRung: CGFloat = 124
    static let gutter: CGFloat = 40

    let wide: Bool
    let sideBySide: Bool
    /// A word tile's height. Its width is a quarter of the words' width.
    let tile: CGFloat
    /// The width of the four columns of words.
    let wordsWidth: CGFloat
    /// The column's width when wide and upright; the whole width otherwise.
    let columnWidth: CGFloat

    init(width: CGFloat, height: CGFloat) {
        wide = width >= Self.wideFrom
        sideBySide = wide && width > height
        if !wide {
            tile = Self.phoneTile
            columnWidth = width
            wordsWidth = width - 32
        } else if sideBySide {
            let pane = (width - 48 - Self.gutter) / 2          // padding at the sides, and a gutter between the halves
            tile = max(Self.phoneTile, min(Self.tabletTile, height * 0.13))
            columnWidth = width
            wordsWidth = min(pane, Self.paneMax)
        } else {
            columnWidth = min(width - 64, Self.columnMax)
            // The header, tries, note and buttons take about 260 points and a comfortable ladder 330 more.
            tile = max(Self.phoneTile, min(Self.tabletTile, (height - 590) / 5))
            wordsWidth = columnWidth
        }
    }

    // What the ladder grows to when there's height for it.
    var rungMax: CGFloat { wide ? Self.tabletRung : Self.phoneRung }
    var rungGapMax: CGFloat { wide ? 34 : 22 }
    var rungFontMax: CGFloat { wide ? 30 : 20 }

    var wordFont: CGFloat { wide ? max(17, tile * 0.24) : 15 }
    var pictureFont: CGFloat { wide ? tile * 0.56 : 30 }
    var tileGap: CGFloat { wide ? 12 : 8 }
    var button: CGFloat { wide ? 60 : 52 }
    /// Text grows a little on a wide screen.
    var textScale: CGFloat { wide ? 1.15 : 1 }
    /// Where the ladder's middle is across the screen: the win's sparks rise from it.
    var ladderX: CGFloat { sideBySide ? 0.25 : 0.5 }

    /// A rung's height, and the gap between rungs, when the ladder has this much height to itself.
    func rungs(in height: CGFloat) -> (height: CGFloat, gap: CGFloat) {
        let gap = max(10, min(rungGapMax, height * 0.05))
        return (max(46, min(rungMax, (height - gap * 3 - 24) / 4)), gap)
    }
}
