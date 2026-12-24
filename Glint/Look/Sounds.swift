import AVFoundation
import CoreHaptics
import UIKit

/// A row of tuned glasses, and the sounds of glass itself.
/// Each page you open plays the next few notes of the tune, so browsing slowly plays it through.
@MainActor
final class Sounds {
    static let shared = Sounds()
    var on = true { didSet { if !on { rest() } } }
    var volume: Float = 0.8 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private struct Bank: @unchecked Sendable { var bell: [AVAudioPCMBuffer] = [], rim: [AVAudioPCMBuffer] = [], bead: [AVAudioPCMBuffer] = [], pad: [AVAudioPCMBuffer] = [] }
    private struct Cabinet: @unchecked Sendable { var takes: [Int: [AVAudioPCMBuffer]] = [:] }

    private let engine = AVAudioEngine(), reverb = AVAudioUnitReverb(), wet = AVAudioMixerNode(), dry = AVAudioMixerNode()
    private var wetPlayers: [AVAudioPlayerNode] = []
    private var dryPlayers: [AVAudioPlayerNode] = []
    private var built = false
    private var turn = 0
    private var banks: [String: Bank] = [:]
    private var work = Cabinet()
    private var current = "", tune = Pane.all[0].tune
    private var hole = UserDefaults.standard.integer(forKey: "hole")
    private var lastStir = Date.distantPast, lastKey = Date.distantPast
    private var bank: Bank? { banks[current] }

    // MARK: Making them

    /// Works out a glass's notes away from the main thread, once each.
    func tune(to pane: Pane) {
        tune = pane.tune
        guard banks[pane.id] == nil else { current = pane.id; return }
        let t = pane.tune, id = pane.id
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> Bank in
                func hz(_ n: Int) -> Double { 440 * pow(2, Double(t.root + 12 * (n / 5) + t.scale[n % 5] - 69) / 12) }
                return Bank(bell: (0..<16).compactMap { Self.make(2.4, hz($0 + 5), Int(SOUND_BELL)) }, rim: (0..<10).compactMap { Self.make(2.0, hz($0), Int(SOUND_RIM)) },
                            bead: (0..<10).compactMap { Self.make(0.7, hz($0 + 5), Int(SOUND_BEAD)) }, pad: [0, 3].compactMap { Self.make(4.5, hz($0) / 2, Int(SOUND_PAD)) })
            }.value
            banks[id] = made
            if Look.shared.pane.id == id { current = id }
            if work.takes.isEmpty {
                work = await Task.detached(priority: .utility) { () -> Cabinet in
                    var w = Cabinet()
                    for (v, len, takes) in [(SOUND_SLIDE, 0.42, 3), (SOUND_CHIME, 0.8, 3), (SOUND_TICK, 0.08, 6), (SOUND_SET, 0.5, 1), (SOUND_CHIP, 0.6, 3), (SOUND_BREAK, 1.3, 3), (SOUND_SHOWER, 3.0, 1), (SOUND_RUB, 0.6, 3)] {
                        w.takes[Int(v)] = (0..<takes).compactMap { Self.make(len, 0, Int(v), $0) }
                    }
                    return w
                }.value
            }
        }
    }

    nonisolated private static func make(_ seconds: Double, _ hz: Double, _ voice: Int, _ take: Int = 0) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(seconds * 44_100)
        guard let f = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1), let b = AVAudioPCMBuffer(pcmFormat: f, frameCapacity: frames), let data = b.floatChannelData else { return nil }
        b.frameLength = frames
        sound_render(data[0], Int32(frames), 44_100, hz, Int32(voice), Int32(take))
        return b
    }

    private func build() {
        built = true
        // Ambient: follows the silent switch and leaves music from other apps playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        let mono = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1), stereo = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 40
        [wet, dry, reverb].forEach(engine.attach)
        for i in 0..<20 {
            let p = AVAudioPlayerNode()
            engine.attach(p); engine.connect(p, to: i < 14 ? wet : dry, format: mono)
            if i < 14 { wetPlayers.append(p) } else { dryPlayers.append(p) }
        }
        engine.connect(wet, to: reverb, format: stereo)
        engine.connect(reverb, to: engine.mainMixerNode, format: stereo)
        engine.connect(dry, to: engine.mainMixerNode, format: stereo)
        engine.mainMixerNode.outputVolume = volume
    }

    private func play(_ b: [AVAudioPCMBuffer]?, _ i: Int, _ level: Float, _ pan: Float = 0, dry: Bool = false) {
        guard on, let b, b.indices.contains(i), !Demo.on else { return }
        if !built { build() }
        if !engine.isRunning { do { try engine.start() } catch { return } }
        let set = dry ? dryPlayers : wetPlayers, p = set[turn % set.count]
        turn += 1
        p.stop(); p.volume = level; p.pan = pan
        p.scheduleBuffer(b[i], completionHandler: nil)
        p.play()
    }
    private func glass(_ v: Int, _ level: Float, pan: Float = 0) {
        guard let t = work.takes[v], !t.isEmpty else { return }
        play(t, Int.random(in: 0..<t.count), level, pan, dry: true)
    }
    func rest() { guard built, engine.isRunning else { return }; (wetPlayers + dryPlayers).forEach { $0.stop() }; engine.pause() }

    // MARK: Playing them

    private func notes(_ n: [Int], gap: Double, level: Float, after: Double = 0) {
        guard on else { return }
        Task {
            if after > 0 { try? await Task.sleep(for: .seconds(after)) }
            for (i, k) in n.enumerated() {
                if i > 0 { try? await Task.sleep(for: .seconds(gap)) }
                play(bank?.bell, k, level * Float.random(in: 0.88...1), Float(i) / Float(max(n.count - 1, 1)) * 0.5 - 0.25)
            }
        }
    }
    /// The next note of the tune.
    private func strip(_ level: Float) { play(bank?.bell, tune.notes[hole % tune.notes.count], level, .random(in: -0.25...0.25)); hole += 1 }

    func tap() { play(bank?.bell, 10, 0.14) }
    func toggle(_ on: Bool) { notes(on ? [7, 10] : [10, 7], gap: 0.07, level: 0.18) }
    func drop(_ height: Double = .random(in: 0...1), pan: Float = 0) { play(bank?.bead, Int((1 - max(0, min(1, height))) * 8.99), 0.26, pan) }
    func stir(speed: Double, pan: Float) {
        guard Date.now.timeIntervalSince(lastStir) > 0.13 else { return }
        lastStir = .now
        glass(Int(SOUND_RUB), Float(min(0.16, 0.05 + speed * 1.2)), pan: pan)
    }
    func key() {
        guard Look.shared.typing, Date.now.timeIntervalSince(lastKey) > 0.05 else { return }
        lastKey = .now
        glass(Int(SOUND_TICK), .random(in: 0.09...0.15), pan: .random(in: -0.2...0.2))
    }
    // The browser says what happened; here is what it sounds like in glass.
    func page() { glass(Int(SOUND_SLIDE), 0.30) }
    func rustle() { glass(Int(SOUND_CHIME), 0.16) }
    func stamp() { glass(Int(SOUND_SET), 0.44); notes([7, 12], gap: 0.09, level: 0.15, after: 0.10) }
    func tear() { glass(Int(SOUND_CHIP), 0.26) }
    func crumple() { glass(Int(SOUND_BREAK), 0.36) }
    func shred() { glass(Int(SOUND_SHOWER), 0.44) }
    func clear() { notes([4, 7, 9, 12], gap: 0.14, level: 0.22); play(bank?.pad, 0, 0.22) }
    func depart() { drop(0.7); play(bank?.rim, [0, 2, 4].randomElement()!, 0.17); strip(0.22) }
    func step() { strip(0.20) }
    func arrive() { strip(0.24); play(bank?.rim, 5, 0.13) }
    func lost() { notes([4, 2, 1], gap: 0.2, level: 0.22); play(bank?.rim, 0, 0.14) }
    func fold() { play(bank?.rim, 2, 0.18); notes([4, 7, 9], gap: 0.12, level: 0.18, after: 0.22) }
    func bloom() { play(bank?.pad, 0, 0.36); notes([0, 2, 4, 5, 7, 9, 12], gap: 0.13, level: 0.24, after: 0.1) }
    func change() { play(bank?.pad, 1, 0.22); drop(0.5); notes(Array(tune.notes.prefix(5)), gap: 0.13, level: 0.24, after: 0.12) }
    func remember() { UserDefaults.standard.set(hole % 10_000, forKey: "hole") }
}

