import AVFoundation
import CoreHaptics
import UIKit

/// Soft harp and glass in a large room. Each world has its own key, and every scale is pentatonic, so any two notes sound right together.
@MainActor
final class Sounds {
    static let shared = Sounds()
    var isOn = true { didSet { if !isOn { sleep() } } }
    var volume: Float = 0.8 { didSet { if built { engine.mainMixerNode.outputVolume = volume } } }

    static let count = 16
    private struct Bank: @unchecked Sendable { var harp: [AVAudioPCMBuffer] = [], glass: [AVAudioPCMBuffer] = [], bloom: [AVAudioPCMBuffer] = [], air: [AVAudioPCMBuffer] = [], wood: [AVAudioPCMBuffer] = [] }

    private let engine = AVAudioEngine()
    private let mix = AVAudioMixerNode(), reverb = AVAudioUnitReverb()
    private var players: [AVAudioPlayerNode] = []
    private var built = false, turn = 0
    private var banks: [String: Bank] = [:], making: Set<String> = []
    private var last = Date.distantPast, lastKey = Date.distantPast
    private var bank: Bank? { banks[Style.shared.world.id] ?? banks.values.first }
    private var main: [AVAudioPCMBuffer]? { Style.shared.glassy ? bank?.glass : bank?.harp }

    // MARK: What the app plays

    /// One note under a finger. `height` runs from 0 (low) to 1 (high).
    func pluck(_ height: Double, volume: Float = 0.4, pan: Float = 0) {
        guard Date.now.timeIntervalSince(last) > 0.06 else { return }
        last = .now
        play(main, min(max(Int((height * Double(Self.count - 1)).rounded()), 0), Self.count - 1), volume, pan)
    }
    func phrase(_ notes: [Int], glass: Bool = false, volume: Float = 0.36, gap: Double = 0.09, after: Double = 0) {
        guard isOn else { return }
        Task {
            if after > 0 { try? await Task.sleep(for: .seconds(after)) }
            for (i, n) in notes.enumerated() {
                if i > 0 { try? await Task.sleep(for: .seconds(gap)) }
                play(glass ? bank?.glass : main, n, volume, Float(i) / Float(max(notes.count - 1, 1)) * 0.6 - 0.3)
            }
        }
    }
    private func bloom(_ i: Int, _ volume: Float) { play(bank?.bloom, i, volume, 0) }

    func tap() { phrase([10], glass: true, volume: 0.17) }
    func toggle(_ on: Bool) { phrase(on ? [9, 12] : [12, 9], glass: true, volume: 0.2, gap: 0.07) }
    func open() { phrase([5, 7, 10], volume: 0.28) }
    func close() { phrase([9, 7, 5], volume: 0.2) }
    func keep() { phrase([9, 11, 14], glass: true, volume: 0.32, gap: 0.08) }
    func key() {
        guard Style.shared.typing, Date.now.timeIntervalSince(lastKey) > 0.09 else { return }
        lastKey = .now
        play(bank?.glass, [10, 12, 9, 13, 11, 14].randomElement()!, 0.07, .random(in: -0.35...0.35))
    }
    /// Setting off for a page, one note for each stretch of the way, and arriving.
    func depart() { play(bank?.air, 0, 0.16, 0); bloom(0, 0.20); phrase([0, 5, 7], volume: 0.30, gap: 0.10) }
    func step(_ progress: Double) { play(main, min(5 + Int(progress * 9), 14), 0.20, Float(progress) * 0.8 - 0.4) }
    func arrive() { play(bank?.air, 0, 0.12, 0); phrase([10, 12, 15], glass: true, volume: 0.30, gap: 0.10) }
    func lost() { phrase([7, 5, 3], volume: 0.30, gap: 0.2) }
    func world() { bloom(1, 0.34); phrase([5, 7, 9, 12], volume: 0.34, gap: 0.12) }
    func wake() { bloom(0, 0.55); phrase([0, 5, 7, 9, 10, 12, 15], volume: 0.42, gap: 0.11) }
    func sweep() { play(bank?.air, 0, 0.12, 0) }

