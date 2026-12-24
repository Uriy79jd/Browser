import CoreMotion
import MetalKit
import SwiftUI

/// The graphics every lit surface shares.
final class Lamp: @unchecked Sendable {
    static let shared = Lamp()
    let device: MTLDevice?
    let queue: MTLCommandQueue?
    let map, net, beam, wall, veil: MTLRenderPipelineState?
    let noise: MTLTexture?
    let blank: MTLTexture?
    /// What each colour of light adds to red, green and blue, and how far it strays from the middle of the rainbow.
    static let hues: [SIMD4<Float>] = {
        let n = Int(HUES), t = (0..<n).map { (Double($0) + 0.5) / Double(n) }
        func hump(_ t: Double, _ c: Double, _ w: Double) -> Double { exp(-pow((t - c) / w, 2)) }
        let r = t.map { hump($0, 0.17, 0.21) + 0.40 * hump($0, 1.02, 0.16) }, g = t.map { hump($0, 0.47, 0.215) }, b = t.map { hump($0, 0.80, 0.21) }
        let sum = (r.reduce(0, +), g.reduce(0, +), b.reduce(0, +))
        return (0..<n).map { SIMD4(Float(r[$0] / sum.0), Float(g[$0] / sum.1), Float(b[$0] / sum.2), Float(t[$0] - 0.5) * 2) }
    }()

    private init() {
        let gpu = MTLCreateSystemDefaultDevice(), library = gpu?.makeDefaultLibrary()
        device = gpu
        queue = gpu?.makeCommandQueue()
        func pipe(_ v: String, _ f: String, _ formats: [MTLPixelFormat], add: Bool = false) -> MTLRenderPipelineState? {
            guard let gpu, let library else { return nil }
            let d = MTLRenderPipelineDescriptor()
            d.vertexFunction = library.makeFunction(name: v)
            d.fragmentFunction = library.makeFunction(name: f)
            for (i, k) in formats.enumerated() {
                d.colorAttachments[i].pixelFormat = k
                if add { let c = d.colorAttachments[i]!; c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .one; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .one }
            }
            do { return try gpu.makeRenderPipelineState(descriptor: d) } catch { print("Lamp: \(f) failed: \(error)"); return nil }
        }
        map = pipe("coverScreen", "mapPass", [.rgba16Float, .rgba8Unorm])
        net = pipe("netVertex", "netFragment", [.rgba16Float], add: true)
        beam = pipe("beamVertex", "beamFragment", [.rgba16Float], add: true)
        wall = pipe("coverScreen", "wallScreen", [.bgra8Unorm])
        veil = pipe("coverScreen", "veilPass", [.bgra8Unorm])
        noise = gpu.flatMap { g in Bundle.main.url(forResource: "noise", withExtension: "png").flatMap { try? MTKTextureLoader(device: g).newTexture(URL: $0, options: [.SRGB: false, .generateMipmaps: true, .allocateMipmaps: true]) } }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 1, height: 1, mipmapped: false)
        blank = gpu?.makeTexture(descriptor: d)
        var none = SIMD4<UInt16>(repeating: 0)
        blank?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &none, bytesPerRow: 8)
    }
}

extension LightUniforms {
    init(pane: Pane) {
        self.init()
        withUnsafeMutableBytes(of: &hues) { p in Lamp.hues.withUnsafeBytes { p.copyMemory(from: $0) } }
        ground = pane.wall.simd; tint = pane.tint.simd; ink = pane.deep.simd; glow3 = pane.glow.simd
        warm = pane.pools[0].simd; cool = pane.pools[1].simd; extra = pane.pools[2].simd
        kind = pane.kind; power = pane.power; spread = pane.spread; shade = pane.shade; vivid = pane.vivid
        dark = pane.dark ? 1 : 0; scale = 1; day = 1; sun = SIMD2(0.34, 0.94)
    }
}

// MARK: - Words cast in glass

struct Cast: Equatable {
    var text: String
    var pane: Pane
    /// Where it lies: the middle of the letters, how wide they may be and how tall, in points.
    var middle: CGPoint
    var room: CGSize
}

