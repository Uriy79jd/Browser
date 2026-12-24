import CoreMotion
import MetalKit
import SwiftUI

/// The graphics every inked surface shares.
final class Press: @unchecked Sendable {
    static let shared = Press()
    let device: MTLDevice?
    let queue: MTLCommandQueue?
    let marble: MTLRenderPipelineState?
    let veil: MTLRenderPipelineState?
    let paper: MTLTexture?
    let noise: MTLTexture?

    private init() {
        let gpu = MTLCreateSystemDefaultDevice(), library = gpu?.makeDefaultLibrary()
        device = gpu
        queue = gpu?.makeCommandQueue()
        func pipe(_ name: String) -> MTLRenderPipelineState? {
            guard let gpu, let library else { return nil }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: "coverScreen")
            d.fragmentFunction = library.makeFunction(name: name)
            d.colorAttachments[0].pixelFormat = .bgra8Unorm
            do { return try gpu.makeRenderPipelineState(descriptor: d) } catch { print("Press: \(name) failed: \(error)"); return nil }
        }
        func load(_ name: String) -> MTLTexture? {
            guard let gpu, let url = Bundle.main.url(forResource: name, withExtension: "png") else { return nil }
            return try? MTKTextureLoader(device: gpu).newTexture(URL: url, options: [.SRGB: false, .generateMipmaps: true, .allocateMipmaps: true])
        }
        marble = pipe("marblePass"); veil = pipe("veilPass")
        paper = load("paper"); noise = load("noise")
    }

    func draw(_ pipe: MTLRenderPipelineState?, _ u: InkUniforms, _ ops: [MarbleOp], into pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        guard let pipe, let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = u, ops = ops.isEmpty ? [MarbleOp()] : ops
        u.count = Int32(ops.count)
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<InkUniforms>.stride, index: 0)
        enc.setFragmentBytes(&ops, length: MemoryLayout<MarbleOp>.stride * ops.count, index: 1)
        enc.setFragmentTexture(paper, index: 0)
        enc.setFragmentTexture(noise, index: 1)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }
}

extension InkUniforms {
    init(paper: Paper, first: UInt32? = nil) {
        self.init()
        var k = paper.inks.map(\.simd)
        if let first { k[1] = first.simd }
        inks = (k[0], k[1], k[2], k[3], k[4], k[5])
        gold = paper.gold ? 1 : 0
        scale = 1
    }
}

/// Recipes for marbled sheets.
enum Marble {
    static func base(_ pattern: Int, seed: UInt32, height: Double) -> [MarbleOp] {
        var out = [MarbleOp](repeating: MarbleOp(), count: Int(MARBLE_MAX))
        let n = marble_make(Int32(pattern), seed, Float(height), &out, Int32(MARBLE_BASE) + 8)
        return Array(out.prefix(Int(n)))
    }

    /// The paper's own pattern with a drop of each colour poured in before it was combed.
    static func sheet(_ paper: Paper, height: Double, colors: [UInt32] = [], seed: UInt32? = nil) -> [MarbleOp] {
        var ops = base(paper.pattern, seed: seed ?? paper.seed, height: height)
        let at = ops.firstIndex { $0.kind > 0.5 } ?? ops.count
        let poured = colors.suffix(14).enumerated().map { i, c -> MarbleOp in
            let x = (0.31 + Double(i) * 0.6180340).truncatingRemainder(dividingBy: 1), y = (0.42 + Double(i) * 0.7548777).truncatingRemainder(dividingBy: 1)
            return MarbleOp(x: Float(x), y: Float(y * height), r: 0.085, kind: 0, a: 1, b: Float(c), c: 1, d: 1)
        }
        ops.insert(contentsOf: poured, at: at)
        return ops
    }

    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()
    /// A still picture of a sheet, for swatches and history.
    static func picture(_ paper: Paper, size: CGSize, colors: [UInt32] = [], seed: UInt32? = nil, zoom: Double = 1) -> UIImage? {
        let key = "\(paper.id) \(size) \(colors) \(seed ?? 0) \(zoom)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let press = Press.shared, scale = 3.0, w = Int(size.width * scale), h = Int(size.height * scale)
        guard w > 0, h > 0, let device = press.device, let buffer = press.queue?.makeCommandBuffer() else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .store
        var u = InkUniforms(paper: paper)
        u.size = SIMD2(Float(w), Float(h)); u.scale = Float(scale); u.tilt = SIMD2(0.1, 0.1)
        let ops = sheet(paper, height: size.height / size.width * zoom, colors: colors, seed: seed).map { o -> MarbleOp in
            // Zooming out fits more of the sheet into a small picture.
            guard zoom != 1 else { return o }
            var k = o; let z = Float(1 / zoom)
            k.x = o.kind == 2 ? o.x * z : o.kind == 3 ? o.x : o.x * z; k.y *= z; k.r *= z
            if o.kind == 0 { return k }
            if o.kind == 4 { k.c *= z } else { k.a *= z; k.b *= z; if o.kind == 2 { k.c *= z } }
            return k
        }
        press.draw(press.marble, u, ops, into: pass, buffer)
        buffer.commit(); buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        t.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        guard let p = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }
        let image = UIImage(cgImage: cg, scale: scale, orientation: .up)
        cache.setObject(image, forKey: key)
        return image
    }
}

