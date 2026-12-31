import SwiftUI
import UIKit

/// Keys from a hardware keyboard (an iPad's, mostly) for the game screen.
///
/// Copied from Slate (docs/tablet-pattern.md); Rungs adds Space and Shift with an arrow. SwiftUI's `.onKeyPress` only hears keys while its view holds focus, and on the iPad simulator a `.focusable()` game
/// screen never got it (measured 2026-12-12: XCUITest's `typeKey` reached nothing). So a small UIKit view takes first
/// responder, the way Android's `Activity.dispatchKeyEvent` hears every key, and hands each press on. It lets go while a
/// sheet is up, so the sheet's own shortcuts (Escape) work, and takes it back when the sheet closes.
struct KeyCatcher: UIViewRepresentable {
    enum Key: Equatable { case letter(Character), erase, enter, space, move(rows: Int, cols: Int), moveRung(up: Bool) }

    var active: Bool
    var onKey: (Key) -> Void

    func makeUIView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onKey = onKey
        return view
    }

    func updateUIView(_ view: CatcherView, context: Context) {
        view.onKey = onKey
        view.active = active
        DispatchQueue.main.async { view.claim() }
    }

    final class CatcherView: UIView {
        var onKey: ((Key) -> Void)?
        var active = true
        private var mine = Set<ObjectIdentifier>()   // presses this view handled, so their key-up isn't passed on either
        private var heard = ""

        #if DEBUG
        /// -RungsKeyProbe (UI tests only): shows whether this view holds first responder and what it last heard, as an
        /// accessibility element "key-catcher", so a failing keyboard test can tell "no key arrived" from "no focus".
        private let probe = ProcessInfo.processInfo.arguments.contains("-RungsKeyProbe")
        private func report() {
            guard probe else { return }
            isAccessibilityElement = true
            accessibilityIdentifier = "key-catcher"
            accessibilityLabel = "key catcher"
            let fr = isFirstResponder ? "yes" : "no", kw = window?.isKeyWindow == true ? "yes" : "no"
            accessibilityValue = "first responder \(fr), key window \(kw), heard [\(heard)]"
        }
        #else
        private func report() {}
        #endif

        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { self.claim() }
        }

        /// First responder while the board is in front; none while a sheet is up.
        func claim() {
            defer { report() }
            guard window != nil else { return }
            if active, !isFirstResponder { becomeFirstResponder() }
            if !active, isFirstResponder { resignFirstResponder() }
        }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            var others = Set<UIPress>()
            defer { report() }
            for press in presses {
                heard += press.key.map { "\($0.keyCode.rawValue) " } ?? "? "
                if active, let key = Self.key(press) {
                    mine.insert(ObjectIdentifier(press))
                    onKey?(key)
                } else {
                    others.insert(press)
                }
            }
            if !others.isEmpty { super.pressesBegan(others, with: event) }
        }

        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let others = finish(presses)
            if !others.isEmpty { super.pressesEnded(others, with: event) }
        }

        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            let others = finish(presses)
            if !others.isEmpty { super.pressesCancelled(others, with: event) }
        }

        private func finish(_ presses: Set<UIPress>) -> Set<UIPress> {
            presses.filter { mine.remove(ObjectIdentifier($0)) == nil }
        }

        /// What a press means to the game, or nil to pass it on (Command, Control and Option shortcuts always pass).
        static func key(_ press: UIPress) -> Key? {
            guard let key = press.key, key.modifierFlags.isDisjoint(with: [.command, .control, .alternate]) else { return nil }
            switch key.keyCode {
            case .keyboardReturnOrEnter, .keypadEnter: return .enter
            case .keyboardDeleteOrBackspace, .keyboardDeleteForward: return .erase
            case .keyboardSpacebar: return .space
            case .keyboardUpArrow where key.modifierFlags.contains(.shift): return .moveRung(up: true)
            case .keyboardDownArrow where key.modifierFlags.contains(.shift): return .moveRung(up: false)
            case .keyboardLeftArrow: return .move(rows: 0, cols: -1)
            case .keyboardRightArrow: return .move(rows: 0, cols: 1)
            case .keyboardUpArrow: return .move(rows: -1, cols: 0)
            case .keyboardDownArrow: return .move(rows: 1, cols: 0)
            default:
                if ["\u{8}", "\u{7F}"].contains(key.charactersIgnoringModifiers) { return .erase }
                if ["\r", "\n"].contains(key.charactersIgnoringModifiers) { return .enter }
                let text = key.charactersIgnoringModifiers.uppercased()
                guard text.count == 1, let ch = text.first, ch.isASCII, ch.isLetter || ch.isNumber else { return nil }
                return .letter(ch)
            }
        }
    }
}
