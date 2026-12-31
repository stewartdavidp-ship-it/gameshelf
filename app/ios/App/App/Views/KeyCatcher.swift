import SwiftUI
import UIKit

/// Keys from a hardware keyboard (an iPad's, mostly) for the lists: arrows and Tab move, Return opens, Escape goes back.
///
/// Slate's KeyCatcher, for a list: a small UIKit view takes first responder, because SwiftUI's own focus never reached it
/// on the iPad simulator. A list app needs two things more. Tab and the arrows are key commands with priority over the
/// system, which otherwise uses them to move its own focus ring; and the view never takes over from a text field, so
/// typing in Discover's search box goes to the search box. It lets go while a sheet is up, so the sheet hears Escape.
struct KeyCatcher: UIViewRepresentable {
    var active: Bool
    var onKey: (HubKey) -> Void

    func makeUIView(context: Context) -> CatcherView {
        let view = CatcherView()
        view.onKey = onKey
        view.active = active
        return view
    }

    func updateUIView(_ view: CatcherView, context: Context) {
        view.onKey = onKey
        view.active = active
        DispatchQueue.main.async { view.claim() }
    }

    /// For a sheet that UIKit puts up (the name card): lets go of the keys, and takes them back once it has closed.
    static func release() { NotificationCenter.default.post(name: CatcherView.letGo, object: nil) }
    static func wake() { NotificationCenter.default.post(name: CatcherView.takeBack, object: nil) }

    final class CatcherView: UIView {
        static let letGo = Notification.Name("KeyCatcher.release"), takeBack = Notification.Name("KeyCatcher.wake")
        var onKey: ((HubKey) -> Void)?
        var active = true
        private var held = false
        private var typing = false
        private var heard = ""

        override init(frame: CGRect) {
            super.init(frame: frame)
            let center = NotificationCenter.default
            center.addObserver(self, selector: #selector(stopListening), name: Self.letGo, object: nil)
            center.addObserver(self, selector: #selector(listenAgain), name: Self.takeBack, object: nil)
            center.addObserver(self, selector: #selector(typingBegan), name: UITextField.textDidBeginEditingNotification, object: nil)
            center.addObserver(self, selector: #selector(typingEnded), name: UITextField.textDidEndEditingNotification, object: nil)
        }
        required init?(coder: NSCoder) { fatalError("not used") }

        #if DEBUG
        /// -GSKeyProbe (UI tests only): what this view last heard, as an accessibility element "key-catcher", so a failing
        /// keyboard test can tell "no key arrived" from "no focus".
        private let probe = ProcessInfo.processInfo.arguments.contains("-GSKeyProbe")
        private func report() {
            guard probe else { return }
            isAccessibilityElement = active
            accessibilityIdentifier = "key-catcher"
            accessibilityLabel = "key catcher"
            accessibilityValue = "first responder \(isFirstResponder ? "yes" : "no"), key window \(window?.isKeyWindow == true ? "yes" : "no"), heard [\(heard)]\(corner)"
        }
        /// UIKit's own measure of the window's buttons, to check what the lists are told against.
        private var corner: String {
            guard #available(iOS 26.0, *), let window else { return "" }
            return ", window buttons \(window.edgeInsets(for: .safeArea(cornerAdaptation: .horizontal)).left)"
        }
        override func layoutSubviews() { super.layoutSubviews(); report() }
        #else
        private func report() {}
        #endif

        override var canBecomeFirstResponder: Bool { true }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            DispatchQueue.main.async { self.claim() }
        }

        // Not named "release": to Objective-C that's the memory call every object has, and replacing it crashes the app.
        @objc private func stopListening() { held = true; claim() }
        @objc private func listenAgain() {
            held = false
            DispatchQueue.main.async { self.claim() }
        }

        @objc private func typingBegan() { typing = true }
        /// Done typing in the search box: the arrows move the list again.
        @objc private func typingEnded() {
            typing = false
            DispatchQueue.main.async { self.claim() }
        }

        /// First responder while its list is in front; never while a sheet is up or something is being typed.
        func claim() {
            defer { report() }
            guard let window else { return }
            guard active, !held else {
                if isFirstResponder { resignFirstResponder() }
                return
            }
            if !isFirstResponder, !typing, !(window.keyboardOwner is UITextInput) { becomeFirstResponder() }
        }

        private static let keys: [(input: String, shift: Bool, key: HubKey)] = [
            (UIKeyCommand.inputUpArrow, false, .up), (UIKeyCommand.inputDownArrow, false, .down),
            (UIKeyCommand.inputLeftArrow, false, .left), (UIKeyCommand.inputRightArrow, false, .right),
            ("\t", false, .next), ("\t", true, .previous), ("\r", false, .enter), (UIKeyCommand.inputEscape, false, .escape),
        ]

        override var keyCommands: [UIKeyCommand]? {
            guard active, !held else { return nil }
            return Self.keys.map { k in
                let command = UIKeyCommand(input: k.input, modifierFlags: k.shift ? .shift : [], action: #selector(heardKey))
                command.wantsPriorityOverSystemBehavior = true
                return command
            }
        }

        @objc private func heardKey(_ command: UIKeyCommand) {
            let shift = command.modifierFlags.contains(.shift)
            guard let k = Self.keys.first(where: { $0.input == command.input && $0.shift == shift }) else { return }
            heard += "\(k.key) "
            onKey?(k.key)
            report()
        }
    }
}

private extension UIView {
    /// The view under this one that has the keyboard, if any.
    var keyboardOwner: UIView? {
        // The innermost one: a search bar says it's first responder whenever the text field inside it is.
        for v in subviews { if let r = v.keyboardOwner { return r } }
        return isFirstResponder ? self : nil
    }
}
