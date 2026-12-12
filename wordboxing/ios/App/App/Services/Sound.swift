import AVFoundation

/// Word Boxing's few sounds, made on the phone (no audio files): the bell, a jab landing, a whiff, the knockout. They
/// follow the ring/silent switch (ambient audio), can be turned off in the menu, and the tap test turns them off with
/// -WordBoxingSilent so a build Mac stays quiet.
@MainActor
final class Sound {
    static let shared = Sound()

    var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "wordboxingSound") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "wordboxingSound") }
    }

    private let silenced = ProcessInfo.processInfo.arguments.contains("-WordBoxingSilent")
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var ready = false
    private var cache: [String: AVAudioPCMBuffer] = [:]

    private init() {}

    private func start() -> Bool {
        guard enabled, !silenced else { return false }
        if ready { return true }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.6
        do { try engine.start(); player.play(); ready = true } catch { return false }
        return true
    }

    /// The bell: two bright rings.
    func bell() { play("bell") { t in Self.ring(t, 1568) + Self.ring(t - 0.22, 1568) } }
    /// A jab landing: a short, low punch.
    func hit() { play("hit", length: 0.18) { t in Self.thump(t) } }
    /// A miss: a breath of noise.
    func whiff() { play("whiff", length: 0.22) { t in Double.random(in: -1...1) * 0.25 * sin(.pi * min(1, t / 0.22)) } }
    /// Their hit on your word: two lower punches.
    func taken() { play("taken", length: 0.3) { t in 0.8 * (Self.thump(t, f: 70) + Self.thump(t - 0.1, f: 60)) } }
    /// The knockout: a punch and a rising fanfare.
    func knockout() {
        play("ko", length: 1.1) { t in
            Self.thump(t) + [523.0, 659, 784, 1047].enumerated().reduce(0) { s, n in s + 0.22 * Self.tone(t - 0.15 - Double(n.offset) * 0.11, n.element, 0.5) }
        }
    }
    /// A lost round.
    func down() { play("down", length: 0.6) { t in 0.3 * Self.tone(t, 220 - 60 * t, 0.6) } }

    private func play(_ name: String, length: Double = 0.8, _ wave: (Double) -> Double) {
        guard start() else { return }
        let buf: AVAudioPCMBuffer
        if let b = cache[name] { buf = b } else {
            let n = AVAudioFrameCount(length * format.sampleRate)
            guard let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: n) else { return }
            b.frameLength = n
            let data = b.floatChannelData![0]
            for i in 0..<Int(n) { data[i] = Float(max(-1, min(1, wave(Double(i) / format.sampleRate)))) }
            cache[name] = b
            buf = b
        }
        player.scheduleBuffer(buf, at: nil, options: .interrupts)
        if !player.isPlaying { player.play() }
    }

    private static func tone(_ t: Double, _ f: Double, _ len: Double) -> Double {
        guard t >= 0, t < len else { return 0 }
        return sin(2 * .pi * f * t) * exp(-4 * t / len)
    }
    private static func ring(_ t: Double, _ f: Double) -> Double {
        guard t >= 0 else { return 0 }
        return 0.35 * (sin(2 * .pi * f * t) + 0.4 * sin(2 * .pi * f * 2.76 * t)) * exp(-6 * t)
    }
    private static func thump(_ t: Double, f: Double = 90) -> Double {
        guard t >= 0, t < 0.18 else { return 0 }
        return 0.9 * sin(2 * .pi * f * t * (1 - t * 2)) * exp(-22 * t) + Double.random(in: -0.15...0.15) * exp(-60 * t)
    }
}
