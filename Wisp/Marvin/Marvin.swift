import SwiftUI

/// What Marvin is doing and feeling. He is only a few thick lines, so everything he feels has to come from two eyes and a mouth.
/// Every part is a spring that chases a target, so nothing ever snaps.
@MainActor @Observable
final class Marvin {
    static let shared = Marvin()

    /// He never speaks. When something is on his mind it shows as a small picture, and sometimes you can tap it.
    struct Thought: Equatable { var icon = ""; var site: URL?; var label = ""; var tappable = false }

    enum Move {
        case wave, hop, spin, giggle, surprise, shy, dizzy, dance, wink(Bool), ding, nod, cheer, shake, stretch, munch
        case love, starry, woozy, faint, huff, cry, sneeze, yawn, shiver, cool, sing, blep, aha, shrug, peek, worry
    }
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
    @ObservationIgnored var sad = false
    @ObservationIgnored var tucked = false   // small, in the bar
    @ObservationIgnored var dozes = true
    /// Something to look at, from -1 to 1 each way. Nil lets him look around.
    @ObservationIgnored var interest: CGPoint? { didSet { if interest != nil { rouse() } } }
    @ObservationIgnored var push = CGSize.zero          // how fast he is being carried

    private enum C: Int, CaseIterable { case yaw, pitch, roll, squash, openL, openR, smileL, smileR, wide, gx, gy, mouth, mouthOpen, blush, dizzy, think, shades, bob, fancy, brow, slant, ko, whirl, tear, sweat, wavy, tongue, notes }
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
    /// How much he has been bothered lately. It builds with every tap and fades on its own.
    @ObservationIgnored private(set) var heat = 0.0
    @ObservationIgnored private var lastPoke = -9.0
    @ObservationIgnored private var cross = 0.0          // still in a huff until then
    @ObservationIgnored private var idleAt = 14.0
    @ObservationIgnored private var gaze = Look.Eyes.plain
    @ObservationIgnored private var tremble = 0.0
    /// He is flat on his back, or getting his bearings.
    var down: Bool { if case .faint? = move?.0 { return true }; return false }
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
    /// Once is hello. Keep going and it tickles, then his head swims, then the stars come out, and then he falls over.
    func poke(_ p: CGPoint) {
        let s = Sounds.shared, h = Haptics.shared
        if asleep { rouse(); play(.surprise); s.say(.surprise); h.double(); return }
        if down { h.tick(); stirred = clock; return }
        let quick = clock - lastPoke < 0.75
        lastPoke = clock; heat = min(12, heat + (quick ? 1 : 0.5)); count += 1
        if clock < cross { cross = clock + 1.6; play(.huff); s.say(.curious); h.soft(); return }        // not now
        switch heat {
        case 8.5...: play(.faint); s.say(.dizzy); h.arrive(); return
        case 6...: play(.dizzy); s.say(.dizzy); h.giggle(); return
        case 4...: play(.woozy); s.say(.surprise); h.double(); return
        case 2.5...: play(.giggle); s.say(.giggle); h.giggle(); return
        default: break
        }
        if p.y > 0.12, abs(p.x) > 0.08, count % 2 == 0 { play(.wink(p.x > 0)); s.say(.curious); h.tick(); return }
        if p.y < -0.30, count % 3 != 0 { play(count % 2 == 0 ? .blep : .giggle); s.say(.giggle); h.giggle(); return }
        switch count % 9 {
        case 1: play(.wave); s.say(.hello); h.double()
        case 2: play(.hop); s.say(.happy); h.double()
        case 3: play(.spin); s.say(.happy); h.arrive()
        case 4: play(.shy); s.say(.curious); h.soft()
        case 5: play(.dance); s.say(.happy); h.giggle()
        case 6: play(.starry); s.say(.happy); h.double()
        case 7: play(.cool); s.say(.curious); h.soft()
        case 8: play(.blep); s.say(.giggle); h.tick()
        default: play(.surprise); s.say(.surprise); h.double()
        }
    }
    /// A finger resting on him. He likes that, and it puts right anything that came before.
    func pet() {
        guard !down else { return }
        rouse(); heat = 0; cross = 0
        if case .love? = move?.0 { return }
        play(.love); Sounds.shared.say(.happy); Haptics.shared.soft()
    }
    /// Swung about, or the phone shaken: enough of it and the room keeps moving.
    func jolt(_ amount: Double) {
        guard !down else { return }
        heat = min(12, heat + amount)
        if heat > 8, !dizzying { play(.dizzy); Sounds.shared.say(.dizzy); Haptics.shared.giggle() }
    }
    private var dizzying: Bool { if case .dizzy? = move?.0 { return true }; return false }