@MainActor
final class Touch {
    static let shared = Touch()
    private var engine: CHHapticEngine?
    private let pick = UISelectionFeedbackGenerator()

    func tick() { if Look.shared.haptics { pick.selectionChanged() } }
    func soft() { beats([(0, 0.40, 0.2)]) }
    func thud() { beats([(0, 0.95, 0.25), (0.11, 0.25, 0.6)]) }
    func arrive() { beats([(0, 0.30, 0.2), (0.09, 0.5, 0.3)]) }
    func crumple() {
        var b: [(Double, Float, Float)] = [(0, 0.5, 0.9), (0.11, 1, 0.7)]
        for i in 0..<9 { b.append((0.16 + Double(i) * 0.05 + Double.random(in: 0...0.03), Float.random(in: 0.12...0.45), Float.random(in: 0.7...1))) }
        beats(b)
    }
    func shred() {
        var b: [(Double, Float, Float)] = [(0, 0.6, 0.9), (0.30, 1, 0.4)]
        for i in 0..<26 { let k = Double(i) / 26; b.append((0.36 + pow(k, 1.4) * 1.5, Float.random(in: 0.10...0.5) * Float(1 - k * 0.75), Float.random(in: 0.7...1))) }
        beats(b)
    }

    private func beats(_ b: [(Double, Float, Float)]) {
        guard Look.shared.haptics, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            if engine == nil { engine = try CHHapticEngine(); engine?.isAutoShutdownEnabled = true }
            try engine?.start()
            let events = b.map { CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: $0.1), .init(parameterID: .hapticSharpness, value: $0.2)], relativeTime: $0.0) }
            try engine?.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: 0)
        } catch { engine = nil }
    }
}
