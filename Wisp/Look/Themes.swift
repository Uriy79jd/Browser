import MetalKit
import SwiftUI

/// The moving themes. One dissolves into the next, and they lean toward a finger.
final class SkyCanvas: Canvas3 {
    private(set) var world: World?
    var speed: Float = 1, lift: Float = 0, dim: Float = 0
    var touch = SIMD2<Float>(0.5, 0.5), touching = false
    var still = false { didSet { settle = 0 } }
    private var now: Plates.Pair?, before: Plates.Pair?, life = Life(), was = Life()
    private var time: Float = 40, glow: Float = 0, liftNow: Float = 0, dimNow: Float = 0, blend: Float = 1, settle = 0, brisk = false

    /// A phone that opens up is wider than it is tall, and every theme has a wide picture for that.
    private var wide = false
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width > bounds.height * 1.15
        if bounds.width > 20, w != wide { wide = w; if let world { load(world) } }
    }
    func show(_ w: World) {
        guard w != world else { return }
        brisk = w.id == "private" || world?.id == "private"; world = w
        load(w)
    }
    private func load(_ w: World) {
        let wide = wide
        Task { [weak self] in
            guard let pair = await Plates.shared.pair(w.id, wide: wide), let self, self.world == w, self.wide == wide else { return }
            self.before = self.now; self.was = self.life; self.now = pair; self.life = Life.of(w.id); self.blend = 0; self.settle = 0
            if self.isPaused { self.blend = 1; self.before = nil; self.draw() }       // nobody is watching, so it is simply there
        }
    }

    override func draw(in view: MTKView) {
        let dt = Float(tick()); if !isPaused { pace(30) }
        guard let now else { return }
        if still { settle += 1; if settle > 50, glow < 0.01 { return } }
        blend = min(1, blend + dt / (brisk || before == nil ? 0.55 : 1.0))
        time += still ? 0 : dt * (0.35 + 0.65 * speed)
        glow += ((touching ? 1 : 0) - glow) * min(1, dt * 5)
        liftNow += (lift - liftNow) * min(1, dt * 3)
        dimNow += (dim - dimNow) * min(1, dt * 4)
        guard drawableSize.width > 8, let pipe = Art.shared.plate, let buffer = Art.shared.queue?.makeCommandBuffer(), let out = currentRenderPassDescriptor, let drawable = currentDrawable, let enc = buffer.makeRenderCommandEncoder(descriptor: out) else { return }
        enc.setRenderPipelineState(pipe)
        let e = blend * blend * (3 - 2 * blend), size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height))
        if blend < 1, let before { paint(before, was, 1, size, enc) } else { before = nil }
        paint(now, life, e, size, enc)
        enc.endEncoding(); buffer.present(drawable); buffer.commit()
    }
    private func paint(_ p: Plates.Pair, _ l: Life, _ fade: Float, _ size: SIMD2<Float>, _ enc: MTLRenderCommandEncoder) {
        var u = PlateUniforms(); u.size = size; u.time = time; u.fade = fade; u.touch = touch; u.touchGlow = glow; u.dim = dimNow; u.lift = liftNow
        u.tilt = SIMD2(sin(time * 0.05), cos(time * 0.037) * 0.5) * (0.3 + 0.7 * speed)
        u.drift = l.drift; u.water = l.water; u.sway = l.sway; u.shine = l.shine; u.sheen = l.sheen; u.kind = l.kind; u.amount = l.amount; u.tint = l.tint
        enc.setFragmentTexture(p.plate, index: 0); enc.setFragmentTexture(p.about, index: 1)
        enc.setFragmentBytes(&u, length: MemoryLayout<PlateUniforms>.stride, index: 0)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}

