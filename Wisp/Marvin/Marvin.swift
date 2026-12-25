import SwiftUI

/// What Marvin is doing and feeling. He is only a few thick lines, so everything he feels has to come from two eyes and a mouth.
/// Every part is a spring that chases a target, so nothing ever snaps.
@MainActor @Observable
final class Marvin {
    static let shared = Marvin()

    /// He never speaks. When something is on his mind it shows as a small picture, and sometimes you can tap it.
    struct Thought: Equatable { var icon = ""; var site: URL?; var label = ""; var tappable = false }

    enum Move { case wave, hop, spin, giggle, surprise, shy, dizzy, dance, wink(Bool), ding, nod, cheer, shake, stretch, munch }
    @ObservationIgnored private(set) var asleep = false
    private(set) var thought: Thought?
    @ObservationIgnored private(set) var act: (() -> Void)?
    @ObservationIgnored var thinking = false { didSet { if thinking { rouse() } } }
    /// Watching you type, and guessing.
    @ObservationIgnored var pondering = false { didSet { if pondering { rouse() } } }
    /// Waiting on a page.
    @ObservationIgnored var waiting = false { didSet { if waiting { rouse() } } }
    /// Eyes moving along lines of text: reading a page, or writing an answer.
    @ObservationIgnored var scanning = false { didSet { if scanning { rouse() } } }
    /// Something is playing on the page.
    @ObservationIgnored var listening = false
    @ObservationIgnored var flying = false { didSet { if flying { rouse() } } }
    @ObservationIgnored var hiding = false   // sunglasses on, for private tabs
    @ObservationIgnored var sad = false
    @ObservationIgnored var tucked = false   // small, in the bar
    @ObservationIgnored var dozes = true
    /// Something to look at, from -1 to 1 each way. Nil lets him look around.
    @ObservationIgnored var interest: CGPoint? { didSet { if interest != nil { rouse() } } }
    @ObservationIgnored var push = CGSize.zero          // how fast he is being carried

    private enum C: Int, CaseIterable { case yaw, pitch, roll, squash, openL, openR, smileL, smileR, wide, gx, gy, mouth, mouthOpen, blush, dizzy, think, shades, bob }
    @ObservationIgnored private var x = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var v = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var goal = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var move: (Move, Double)?
    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var last: Date?
    @ObservationIgnored private var turn = 0.0
    @ObservationIgnored private var blinkAt = 2.0
    @ObservationIgnored private var glanceAt = 1.0
    @ObservationIgnored private var glance = CGPoint.zero
    @ObservationIgnored private var stirred = 0.0
    @ObservationIgnored private var follow = (y: 0.0, until: 0.0)
    @ObservationIgnored private var pulse = 0.0
    @ObservationIgnored private var pokes: [Double] = []
    @ObservationIgnored private var count = 0
    @ObservationIgnored private var fading: Task<Void, Never>?

    init() { x[C.openL.rawValue] = 1; x[C.openR.rawValue] = 1; x[C.mouth.rawValue] = 0.75 }

    // MARK: Reacting

    func play(_ m: Move) { move = (m, clock); rouse() }
    func rouse() { stirred = clock; asleep = false }
    func nap() { asleep = true; forget() }

    /// Shows what is on his mind for a while. With an action, tapping the thought does it.
    func think(_ t: Thought, for seconds: Double? = 2.4, act: (() -> Void)? = nil) {
        fading?.cancel()
        self.act = act
        var t = t; t.tappable = act != nil
        if thought != t { withAnimation(.spring(duration: 0.5, bounce: 0.38)) { thought = t } }
        guard let seconds else { return }
        fading = Task { try? await Task.sleep(for: .seconds(seconds)); if !Task.isCancelled { forget() } }
    }
    func forget() { fading?.cancel(); act = nil; if thought != nil { withAnimation(.easeOut(duration: 0.28)) { thought = nil } } }
    /// The page moved, so his eyes go with it.
    func lookAlong(_ dy: Double) { follow = (dy > 0 ? -0.9 : 0.9, clock + 0.45) }
    /// A key was pressed: a tiny bounce.
    func keystroke() { pulse = 1; stirred = clock }