/// The letters as a solid: which way their surface leans, and how thick they are.
final class Casting {
    let texture: MTLTexture
    let size: CGSize            // of the whole picture, margins included, in points
    private init(_ t: MTLTexture, _ s: CGSize) { texture = t; size = s }
    nonisolated(unsafe) private static var kept: [String: Casting] = [:]

    static func make(_ text: String, _ pane: Pane, _ room: CGSize) -> Casting? {
        let key = "\(text)|\(pane.id)|\(Int(room.width))x\(Int(room.height))"
        if let k = kept[key] { return k }
        guard let gpu = Lamp.shared.device, !text.isEmpty, room.width > 20 else { return nil }
        // As large as fits.
        func measure(_ s: CGFloat) -> CGSize { (text as NSString).size(withAttributes: [.font: pane.face.font(s)]) }
        let probe = measure(100), point = min(room.width / probe.width, room.height / probe.height) * 100
        let font = pane.face.font(point), box = measure(point), bevel = point * 0.135, edge = point * 0.34, scale = min(2.2, 1500 / (box.width + edge * 2))
        let full = CGSize(width: box.width + edge * 2, height: box.height + edge * 1.2), w = Int(full.width * scale), h = Int(full.height * scale)
        guard w > 8, h > 8, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue), let mask = c.data else { return nil }
        memset(mask, 0, w * h)
        c.translateBy(x: 0, y: CGFloat(h)); c.scaleBy(x: scale, y: -scale)
        UIGraphicsPushContext(c)
        (text as NSString).draw(at: CGPoint(x: edge, y: edge * 0.6), withAttributes: [.font: font, .foregroundColor: UIColor.white])
        UIGraphicsPopContext()
        var solid = [UInt16](repeating: 0, count: w * h * 4)
        cast_glass(mask.assumingMemoryBound(to: UInt8.self), Int32(w), Int32(h), Float(bevel * scale), &solid)
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: true)
        guard let t = gpu.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: solid, bytesPerRow: w * 8)
        if let b = Lamp.shared.queue?.makeCommandBuffer(), let e = b.makeBlitCommandEncoder() { e.generateMipmaps(for: t); e.endEncoding(); b.commit() }
        let made = Casting(t, full)
        if kept.count > 14 { kept = [:] }
        kept[key] = made
        return made
    }
}

// MARK: - Drawing a lit wall

/// The working surfaces for one lit wall.
final class Bench {
    private var bend: MTLTexture?, tone: MTLTexture?, light: MTLTexture?, index: MTLBuffer?
    private var grid = SIMD2<UInt32>(0, 0)
    private var made = SIMD2<Int>(0, 0)
    private var fine = 0

