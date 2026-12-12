import CoreHaptics
import UIKit

/// Every vibration Parity makes, in one place. The shared Game Shelf vocabulary (select, place, nudge, solved, win),
/// plus Parity's own: lifting a tile, the detent over a square it can take, the bump when it springs back, and the
/// crisp-or-flat tick that says whether a move took you closer to home.
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "parityHaptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "parityHaptics") }
    }

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notice = UINotificationFeedbackGenerator()
    private var engine: CHHapticEngine?

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    func prepare() { guard enabled else { return }; selection.prepare(); light.prepare(); rigid.prepare(); soft.prepare() }

    /// Picking up a tile, or tapping to pick it.
    func lift() { guard enabled else { return }; light.impactOccurred(intensity: 0.7) }
    /// Dragging over a square the tile can take.
    func detent() { guard enabled else { return }; selection.selectionChanged() }
    /// Let go somewhere it can't go: it springs back.
    func bump() { guard enabled else { return }; heavy.impactOccurred(intensity: 0.45) }
    /// A tile with nowhere to go, or a tap that does nothing yet.
    func nudge() { guard enabled else { return }; soft.impactOccurred(intensity: 0.4) }
    /// A move that took you closer to home: crisp and bright.
    func closer() { guard enabled else { return }; rigid.impactOccurred(intensity: 0.9) }
    /// A move that took you further away: flat and dull.
    func further() { guard enabled else { return }; soft.impactOccurred(intensity: 0.55) }
    /// One step along your path (undo, redo).
    func scrub() { guard enabled else { return }; selection.selectionChanged() }
    /// A hint: two quick taps, one per tile.
    func hint() { play([(0, 0.6, 0.6), (0.11, 0.6, 0.6)], fallback: { self.light.impactOccurred() }) }
    /// One tile clicking home in the solve cascade, rising from 1 to 9.
    func homeTick(_ i: Int) { guard enabled else { return }; rigid.impactOccurred(intensity: 0.45 + CGFloat(i) * 0.06) }

    /// Home: a swell, then a bright burst.
    func win() {
        guard enabled else { return }
        guard let engine else { notice.notificationOccurred(.success); return }
        var events: [CHHapticEvent] = [
            CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0, duration: 0.4),
        ]
        for (i, t) in [0.4, 0.5, 0.57, 0.65, 0.77].enumerated() {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(1.0 - Double(i) * 0.12)),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)], relativeTime: t))
        }
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.2), .init(relativeTime: 0.4, value: 1.0)], relativeTime: 0)
        run(engine, events: events, curves: [curve])
    }

    /// The answer finished playing: one soft thump.
    func shown() { guard enabled else { return }; notice.notificationOccurred(.warning) }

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