    /// A tap somewhere on him: x and y run from -1 to 1, up is positive.
    func poke(_ p: CGPoint) {
        let s = Sounds.shared, h = Haptics.shared
        if asleep { rouse(); play(.surprise); s.say(.surprise); h.double(); return }
        pokes = pokes.filter { clock - $0 < 2.6 } + [clock]
        count += 1
        if pokes.count >= 6 { pokes = []; play(.dizzy); s.say(.dizzy); h.giggle(); return }
        if p.y > 0.12, abs(p.x) > 0.08, count % 2 == 0 { play(.wink(p.x > 0)); s.say(.curious); h.tick(); return }
        if p.y < -0.30 { play(.giggle); s.say(.giggle); h.giggle(); return }
        switch count % 6 {
        case 1: play(.wave); s.say(.hello); h.double()
        case 2: play(.hop); s.say(.happy); h.double()
        case 3: play(.spin); s.say(.happy); h.arrive()
        case 4: play(.shy); s.say(.curious); h.soft()
        case 5: play(.dance); s.say(.happy); h.giggle()
        default: play(.surprise); s.say(.surprise); h.double()
        }
    }

    // MARK: Moving

    private func set(_ c: C, _ value: Double) { goal[c.rawValue] = value }
    private func add(_ c: C, _ value: Double) { goal[c.rawValue] += value }
    private func eyes(_ open: Double) { set(.openL, open); set(.openR, open) }
    private func grin(_ k: Double) { set(.smileL, k); set(.smileR, k) }