    private func prepare(_ size: SIMD2<Float>, _ columns: Int, _ lw: Int) -> Bool {
        let aspect = size.y / size.x, lh = max(8, Int(Float(lw) * aspect)), rows = Int(Float(columns) * (aspect + 2 * Float(MARGIN)) / (1 + 2 * Float(MARGIN)))
        guard made != SIMD2(lw, lh) || fine != columns else { return light != nil }
        guard let gpu = Lamp.shared.device else { return false }
        made = SIMD2(lw, lh); fine = columns
        func texture(_ f: MTLPixelFormat, _ w: Int, _ h: Int) -> MTLTexture? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: w, height: h, mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]; d.storageMode = .private
            return gpu.makeTexture(descriptor: d)
        }
        bend = texture(.rgba16Float, columns * 2, rows * 2); tone = texture(.rgba8Unorm, columns * 2, rows * 2); light = texture(.rgba16Float, lw, lh)
        grid = SIMD2(UInt32(columns), UInt32(rows))
        var k: [UInt32] = []; k.reserveCapacity(columns * rows * 6)
        for y in 0..<UInt32(rows) { for x in 0..<UInt32(columns) { let i = y * UInt32(columns + 1) + x, j = i + UInt32(columns + 1); k += [i, i + 1, j, i + 1, j + 1, j] } }
        index = gpu.makeBuffer(bytes: k, length: k.count * 4)
        return light != nil && index != nil
    }

    func draw(_ u: LightUniforms, _ beams: [Beam], _ words: MTLTexture?, columns: Int, light lw: Int, into pass: MTLRenderPassDescriptor, _ buffer: MTLCommandBuffer) {
        let lamp = Lamp.shared
        guard prepare(u.size, columns, lw), let map = lamp.map, let net = lamp.net, let beam = lamp.beam, let wall = lamp.wall, let bend, let tone, let light, let index else { return }
        var u = u
        let all = MemoryLayout<LightUniforms>.stride, words = words ?? lamp.blank

        let one = MTLRenderPassDescriptor()
        for (i, t) in [bend, tone].enumerated() { one.colorAttachments[i].texture = t; one.colorAttachments[i].loadAction = .dontCare; one.colorAttachments[i].storeAction = .store }
        guard let a = buffer.makeRenderCommandEncoder(descriptor: one) else { return }
        var across = SIMD2(Float(bend.width), Float(bend.height))
        a.setRenderPipelineState(map)
        a.setFragmentBytes(&u, length: all, index: 0); a.setFragmentBytes(&across, length: 8, index: 1)
        a.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        a.endEncoding()

        let two = MTLRenderPassDescriptor()
        two.colorAttachments[0].texture = light; two.colorAttachments[0].loadAction = .clear; two.colorAttachments[0].storeAction = .store
        two.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        guard let b = buffer.makeRenderCommandEncoder(descriptor: two) else { return }
        b.setRenderPipelineState(net)
        b.setVertexBytes(&u, length: all, index: 0); b.setVertexBytes(&grid, length: 8, index: 1)
        b.setVertexTexture(bend, index: 0); b.setFragmentTexture(tone, index: 0)
        b.drawIndexedPrimitives(type: .triangle, indexCount: Int(grid.x * grid.y) * 6, indexType: .uint32, indexBuffer: index, indexBufferOffset: 0, instanceCount: Int(HUES) / 2)
        if !beams.isEmpty {
            var k = Array(beams.prefix(Int(BEAMS)))
            b.setRenderPipelineState(beam)
            b.setVertexBytes(&k, length: MemoryLayout<Beam>.stride * k.count, index: 1)
            b.setFragmentTexture(words, index: 0)
            b.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: k.count * Int(HUES))
        }
        b.endEncoding()

        guard let c = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        c.setRenderPipelineState(wall)
        c.setFragmentBytes(&u, length: all, index: 0)
        c.setFragmentTexture(light, index: 0); c.setFragmentTexture(words, index: 1); c.setFragmentTexture(lamp.noise, index: 2)
        c.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        c.endEncoding()
    }
}

enum Shine {
    /// Everything that throws light on the wall just now.
    static func beams(_ u: LightUniforms, lean: SIMD2<Float> = .zero, pieces: [Piece] = [], colors: [UInt32] = []) -> [Beam] {
        var out = [Beam](repeating: Beam(), count: Int(BEAMS)), tint = [u.tint.x, u.tint.y, u.tint.z], w = [u.words.x, u.words.y, u.words.z, u.words.w]
        let a = u.size.y / u.size.x
        let n = Int(spill_make(u.kind, a, u.time, u.sun.x, u.sun.y, lean.x, lean.y, &tint, pieces, Int32(pieces.count), &w, u.letters, &out, Int32(BEAMS)))
        var all = Array(out.prefix(n))
        // Sites you've been to today leave a little of their colour in the light.
        for (i, c) in colors.suffix(6).enumerated() where all.count < Int(BEAMS) {
            let k = Float(i), s = c.simd, m: Float = max(max(s.x, s.y), max(s.z, 0.01))
            let across: Float = (0.21 + k * 0.6180340).truncatingRemainder(dividingBy: 1), down: Float = (0.38 + k * 0.3819660).truncatingRemainder(dividingBy: 1)
            let r: Float = 0.10 + 0.03 * Float(i % 3), x: Float = across + 0.03 * sin(u.time * 0.05 + k), y: Float = (0.30 + 0.60 * down) * a + 0.03 * cos(u.time * 0.04 + k)
            let gain: Float = u.dark > 0.5 ? 0.9 : 0.34
            all.append(Beam(x: x, y: y, w: r, h: r, dx: 0.02, dy: 0.05, soft: 0.10, corner: r, r: s.x / m, g: s.y / m, b: s.z / m, gain: gain, c: 1, s: 0, kind: 0, pad: 0))
        }
        return all
    }

