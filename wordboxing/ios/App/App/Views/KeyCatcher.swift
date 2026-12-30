import SwiftUI
import UIKit

/// Keys from a hardware keyboard (an iPad's, mostly) for the match screens.
///
/// SwiftUI's `.onKeyPress` only hears keys while its view holds focus, and on the iPad simulator a `.focusable()` game
/// screen never got it (measured on Slate, 2026-12-12: XCUITest's `typeKey` reached nothing). So a small UIKit view takes first
/// responder, the way Android's `Activity.dispatchKeyEvent` hears every key, and hands each press on. It lets go while a
/// question or a card is up, and takes it back when that closes. Only the pick, plan and fight screens have one, so it
/// never takes the keyboard from a name or code field.
struct KeyCatcher: UIViewRepresentable {
    enum Key: Equatable { case letter(Character), erase, enter, escape, up, down }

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
        /// -WordBoxingKeyProbe (UI tests only): shows whether this view holds first responder and what it last heard, as an
        /// accessibility element "key-catcher", so a failing keyboard test can tell "no key arrived" from "no focus".
        private let probe = ProcessInfo.processInfo.arguments.contains("-WordBoxingKeyProbe")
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

        /// First responder while the match is in front; none while a question is up.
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
            case .keyboardEscape: return .escape
            case .keyboardUpArrow: return .up
            case .keyboardDownArrow: return .down
            default:
                if ["\u{8}", "\u{7F}"].contains(key.charactersIgnoringModifiers) { return .erase }
                if ["\r", "\n"].contains(key.charactersIgnoringModifiers) { return .enter }
                let text = key.charactersIgnoringModifiers.uppercased()
                guard text.count == 1, let ch = text.first, ch.isASCII, ch.isLetter else { return nil }
                return .letter(ch)
            }
        }
    }
}

/// What a key means on each match screen. Kept apart from the views so Delete and Return can be unit-tested: XCUITest's
/// Delete and Return never arrive on the iPad simulator. The same rules are in the Android app's HardwareKeys.kt.
enum HardwareKeys {
    /// Picking a word, or planning three.
    enum Entry: Equatable { case type(Character), erase, submit, rowUp, rowDown, nothing }

    static func entry(_ key: KeyCatcher.Key, ready: Bool) -> Entry {
        switch key {
        case .letter(let c): return .type(c)
        case .erase: return .erase
        case .enter: return ready ? .submit : .nothing
        case .up: return .rowUp
        case .down: return .rowDown
        case .escape: return .nothing
        }
    }

    /// The fight. A letter jabs, or fills a blank once the knockout is open. Return opens the knockout, and throws it once
    /// every blank is filled; Escape closes it. Nothing happens out of turn, or for a letter whose key is off.
    enum Fight: Equatable { case jab(Character), fill(Character), erase, open, throwIt, close, nothing }

    static func fight(_ key: KeyCatcher.Key, myTurn: Bool, solving: Bool, full: Bool, keyOff: (Character) -> Bool) -> Fight {
        guard myTurn else { return .nothing }
        switch key {
        case .letter(let c): return solving ? .fill(c) : (keyOff(c) ? .nothing : .jab(c))
        case .erase: return solving ? .erase : .nothing
        case .enter: return solving ? (full ? .throwIt : .nothing) : .open
        case .escape: return solving ? .close : .nothing
        case .up, .down: return .nothing
        }
    }
}