    /// Moves him on to this moment and returns how he looks.
    func look(at date: Date, still: Bool) -> Look {
        let dt = min(max(last.map { date.timeIntervalSince($0) } ?? 1 / 60, 0), 0.1); last = date
        clock += dt
        let t = clock, lively = still ? 0.25 : 0.55 + 0.45 * Style.shared.motion
        if dozes, !asleep, !thinking, !pondering, !waiting, !scanning, !listening, !flying, interest == nil, t - stirred > 45 { asleep = true }

        // Where he looks when nothing is going on.
        if t > glanceAt {
            glanceAt = t + .random(in: 1.4...4.2)
            glance = Bool.random() ? .zero : CGPoint(x: .random(in: -0.8...0.8), y: .random(in: -0.5...0.6))
        }
        var look = interest ?? glance
        if t < follow.until { look = CGPoint(x: look.x * 0.4, y: follow.y) }
        pulse *= exp(-dt * 9)
        if thinking { look = CGPoint(x: 0.6 + 0.3 * sin(t * 0.7), y: 0.9) }
        // Typing: down at the words, then up and away to turn them over.
        let away = 0.5 + 0.5 * sin(t * 0.85) > 0.55
        if pondering { look = away ? CGPoint(x: 0.7, y: 0.9) : CGPoint(x: -0.6 + 0.4 * sin(t * 1.7), y: -1) }
        if waiting { look = CGPoint(x: 0.75 * sin(t * 1.1), y: 0.8) }
        if scanning {
            let line = (t * 0.62).truncatingRemainder(dividingBy: 1), page = (t * 0.124).truncatingRemainder(dividingBy: 1)
            look = CGPoint(x: line < 0.86 ? -1 + 2 * line / 0.86 : 1 - 2 * (line - 0.86) / 0.14, y: -0.4 - 0.4 * page)
        }
        if flying { look = CGPoint(x: 0.6 * sin(t * 1.1), y: 0.85) }

        set(.yaw, look.x * 0.26); set(.pitch, -look.y * 0.20); set(.roll, 0.03 * sin(t * 0.8) * lively - look.x * 0.03)
        set(.squash, 0.014 * sin(t * 1.9) * lively - 0.05 * pulse); eyes(1); grin(0); set(.wide, 0); set(.gx, look.x); set(.gy, look.y)
        set(.mouth, sad ? -0.70 : 0.75); set(.mouthOpen, 0); set(.blush, 0); set(.dizzy, 0); set(.think, thinking ? 1 : 0); set(.shades, hiding ? 1 : 0)
        set(.bob, (0.022 * sin(t * 1.5) + 0.008 * sin(t * 2.7)) * lively)
        if sad { eyes(0.72); set(.gy, look.y * 0.4 - 0.4) }
        if thinking { set(.mouth, 0.25) }
        if flying { set(.think, 1); set(.mouth, 0.35); add(.bob, 0.02 * sin(t * 3)) }
        if pondering { set(.think, away ? 1 : 0); set(.mouth, away ? 0.2 : 0.5); set(.roll, away ? 0.08 : -0.03) }
        if waiting { set(.think, 1); set(.mouth, 0.25); set(.roll, 0.05 * sin(t * 1.1)) }
        if scanning { set(.mouth, 0.45); eyes(0.84) }
        if listening, !thinking, !pondering, !waiting { let b = t * 2 * .pi / 1.15; add(.roll, 0.09 * sin(b)); add(.bob, 0.022 * abs(sin(b))); set(.mouth, 0.95); grin(0.5 + 0.5 * sin(b * 0.25) > 0.75 ? 1 : 0) }
        if asleep { eyes(0); set(.roll, 0.08); set(.gx, 0); set(.gy, -0.5); set(.yaw, 0.04); set(.pitch, 0.1); set(.mouth, 0.32); set(.bob, 0.018 * sin(t * 0.9) - 0.02); set(.squash, 0.030 * sin(t * 0.9)) }
        turn = 0
        perform(t)

        // Being carried swings him about.
        add(.roll, -push.width * 0.00045); add(.squash, -min(abs(push.height), 900) * 0.00016); add(.gy, max(-1, min(1, push.height * 0.002)))
        push = CGSize(width: push.width * 0.90, height: push.height * 0.90)

        for c in C.allCases {
            let i = c.rawValue
            let (k, d): (Double, Double) = switch c {
            case .squash, .bob: (240, 13)
            case .gx, .gy: (420, 34)
            case .openL, .openR, .mouthOpen: (900, 52)
            case .smileL, .smileR, .dizzy: (520, 42)
            case .mouth: (230, 20)
            default: (110, 15)
            }
            let steps = 2, h = min(dt, 0.05) / Double(steps)
            for _ in 0..<steps { v[i] += (k * (goal[i] - x[i]) - d * v[i]) * h; x[i] += v[i] * h }
        }

        // Blinking sits on top of everything.
        var lid = 1.0
        if t > blinkAt {
            let b = (t - blinkAt) / 0.17
            if b >= 1 { blinkAt = t + (Double.random(in: 0...1) < 0.2 ? 0.12 : .random(in: 1.8...5)) } else { lid = abs(b * 2 - 1) }
        }
        return now(t, lid)
    }

