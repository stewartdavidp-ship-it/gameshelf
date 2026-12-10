import CoreHaptics
import UIKit

/// Every vibration Slate makes, in one place, so each game in the shelf can share the same vocabulary.
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "slateHaptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "slateHaptics") }
    }

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let notice = UINotificationFeedbackGenerator()
    private var engine: CHHapticEngine?

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    func prepare() { guard enabled else { return }; selection.prepare(); light.prepare(); rigid.prepare() }

    /// Picking a square.
    func select() { guard enabled else { return }; selection.selectionChanged() }
    /// Putting a letter in a square.
    func place() { guard enabled else { return }; light.impactOccurred(intensity: 0.85) }
    /// A tap that does nothing yet (no square picked).
    func nudge() { guard enabled else { return }; soft.impactOccurred(intensity: 0.4) }
    /// The hold-to-reveal ring filling: a faint tick at each third.
    func charge(_ step: Int) { guard enabled else { return }; soft.impactOccurred(intensity: 0.3 + 0.2 * CGFloat(step)) }
    /// The reveal landing.
    func reveal() { guard enabled else { return }; rigid.impactOccurred(intensity: 1) }
    /// One free letter chalking in (the ripple after a solve or a reveal).
    func tick(_ i: Int) { guard enabled else { return }; soft.impactOccurred(intensity: max(0.35, 0.8 - CGFloat(i) * 0.05)) }
    /// Not a word: no penalty.
    func notAWord() { guard enabled else { return }; notice.notificationOccurred(.warning) }
    /// A wrong real word: +1.
    func wrong() { guard enabled else { return }; notice.notificationOccurred(.error) }

    /// A solved word: three quick rising taps.
    func solved() {
        play([(0, 0.5, 0.5), (0.07, 0.7, 0.6), (0.14, 1.0, 0.8)], fallback: { self.notice.notificationOccurred(.success) })
    }

    /// All eight solved: a swell, then a bright burst.
    func win() {
        guard enabled else { return }
        guard let engine else { notice.notificationOccurred(.success); return }
        var events: [CHHapticEvent] = [
            CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0, duration: 0.45),
        ]
        for (i, t) in [0.45, 0.55, 0.62, 0.7, 0.82].enumerated() {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(1.0 - Double(i) * 0.12)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)], relativeTime: t))
        }
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.2), .init(relativeTime: 0.45, value: 1.0)], relativeTime: 0)
        run(engine, events: events, curves: [curve])
    }

    /// The game is lost: two low thumps.
    func lose() {
        play([(0, 0.9, 0.1), (0.22, 0.6, 0.05)], fallback: { self.notice.notificationOccurred(.error) })
    }

    private func play(_ taps: [(TimeInterval, Float, Float)], fallback: @escaping () -> Void) {
        guard enabled else { return }
        guard let engine else { fallback(); return }
        let events = taps.map { t, i, s in
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: i),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: s)], relativeTime: t)
        }
        run(engine, events: events, curves: [])
    }

    private func run(_ engine: CHHapticEngine, events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            notice.notificationOccurred(.success)
        }
    }
}
