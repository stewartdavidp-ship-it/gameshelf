import AVFoundation

/// Reads the quote aloud (hold the quote). No permission needed; nothing leaves the phone.
@MainActor
final class Voice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published private(set) var speaking = false
    private let synth = AVSpeechSynthesizer()

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Debug builds can stay silent (`-QuotleSilent`): the tap test holds the quote on a shared build Mac, and nobody
    /// there should hear it. The state still flips, so the test can see the hold worked.
    private static let silent: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.arguments.contains("-QuotleSilent")
        #else
        return false
        #endif
    }()

    func toggle(_ text: String) {
        if Self.silent { speaking.toggle(); return }
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate); speaking = false; return }
        let u = AVSpeechUtterance(string: text)
        u.rate = AVSpeechUtteranceDefaultSpeechRate * 0.92
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        speaking = true
        Haptics.shared.pick()
        synth.speak(u)
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = false }
    }

    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.speaking = false }
    }
}
