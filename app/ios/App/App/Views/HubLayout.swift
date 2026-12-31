import SwiftUI

/// The hub's sizes, from the width it's drawn in (docs/tablet-pattern.md): never "is this an iPad?", so split screen,
/// Stage Manager and a half-width window all get the right layout without asking.
///
/// - Under 600 points: the phone layout, exactly as on iPhone.
/// - 600 up to 720: the same screens in one centered column, at most 640 across.
/// - 720 and up (every full-screen iPad, upright or sideways): two panes, the list beside what's chosen in it.
///
/// The same numbers are in the Android app's HubLayout.kt (dp) and the website's CSS (px, from 768).
struct HubLayout: Equatable {
    static let wideFrom: CGFloat = 600, twoPanesFrom: CGFloat = 720
    static let listMin: CGFloat = 340, listMax: CGFloat = 420, listShare: CGFloat = 0.42
    static let columnMax: CGFloat = 640, detailMax: CGFloat = 720

    let width: CGFloat

    var wide: Bool { width >= Self.wideFrom }
    var twoPanes: Bool { width >= Self.twoPanesFrom }
    /// The list pane's width when there are two.
    var listWidth: CGFloat { min(Self.listMax, max(Self.listMin, (width * Self.listShare).rounded())) }
    /// The widest a screen's content gets, or nil to fill the space (a phone, or the list pane).
    var listContentMax: CGFloat? { wide && !twoPanes ? Self.columnMax : nil }
    /// The same for a game's page: a reading width, whether it's pushed over the list or beside it.
    var detailContentMax: CGFloat? { twoPanes ? Self.detailMax : wide ? Self.columnMax : nil }
    /// An iPad's navigation bar, where its floating tabs sit.
    static let navigationBar: CGFloat = 50
    /// Side margins that keep a system list (Discover, More) to the centered column; nil leaves the system's own.
    var listMargin: CGFloat? { listContentMax.map { max(0, (width - $0) / 2) } }
}

private struct HubLayoutKey: EnvironmentKey { static let defaultValue = HubLayout(width: 390) }
private struct ChosenPageKey: EnvironmentKey { static let defaultValue: HubPage? = nil }
private struct WindowButtonsKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }

extension EnvironmentValues {
    var hubLayout: HubLayout {
        get { self[HubLayoutKey.self] }
        set { self[HubLayoutKey.self] = newValue }
    }
    /// The row to mark: what the right pane shows, or where the keyboard is on a one-pane screen.
    var chosenPage: HubPage? {
        get { self[ChosenPageKey.self] }
        set { self[ChosenPageKey.self] = newValue }
    }
    /// How far a resized iPad window's own buttons reach in over the top left of the list; 0 when they aren't there.
    var windowButtons: CGFloat {
        get { self[WindowButtonsKey.self] }
        set { self[WindowButtonsKey.self] = newValue }
    }
}

extension View {
    /// Keeps content to a reading width, in the middle of the space.
    func reading(_ max: CGFloat?) -> some View {
        frame(maxWidth: max ?? .infinity, alignment: .leading).frame(maxWidth: .infinity)
    }
}
