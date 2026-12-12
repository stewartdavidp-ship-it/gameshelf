import CoreHaptics
import UIKit

/// Game Shelf's vibrations, in the same vocabulary as the games (slate/ios/App/App/Services/Haptics.swift).
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "haptics") }
    }

    private let selection = UISelectionFeedbackGenerator()
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let notice = UINotificationFeedbackGenerator()
    private var engine: CHHapticEngine?

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    /// A tab, a chip, a switch.
    func select() { guard enabled else { return }; selection.selectionChanged() }
    /// A spine lighting up as a new result arrives: one soft tick each, a little stronger each time.
    func arrived(_ i: Int) { guard enabled else { return }; soft.impactOccurred(intensity: min(1, 0.45 + CGFloat(i) * 0.15)) }
    /// A result pasted in.
    func logged() { guard enabled else { return }; notice.notificationOccurred(.success) }
    /// Nothing in what was pasted could be read.
    func nothing() { guard enabled else { return }; notice.notificationOccurred(.warning) }

    /// A streak milestone (7, 14, 30 …) or the whole shelf done: a swell and three rising taps.
    func milestone() {
        guard enabled else { return }
        guard let engine else { notice.notificationOccurred(.success); return }
        var events = [CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.45),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0, duration: 0.35)]
        for (i, t) in [0.36, 0.46, 0.56].enumerated() {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(0.6 + Double(i) * 0.2)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.7)], relativeTime: t))
        }
        do {
            try engine.start()
            try engine.makePlayer(with: CHHapticPattern(events: events, parameterCurves: [])).start(atTime: CHHapticTimeImmediate)
        } catch {
            notice.notificationOccurred(.success)
        }
    }
}
