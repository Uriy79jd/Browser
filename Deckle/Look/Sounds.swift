import AVFoundation
import CoreHaptics
import UIKit

/// A music box that plays from a strip of punched paper, and the sounds of paper itself.
/// Each page you open plays the next few holes of the strip, so browsing slowly plays the tune.
@MainActor
final class Sounds {
    static let shared = Sounds()
    var on = true { didSet { if !on { rest() } } }
    var volume: Float = 0.8 { didSet { engine.mainMixerNode.outputVolume = volume } }

    private struct Bank: @unchecked Sendable { var tine: [AVAudioPCMBuffer] = [], felt: [AVAudioPCMBuffer] = [], drop: [AVAudioPCMBuffer] = [], pad: [AVAudioPCMBuffer] = [] }
    private struct Paperwork: @unchecked Sendable { var takes: [Int: [AVAudioPCMBuffer]] = [:] }

    private let engine = AVAudioEngine(), reverb = AVAudioUnitReverb(), wet = AVAudioMixerNode(), dry = AVAudioMixerNode()
    private var wetPlayers: [AVAudioPlayerNode] = []
    private var dryPlayers: [AVAudioPlayerNode] = []
    private var built = false
    private var turn = 0
    private var banks: [String: Bank] = [:]
    private var work = Paperwork()
    private var current = "", tune = Paper.all[0].tune
    private var hole = UserDefaults.standard.integer(forKey: "hole")
    private var lastStir = Date.distantPast, lastKey = Date.distantPast
    private var bank: Bank? { banks[current] }

    // MARK: Making them

    /// Works out a paper's notes away from the main thread, once each.
    func tune(to paper: Paper) {
        tune = paper.tune
        guard banks[paper.id] == nil else { current = paper.id; return }
        let t = paper.tune, id = paper.id
        Task {
            let made = await Task.detached(priority: .userInitiated) { () -> Bank in
                func hz(_ n: Int) -> Double { 440 * pow(2, Double(t.root + 12 * (n / 5) + t.scale[n % 5] - 69) / 12) }
                return Bank(tine: (0..<16).compactMap { Self.make(2.0, hz($0 + 5), Int(SOUND_TINE)) }, felt: (0..<10).compactMap { Self.make(2.2, hz($0) / 2, Int(SOUND_FELT)) },
                            drop: (0..<10).compactMap { Self.make(0.6, hz($0), Int(SOUND_DROP)) }, pad: [0, 3].compactMap { Self.make(4.5, hz($0) / 2, Int(SOUND_PAD)) })
            }.value
            banks[id] = made
            if Look.shared.paper.id == id { current = id }
            if work.takes.isEmpty {
                work = await Task.detached(priority: .utility) { () -> Paperwork in
                    var w = Paperwork()
                    for (v, len, takes) in [(SOUND_TURN, 0.42, 3), (SOUND_RUSTLE, 0.5, 3), (SOUND_SCRATCH, 0.10, 6), (SOUND_STAMP, 0.36, 1), (SOUND_TEAR, 0.55, 2), (SOUND_CRUMPLE, 0.75, 3), (SOUND_SHRED, 2.2, 1), (SOUND_BRUSH, 0.6, 3)] {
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
        reverb.wetDryMix = 34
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
    private func paper(_ v: Int, _ level: Float, pan: Float = 0) {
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
                play(bank?.tine, k, level * Float.random(in: 0.88...1), Float(i) / Float(max(n.count - 1, 1)) * 0.5 - 0.25)
            }
        }
    }
    /// The next hole in the strip.
    private func strip(_ level: Float) { play(bank?.tine, tune.notes[hole % tune.notes.count], level, .random(in: -0.25...0.25)); hole += 1 }

    func tap() { play(bank?.tine, 10, 0.14) }
    func toggle(_ on: Bool) { notes(on ? [7, 10] : [10, 7], gap: 0.07, level: 0.18) }
    func drop(_ height: Double = .random(in: 0...1), pan: Float = 0) { play(bank?.drop, Int((1 - height) * 8.99), 0.34, pan) }
    func stir(speed: Double, pan: Float) {
        guard Date.now.timeIntervalSince(lastStir) > 0.13 else { return }
        lastStir = .now
        paper(Int(SOUND_BRUSH), Float(min(0.16, 0.05 + speed * 1.2)), pan: pan)
    }
    func key() {
        guard Look.shared.typing, Date.now.timeIntervalSince(lastKey) > 0.05 else { return }
        lastKey = .now
        paper(Int(SOUND_SCRATCH), .random(in: 0.09...0.15), pan: .random(in: -0.2...0.2))
    }
    func page() { paper(Int(SOUND_TURN), 0.34) }
    func rustle() { paper(Int(SOUND_RUSTLE), 0.26) }
    func stamp() { paper(Int(SOUND_STAMP), 0.62); notes([7, 12], gap: 0.09, level: 0.16, after: 0.13) }
    func tear() { paper(Int(SOUND_TEAR), 0.40) }
    func crumple() { paper(Int(SOUND_CRUMPLE), 0.50); play(bank?.felt, 1, 0.16) }
    func shred() { paper(Int(SOUND_SHRED), 0.46); notes([9, 7, 5, 4, 2, 0], gap: 0.27, level: 0.16, after: 0.3) }
    func depart() { drop(0.7); play(bank?.felt, [0, 2, 4].randomElement()!, 0.24); strip(0.24) }
    func step() { strip(0.24) }
    func arrive() { strip(0.26); play(bank?.felt, 5, 0.18); rustleSoft() }
    private func rustleSoft() { paper(Int(SOUND_RUSTLE), 0.10) }
    func lost() { notes([4, 2, 1], gap: 0.2, level: 0.24) }
    func fold() { paper(Int(SOUND_TURN), 0.30); notes([4, 7, 9], gap: 0.1, level: 0.18, after: 0.18) }
    func bloom() { play(bank?.pad, 0, 0.34); notes([0, 2, 4, 5, 7, 9, 12], gap: 0.12, level: 0.26, after: 0.1) }
    func change() { play(bank?.pad, 1, 0.24); drop(0.5); notes(Array(tune.notes.prefix(5)), gap: 0.13, level: 0.26, after: 0.12) }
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
    func crumple() { beats((0..<9).map { (Double($0) * 0.055 + .random(in: 0...0.03), Float.random(in: 0.2...0.7), Float.random(in: 0.5...0.9)) }) }
    func shred() { beats((0..<40).map { (Double($0) * 0.045, 0.26, 0.75) }) }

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
