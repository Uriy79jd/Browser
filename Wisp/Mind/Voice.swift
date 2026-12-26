import AVFoundation
import SwiftUI

/// Marvin reading a page aloud.
@MainActor @Observable
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    /// Reading the page you are on, from the panel.
    static let page = Voice()
    private(set) var on = false
    private(set) var now: Int?
    @ObservationIgnored private let speaker = AVSpeechSynthesizer()
    @ObservationIgnored private var places: [ObjectIdentifier: Int] = [:]

    func start(_ a: Article) {
        speaker.delegate = self
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        on = true; places = [:]
        let voice = AVSpeechSynthesisVoice(language: a.lang.isEmpty ? AVSpeechSynthesisVoice.currentLanguageCode() : a.lang)
        for b in a.blocks where b.t != "img" && b.t != "c" {
            let u = AVSpeechUtterance(string: b.s)
            u.voice = voice; u.pitchMultiplier = 1.12; u.postUtteranceDelay = b.t == "h" ? 0.35 : 0.2
            places[ObjectIdentifier(u)] = b.i
            speaker.speak(u)
        }
    }
    func stop() {
        guard on else { return }
        on = false; now = nil
        speaker.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didStart u: AVSpeechUtterance) { let id = ObjectIdentifier(u); Task { @MainActor in now = places[id] } }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { let id = ObjectIdentifier(u); Task { @MainActor in if places[id] == places.values.max() { stop() } } }
}
