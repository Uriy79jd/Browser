import SwiftUI
import UIKit

/// Where each card sits. The page in focus is centred, the next one overlaps it from the right, and older ones pile up at the left edge.
struct DeckShape: Equatable {
    var card: CGSize, left: CGFloat, top: CGFloat, bottom: CGFloat
    private var reach: Double, bend: Double
    private static let a = 0.45

    init(full: CGSize, safe: UIEdgeInsets) {
        let tall = full.height > full.width, room = full.height - safe.top - 46 - max(safe.bottom, 12) - 72
        let ratio: CGFloat = tall ? 1.82 : 0.62, space = tall ? max(room - 150, room * 0.8) : room
        var w = min(full.width * 0.69, 430)
        if w * ratio > space { w = max(80, space / ratio) }
        card = CGSize(width: w, height: w * ratio)
        left = (full.width - w) / 2; top = safe.top + 46; bottom = top + w * ratio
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
    @ObservationIgnored private(set) var ids: [UUID] = []
    @ObservationIgnored private var link: CADisplayLink?
    @ObservationIgnored private var last = 0.0
    @ObservationIgnored private var held = false
    @ObservationIgnored private var from = 0.0
    @ObservationIgnored private var lifted: UUID?
    @ObservationIgnored private var leaving: Set<UUID> = []
    @ObservationIgnored private var focus = 0
    @ObservationIgnored var passed: (Int, Double) -> Void = { _, _ in }
    @ObservationIgnored var left: (UUID) -> Void = { _ in }

    func open(_ list: [UUID], at i: Int) {
        ids = list; leaving = []; lifts = [:]
        places = Dictionary(uniqueKeysWithValues: list.enumerated().map { ($1, Spring(x: Double($0), to: Double($0))) })
        pos = Spring(x: Double(i), to: Double(i)); focus = i
        enter = Spring(x: 0, to: 1, k: 130, c: 19)
        run()
    }
    /// The tabs changed: everyone slides to a new place.
    func sync(_ list: [UUID]) {
        ids = list
        for (i, id) in list.enumerated() { if places[id] == nil { places[id] = Spring(x: Double(i) + 0.7, to: Double(i)) } else { places[id]!.to = Double(i) } }
        for id in places.keys where !list.contains(id) { places[id] = nil; lifts[id] = nil; leaving.remove(id) }
        pos.to = min(max(pos.to, 0), Double(max(list.count - 1, 0)))
        run()
    }
    func distance(_ id: UUID) -> Double { ((places[id]?.x ?? 0) - pos.x) * (1 + (1 - enter.x) * 1.1) }
    func lift(_ id: UUID) -> CGFloat { lifts[id]?.x ?? 0 }

    func go(to i: Int) { pos.to = Double(min(max(i, 0), max(ids.count - 1, 0))); run() }

    // MARK: Under a finger

    func pan(_ g: UIPanGestureRecognizer, shape: DeckShape) {
        let t = g.translation(in: g.view), v = g.velocity(in: g.view)
        switch g.state {
        case .began:
            held = true; from = pos.x; lifted = nil
            if abs(v.y) > abs(v.x) * 1.15 {
                let p = CGPoint(x: g.location(in: g.view).x - t.x, y: g.location(in: g.view).y - t.y)
                lifted = ids.reversed().first { !leaving.contains($0) && distance($0) < 2.2 && shape.rect(distance($0)).contains(p) }
            }
        case .changed:
            if let id = lifted {
                lifts[id] = Spring(x: t.y < 0 ? t.y : t.y * 0.22, v: 0, to: 0)
            } else {
                let raw = from - t.x / shape.slot, top = Double(max(ids.count - 1, 0))
                pos.x = raw < 0 ? raw * 0.32 : raw > top ? top + (raw - top) * 0.32 : raw      // a soft end
                pos.v = -v.x / shape.slot; pos.to = pos.x
            }
        default:
            held = false
            if let id = lifted {
                let away = g.state == .ended && (t.y < -shape.card.height * 0.26 || v.y < -850)
                lifts[id] = Spring(x: lifts[id]?.x ?? 0, v: v.y, to: away ? -(shape.bottom + 60) : 0, k: away ? 90 : 240, c: away ? 17 : 21)
                if away { leaving.insert(id) }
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
    func dismiss(_ id: UUID, shape: DeckShape) { leaving.insert(id); lifts[id] = Spring(x: lift(id), v: -300, to: -(shape.bottom + 60), k: 90, c: 17); run() }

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
        }
        for id in leaving where (lifts[id]?.x ?? 0) < (lifts[id]?.to ?? 0) * 0.86 { leaving.remove(id); left(id) }
        for (id, s) in lifts where s.still && s.to == 0 && id != lifted { lifts[id] = nil }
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