    nonisolated(unsafe) private static let cache = NSCache<NSString, UIImage>()
    nonisolated(unsafe) private static let bench = Bench()
    /// A still picture of the light, for swatches.
    @MainActor static func picture(_ pane: Pane, size: CGSize, word: String? = nil, zoom: CGFloat = 1, time: Float = 14) -> UIImage? {
        let key = "\(pane.id) \(size) \(word ?? "") \(zoom) \(time)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        let scale = 3.0, w = Int(size.width * scale), h = Int(size.height * scale)
        guard w > 0, h > 0, let gpu = Lamp.shared.device, let buffer = Lamp.shared.queue?.makeCommandBuffer() else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]; d.storageMode = .shared
        guard let t = gpu.makeTexture(descriptor: d) else { return nil }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = t; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        var u = LightUniforms(pane: pane)
        u.size = SIMD2(Float(w), Float(h)); u.time = time
        var cast: Casting?
        if let word, let c = Casting.make(word, pane, CGSize(width: size.width * 0.62, height: size.height * 0.34)) {
            cast = c; u.letters = 1
            let z = Float(size.width), f = SIMD2(Float(c.size.width), Float(c.size.height)) / z
            u.words = SIMD4(0.5 - f.x / 2, Float(size.height) / z * 0.36 - f.y / 2, f.x, f.y)
        }
        bench.draw(u, beams(u), cast?.texture, columns: 110, light: min(w, 520), into: pass, buffer)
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

/// The glass on screen right now. Buttons and cards say where they are, and the light behind them bends to suit.
@MainActor
final class Glassware {
    static let shared = Glassware()
    struct Item { var rect: CGRect; var corner: CGFloat; var strength: Float }
    private(set) var items: [String: Item] = [:]
    func place(_ id: String, _ r: CGRect, _ corner: CGFloat, _ strength: Float) { items[id] = Item(rect: r, corner: corner, strength: strength) }
    func lift(_ id: String) { items[id] = nil }
}
private struct Casts: ViewModifier {
    var id: String
    var corner: CGFloat
    var strength: Float
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { Glassware.shared.place(id, $0, corner, strength) }
            .onDisappear { Glassware.shared.lift(id) }
    }
}
extension View {
    /// Light passes through this view and lands on the wall behind it as a small rainbow.
    func spills(_ id: String, corner: CGFloat = 999, strength: Float = 1) -> some View { modifier(Casts(id: id, corner: corner, strength: strength)) }
}

/// Which way the phone is leaning, so the sun can move.
@MainActor
final class Tilt {
    static let shared = Tilt()
    private let motion = CMMotionManager()
    private var users = 0
    private var still: SIMD2<Float>?
    /// How far it has leaned from the way it's usually held. The usual way slowly follows.
    func lean(_ dt: Double) -> SIMD2<Float> {
        guard let g = motion.deviceMotion?.gravity else { return .zero }
        let now = SIMD2(Float(g.x), Float(g.y)), was = still ?? now
        still = was + (now - was) * Float(min(1, dt * 0.25))
        return simd_clamp(now - was, SIMD2(repeating: -0.8), SIMD2(repeating: 0.8))
    }
    func start() { users += 1; if users == 1, motion.isDeviceMotionAvailable { motion.deviceMotionUpdateInterval = 1 / 30; motion.startDeviceMotionUpdates() } }
    func stop() { users = max(0, users - 1); if users == 0 { motion.stopDeviceMotionUpdates(); still = nil } }
}