    private func perform(_ t: Double) {
        guard let (m, start) = move else { return }
        let s = t - start
        func ends(_ d: Double) -> Bool { if s > d { move = nil; return true }; return false }
        func bell(_ d: Double) -> Double { sin(min(s / d, 1) * .pi) }
        set(.think, 0)
        switch m {
        case .wave:
            if ends(1.5) { return }
            set(.roll, 0.16 * sin(s * 9) * (1 - s / 1.7)); set(.mouth, 1); set(.mouthOpen, s < 1.1 ? 0.8 : 0); set(.gx, 0); set(.gy, 0.1); if s > 0.5, s < 1.0 { set(.smileR, 1) }
        case .hop:
            if ends(0.95) { return }
            set(.squash, s < 0.14 ? 0.24 : -0.16 * bell(0.9)); add(.bob, s < 0.14 ? -0.04 : 0.20 * sin(min((s - 0.14) / 0.6, 1) * .pi)); grin(1); set(.mouth, 1)
        case .spin:
            if ends(1.0) { return }
            let e = min(s / 0.9, 1), q = e * e * (3 - 2 * e)
            turn = q * 2 * .pi; grin(1); set(.mouth, 1); set(.mouthOpen, 0.8); add(.bob, 0.10 * bell(1))
        case .giggle:
            if ends(1.1) { return }
            add(.roll, 0.10 * sin(s * 26) * (1 - s / 1.1)); grin(1); set(.mouth, 1); set(.mouthOpen, 0.75 + 0.25 * sin(s * 26)); add(.squash, 0.06 * sin(s * 26)); set(.blush, 0.6)
        case .surprise:
            if ends(1.0) { return }
            set(.wide, 1.2); set(.mouthOpen, 0.95); set(.mouth, 0); add(.bob, 0.10 * bell(0.6)); set(.squash, -0.12 * bell(0.7)); set(.gx, 0); set(.gy, 0)
        case .shy:
            if ends(1.8) { return }
            grin(1); set(.blush, 1.2); set(.roll, 0.13); set(.yaw, -0.24); set(.mouth, 0.55); set(.pitch, 0.08)
        case .dizzy:
            if ends(2.3) { return }
            set(.dizzy, 1); set(.roll, 0.26 * sin(s * 5.5)); set(.yaw, 0.18 * sin(s * 4)); set(.mouth, -0.40); add(.bob, 0.03 * sin(s * 7)); set(.gx, 0); set(.gy, 0)
        case .dance:
            if ends(2.7) { return }
            let b = s * 2 * .pi / 0.64
            set(.roll, 0.20 * sin(b)); add(.bob, 0.06 * abs(sin(b))); grin(1); set(.mouth, 1); set(.mouthOpen, 0.35); set(.squash, 0.07 * cos(b * 2)); set(.yaw, 0.10 * sin(b))
        case .wink(let right):
            if ends(0.9) { return }
            set(right ? .smileR : .smileL, 1); set(.roll, right ? 0.09 : -0.09); set(.mouth, 0.95); set(.gx, 0); set(.gy, 0)
        case .ding:
            if ends(1.0) { return }
            set(.gy, 1); set(.gx, 0.1); set(.wide, 0.7); set(.mouth, 0.9); set(.mouthOpen, 0.5)
        case .nod:
            if ends(0.8) { return }
            add(.pitch, 0.34 * sin(s * 16)); add(.gy, -0.7 * sin(s * 16)); grin(1); set(.mouth, 1)
        case .cheer:
            if ends(1.5) { return }
            grin(1); set(.mouth, 1); set(.mouthOpen, 0.95); add(.bob, 0.12 * abs(sin(s * 6.5))); set(.squash, 0.09 * cos(s * 13))
        case .munch:
            if ends(1.0) { return }
            set(.mouthOpen, 0.5 + 0.5 * sin(s * 25)); set(.mouth, 0.85); set(.squash, 0.07 * sin(s * 25)); grin(s > 0.55 ? 1 : 0); set(.gy, -0.3)
        case .shake:
            if ends(0.8) { return }
            set(.yaw, 0.42 * sin(s * 17) * (1 - s / 0.8)); set(.mouth, -0.45)
        case .stretch:
            if ends(1.8) { return }
            set(.squash, -0.20 * bell(1.8)); set(.mouth, 0.1); set(.mouthOpen, 1.1 * bell(1.4)); eyes(1 - bell(1.5))
        }
    }

    private func now(_ t: Double, _ lid: Double) -> Look {
        func f(_ c: C, _ a: Double = 0, _ b: Double = 1) -> Double { max(a, min(b, x[c.rawValue])) }
        return Look(gx: f(.gx, -1, 1), gy: f(.gy, -1, 1), yaw: f(.yaw, -0.5, 0.5), pitch: f(.pitch, -0.6, 0.6), roll: f(.roll, -1, 1), squash: f(.squash, -0.25, 0.30),
                    openL: f(.openL) * lid, openR: f(.openR) * lid, smileL: f(.smileL), smileR: f(.smileR), wide: f(.wide, 0, 1.3), mouth: f(.mouth, -1, 1), open: f(.mouthOpen, 0, 1.1),
                    blush: f(.blush, 0, 1.2), dizzy: f(.dizzy), think: f(.think), shades: f(.shades), bob: x[C.bob.rawValue] * (tucked ? 0.5 : 1), turn: turn, sleep: asleep ? 1 : 0, time: t)
    }
}