    /// Something small to do when nobody is asking anything of him.
    private func fidget() {
        let hour = Calendar.current.component(.hour, from: .now), late = hour >= 22 || hour < 6, place = Style.shared.world
        var ideas: [Move] = [.peek, .sing, .blep, .wink(Bool.random()), .stretch, .sneeze, .starry]
        if late { ideas += [.yawn, .yawn, .yawn] }
        if ["snowfall", "peaks", "storm", "rain", "ice", "thunder"].contains(place.id) { ideas += [.shiver, .shiver, .sneeze] }
        if ["day", "tide", "dunes", "lagoon", "sunflower", "canyon"].contains(place.id) { ideas += [.cool, .cool] }
        if ["orbit", "night", "lanterns", "meadow", "milkyway", "trails", "moonsea"].contains(place.id) { ideas += [.starry, .starry] }
        if ["blossom", "lavender", "maple", "tulips", "wisteria", "valley"].contains(place.id) { ideas += [.sneeze, .sneeze] }
        let was = stirred; play(ideas.randomElement()!); stirred = was        // it doesn't keep him awake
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

        heat = max(0, heat - dt * 0.62)
        let busy = thinking || pondering || waiting || scanning || listening || flying || sad || interest != nil
        if dozes, !tucked, !asleep, !busy, move == nil, !still { if t > idleAt { idleAt = t + .random(in: 11...24); if t - stirred > 6 { fidget() } } } else { idleAt = max(idleAt, t + 5) }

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
        set(.mouth, sad ? -0.70 : 0.75); set(.mouthOpen, 0); set(.blush, 0); set(.dizzy, 0); set(.think, thinking ? 1 : 0); set(.shades, 0)
        set(.bob, (0.022 * sin(t * 1.5) + 0.008 * sin(t * 2.7)) * lively)
        if sad { eyes(0.72); set(.gy, look.y * 0.4 - 0.4) }
        if thinking { set(.mouth, 0.25) }
        if flying { set(.think, 1); set(.mouth, 0.35); add(.bob, 0.02 * sin(t * 3)) }
        if pondering { set(.think, away ? 1 : 0); set(.mouth, away ? 0.2 : 0.5); set(.roll, away ? 0.08 : -0.03) }
        if waiting { set(.think, 1); set(.mouth, 0.25); set(.roll, 0.05 * sin(t * 1.1)) }
        if scanning { set(.mouth, 0.45); eyes(0.84) }
        if listening, !thinking, !pondering, !waiting { let b = t * 2 * .pi / 1.15; add(.roll, 0.09 * sin(b)); add(.bob, 0.022 * abs(sin(b))); set(.mouth, 0.95); grin(0.5 + 0.5 * sin(b * 0.25) > 0.75 ? 1 : 0) }
        if asleep { eyes(0); set(.roll, 0.08); set(.gx, 0); set(.gy, -0.5); set(.yaw, 0.04); set(.pitch, 0.1); set(.mouth, 0.32); set(.bob, 0.018 * sin(t * 0.9) - 0.02); set(.squash, 0.030 * sin(t * 0.9)) }
        for c in [C.fancy, .brow, .slant, .ko, .whirl, .tear, .sweat, .wavy, .tongue, .notes] { set(c, 0) }
        if sad { set(.brow, 0.8); set(.slant, -0.8); set(.tear, 0.55) }
        if thinking || pondering && away { set(.brow, 0.7); set(.slant, 0.10) }
        if waiting, t - stirred > 6 { set(.sweat, 0.8) }
        // His head goes on swimming a little after a lot of tapping.
        let swim = max(0, min(1, (heat - 2.5) / 5)); add(.roll, 0.13 * swim * sin(t * 4.6)); add(.yaw, 0.10 * swim * sin(t * 3.7)); if swim > 0.35 { set(.brow, swim); set(.slant, -0.5) }
        if t < cross { set(.brow, 1); set(.slant, 0.9); set(.mouth, -0.5); set(.gx, -1); set(.gy, 0.3); set(.yaw, -0.22) }
        turn = 0; tremble = 0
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
            case .smileL, .smileR, .dizzy, .ko, .brow, .wavy: (520, 42)
            case .fancy, .tongue, .whirl: (300, 19)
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
            if ends(3.0) { return }
            let calm = 1 - max(0, s - 2.2) / 0.8
            set(.dizzy, 1); set(.whirl, calm); set(.wavy, 1); set(.roll, 0.30 * sin(s * 4.6) * calm); set(.yaw, 0.20 * sin(s * 3.4) * calm); add(.bob, 0.03 * sin(s * 7)); set(.gx, 0.5 * sin(s * 4.6)); set(.gy, 0); set(.squash, 0.05 * sin(s * 9.2))
        case .woozy:
            if ends(1.6) { return }
            set(.wavy, 1); set(.brow, 1); set(.slant, -0.9); set(.roll, 0.20 * sin(s * 6.5)); set(.gx, sin(s * 6.5)); set(.gy, 0.3 * cos(s * 6.5)); set(.sweat, 1); set(.squash, 0.06 * sin(s * 13))
        case .faint:
            // Over he goes, lies there, and comes round in a mood.
            if s > 4.2 { move = nil; heat = 0; cross = t + 3.2; move = (.huff, t); return }
            set(.ko, s < 3.5 ? 1 : 0); set(.dizzy, s < 0.35 ? 1 : 0); set(.whirl, s < 3.6 ? 1 : 0); set(.gx, 0); set(.gy, 0); set(.mouth, -0.35)
            let fall = min(1, max(0, (s - 0.25) / 0.45)), rise = min(1, max(0, (s - 3.4) / 0.5)), over = fall * fall * (1 - rise)
            set(.roll, 1.50 * over); add(.bob, -0.24 * over + (s > 0.7 && s < 1.1 ? 0.06 * sin((s - 0.7) / 0.4 * .pi) : 0)); set(.squash, s > 0.66 && s < 0.86 ? 0.22 : 0); if s > 1, s < 3.4 { set(.tongue, 0.9); set(.mouth, 0.3) }
        case .huff:
            if ends(1.5) { return }
            set(.brow, 1); set(.slant, 1); set(.mouth, -0.65); set(.gx, -1); set(.gy, 0.35); set(.yaw, -0.32); set(.roll, 0.05 * sin(s * 22) * max(0, 1 - s)); set(.squash, s < 0.3 ? 0.12 : -0.03); eyes(0.72); if s > 0.3, s < 0.7 { set(.mouthOpen, 0.25) }
        case .love:
            if ends(2.4) { return }
            gaze = .hearts; set(.fancy, 1); set(.blush, 1.1); set(.mouth, 1); set(.mouthOpen, 0.25); set(.roll, 0.10 * sin(s * 3.2)); add(.bob, 0.035 * abs(sin(s * 4.2))); set(.squash, 0.05 * sin(s * 8.4)); set(.gx, 0); set(.gy, 0)
        case .starry:
            if ends(1.9) { return }
            gaze = .stars; set(.fancy, 1); set(.mouth, 1); set(.mouthOpen, 0.8); set(.squash, -0.07 * bell(1.9)); add(.bob, 0.06 * bell(1.9)); set(.gx, 0); set(.gy, 0.2)
        case .cry:
            if ends(2.6) { return }
            set(.brow, 1); set(.slant, -1); set(.tear, 1); set(.mouth, -0.9); set(.mouthOpen, 0.35 + 0.2 * sin(s * 9)); eyes(0.25); add(.roll, 0.04 * sin(s * 18)); set(.gx, 0)
        case .sneeze:
            if ends(1.9) { return }
            if s < 0.95 { eyes(0.35 - 0.25 * s); set(.squash, -0.14 * s); set(.pitch, -0.16 * s); set(.mouth, 0); set(.mouthOpen, 0.55 * s); set(.brow, 1); set(.slant, -0.6) }
            else if s < 1.2 { set(.smileL, 0); eyes(0); set(.squash, 0.26); set(.pitch, 0.34); set(.mouth, 0.1); set(.mouthOpen, 0.9); add(.bob, -0.05) }
            else { set(.wide, 0.5); set(.mouth, 0.4); set(.blush, 0.7); set(.gx, 0.7) }
        case .yawn:
            if ends(2.5) { return }
            let k = bell(2.1); eyes(1 - 1.0 * min(1, k * 1.3)); set(.mouth, 0.05); set(.mouthOpen, 1.1 * k); set(.squash, -0.13 * k); set(.roll, 0.07 * k); set(.gy, 0.3); if s > 1.5 { set(.tear, 0.4) }
        case .shiver:
            if ends(1.9) { return }
            tremble = 0.045 * sin(s * 64); set(.wavy, 1); set(.brow, 1); set(.slant, -0.8); set(.squash, 0.10); eyes(0.75); set(.gx, 0.4 * sin(s * 3))
        case .cool:
            if ends(2.7) { return }
            set(.shades, s < 2.25 ? 1 : 0); set(.mouth, 0.85); set(.roll, s > 0.5 ? 0.09 : 0); if s > 0.45, s < 0.75 { add(.pitch, 0.22) }; add(.bob, 0.02 * sin(s * 5))
        case .sing:
            if ends(3.4) { return }
            let b = s * 2 * .pi / 0.92; set(.notes, 1); set(.mouth, 0.35); set(.mouthOpen, 0.45 + 0.35 * sin(b * 2)); set(.roll, 0.13 * sin(b)); add(.bob, 0.03 * abs(sin(b))); grin(sin(b * 0.5) > 0 ? 1 : 0); set(.gy, 0.4)
        case .blep:
            if ends(1.5) { return }
            set(.tongue, s < 1.2 ? 1 : 0); set(.mouth, 0.95); set(.smileR, 1); set(.roll, 0.12); set(.gx, -0.2)
        case .aha:
            if ends(1.1) { return }
            set(.wide, s < 0.5 ? 1 : 0.2); set(.brow, 1); set(.gy, 0.9); set(.mouth, 1); set(.mouthOpen, s < 0.7 ? 0.75 : 0.2); add(.bob, 0.11 * bell(0.6)); set(.squash, s < 0.12 ? 0.14 : -0.10 * bell(0.8))
        case .shrug:
            if ends(1.3) { return }
            set(.brow, 1); set(.slant, -0.7); set(.mouth, -0.18); set(.roll, 0.14); add(.bob, 0.05 * bell(0.7)); set(.squash, -0.07 * bell(0.7)); set(.gx, 0.7); set(.gy, 0.6)
        case .peek:
            if ends(2.6) { return }
            let way = s < 1.2 ? -1.0 : 1.0; set(.gx, way); set(.yaw, way * 0.34); set(.roll, way * -0.10); set(.gy, 0); set(.brow, 0.9); set(.slant, 0.1); set(.mouth, 0.5)
        case .worry:
            if ends(1.7) { return }
            set(.brow, 1); set(.slant, -1); set(.sweat, 1); set(.mouth, -0.35); set(.gx, 0.6 * sin(s * 7)); set(.squash, 0.05)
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
        return Look(gx: f(.gx, -1, 1), gy: f(.gy, -1, 1), yaw: f(.yaw, -0.5, 0.5), pitch: f(.pitch, -0.6, 0.6), roll: f(.roll, -1.7, 1.7) + tremble, squash: f(.squash, -0.25, 0.30),
                    openL: f(.openL) * lid, openR: f(.openR) * lid, smileL: f(.smileL), smileR: f(.smileR), wide: f(.wide, 0, 1.3), mouth: f(.mouth, -1, 1), open: f(.mouthOpen, 0, 1.1),
                    blush: f(.blush, 0, 1.2), dizzy: f(.dizzy), think: f(.think), shades: f(.shades), bob: x[C.bob.rawValue] * (tucked ? 0.5 : 1), turn: turn, sleep: asleep ? 1 : 0, time: t,
                    eyes: gaze, fancy: f(.fancy, 0, 1.2), brow: f(.brow), slant: f(.slant, -1, 1), ko: f(.ko), whirl: f(.whirl), tear: f(.tear), sweat: f(.sweat), wavy: f(.wavy), tongue: f(.tongue, 0, 1.2), notes: f(.notes))
    }
}
