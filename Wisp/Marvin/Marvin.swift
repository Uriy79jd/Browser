import SwiftUI

/// What Marvin is doing and feeling. Every part of him is a spring that chases a target, so nothing ever snaps.
@MainActor @Observable
final class Marvin {
    static let shared = Marvin()

    /// He never speaks. When something is on his mind it shows as a small picture, and sometimes you can tap it.
    struct Thought: Equatable { var icon = ""; var site: URL?; var label = ""; var tappable = false }

    enum Move { case wave, hop, spin, giggle, surprise, shy, dizzy, dance, ear(Bool), ding, nod, cheer, shake, stretch, munch }
    private(set) var asleep = false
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
    @ObservationIgnored var hiding = false   // shades on, for private tabs
    @ObservationIgnored var sad = false
    /// Sitting in the bar, where a glow around him would be cut off.
    @ObservationIgnored var tucked = false
    @ObservationIgnored private var halo = 1.0
    @ObservationIgnored var dozes = true
    /// Something to look at, from -1 to 1 each way. Nil lets him look around.
    @ObservationIgnored var interest: CGPoint? { didSet { if interest != nil { rouse() } } }

    private enum C: Int, CaseIterable { case yaw, pitch, roll, squash, open, smile, wide, gx, gy, mouth, mouthOpen, blush, power, earL, earR, armL, armR, antX, antY, dizzy, think, shades, bob }
    @ObservationIgnored private var x = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var v = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var goal = [Double](repeating: 0, count: C.allCases.count)
    @ObservationIgnored private var move: (Move, Double)?
    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var spin = 0.0
    @ObservationIgnored private var blinkAt = 2.0
    @ObservationIgnored private var glanceAt = 1.0
    @ObservationIgnored private var glance = CGPoint.zero
    @ObservationIgnored private var stirred = 0.0
    @ObservationIgnored private var follow = (y: 0.0, until: 0.0)
    @ObservationIgnored private var pulse = 0.0
    @ObservationIgnored private var pokes: [Double] = []
    @ObservationIgnored private var count = 0
    @ObservationIgnored private var fading: Task<Void, Never>?
    @ObservationIgnored var push = CGSize.zero          // how fast he is being carried

    /// Whether anything quick is happening.
    var busy: Bool { move != nil || interest != nil || thinking || pondering || waiting || scanning || flying || clock < follow.until || abs(push.width) + abs(push.height) > 4 || clock - stirred < 1.2 }

    init() { x[C.open.rawValue] = 1; x[C.earL.rawValue] = 0.7; x[C.earR.rawValue] = 0.7; x[C.mouth.rawValue] = 0.7 }

    // MARK: Reacting

    func play(_ m: Move) { move = (m, clock); rouse() }
    func rouse() { stirred = clock; if asleep { asleep = false } }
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
    func lookAlong(_ dy: Double) { follow = (dy > 0 ? -0.8 : 0.8, clock + 0.45) }
    /// A key was pressed: his light flickers.
    func keystroke() { pulse = 1; stirred = clock }

