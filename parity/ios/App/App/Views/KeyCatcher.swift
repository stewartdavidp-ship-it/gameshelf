import SwiftUI
import UIKit

/// Keys from a hardware keyboard (an iPad's, mostly) for the game screen. The same view as Slate's, with Parity's keys.
///
/// SwiftUI's `.onKeyPress` only hears keys while its view holds focus, and on the iPad simulator a `.focusable()` game
/// screen never got it (measured 2026-12-12: XCUITest's `typeKey` reached nothing). So a small UIKit view takes first
/// responder, the way Android's `Activity.dispatchKeyEvent` hears every key, and hands each press on. It lets go while a
/// sheet is up, so the sheet's own shortcuts (Escape) work, and takes it back when the sheet closes.
struct KeyCatcher: UIViewRepresentable {
    enum Key: Equatable { case act, undo, redo, move(rows: Int, cols: Int) }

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
        /// -ParityKeyProbe (UI tests only): shows whether this view holds first responder and what it last heard, as an
        /// accessibility element "key-catcher", so a failing keyboard test can tell "no key arrived" from "no focus".
        private let probe = ProcessInfo.processInfo.arguments.contains("-ParityKeyProbe")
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

        /// What a press means to the game, or nil to pass it on.
        static func key(_ press: UIPress) -> Key? {
            guard let key = press.key else { return nil }
            return Self.key(key.keyCode, key.charactersIgnoringModifiers, key.modifierFlags)
        }

        /// Arrows move around the board, Return or Space picks a tile up or swaps it, Z undoes and Shift and Z redoes (with
        /// Command too). Every other Command, Control or Option press passes on.
        static func key(_ code: UIKeyboardHIDUsage, _ characters: String, _ flags: UIKeyModifierFlags) -> Key? {
            guard flags.isDisjoint(with: [.control, .alternate]) else { return nil }
            if characters.lowercased() == "z" { return flags.contains(.shift) ? .redo : .undo }
            guard !flags.contains(.command) else { return nil }
            switch code {
            case .keyboardReturnOrEnter, .keypadEnter, .keyboardSpacebar: return .act
            case .keyboardLeftArrow: return .move(rows: 0, cols: -1)
            case .keyboardRightArrow: return .move(rows: 0, cols: 1)
            case .keyboardUpArrow: return .move(rows: -1, cols: 0)
            case .keyboardDownArrow: return .move(rows: 1, cols: 0)
            default: return ["\r", "\n", " "].contains(characters) ? .act : nil
            }
        }
    }
}