/// A Metal view that draws one full-screen picture.
class LampView: MTKView, MTKViewDelegate {
    private var last = CACurrentMediaTime()
    var density: CGFloat = 2 { didSet { if density != oldValue { resize() } } }

    init(clear: Bool, fps: Int) {
        super.init(frame: CGRect(x: 0, y: 0, width: 10, height: 10), device: Lamp.shared.device)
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
}

// MARK: - The wall behind everything

final class WallCanvas: LampView {
    var pane = Pane.all[0] { didSet { if pane != oldValue { was = shown; blend = 0; if pane.kind != oldValue.kind { swap = 1 } } } }
    var colors: [UInt32] = []
    var cast: Cast? { didSet { if cast != oldValue { recast() } } }
    var still = false
    var playful = true
    /// An unlit room. When it stops being dim the sun comes round.
    var dim = false { didSet { if dim, time < 14.05 { sun = 0 }; if oldValue, !dim { busy = time + 3 } } }
    var touched: ((CGPoint) -> Void)?

    private let bench = Bench()
    private var time = 14.0, blend: Float = 1, swap: Float = 0, kind: Int32 = 0, sun: Float = 1, busy = 0.0
    private var shown = LightUniforms(pane: Pane.all[0]), was = LightUniforms(pane: Pane.all[0])
    private var casting: Casting?, place = CGRect.zero, waiting: (Casting, CGRect)?, letters: Float = 0, wanted = false
    private var rings: [(CGPoint, Double, Float)] = []
    private var lean = SIMD2<Float>(0, 0), pull = SIMD2<Float>(0, 0), tug = SIMD2<Float>(0, 0), grip: CGPoint?
    private var pieces: [String: (Glassware.Item, Float)] = [:]

    init(pane: Pane) {
        super.init(clear: false, fps: 30)
        self.pane = pane
        shown = LightUniforms(pane: pane); was = shown; kind = pane.kind; blend = 1; swap = 0
        isMultipleTouchEnabled = true
    }
    required init(coder: NSCoder) { fatalError("not used") }

    private func recast() {
        guard let cast, let made = Casting.make(cast.text, cast.pane, cast.room) else { wanted = false; waiting = nil; return }
        let r = CGRect(x: cast.middle.x - made.size.width / 2, y: cast.middle.y - made.size.height / 2, width: made.size.width, height: made.size.height)
        if casting === made || casting == nil || letters < 0.02 { casting = made; place = r; waiting = nil } else { waiting = (made, r) }
        wanted = true; busy = time + 1.2
    }

    // A finger takes hold of the sun; a tap rings the glass.
    private func at(_ t: UITouch) -> CGPoint { let p = t.location(in: self); return CGPoint(x: p.x / max(bounds.width, 1), y: p.y / max(bounds.width, 1)) }
    func ring(at p: CGPoint, hard: Float = 1) { if rings.count > 5 { rings.removeFirst() }; rings.append((p, time, hard)); busy = max(busy, time + 2.5) }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard playful, let t = touches.first else { return }
        let p = at(t); grip = p; tug = pull; ring(at: p); touched?(p)
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard playful, let g = grip, let t = touches.first else { return }
        let p = at(t), before = pull
        pull = tug + SIMD2(Float(p.x - g.x), Float(p.y - g.y)) * 1.5
        busy = time + 2
        Sounds.shared.stir(speed: Double(simd_length(pull - before)) * 0.5, pan: Float(p.x * 2 - 1))
    }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { grip = nil }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { grip = nil }

