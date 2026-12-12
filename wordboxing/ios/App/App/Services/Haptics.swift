import CoreHaptics
import UIKit

/// Every vibration Word Boxing makes, in one place: the shared Game Shelf vocabulary plus the boxing ones. A jab that
/// lands thumps once per tile, a miss whiffs, their hit on your word double-thuds, the knockout hold tightens as it
/// fills, and the bell rings three quick taps at each round's start.
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "wordboxingHaptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "wordboxingHaptics") }
    }

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notice = UINotificationFeedbackGenerator()
    private var engine: CHHapticEngine?
    private var holdPlayer: CHHapticAdvancedPatternPlayer?

    private init() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { [weak self] in try? self?.engine?.start() }
    }

    func prepare() { guard enabled else { return }; selection.prepare(); heavy.prepare(); soft.prepare(); rigid.prepare() }

    /// A key on the word keyboard.
    func key() { guard enabled else { return }; light.impactOccurred(intensity: 0.6) }
    /// Not a word, or a move that isn't allowed: a dull buzz.
    func nope() { guard enabled else { return }; notice.notificationOccurred(.error) }
    /// A jab that lands: one heavy thump for each tile it uncovered.
    func landed(_ tiles: Int) {
        guard enabled else { return }
        play((0..<max(1, tiles)).map { (Double($0) * 0.12, 1.0, 0.55) }, fallback: { self.heavy.impactOccurred() })
    }
    /// A jab that misses: a soft whiff.
    func whiff() { guard enabled else { return }; soft.impactOccurred(intensity: 0.4) }
    /// Their jab lands on your word: a double thud.
    func hitTaken() { play([(0, 0.9, 0.2), (0.09, 0.7, 0.2)], fallback: { self.heavy.impactOccurred(intensity: 0.8) }) }
    /// Your turn.
    func yourTurn() { guard enabled else { return }; rigid.impactOccurred(intensity: 0.6) }
    /// The bell at a round's start: three quick taps.
    func bell() { play([(0, 0.8, 0.9), (0.1, 0.8, 0.9), (0.2, 0.8, 0.9)], fallback: { self.rigid.impactOccurred() }) }
    /// Losing a round, or a wrong knockout: one low tap.
    func lowTap() { guard enabled else { return }; heavy.impactOccurred(intensity: 0.35) }
    /// A step along a list (picking a level, a row).
    func tick() { guard enabled else { return }; selection.selectionChanged() }

    /// Holding to throw the knockout: a hum that tightens over `duration`.
    func holdStart(duration: Double) {
        guard enabled, let engine else { return }
        let hum = CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.1)], relativeTime: 0, duration: duration)
        let ramp = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.15), .init(relativeTime: duration, value: 1.0)], relativeTime: 0)
        let sharp = CHHapticParameterCurve(parameterID: .hapticSharpnessControl, controlPoints: [
            .init(relativeTime: 0, value: -0.3), .init(relativeTime: duration, value: 0.6)], relativeTime: 0)
        do {
            try engine.start()
            let p = try engine.makeAdvancedPlayer(with: CHHapticPattern(events: [hum], parameterCurves: [ramp, sharp]))
            try p.start(atTime: CHHapticTimeImmediate)
            holdPlayer = p
        } catch {}
    }

    func holdCancel() { try? holdPlayer?.stop(atTime: CHHapticTimeImmediate); holdPlayer = nil }

    /// The hold filled: a hard snap.
    func holdSnap() {
        holdCancel()
        guard enabled else { return }
        rigid.impactOccurred(intensity: 1)
    }

    /// Knockout: a swell, then a bright burst.
    func knockout() {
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
            heavy.impactOccurred()
        }
    }
}
