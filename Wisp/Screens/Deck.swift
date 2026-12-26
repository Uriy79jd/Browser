import SwiftUI
import UIKit

/// Where each card sits. The page in focus is centred, the next one overlaps it from the right, and older ones pile up at the left edge.
struct DeckShape: Equatable {
    var card: CGSize, left: CGFloat, top: CGFloat, bottom: CGFloat
    private var reach: Double, bend: Double
    private static let a = 0.45

    init(full: CGSize, safe: UIEdgeInsets) {
        let tall = full.height > full.width, room = full.height - safe.top - 46 - max(safe.bottom, 12) - 54 - 22
        let ratio: CGFloat = tall ? 2.0 : 0.62
        var w = min(full.width * 0.735, 460)
        if w * ratio > room { w = max(80, room / ratio) }
        card = CGSize(width: w, height: w * ratio)
        left = (full.width - w) / 2; top = safe.top + 46 + max(0, room - w * ratio) * 0.42; bottom = top + w * ratio
        reach = Double(max(left - 1, 1)) / log(1 + Self.a)
        bend = log(max(1.5, (exp(Double(full.width * 0.70 - 1) / reach) - 1) / Self.a))
    }
    /// `d` counts cards from the one in focus: 0 is centred, 1 is the next, -1 the one before.
    func x(_ d: Double) -> CGFloat { 1 + reach * log(1 + Self.a * exp(bend * min(d, 4))) }
    func scale(_ d: Double) -> CGFloat { 1 + 0.024 * max(-4, min(1.6, d)) }
    var slot: CGFloat { x(1) - x(0) }
    func rect(_ d: Double) -> CGRect {
        let s = scale(d), h = card.height * s
        return CGRect(x: x(d), y: top + (card.height - h) / 2, width: card.width * s, height: h)
    }
}

/// Moves the cards. Everything is a spring stepped once a frame, so you can catch the stack mid-flight and flick it again.
@MainActor @Observable
final class Deck: NSObject {
    struct Spring {
        var x = 0.0, v = 0.0, to = 0.0, k = 195.0, c = 25.5
        mutating func step(_ h: Double) { v += (k * (to - x) - c * v) * h; x += v * h }
        var still: Bool { abs(to - x) < 0.001 && abs(v) < 0.01 }
    }
    private(set) var pos = Spring()
    private(set) var places: [UUID: Spring] = [:]
    private(set) var lifts: [UUID: Spring] = [:]
    private(set) var enter = Spring()
    /// The cards are all the way out, and the control they came from is long gone.
    private(set) var arrived = false
    @ObservationIgnored private var cleared = false
    @ObservationIgnored private var gripped = false
    @ObservationIgnored var sank: () -> Void = {}
    @ObservationIgnored private(set) var ids: [UUID] = []
    /// The control the cards pour out of, or nil when they simply spread out from the page.
    @ObservationIgnored private(set) var origin: CGRect?
    private(set) var sways: [UUID: Spring] = [:]
    @ObservationIgnored private var warned = false
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var held = false
    @ObservationIgnored private var from = 0.0
    @ObservationIgnored private var lifted: UUID?
    @ObservationIgnored private var leaving: Set<UUID> = []
    @ObservationIgnored private var focus = 0
    @ObservationIgnored var passed: (Int, Double) -> Void = { _, _ in }
    @ObservationIgnored var left: (UUID) -> Void = { _ in }