    override func draw(in view: MTKView) {
        let dt = tick()
        time += dt
        guard drawableSize.width > 8, bounds.width > 10 else { return }
        let f = Float(dt)
        blend = min(1, blend + f / 0.8)
        // One glass is lifted out of the light and the next lowered in.
        if swap > 0 { swap = max(0, swap - f / 0.35); if swap == 0 { kind = pane.kind } }
        let rise: Float = kind == pane.kind && swap == 0 ? 1 : 0
        let day: Float = dim ? 0 : 1
        sun += (day - sun) * min(1, f * (dim ? 20 : 1.5)); if abs(day - sun) < 0.004 { sun = day }
        let moving = time < busy || blend < 1 || swap > 0 || grip != nil || (wanted && letters < 1)
        pace(moving ? 60 : still ? 10 : 30)

        let e = blend * blend * (3 - 2 * blend), to = LightUniforms(pane: pane)
        func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a + (b - a) * e }
        func mix(_ a: Float, _ b: Float) -> Float { a + (b - a) * e }
        shown = to
        shown.ground = mix(was.ground, to.ground); shown.tint = mix(was.tint, to.tint); shown.ink = mix(was.ink, to.ink); shown.glow3 = mix(was.glow3, to.glow3)
        shown.warm = mix(was.warm, to.warm); shown.cool = mix(was.cool, to.cool); shown.extra = mix(was.extra, to.extra)
        shown.vivid = mix(was.vivid, to.vivid); shown.spread = mix(was.spread, to.spread)
        if was.dark == to.dark { shown.shade = mix(was.shade, to.shade) } else if e < 0.5 { shown.dark = was.dark; shown.shade = was.shade }
        shown.kind = kind
        // The glass settles into place: its bends grow from nothing.
        depth += ((rise > 0 ? 1 : 0) - depth) * min(1, f * (rise > 0 ? 3.2 : 9))
        shown.power = pane.power * depth * sun

        if grip == nil { pull *= max(0, 1 - f * 0.9) }
        let l = still ? .zero : Tilt.shared.lean(dt)
        lean += (l + pull - lean) * min(1, f * 7)
        let turn: Float = -lean.x * 0.55, c = cos(turn), z = sin(turn), far: Float = 1 + max(-0.4, min(0.5, lean.y * 0.4))
        shown.sun = SIMD2<Float>(0.34 * c - 0.94 * z, 0.34 * z + 0.94 * c) * far
        shown.time = still ? 14 : Float(time)
        shown.size = SIMD2(Float(drawableSize.width), Float(drawableSize.height)); shown.scale = Float(density)
        shown.day = 0.80 + 0.20 * sun

        // Letters fade through one another.
        if let n = waiting { letters = max(0, letters - f * 4.5); if letters == 0 { casting = n.0; place = n.1; waiting = nil } } else { letters = wanted && !dim ? min(1, letters + f * 1.7) : max(0, letters - f * 4.5) }
        let w = Float(bounds.width)
        shown.letters = casting == nil ? 0 : letters * letters * (3 - 2 * letters)
        shown.words = SIMD4(Float(place.minX), Float(place.minY), Float(place.width), Float(place.height)) / w

        rings.removeAll { time - $0.1 > 3.2 }
        shown.taps = Int32(rings.count)
        withUnsafeMutableBytes(of: &shown.rings) { p in
            let q = p.bindMemory(to: SIMD4<Float>.self)
            for (i, r) in rings.enumerated() where i < 6 { q[i] = SIMD4(Float(r.0.x), Float(r.0.y), Float(time - r.1), r.2) }
        }

        // Glass that has come or gone brightens or fades instead of popping.
        let origin = convert(CGPoint.zero, to: nil), now = Glassware.shared.items
        for (k, v) in now { pieces[k] = (v, min(1, (pieces[k]?.1 ?? 0) + f * 2.4)) }
        for (k, v) in pieces where now[k] == nil { let s = v.1 - f * 5; pieces[k] = s > 0 ? (v.0, s) : nil }
        let glass = pieces.sorted { $0.key < $1.key }.compactMap { _, v -> Piece? in
            let r = v.0.rect.offsetBy(dx: -origin.x, dy: -origin.y)
            guard r.maxY > -60, r.minY < bounds.height + 60, r.maxX > -60, r.minX < bounds.width + 60, r.width > 2 else { return nil }
            let half = min(r.width, r.height) / 2
            let x = Float(r.midX) / w, y = Float(r.midY) / w, wide = Float(r.width / 2) / w, tall = Float(r.height / 2) / w, corner = Float(min(v.0.corner, half)) / w
            return Piece(x: x, y: y, w: wide, h: tall, corner: corner, strength: v.0.strength * v.1 * sun)
        }
        var beams = Shine.beams(shown, lean: lean, pieces: Array(glass.prefix(18)), colors: colors)
        if sun < 1 || depth < 0.98 { for i in beams.indices where beams[i].kind != 1 { beams[i].gain *= sun * (0.25 + 0.75 * depth) } }