    /// A tap somewhere on him: x and y run from -1 to 1, up is positive.
    func poke(_ p: CGPoint) {
        let s = Sounds.shared, h = Haptics.shared
        if asleep { rouse(); play(.surprise); s.say(.surprise); h.double(); return }
        pokes = pokes.filter { clock - $0 < 2.6 } + [clock]
        count += 1
        if pokes.count >= 6 { pokes = []; play(.dizzy); s.say(.dizzy); h.giggle(); return }
        if p.y > 0.62, abs(p.x) < 0.3 { play(.ding); s.phrase([12], glass: true, volume: 0.20); h.double(); return }
        if abs(p.x) > 0.36, p.y > 0.30 { play(.ear(p.x > 0)); s.say(.curious); h.tick(); return }
        if p.y < -0.18 { play(.giggle); s.say(.giggle); h.giggle(); return }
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

    /// Advances him by one frame and returns what to draw.
    func frame(_ dt: Double, still: Bool) -> DroidUniforms {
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
        pulse *= exp(-dt * 7)
        halo += ((tucked ? 0 : 1) - halo) * min(1, dt * 6)
        if thinking { look = CGPoint(x: 0.55 * sin(t * 0.7), y: 0.85) }
        // Typing: down at the words, then up and away to turn them over.
        let musing = 0.5 + 0.5 * sin(t * 0.85)
        if pondering { look = musing > 0.62 ? CGPoint(x: 0.55, y: 0.80) : CGPoint(x: -0.55 + 0.35 * sin(t * 1.7), y: -0.90) }
        if waiting { look = CGPoint(x: 0.60 * sin(t * 0.9), y: 0.70) }
        if scanning {
            let line = (t * 0.62).truncatingRemainder(dividingBy: 1), page = (t * 0.124).truncatingRemainder(dividingBy: 1)
            look = CGPoint(x: line < 0.86 ? -0.85 + 1.7 * line / 0.86 : 0.85 - 1.7 * (line - 0.86) / 0.14, y: -0.35 - 0.3 * page)
        }
        if flying { look = CGPoint(x: 0, y: 0.75) }

        set(.yaw, look.x * 0.42 + 0.05 * sin(t * 0.6)); set(.pitch, -look.y * 0.17); set(.roll, 0.035 * sin(t * 0.8) * lively - look.x * 0.03)
        set(.squash, 0.018 * sin(t * 1.9)); set(.open, 1); set(.smile, 0); set(.wide, 0); set(.gx, look.x); set(.gy, look.y)
        set(.mouth, sad ? -0.65 : 0.75); set(.mouthOpen, 0); set(.blush, 0.55); set(.power, 0.6 + 0.12 * sin(t * 1.4))
        set(.earL, 0.72 + 0.07 * sin(t * 1.1)); set(.earR, 0.72 + 0.07 * sin(t * 1.1 + 0.6)); set(.armL, 0.10 + 0.05 * sin(t * 1.5)); set(.armR, 0.10 + 0.05 * sin(t * 1.5 + 1))
        set(.antX, 0.16 + 0.10 * sin(t * 1.3)); set(.antY, 0.1 * sin(t * 1.7)); set(.dizzy, 0); set(.think, thinking ? 1 : 0); set(.shades, hiding ? 1 : 0)
        set(.bob, (0.055 * sin(t * 1.5) + 0.02 * sin(t * 2.7)) * lively)
        if sad { set(.earL, 0.25); set(.earR, 0.25); set(.open, 0.85) }
        if thinking { set(.mouth, 0.15); set(.armR, 0.62); set(.earL, 0.95) }
        if flying {
            set(.armL, 0.42 + 0.06 * sin(t * 9)); set(.armR, 0.42 + 0.06 * sin(t * 9 + 1)); set(.earL, 0.35 + 0.16 * sin(t * 13)); set(.earR, 0.35 + 0.16 * sin(t * 13 + 0.5))
            set(.power, 1); set(.squash, -0.05); set(.mouth, 0.3); set(.wide, 0.2); set(.think, 1); add(.yaw, 0.16 * sin(t * 1.1)); add(.gx, 0.5 * sin(t * 1.1))
        }
        if pondering {      // a hand to his chin while he guesses
            let away = musing > 0.62
            set(.armR, 0.66 + 0.03 * sin(t * 2.2)); set(.mouth, away ? 0.05 : 0.35); set(.roll, away ? 0.10 : -0.03); set(.earL, 0.95); set(.earR, 0.80 + 0.12 * pulse)
            set(.power, 0.55 + 0.75 * pulse); set(.think, away ? 0.8 : 0); set(.wide, 0.15)
        }
        if waiting { set(.think, 1); set(.mouth, 0.2); set(.earL, 0.92); set(.earR, 0.92); set(.power, 0.75 + 0.25 * sin(t * 4)); set(.roll, 0.06 * sin(t * 0.9)) }
        if scanning { set(.mouth, 0.35); set(.earL, 0.85); set(.earR, 0.85); set(.power, 0.7); set(.open, 0.86) }
        if listening, !thinking, !pondering, !waiting {
            let b = t * 2 * .pi / 1.15
            add(.roll, 0.075 * sin(b)); add(.bob, 0.022 * abs(sin(b))); add(.earL, 0.08 * sin(b)); add(.earR, -0.08 * sin(b)); set(.mouth, 0.95)
        }
        if asleep {
            set(.open, 0.02); set(.earL, 0.12); set(.earR, 0.12); set(.roll, 0.10); set(.pitch, 0.16); set(.yaw, 0.1); set(.gx, 0); set(.gy, 0); set(.mouth, 0.35); set(.armL, 0); set(.armR, 0)
            set(.power, 0.22 + 0.12 * sin(t * 0.9)); set(.bob, 0.03 * sin(t * 0.9) - 0.03); set(.squash, 0.028 * sin(t * 0.9)); set(.mouthOpen, 0.12 + 0.10 * sin(t * 0.9)); set(.blush, 0.8)
        }
        spin = 0
        perform(t)

        // Being carried swings everything loose.
        add(.antX, -push.width * 0.0022); add(.roll, -push.width * 0.00035); add(.earL, push.height * 0.0009 + push.width * 0.0004); add(.earR, push.height * 0.0009 - push.width * 0.0004)
        add(.armL, push.height * 0.0008); add(.armR, push.height * 0.0008); add(.squash, -min(abs(push.height), 900) * 0.00010)
        push = CGSize(width: push.width * 0.90, height: push.height * 0.90)

        for c in C.allCases {
            let i = c.rawValue
            let (k, d): (Double, Double) = switch c {
            case .antX, .antY: (150, 5.5)
            case .earL, .earR: (230, 13)
            case .squash, .bob: (240, 13)
            case .gx, .gy: (420, 34)
            case .open, .mouthOpen: (900, 52)
            case .smile, .dizzy: (520, 42)
            case .armL, .armR: (170, 16)
            default: (110, 15)
            }
            let steps = 2, h = min(dt, 0.05) / Double(steps)
            for _ in 0..<steps { v[i] += (k * (goal[i] - x[i]) - d * v[i]) * h; x[i] += v[i] * h }
        }

        // Blinking sits on top of everything.
        var lid = 1.0
        if t > blinkAt {
            let b = (t - blinkAt) / 0.16
            if b >= 1 { blinkAt = t + (Double.random(in: 0...1) < 0.2 ? 0.12 : .random(in: 1.8...5)) } else { lid = abs(b * 2 - 1) }
        }
        return uniforms(t, lid: lid, still: still)
    }

    private func perform(_ t: Double) {
        guard let (m, start) = move else { return }
        let s = t - start
        func ends(_ d: Double) -> Bool { if s > d { move = nil; return true }; return false }
        func bell(_ d: Double) -> Double { sin(min(s / d, 1) * .pi) }
        switch m {
        case .wave:
            if ends(1.7) { return }
            set(.armR, 0.92 + 0.13 * sin(s * 15)); set(.roll, 0.10); set(.mouth, 1); set(.mouthOpen, 0.55); set(.earR, 1.02); set(.earL, 0.95); set(.blush, 0.9); set(.gx, 0); set(.gy, 0.1); set(.yaw, 0.08)
        case .hop:
            if ends(0.9) { return }
            set(.squash, s < 0.14 ? 0.20 : -0.12 * bell(0.9)); add(.bob, s < 0.14 ? -0.05 : 0.30 * sin(min((s - 0.14) / 0.6, 1) * .pi)); set(.smile, 1); set(.mouth, 1); set(.armL, 0.85); set(.armR, 0.85); set(.earL, 1.1); set(.earR, 1.1)
        case .spin:
            if ends(1.05) { return }
            let e = min(s / 0.95, 1), q = e * e * (3 - 2 * e)
            spin = q * 2 * .pi
            set(.armL, 0.6); set(.armR, 0.6); set(.smile, 1); set(.mouthOpen, 0.7); add(.bob, 0.16 * bell(1)); set(.antX, -1.2 * bell(1)); set(.yaw, 0)
        case .giggle:
            if ends(1.1) { return }
            add(.roll, 0.10 * sin(s * 26) * (1 - s / 1.1)); set(.smile, 1); set(.mouth, 1); set(.mouthOpen, 0.55 + 0.25 * sin(s * 26)); set(.blush, 1.1); set(.earL, 0.8 + 0.2 * sin(s * 30)); set(.earR, 0.8 - 0.2 * sin(s * 30)); set(.armL, 0.42); set(.armR, 0.42)
            add(.squash, 0.05 * sin(s * 26))
        case .surprise:
            if ends(0.95) { return }
            set(.wide, 1.2); set(.mouthOpen, 0.65); set(.mouth, 0); set(.earL, 1.2); set(.earR, 1.2); set(.armL, 0.62); set(.armR, 0.62); add(.bob, 0.18 * bell(0.6)); set(.squash, -0.10); set(.power, 1.1)
        case .shy:
            if ends(1.8) { return }
            set(.smile, 1); set(.blush, 1.35); set(.armL, 0.74); set(.armR, 0.74); set(.roll, 0.13); set(.yaw, -0.22); set(.earL, 0.45); set(.earR, 0.45); set(.mouth, 0.9); set(.pitch, 0.12)
        case .dizzy:
            if ends(2.4) { return }
            set(.dizzy, 1); set(.roll, 0.24 * sin(s * 5.5)); set(.yaw, 0.35 * sin(s * 4)); set(.mouth, -0.6); set(.earL, 0.3 + 0.2 * sin(s * 8)); set(.earR, 0.3 - 0.2 * sin(s * 8)); add(.bob, 0.05 * sin(s * 7)); set(.gx, 0); set(.gy, 0)
        case .dance:
            if ends(2.7) { return }
            let b = s * 2 * .pi / 0.64
            set(.roll, 0.17 * sin(b)); add(.bob, 0.07 * abs(sin(b))); set(.armL, 0.5 + 0.38 * sin(b)); set(.armR, 0.5 - 0.38 * sin(b)); set(.smile, 1); set(.mouth, 1); set(.mouthOpen, 0.3); set(.squash, 0.06 * cos(b * 2)); set(.earL, 0.85 + 0.2 * sin(b)); set(.earR, 0.85 - 0.2 * sin(b))
        case .ear(let right):
            if ends(1.0) { return }
            let f = 0.4 * sin(s * 40) * (1 - s)
            if right { set(.earR, 0.75 + f); set(.gx, 1); set(.yaw, 0.4) } else { set(.earL, 0.75 + f); set(.gx, -1); set(.yaw, -0.4) }
            set(.mouthOpen, 0.2); set(.wide, 0.4)
        case .ding:
            if ends(1.2) { return }
            if s < 0.05 { v[C.antX.rawValue] += 1.6 }
            set(.power, 1.5 * (1 - s / 1.2) + 0.6); set(.gy, 1); set(.gx, 0.1); set(.pitch, -0.2); set(.wide, 0.7); set(.mouth, 0.9); set(.mouthOpen, 0.35)
        case .nod:
            if ends(0.8) { return }
            add(.pitch, 0.18 * sin(s * 16)); set(.smile, 1); set(.mouth, 1)
        case .cheer:
            if ends(1.5) { return }
            set(.armL, 0.98 + 0.08 * sin(s * 18)); set(.armR, 0.98 - 0.08 * sin(s * 18)); set(.smile, 1); set(.mouth, 1); set(.mouthOpen, 0.75); add(.bob, 0.20 * abs(sin(s * 6.5))); set(.squash, 0.07 * cos(s * 13)); set(.earL, 1.1); set(.earR, 1.1); set(.power, 1.2); set(.blush, 1)
        case .munch:
            if ends(1.0) { return }
            set(.mouthOpen, 0.45 + 0.45 * sin(s * 25)); set(.squash, 0.07 * sin(s * 25)); set(.smile, s > 0.55 ? 1 : 0); set(.blush, 1); set(.gy, -0.2)
        case .shake:
            if ends(0.8) { return }
            set(.yaw, 0.38 * sin(s * 17) * (1 - s / 0.8)); set(.mouth, -0.4); set(.earL, 0.4); set(.earR, 0.4)
        case .stretch:
            if ends(1.8) { return }
            set(.armL, 0.95 * bell(1.8)); set(.armR, 0.95 * bell(1.8)); set(.squash, -0.14 * bell(1.8)); set(.mouthOpen, 0.85 * bell(1.4)); set(.open, 1 - 0.95 * bell(1.5)); set(.earL, 1.1 * bell(1.8)); set(.earR, 1.1 * bell(1.8))
        }
    }

    /// Looking straight ahead, close up, for his picture.
    func portrait() -> DroidUniforms {
        var u = uniforms(1.2, lid: 1, still: true)
        u.zoom = 1.12; u.bob = -0.42; u.halo = 0; u.power = 0.7; u.blush = 0.55; u.gaze = .zero; u.yaw = 0; u.roll = 0; u.antX = 0.15
        return u
    }

    /// Standing still and facing you.
    func figure(hiding: Bool) -> DroidUniforms {
        var u = uniforms(1.2, lid: 1, still: true)
        u.gaze = .zero; u.yaw = 0; u.roll = 0; u.antX = 0.15; u.armL = 0.12; u.armR = 0.12; u.power = 0.7; u.blush = 0.55; u.shades = hiding ? 1 : 0
        return u
    }

    private func uniforms(_ t: Double, lid: Double, still: Bool) -> DroidUniforms {
        func f(_ c: C) -> Float { Float(x[c.rawValue]) }
        let s = Style.shared, w = s.world.colors, c = s.shellColors
        var u = DroidUniforms()
        u.shell = rgb(c.shell); u.trim = rgb(c.trim); u.light = rgb(s.light)
        u.skyTop = w.top; u.skyLow = w.low; u.sun = w.sun
        u.time = Float(t); u.zoom = 1.95
        u.yaw = f(.yaw) + Float(spin); u.pitch = f(.pitch); u.roll = f(.roll); u.squash = max(min(f(.squash), 0.3), -0.25)
        let open = max(0.0, min(1, x[C.open.rawValue])) * lid
        u.eyeL = Float(open); u.eyeR = Float(open)
        u.smileEyes = f(.smile); u.wide = max(0, f(.wide))
        u.gaze = SIMD2(max(-1, min(1, f(.gx))), max(-1, min(1, f(.gy))))
        u.mouth = f(.mouth); u.mouthOpen = max(0, min(1, f(.mouthOpen)))
        u.blush = max(0, min(1.3, f(.blush))); u.power = max(0, min(1.4, f(.power)))
        u.earL = f(.earL); u.earR = f(.earR); u.armL = f(.armL); u.armR = f(.armR)
        u.antX = max(-1.6, min(1.6, f(.antX))); u.antY = f(.antY)
        u.outfit = Float(s.outfit.rawValue); u.shades = max(0, min(1, f(.shades))); u.dizzy = max(0, min(1, f(.dizzy))); u.think = max(0, min(1, f(.think)))
        u.bob = f(.bob) * (tucked ? 0.45 : 1); u.halo = Float(halo); u.night = s.world.dark && s.world.id != "rain" && s.world.id != "dusk" ? 1 : 0
        if s.pageLight == true, s.world.dark { u.night = 0; u.skyTop = rgb(0xDDE6F5); u.skyLow = rgb(0xFFF4E6); u.sun = rgb(0xFFF6E0) }     // bright pages light him too
        return u
    }
}
