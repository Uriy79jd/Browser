import AVFoundation
import SwiftUI
import Translation

/// Reads an article aloud, a paragraph at a time.
@MainActor @Observable
final class Reciter: NSObject, AVSpeechSynthesizerDelegate {
    static let shared = Reciter()
    private(set) var at: Int?
    private(set) var going = false
    @ObservationIgnored private let voice = AVSpeechSynthesizer()
    @ObservationIgnored private var lines: [(Int, String)] = []
    @ObservationIgnored private var lang = ""
    @ObservationIgnored private var next = 0

    override private init() { super.init(); voice.delegate = self }
    func start(_ a: Article, from block: Int = 0) {
        stop()
        lines = a.blocks.enumerated().filter { !["img", "cap", "pre"].contains($0.element.t) && $0.offset >= block }.map { ($0.offset, $0.element.s) }
        lang = a.lang; next = 0; going = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        speak()
    }
    func toggle() { if voice.isPaused { voice.continueSpeaking(); going = true } else if going { voice.pauseSpeaking(at: .word); going = false } }
    func stop() {
        guard at != nil || going else { return }
        going = false; at = nil; lines = []
        voice.stopSpeaking(at: .immediate)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
    }
    private func speak() {
        guard next < lines.count else { stop(); return }
        let u = AVSpeechUtterance(string: lines[next].1)
        if !lang.isEmpty { u.voice = AVSpeechSynthesisVoice(language: lang) }
        u.postUtteranceDelay = 0.18
        withAnimation(.easeInOut) { at = lines[next].0 }
        next += 1
        voice.speak(u)
    }
    nonisolated func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { Task { @MainActor in if self.at != nil { self.speak() } } }
}

/// Translates the page in place, on the phone.
struct PageTranslator: ViewModifier {
    @State private var config: TranslationSession.Configuration?
    @State private var tab: Tab?
    private var hub: Translating { .shared }
    func body(content: Content) -> some View {
        content
            .onChange(of: hub.ask) {
                tab = Browser.shared.current
                if config == nil { config = .init(target: Locale.current.language) } else { config?.invalidate() }
            }
            .translationTask(config) { session in
                guard let tab else { return }
                await run(session, tab)
            }
    }
    @MainActor private func run(_ session: TranslationSession, _ tab: Tab) async {
        guard let web = tab.web, let words = try? await web.evaluateJavaScript(Scripts.gather, in: nil, contentWorld: Scripts.world) as? [String], !words.isEmpty else { return }
        hub.busy = true
        defer { hub.busy = false }
        do {
            var done: [String: String] = [:], any = false
            func flush() async { guard !done.isEmpty else { return }; _ = try? await web.callAsyncJavaScript(Scripts.replace, arguments: ["words": done], in: nil, contentWorld: Scripts.world); done = [:]; any = true }
            let asks = words.enumerated().map { TranslationSession.Request(sourceText: $0.element, clientIdentifier: String($0.offset)) }
            for try await r in session.translate(batch: asks) {
                if let i = r.clientIdentifier { done[i] = r.targetText }
                if done.count >= 40 { await flush() }
            }
            await flush()
            tab.translated = any
            Sounds.shared.arrive()
        } catch { Browser.shared.toast = Toast(text: "This page couldn't be translated", icon: "exclamationmark.bubble") }
    }
}
@MainActor @Observable
final class Translating {
    static let shared = Translating()
    var ask = 0
    var busy = false
    func toggle(_ t: Tab) {
        if t.translated { t.translated = false; Task { _ = try? await t.web?.evaluateJavaScript(Scripts.restore, in: nil, contentWorld: Scripts.world) } } else { ask += 1 }
    }
}