    func open(_ list: [UUID], at i: Int, from: CGRect? = nil, held grip: Bool = false) {
        ids = list; leaving = []; lifts = [:]; sways = [:]; origin = from
        places = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($1, Spring(x: Double($0), to: Double($0))) })
        pos = Spring(x: Double(i), to: Double(i)); focus = i
        enter = Spring(x: grip ? enter.x : 0, to: grip ? enter.to : 1, k: from == nil ? 90 : 25, c: from == nil ? 16.5 : 8.6)
        run()
    }
    /// Called just before the cards are shown, so nothing is left over from last time.
    func prepare(_ from: CGRect?) { origin = from; arrived = false; cleared = false; gripped = false; ids = []; places = [:]; lifts = [:]; sways = [:]; enter = Spring(x: 0, to: 0, k: 34, c: 10) }
    /// How far the page has cleared out of the way. It is gone before the first card shows its picture, so you never see it twice.
    var away: Double { cleared ? 1 : Self.smooth(0.02, 0.40, enter.x) }
    /// The rest of the bar steps aside while one part of it turns into a card, and the buttons for the cards take its place.
    var barLeft: Double { arrived ? 0 : 1 - Self.smooth(0.04, 0.34, enter.x) }
    var buttonsIn: Double { arrived || origin == nil ? 1 : Self.smooth(0.66, 0.96, enter.x) }
    static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = max(0, min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    /// Swiping up from the bar draws the cards out as far as your finger has gone.
    func rise(_ p: Double) { gripped = true; enter.x = p; enter.to = p; enter.v = 0; run() }
    func release(_ open: Bool, _ speed: Double = 0) {
        gripped = false; enter.v = min(speed, 2.4); enter.to = open ? 1 : 0
        if !open { enter.k = 120; enter.c = 23 } else { enter.k = 32; enter.c = 9.9 }
        run()
    }
    /// The tabs changed: everyone slides to a new place.
    func sync(_ list: [UUID]) {
        // Cards after one that left have already started closing the gap, so they carry on from there.
        for (i, id) in ids.enumerated() where !list.contains(id) { for later in ids.dropFirst(i + 1) { places[later]?.x -= 0.6 * gone(id) } }
        ids = list
        for (i, id) in list.enumerated() { if places[id] == nil { places[id] = Spring(x: Double(i) + 0.7, to: Double(i)) } else { places[id]!.to = Double(i) } }
        for id in places.keys where !list.contains(id) { places[id] = nil; lifts[id] = nil; sways[id] = nil; leaving.remove(id) }
        pos.to = min(max(pos.to, 0), Double(max(list.count - 1, 0)))
        run()
    }
    func distance(_ id: UUID) -> Double {
        var d = (places[id]?.x ?? 0) - pos.x
        if !lifts.isEmpty, let mine = ids.firstIndex(of: id) { for (i, other) in ids.enumerated() where i < mine { d -= 0.6 * gone(other) } }
        return origin == nil ? d * (1 + (1 - enter.x) * 1.1) : d
    }
    /// How far a card is on its way out, 0...1.
    func gone(_ id: UUID) -> Double { let p = max(0, min(1, Double(-(lifts[id]?.x ?? 0)) / 420)); return p * p * (3 - 2 * p) }
    func sway(_ id: UUID) -> CGFloat { sways[id]?.x ?? 0 }
    /// How much of a card has come out of the control so far. The one in focus leads and the others follow.
    func birth(_ d: Double) -> Double { guard origin != nil else { return 1 }; let k = min(abs(d), 3) * 0.12; return max(0, (enter.x - k) / (1 - k)) }
    /// The shape of a card on its way out. It starts as the control itself, stretches upward while its foot holds on, then lets go and becomes the card.
    func form(_ d: Double, _ shape: DeckShape) -> (rect: CGRect, corner: CGFloat, shown: Double, titled: Double) {
        let end = shape.rect(d)
        guard let o = origin else { return (end, 27, 1, 1) }
        let e = birth(d), over = max(0, e - 1)
        func ease(_ a: Double, _ b: Double) -> CGFloat { CGFloat(Self.smooth(a, b, e)) }
        func go(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
        let head = ease(0.04, 0.88), foot = ease(0.32, 0.96), side = ease(0.12, 0.92)
        let w = go(o.width, end.width, side) * (1 + over * 0.10), top = go(o.minY, end.minY, head) - over * 26, low = go(o.maxY, end.maxY, foot) - over * 10
        let r = CGRect(x: go(o.midX, end.midX, side) - w / 2, y: top, width: w, height: max(low - top, 20))
        return (r, go(min(o.height, o.width) / 2, 27, side), Double(ease(0.28, 0.54)), Double(ease(0.80, 1)))
    }
    func lift(_ id: UUID) -> CGFloat { lifts[id]?.x ?? 0 }

    func go(to i: Int) { pos.to = Double(min(max(i, 0), max(ids.count - 1, 0))); run() }

    // MARK: Under a finger

    func pan(_ g: UIPanGestureRecognizer, shape: DeckShape) {
        let t = g.translation(in: g.view), v = g.velocity(in: g.view)
        switch g.state {
        case .began:
            held = true; from = pos.x; lifted = nil; warned = false
            if abs(v.y) > abs(v.x) * 1.15 {
                let p = CGPoint(x: g.location(in: g.view).x - t.x, y: g.location(in: g.view).y - t.y)
                lifted = ids.reversed().first { !leaving.contains($0) && distance($0) < 2.2 && shape.rect(distance($0)).contains(p) }
            }
        case .changed:
            if let id = lifted {
                lifts[id] = Spring(x: t.y < 0 ? t.y : t.y * 0.22, v: 0, to: 0); sways[id] = Spring(x: t.x * 0.7, v: 0, to: 0, k: 240, c: 21)
                let past = t.y < -shape.card.height * 0.26
                if past != warned { warned = past; Haptics.shared.tick() }
            } else {
                let raw = from - t.x / shape.slot, top = Double(max(ids.count - 1, 0))
                pos.x = raw < 0 ? raw * 0.32 : raw > top ? top + (raw - top) * 0.32 : raw      // a soft end
                pos.v = -v.x / shape.slot; pos.to = pos.x
            }
        default:
            held = false
            if let id = lifted {
                let away = g.state == .ended && (t.y < -shape.card.height * 0.26 || v.y < -850)
                lifts[id] = Spring(x: lifts[id]?.x ?? 0, v: max(v.y, -1700), to: away ? -(shape.bottom + 60) : 0, k: away ? 44 : 240, c: away ? 12.2 : 21)
                sways[id] = Spring(x: sways[id]?.x ?? 0, v: v.x * 0.7, to: away ? (sways[id]?.x ?? 0) * 2.2 + v.x * 0.12 : 0, k: away ? 40 : 240, c: away ? 13 : 21)
                if away { leaving.insert(id); Sounds.shared.sweep() }
                lifted = nil
            } else {
                let speed = -v.x / shape.slot, far = pos.x + max(-7, min(7, speed * 0.24))
                var next = far.rounded()
                if next == from.rounded(), abs(speed) > 1.1 { next += speed > 0 ? 1 : -1 }     // a light flick always moves one
                pos.v = speed; pos.to = min(max(next, 0), Double(max(ids.count - 1, 0)))
            }
        }
        run()
    }
    func dismiss(_ id: UUID, shape: DeckShape) { leaving.insert(id); lifts[id] = Spring(x: lift(id), v: -300, to: -(shape.bottom + 60), k: 44, c: 12.2); sways[id] = Spring(x: 0, v: 0, to: Double.random(in: -60...60), k: 40, c: 13); run() }

    // MARK: Each frame

    private func run() {
        if link == nil { let l = CADisplayLink(target: self, selector: #selector(step)); l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120); l.add(to: .main, forMode: .common); link = l; last = 0 }
        if link?.isPaused == true { last = 0; link?.isPaused = false }
    }
    func stop() { link?.invalidate(); link = nil }

    @objc private func step(_ l: CADisplayLink) {
        let dt = last == 0 ? 1 / 60 : min(l.timestamp - last, 0.05); last = l.timestamp
        let h = dt / 4
        for _ in 0..<4 {
            if !held || lifted != nil { pos.step(h) }
            enter.step(h)
            for id in places.keys { places[id]!.step(h) }
            for id in lifts.keys where id != lifted { lifts[id]!.step(h) }
            for id in sways.keys where id != lifted { sways[id]!.step(h) }
        }
        if !gripped, origin != nil {
            if enter.to == 1 {
                if !cleared, enter.x > 0.42 { cleared = true }
            } else if enter.to == 0, !arrived, enter.x < 0.006 { enter = Spring(); sank() }
        }
        if !gripped, !arrived, enter.to == 1, enter.x > 0.985 { arrived = true }
        for id in leaving where (lifts[id]?.x ?? 0) < (lifts[id]?.to ?? 0) * 0.80 { leaving.remove(id); left(id) }
        for (id, s) in lifts where s.still && s.to == 0 && id != lifted { lifts[id] = nil; sways[id] = nil }
        let f = Int(pos.x.rounded())
        if f != focus, ids.indices.contains(f) { focus = f; passed(f, pos.v) }
        if !held, pos.still, enter.still, lifts.isEmpty, places.values.allSatisfy(\.still) { l.isPaused = true }
    }
}

/// One finger for the whole stack: sideways moves through it, up throws a card away.
struct DeckPan: UIGestureRecognizerRepresentable {
    var moved: (UIPanGestureRecognizer) -> Void
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer { let g = UIPanGestureRecognizer(); g.maximumNumberOfTouches = 1; return g }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) { moved(g) }
}

/// The control itself turning to liquid. It swells upward into the first card, and what is left of it at the bottom pinches off and becomes a button again.
struct Neck: View {
    var from: CGRect, card: CGRect, corner: CGFloat, e: Double, color: Color, words: String?
    var body: some View {
        if e > 0.001, e < 0.995 {
            let gap = from.minY - card.maxY, left = max(0, min(1, 1.14 - max(0, gap) / 64))       // how much of the neck is left
            Canvas { g, _ in
                g.addFilter(.alphaThreshold(min: 0.5, color: color)); g.addFilter(.blur(radius: 9))
                g.drawLayer { l in
                    l.fill(Path(roundedRect: from.insetBy(dx: -0.5, dy: -0.5), cornerRadius: from.height / 2, style: .continuous), with: .color(.black))
                    l.fill(Path(roundedRect: card.insetBy(dx: -0.5, dy: -0.5), cornerRadius: corner, style: .continuous), with: .color(.black))
                    if gap > -34, left > 0.02 {
                        let a = card.width * 0.44 * left, b = from.width * 0.46 * left, waist = min(a, b) * left * left * 0.70 + 8 * left, y0 = card.maxY - 26, y1 = from.minY + 14, x0 = card.midX, x1 = from.midX, m = (y0 + y1) / 2, xm = (x0 + x1) / 2
                        var neck = Path()
                        neck.move(to: CGPoint(x: x0 - a, y: y0)); neck.addQuadCurve(to: CGPoint(x: xm - waist, y: m), control: CGPoint(x: xm - waist * 1.15, y: y0 + (m - y0) * 0.45))
                        neck.addQuadCurve(to: CGPoint(x: x1 - b, y: y1), control: CGPoint(x: xm - waist * 1.15, y: m + (y1 - m) * 0.55)); neck.addLine(to: CGPoint(x: x1 + b, y: y1))
                        neck.addQuadCurve(to: CGPoint(x: xm + waist, y: m), control: CGPoint(x: xm + waist * 1.15, y: m + (y1 - m) * 0.55)); neck.addQuadCurve(to: CGPoint(x: x0 + a, y: y0), control: CGPoint(x: xm + waist * 1.15, y: y0 + (m - y0) * 0.45)); neck.closeSubpath()
                        l.fill(neck, with: .color(.black))
                    }
                }
            }
            .shadow(color: .black.opacity(0.22), radius: 18, y: 5)
            .overlay(alignment: .topLeading) {
                if let words {      // the address rides up with it and dissolves
                    let gone = Deck.smooth(0.04, 0.24, e)
                    Text(words).label(17, .medium).lineLimit(1).minimumScaleFactor(0.82).truncationMode(.middle).padding(.horizontal, 26).frame(width: from.width, height: from.height)
                        .scaleEffect(1 + 0.12 * gone).blur(radius: 5 * gone).opacity(1 - gone).offset(x: from.minX, y: from.minY + (card.minY - from.minY) * 0.5)
                }
            }
            .opacity(min(1, e / 0.05) * (1 - Deck.smooth(0.90, 0.995, e))).allowsHitTesting(false).accessibilityHidden(true)
        }
    }
}

/// The page making room for the cards: it settles back toward the bar and is gone.
struct Leaving: ViewModifier {
    enum Flight { case none, flying, landed }      // a picture of the page is travelling in its place
    var deck: Deck, on: Bool, flight = Flight.none
    func body(content: Content) -> some View {
        let a = on ? deck.away : 0
        content.animation(on || flight != .none ? nil : .easeOut(duration: 0.35)) {
            $0.scaleEffect(1 - 0.10 * a, anchor: UnitPoint(x: 0.5, y: 0.92)).opacity(flight == .flying ? 0 : 1 - a)
        }
    }
}

/// The bar fading back while the cards are being drawn out of it.
struct StepAside: ViewModifier {
    var deck: Deck, on: Bool
    func body(content: Content) -> some View { let a = on ? max(0.012, deck.barLeft) : 1; content.animation(nil) { $0.opacity(a) } }
}