/// Which way the phone is leaning, for the gold.
@MainActor
final class Tilt {
    static let shared = Tilt()
    private let motion = CMMotionManager()
    private var users = 0
    var value: SIMD2<Float> {
        guard let g = motion.deviceMotion?.gravity else { return SIMD2(0.12, 0.1) }
        return SIMD2(Float(g.x) * 0.9, Float(g.y + 0.6) * 0.9)
    }
    func start() { users += 1; if users == 1, motion.isDeviceMotionAvailable { motion.deviceMotionUpdateInterval = 1 / 30; motion.startDeviceMotionUpdates() } }
    func stop() { users = max(0, users - 1); if users == 0 { motion.stopDeviceMotionUpdates() } }
}

/// A Metal view that draws one full-screen sheet.
class InkCanvas: MTKView, MTKViewDelegate {
    private var last = CACurrentMediaTime()
    var density: CGFloat = 2 { didSet { if density != oldValue { resize() } } }

    init(clear: Bool, fps: Int) {
        super.init(frame: CGRect(x: 0, y: 0, width: 10, height: 10), device: Press.shared.device)
        colorPixelFormat = .bgra8Unorm
        preferredFramesPerSecond = fps
        isOpaque = !clear
        layer.isOpaque = !clear
        backgroundColor = .clear
        clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        autoResizeDrawable = false
        framebufferOnly = true
        delegate = self
        isAccessibilityElement = false
    }
    required init(coder: NSCoder) { fatalError("not used") }
    override func layoutSubviews() { super.layoutSubviews(); resize() }
    private func resize() {
        let s = CGSize(width: max(1, (bounds.width * density).rounded()), height: max(1, (bounds.height * density).rounded()))
        if drawableSize != s { drawableSize = s }
    }
    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}
    func draw(in view: MTKView) {}

    func pause(_ on: Bool) { if isPaused != on { isPaused = on; last = CACurrentMediaTime() } }
    func tick() -> Double { let n = CACurrentMediaTime(), d = min(n - last, 0.1); last = n; return d }
    /// Slower when the phone is warm or saving power.
    func pace(_ fps: Int) {
        let p = ProcessInfo.processInfo, tired = p.isLowPowerModeEnabled || p.thermalState == .serious || p.thermalState == .critical
        let n = tired ? max(12, fps / 2) : fps
        if preferredFramesPerSecond != n { preferredFramesPerSecond = n }
    }
    func ink(_ pipe: MTLRenderPipelineState?, _ u: InkUniforms, _ ops: [MarbleOp]) {
        guard drawableSize.width > 8, let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let buffer = Press.shared.queue?.makeCommandBuffer() else { return }
        var u = u
        u.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)); u.scale = Float(density)
        Press.shared.draw(pipe, u, ops, into: pass, buffer)
        buffer.present(drawable); buffer.commit()
    }
}

// MARK: - The tray of floating ink

final class MarbleCanvas: InkCanvas {
    private struct Live { var op: MarbleOp; var born: Double; var hold: Double; var gone: Double? }
    var paper = Paper.all[0] { didSet { if paper != oldValue { from = shown; blend = 0; rebuild() } } }
    var colors: [UInt32] = [] { didSet { if colors != oldValue { rebuild() } } }
    var still = false
    var playful = true
    /// Clean water, waiting. When it stops being bare the pattern pours itself in.
    var bare = false { didSet { if oldValue, !bare { poured = time } } }
    private var poured = -10.0
    var touched: ((CGPoint) -> Void)?