        guard let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let buffer = Lamp.shared.queue?.makeCommandBuffer() else { return }
        shown.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height))
        bench.draw(shown, beams, casting?.texture, columns: bounds.width > 600 ? 180 : 144, light: Int(min(bounds.width * 1.2, 1000)), into: pass, buffer)
        buffer.present(drawable); buffer.commit()
    }
    private var depth: Float = 1
}

/// The wall. The sun moves as the phone does, or when it's dragged.
struct LightView: UIViewRepresentable {
    var pane: Pane
    var colors: [UInt32] = []
    var cast: Cast? = nil
    var paused = false
    var playful = true
    var dim = false
    var touched: ((CGPoint) -> Void)? = nil
    @Environment(\.accessibilityReduceMotion) private var reduce

    func makeUIView(context: Context) -> WallCanvas { let v = WallCanvas(pane: pane); v.dim = dim; Tilt.shared.start(); return v }
    func updateUIView(_ v: WallCanvas, context: Context) {
        v.pane = pane; v.colors = colors; v.cast = cast; v.dim = dim; v.still = reduce; v.playful = playful; v.touched = touched
        v.isUserInteractionEnabled = playful
        v.pause(paused)
    }
    static func dismantleUIView(_ v: WallCanvas, coordinator: ()) { v.isPaused = true; Tilt.shared.stop() }
}

// MARK: - The glass a page arrives behind

final class VeilCanvas: LampView {
    var pane = Pane.all[0], opening = Opening.fan, first: UInt32?
    var progress = 0.0, open = false, loops = false
    var opened: (() -> Void)?
    var seed: UInt32 = 1
    private var time = 0.0, fill = 0.0, clear = 0.0

    override func draw(in view: MTKView) {
        let dt = tick()
        time += dt
        if loops {
            let p = (time + Double(seed % 7) * 0.9).truncatingRemainder(dividingBy: 5.4)
            fill = min(1, p / 2.4); clear = max(0, min(1, (p - 3.0) / 1.5))
        } else {
            fill += (max(progress, min(0.6, time * 0.46)) - fill) * min(1, dt * (open ? 16 : 5))
            if open { fill = max(fill, min(1, fill + dt * 2.8)); if fill > 0.90 { clear = min(1, clear + dt / (opening == .breath ? 1.0 : 0.80)) } }
        }
        var u = LightUniforms(pane: pane)
        // A site you know tints the glass its own colour.
        if let first { u.cool = u.cool * 0.35 + first.simd * 0.65; u.tint = u.tint * 0.6 + first.simd * 0.4 }
        u.time = Float(time) + 3; u.fill = Float(fill); u.clear = Float(clear); u.mode = opening.mode
        u.seed = Float(seed % 97) / 97
        guard drawableSize.width > 8, let pipe = Lamp.shared.veil, let pass = currentRenderPassDescriptor, let drawable = currentDrawable, let buffer = Lamp.shared.queue?.makeCommandBuffer(), let enc = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        u.size = SIMD2(Float(drawable.texture.width), Float(drawable.texture.height)); u.scale = Float(density)
        enc.setRenderPipelineState(pipe)
        enc.setFragmentBytes(&u, length: MemoryLayout<LightUniforms>.stride, index: 0)
        enc.setFragmentTexture(Lamp.shared.noise, index: 2)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
        buffer.present(drawable); buffer.commit()
        if clear >= 1, let done = opened { opened = nil; DispatchQueue.main.async(execute: done) }
    }
}

struct VeilView: UIViewRepresentable {
    var pane: Pane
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
        v.pane = pane; v.opening = opening; v.first = first; v.progress = progress; v.open = open; v.seed = seed
    }
}
