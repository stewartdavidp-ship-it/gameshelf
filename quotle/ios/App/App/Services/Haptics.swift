import CoreHaptics
import UIKit

/// Every vibration Quotle makes, in one place, so each game in the shelf can share the same vocabulary.
@MainActor
final class Haptics {
    static let shared = Haptics()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "quotleHaptics") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "quotleHaptics") }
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

    /// Moving through the list of people, or a tab.
    func select() { guard enabled else { return }; selection.selectionChanged() }
    /// Picking a person to guess.
    func pick() { guard enabled else { return }; light.impactOccurred(intensity: 0.85) }
    /// A tap that does nothing yet.
    func nudge() { guard enabled else { return }; soft.impactOccurred(intensity: 0.4) }
    /// The hold-to-spend ring filling: a faint tick at each third.
    func charge(_ step: Int) { guard enabled else { return }; soft.impactOccurred(intensity: 0.3 + 0.2 * CGFloat(step)) }
    /// A quill spent.
    func spend() { guard enabled else { return }; rigid.impactOccurred(intensity: 1) }
    /// One word of the quote inking in.
    func tick(_ i: Int) { guard enabled else { return }; soft.impactOccurred(intensity: max(0.25, 0.55 - CGFloat(i) * 0.015)) }
    /// A clue tile turning over: a solid thump when it matches, a light tap when it doesn't.
    func clue(_ match: Bool) {
        guard enabled else { return }
        if match { rigid.impactOccurred(intensity: 0.9) } else { light.impactOccurred(intensity: 0.45) }
    }
    /// A wrong guess.
    func wrong() { guard enabled else { return }; notice.notificationOccurred(.error) }

    /// "Popular mix-up!": two knocks, like at a door.
    func mixup() {
        play([(0, 0.9, 0.9), (0.16, 0.9, 0.9)], fallback: { self.notice.notificationOccurred(.warning) })
    }

    /// The right person: a swell, then a bright burst (a first-try win adds a second one).
    func win(firstTry: Bool = false) {
        guard enabled else { return }
        guard let engine else { notice.notificationOccurred(.success); return }
        var events: [CHHapticEvent] = [
            CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.5),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0, duration: 0.45),
        ]
        let taps = firstTry ? [0.45, 0.55, 0.62, 0.7, 0.82, 1.0, 1.06, 1.12] : [0.45, 0.55, 0.62, 0.7, 0.82]
        for (i, t) in taps.enumerated() {
            events.append(CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(max(0.4, 1.0 - Double(i % 5) * 0.12))),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.8)], relativeTime: t))
        }
        let curve = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 0.2), .init(relativeTime: 0.45, value: 1.0)], relativeTime: 0)
        run(engine, events: events, curves: [curve])
    }

    /// The game is lost: one low buzz.
    func lose() {
        play([(0, 0.9, 0.1), (0.05, 0.7, 0.05), (0.1, 0.5, 0.05)], fallback: { self.notice.notificationOccurred(.error) })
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