    private var base: [MarbleOp] = []
    private var live: [Live] = []
    private var time = 20.0, blend: Float = 1, shape = 0.0, next = 0
    private var shown: [SIMD3<Float>] = Paper.all[0].inks.map(\.simd)
    private var from: [SIMD3<Float>] = Paper.all[0].inks.map(\.simd)
    private var held: [ObjectIdentifier: CGPoint] = [:]
    private var busy = 0.0

    init(paper: Paper) {
        super.init(clear: false, fps: 30)
        self.paper = paper
        shown = paper.inks.map(\.simd); from = shown
        isMultipleTouchEnabled = true
    }
    required init(coder: NSCoder) { fatalError("not used") }

    private func rebuild() {
        guard shape > 0 else { return }
        base = Marble.sheet(paper, height: shape, colors: colors)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 10 else { return }
        let s = bounds.height / bounds.width
        if abs(s - shape) > 0.01 { shape = s; rebuild() }
    }

    // Fingers stir the ink; a tap lets a drop fall.
    private func place(_ t: UITouch) -> CGPoint { let p = t.location(in: self); return CGPoint(x: p.x / max(bounds.width, 1), y: p.y / max(bounds.width, 1)) }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard playful else { return }
        for t in touches { let p = place(t); held[ObjectIdentifier(t)] = p; drop(at: p); touched?(p) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard playful else { return }
        for t in touches {
            let p = place(t), id = ObjectIdentifier(t)
            guard let a = held[id] else { continue }
            let dx = p.x - a.x, dy = p.y - a.y, d = hypot(dx, dy)
            guard d > 0.022 else { continue }
            stir(from: a, to: p)
            held[id] = p
            Sounds.shared.stir(speed: d, pan: Float(p.x * 2 - 1))
        }
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { for t in touches { held[ObjectIdentifier(t)] = nil } }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { touchesEnded(touches, with: event) }

    func drop(at p: CGPoint, color: UInt32? = nil, size: Double = 0.075) {
        next = next % 5 + 1
        add(MarbleOp(x: Float(p.x), y: Float(p.y), r: Float(size * .random(in: 0.8...1.25)), kind: 0, a: Float(next), b: Float(color ?? 0), c: color == nil ? 0 : 1, d: 0), hold: 16)
    }
    private func stir(from a: CGPoint, to b: CGPoint) {
        add(MarbleOp(x: Float(b.x), y: Float(b.y), r: 0.085, kind: 1, a: Float(b.x - a.x) * 0.95, b: Float(b.y - a.y) * 0.95, c: 0, d: 0), hold: 12)
    }
    private func add(_ op: MarbleOp, hold: Double) {
        live.append(Live(op: op, born: time, hold: hold))
        busy = time + 1.2
        // Only so many gestures fit in one sheet; the oldest settle first.
        let fresh = live.indices.filter { live[$0].gone == nil }
        for i in fresh.dropLast(26) { live[i].gone = time }
    }

    override func draw(in view: MTKView) {
        let dt = tick()
        time += dt
        blend = min(1, blend + Float(dt) / 0.9)
        pace(time < busy || blend < 1 || !held.isEmpty ? 60 : still ? 10 : 30)
        let e = blend * blend * (3 - 2 * blend), to = paper.inks.map(\.simd)
        shown = zip(from, to).map { $0 + ($1 - $0) * e }
        var u = InkUniforms(paper: paper)
        u.inks = (shown[0], shown[1], shown[2], shown[3], shown[4], shown[5])
        u.time = still ? 20 : Float(time)
        u.tilt = Tilt.shared.value
        var ops = bare ? [] : base
        let pour = (time - poured) / 2.6
        if pour < 1.3 {
            let n = Double(ops.count)
            for i in ops.indices { let k = ops[i].kind == 0 ? max(0, min(1, (pour * 1.2 - Double(i) / n * 0.8) / 0.35)) : max(0, min(1, pour)); ops[i].d *= Float(k * k * (3 - 2 * k)) }
            busy = max(busy, time + 0.2)
        }
        live.removeAll { l in if let g = l.gone { return time - g > 1.2 }; return time - l.born > l.hold + 9 }
        for l in live.suffix(Int(MARBLE_MAX) - base.count) {
            var o = l.op
            let age = time - l.born, grow = min(1, age / (o.kind == 0 ? 0.55 : 0.10)), g = 1 - pow(1 - grow, 3)
            var fade = 1 - max(0, min(1, (age - l.hold) / 9))
            if let gone = l.gone { fade = min(fade, 1 - min(1, (time - gone) / 1.2)) }
            o.d = Float(g * fade * fade * (3 - 2 * fade))
            ops.append(o)
        }
        ink(Press.shared.marble, u, ops)
    }
}

/// The home page's ink. It drifts, takes colour from the day's sites, and can be played with.
struct MarbleView: UIViewRepresentable {
    var paper: Paper
    var colors: [UInt32] = []
    var paused = false
    var playful = true
    var bare = false
    var touched: ((CGPoint) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeUIView(context: Context) -> MarbleCanvas { let v = MarbleCanvas(paper: paper); v.colors = colors; v.bare = bare; Tilt.shared.start(); return v }
    func updateUIView(_ v: MarbleCanvas, context: Context) {
        v.paper = paper; v.colors = colors; v.bare = bare; v.still = reduce; v.playful = playful; v.touched = touched
        v.isUserInteractionEnabled = playful
        v.pause(paused)
    }
    static func dismantleUIView(_ v: MarbleCanvas, coordinator: ()) { v.isPaused = true; Tilt.shared.stop() }
}

// MARK: - The curtain a page loads behind

final class VeilCanvas: InkCanvas {
    var paper = Paper.all[0], opening = Opening.marble, first: UInt32?
    var progress = 0.0, open = false, loops = false
    var opened: (() -> Void)?
    var seed: UInt32 = 1
    private var time = 0.0, fill = 0.0, clear = 0.0
    private var recipe: [MarbleOp] = [], made = ""