/// What moves in each theme.
struct Life {
    var drift: Float = 0, water: Float = 0, sway: Float = 0, shine: Float = 0, sheen: Float = 0, kind: Float = 0, amount: Float = 0
    var tint = SIMD4<Float>(1, 1, 1, 1)
    static let all: [String: Life] = [
        "falls": Life(drift: 0.4, water: 1.3, sway: 0.5, kind: 6, amount: 0.35, tint: [0.92, 1, 1, 0.7]), "lagoon": Life(drift: 0.6, water: 1.3, sway: 0.9), "canyon": Life(drift: 0.5, water: 0.9, sway: 0.4), "ice": Life(drift: 0.6, kind: 1, amount: 0.22, tint: [0.96, 0.98, 1, 0.7]),
        "valley": Life(drift: 0.6, sway: 1.5, kind: 6, amount: 0.25, tint: [1, 1, 0.84, 0.6]), "redwood": Life(sway: 0.8, kind: 6, amount: 0.60, tint: [1, 0.94, 0.78, 0.8]), "autumn": Life(drift: 0.5, water: 0.9, sway: 0.5, kind: 4, amount: 0.24, tint: [0.90, 0.42, 0.10, 0.97]),
        "milkyway": Life(water: 0.6, shine: 1), "moonsea": Life(drift: 0.5, water: 1.4, shine: 0.5), "thunder": Life(drift: 0.9, sway: 1.3, kind: 2, amount: 0.40, tint: [0.84, 0.80, 0.98, 0.5]), "trails": Life(shine: 0.7),
        "tulips": Life(drift: 0.5, sway: 1.2, kind: 6, amount: 0.25, tint: [1, 0.90, 0.78, 0.6]), "sunflower": Life(drift: 0.6, sway: 1.1), "wisteria": Life(sway: 1.0, kind: 3, amount: 0.30, tint: [0.82, 0.72, 0.98, 0.95]),
        "dawn": Life(drift: 1), "day": Life(drift: 1), "dusk": Life(drift: 1), "ember": Life(drift: 1), "cotton": Life(drift: 1), "pearl": Life(drift: 1),
        "night": Life(drift: 0.55, water: 0.8, shine: 1), "rain": Life(drift: 0.4, water: 0.7, kind: 2, amount: 0.62, tint: [0.86, 0.94, 0.92, 0.75]), "storm": Life(drift: 0.9, water: 1.5, kind: 2, amount: 0.45, tint: [0.80, 0.86, 0.94, 0.55]),
        "peaks": Life(drift: 0.6, water: 0.9), "lanterns": Life(water: 1.2, shine: 0.9), "balloons": Life(drift: 0.5), "tide": Life(water: 1.6, shine: 0.3), "koi": Life(water: 1, sway: 0.5),
        "reef": Life(water: 1.4, sway: 1.4, kind: 8, amount: 0.30, tint: [0.80, 1, 1, 0.65]), "dunes": Life(drift: 0.6, kind: 6, amount: 0.30, tint: [1, 0.86, 0.66, 0.5]),
        "meadow": Life(drift: 0.5, sway: 1.7, kind: 5, amount: 0.42, tint: [1, 0.90, 0.46, 1]), "lavender": Life(drift: 0.6, sway: 1.5, kind: 6, amount: 0.22, tint: [1, 0.88, 0.80, 0.5]),
        "grove": Life(sway: 1, kind: 6, amount: 0.55, tint: [1, 1, 0.82, 0.75]), "bamboo": Life(sway: 1.1, kind: 6, amount: 0.40, tint: [1, 1, 0.84, 0.6]),
        "snowfall": Life(sway: 0.35, shine: 0.4, kind: 1, amount: 0.62, tint: [0.95, 0.97, 1, 0.92]), "blossom": Life(sway: 0.9, kind: 3, amount: 0.40, tint: [1, 0.84, 0.89, 0.96]), "maple": Life(sway: 0.9, kind: 4, amount: 0.34, tint: [0.88, 0.36, 0.10, 0.97]),
        "orbit": Life(drift: 0.18, shine: 0.9), 
        "private": Life(sheen: 0.8), "mint": Life(sheen: 0.7)]
    static func of(_ id: String) -> Life { all[id] ?? Life(sheen: 0.45) }
}

/// The pictures behind the themes, read and unpacked away from the main thread so nothing ever waits for them.
actor Plates {
    static let shared = Plates()
    struct Pair: @unchecked Sendable { var plate: MTLTexture, about: MTLTexture }
    private var kept: [(String, Pair)] = []

    func pair(_ id: String, wide: Bool = false) -> Pair? {
        let id = wide && Bundle.main.url(forResource: "plate-" + id + "-wide", withExtension: "jpg") != nil ? id + "-wide" : id
        if let i = kept.firstIndex(where: { $0.0 == id }) { let k = kept.remove(at: i); kept.append(k); return k.1 }
        guard let gpu = Art.shared.device else { return nil }
        let loader = MTKTextureLoader(device: gpu)
        let how: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true, .textureStorageMode: NSNumber(value: MTLStorageMode.private.rawValue), .textureUsage: NSNumber(value: MTLTextureUsage.shaderRead.rawValue)]
        func load(_ name: String, _ kind: String) -> MTLTexture? { Bundle.main.url(forResource: name, withExtension: kind).flatMap { try? loader.newTexture(URL: $0, options: how) } }
        guard let a = load("plate-" + id, "jpg"), let b = load("about-" + id, "png") else { return nil }
        let p = Pair(plate: a, about: b)
        kept.append((id, p)); if kept.count > 3 { kept.removeFirst() }
        return p
    }
}