    /// Marvin has no voice. When you touch him he answers with a soft wooden note or two, and he is silent the rest of the time.
    enum Word { case hello, giggle, surprise, curious, happy, sleepy, dizzy, yes }
    func say(_ w: Word) {
        guard isOn, Style.shared.marvinSounds else { return }
        let notes: [Int] = switch w { case .hello, .yes: [3]; case .giggle: [3, 4]; case .surprise: [5]; case .curious: [2]; case .happy: [2, 4]; case .sleepy: [0]; case .dizzy: [4, 1] }
        Task { for (i, n) in notes.enumerated() { if i > 0 { try? await Task.sleep(for: .seconds(0.13)) }; play(bank?.wood, n, 0.15, 0) } }
    }

    // MARK: Engine

    /// Works out a world's notes away from the main thread. Takes a moment, once per world.
    func prepare(_ world: World) async {
        guard banks[world.id] == nil, making.insert(world.id).inserted else { return }
        let root = world.root, steps = world.scale
        let made = await Task.detached(priority: .userInitiated) { () -> Bank in
            func f(_ n: Int) -> Double { 440 * pow(2, Double(root + n / 5 * 12 + steps[n % 5] - 69) / 12) }
            return Bank(harp: (0..<16).compactMap { Self.note(2.4, f($0), CHIME_HARP) }, glass: (0..<16).compactMap { Self.note(2.4, f($0), CHIME_GLASS) },
                        bloom: [f(0), f(3)].compactMap { Self.note(5, $0, CHIME_BLOOM) }, air: [Self.note(1.1, 0, CHIME_AIR)].compactMap { $0 },
                        wood: (0..<6).compactMap { n in Self.buffer(0.9) { wood_render($0, $1, 44_100, f(n)) } })
        }.value
        if !built { build() }
        banks[world.id] = made
    }

    nonisolated private static func buffer(_ seconds: Double, _ fill: (UnsafeMutablePointer<Float>, Int32) -> Void) -> AVAudioPCMBuffer? {
        let frames = AVAudioFrameCount(seconds * 44_100)
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData else { return nil }
        buffer.frameLength = frames
        fill(data[0], Int32(frames))
        return buffer
    }
    nonisolated private static func note(_ seconds: Double, _ frequency: Double, _ voice: some BinaryInteger) -> AVAudioPCMBuffer? {
        buffer(seconds) { chime_render($0, $1, 44_100, frequency, Int32(voice)) }
    }

    private func build() {
        built = true
        // Ambient: follows the silent switch and never stops music that is already playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
        let mono = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1), stereo = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
        reverb.loadFactoryPreset(.largeHall2)
        reverb.wetDryMix = 42
        engine.attach(mix); engine.attach(reverb)
        for _ in 0..<18 {
            let p = AVAudioPlayerNode()
            engine.attach(p); engine.connect(p, to: mix, format: mono)
            players.append(p)
        }
        engine.connect(mix, to: reverb, format: stereo)
        engine.connect(reverb, to: engine.mainMixerNode, format: stereo)
        engine.mainMixerNode.outputVolume = volume
    }

    private func play(_ buffers: [AVAudioPCMBuffer]?, _ i: Int, _ volume: Float, _ pan: Float) {
        guard isOn, let buffers, buffers.indices.contains(i), !players.isEmpty else { return }
        if !engine.isRunning { do { try engine.start() } catch { return } }
        let p = players[turn % players.count]
        turn += 1
        p.stop(); p.volume = volume; p.pan = pan
        p.scheduleBuffer(buffers[i], completionHandler: nil)
        p.play()
    }

    func sleep() {
        guard engine.isRunning else { return }
        players.forEach { $0.stop() }
        engine.pause()
    }
}

@MainActor
final class Haptics {
    static let shared = Haptics()
    private var engine: CHHapticEngine?
    private let select = UISelectionFeedbackGenerator()

    func tick() { if Style.shared.haptics { select.selectionChanged() } }
    func soft() { beats([(0, 0.45)]) }
    func double() { beats([(0, 0.35), (0.12, 0.6)]) }
    func arrive() { beats([(0, 0.3), (0.10, 0.5), (0.22, 0.75)]) }
    func giggle() { beats([(0, 0.4), (0.10, 0.5), (0.20, 0.4), (0.30, 0.5)]) }

    private func beats(_ b: [(Double, Float)]) {
        guard Style.shared.haptics, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            if engine == nil { engine = try CHHapticEngine(); engine?.isAutoShutdownEnabled = true }
            try engine?.start()
            let events = b.map { CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: $0.1), .init(parameterID: .hapticSharpness, value: 0.2)], relativeTime: $0.0) }
            try engine?.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: 0)
        } catch { engine = nil }
    }
}
