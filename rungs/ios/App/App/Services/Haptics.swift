import CoreHaptics
import UIKit

/// Every vibration Rungs makes, in one place, so each game in the shelf can share the same vocabulary.
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "rungsHaptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "rungsHaptics") }
    }

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let softGen = UIImpactFeedbackGenerator(style: .soft)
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

    /// A word picked up (tapped or lifted to drag).
    func select() { guard enabled else { return }; selection.selectionChanged() }
    /// A pair landing on a rung: a solid clack.
    func land() { guard enabled else { return }; rigid.impactOccurred(intensity: 0.9) }
    /// A lifted rung passing another, like a detent.
    func detent() { guard enabled else { return }; selection.selectionChanged() }
    /// A rung taken apart, or words flipped.
    func soft() { guard enabled else { return }; light.impactOccurred(intensity: 0.6) }
    /// A tap that can't do anything yet.
    func nudge() { guard enabled else { return }; self.softGen.impactOccurred(intensity: 0.4) }
    /// The hold-to-hint ring filling: a faint tick at each third.
    func charge(_ step: Int) { guard enabled else { return }; softGen.impactOccurred(intensity: 0.3 + 0.2 * CGFloat(step)) }
    /// The hint landing.
    func reveal() { guard enabled else { return }; rigid.impactOccurred(intensity: 1) }

    /// Climbing: one firm tap per right pair, a little stronger each rung up.
    func rungRight(_ rung: Int) {
        guard enabled else { return }
        rigid.impactOccurred(intensity: min(1, 0.55 + 0.15 * CGFloat(rung)))
    }

    /// Climbing: a wrong pair cracks with a sharp double buzz.
    func rungWrong() {
        play([(0, 1.0, 1.0), (0.09, 0.8, 0.9)], fallback: { self.notice.notificationOccurred(.error) })
    }

    /// All pairs right but not the order: a short warning.
    func notYet() { guard enabled else { return }; notice.notificationOccurred(.warning) }

    /// The hidden ladder named: a bright double tap.
    func named() {
        play([(0, 0.8, 0.9), (0.1, 1.0, 1.0)], fallback: { self.notice.notificationOccurred(.success) })
    }

    /// A wrong ladder guess (free).
    func wrong() { guard enabled else { return }; notice.notificationOccurred(.error) }

    /// Climbed: a rising run of taps up the ladder, then a long swell.
    func win() {
        guard enabled else { return }
        guard let engine else { notice.notificationOccurred(.success); return }
        var events: [CHHapticEvent] = []
        for (i, t) in [0.0, 0.12, 0.24, 0.36].enumerated() {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(0.55 + Double(i) * 0.15)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(0.4 + Double(i) * 0.15))], relativeTime: t))
        }
        events.append(CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.7),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.3)], relativeTime: 0.5, duration: 0.5))
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0.5, value: 1.0), .init(relativeTime: 1.0, value: 0.1)], relativeTime: 0)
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