    override func draw(in view: MTKView) {
        let dt = tick()
        time += dt
        if loops {
            let p = (time + Double(seed % 7) * 0.9).truncatingRemainder(dividingBy: 5.4)
            fill = min(1, p / 2.6); clear = max(0, min(1, (p - 3.2) / 1.1))
        } else {
            fill += (max(progress, min(0.6, time * 0.42)) - fill) * min(1, dt * (open ? 16 : 5))
            if open { fill = max(fill, min(1, fill + dt * 2.6)); if fill > 0.90 { clear = min(1, clear + dt / 0.72) } }
        }
        var u = InkUniforms(paper: paper, first: first)
        u.time = Float(time); u.fill = Float(fill); u.clear = Float(clear); u.mode = opening.mode
        u.seed = Float(seed % 97) / 97
        let key = "\(paper.id)\(seed)\(Int(bounds.height))"
        if made != key { made = key; recipe = Marble.base(paper.pattern, seed: seed, height: bounds.height / max(bounds.width, 1)) }
        var ops: [MarbleOp] = []
        if opening == .marble {
            // Drops fall one after another, and the combing deepens as they land.
            let n = Double(recipe.count)
            ops = recipe.enumerated().map { i, o in
                var o = o
                let k = o.kind == 0 ? max(0, min(1, (fill * 1.15 - Double(i) / n * 0.9) / 0.25)) : fill
                o.d *= Float(k * k * (3 - 2 * k))
                return o
            }
        }
        ink(Press.shared.veil, u, ops)
        if clear >= 1, let done = opened { opened = nil; DispatchQueue.main.async(execute: done) }
    }
}

struct VeilView: UIViewRepresentable {
    var paper: Paper
    var opening: Opening
    var first: UInt32? = nil
    var seed: UInt32 = 1
    var progress = 0.0
    var open = false
    var loops = false
    var opened: () -> Void = {}

    func makeUIView(context: Context) -> VeilCanvas {
        let v = VeilCanvas(clear: true, fps: loops ? 30 : 60)
        v.density = loops ? 1.5 : 2
        v.isUserInteractionEnabled = false
        v.loops = loops; v.seed = seed; v.opened = opened
        return v
    }
    func updateUIView(_ v: VeilCanvas, context: Context) {
        v.paper = paper; v.opening = opening; v.first = first; v.progress = progress; v.open = open; v.seed = seed
    }
}
